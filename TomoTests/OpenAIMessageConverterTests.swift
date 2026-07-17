import Foundation
import SwiftOpenAI
import SwiftUI
import Testing
@testable import Tomo

@MainActor
struct OpenAIMessageConverterTests {
    private let converter = OpenAIMessageConverter()

    private func withNoPersona<T>(_ body: () -> T) -> T {
        let previous = PersonaManager.shared.selectedPersona
        PersonaManager.shared.selectedPersona = nil
        defer { PersonaManager.shared.selectedPersona = previous }
        return body()
    }

    private func textContent(_ content: ChatCompletionParameters.Message.ContentType) -> String? {
        if case let .text(value) = content { return value }
        return nil
    }

    private func arrayContent(
        _ content: ChatCompletionParameters.Message.ContentType
    ) -> [ChatCompletionParameters.Message.ContentType.MessageContent]? {
        if case let .contentArray(values) = content { return values }
        return nil
    }

    // MARK: - xmlEscape

    @Test func xmlEscapeReplacesAmpersand() {
        #expect(converter.xmlEscape("a & b") == "a &amp; b")
    }

    @Test func xmlEscapeReplacesAngleBrackets() {
        #expect(converter.xmlEscape("<tag>") == "&lt;tag&gt;")
    }

    @Test func xmlEscapeEscapesAmpersandBeforeAngleBracketsToAvoidDoubleEscaping() {
        // If "<" were escaped before "&", the resulting "&lt;" would be re-escaped
        // into "&amp;lt;". Ordering must escape "&" first.
        #expect(converter.xmlEscape("<") == "&lt;")
        #expect(converter.xmlEscape("a < b & c > d") == "a &lt; b &amp; c &gt; d")
    }

    @Test func xmlEscapeLeavesPlainTextUnchanged() {
        #expect(converter.xmlEscape("hello world") == "hello world")
    }

    @Test func xmlEscapeHandlesEmptyString() {
        #expect(converter.xmlEscape("") == "")
    }

    // MARK: - Role mapping

    @Test func mapsUserAssistantSystemRoles() {
        withNoPersona {
            let messages = [
                Message(role: .user, content: "u", messageImages: []),
                Message(role: .assistant, content: "a", messageImages: []),
                Message(role: .system, content: "s", messageImages: []),
            ]

            let result = converter.convertToOpenAIMessages(messages)

            #expect(result.count == 3)
            #expect(result[0].role == "user")
            #expect(result[1].role == "assistant")
            #expect(result[2].role == "system")
        }
    }

    // MARK: - System prompt prepending (PersonaManager.shared dependency)

    @Test func emptySystemPromptDoesNotPrependSystemMessage() {
        withNoPersona {
            let result = converter.convertToOpenAIMessages([Message(role: .user, content: "hi", messageImages: [])])

            #expect(result.count == 1)
            #expect(result[0].role == "user")
        }
    }

    @Test func explicitSystemPromptConversionCanRunOutsideMainActor() async {
        let converter = OpenAIMessageConverter()
        let messages = [
            Message(
                role: .user,
                content: "",
                messageImages: [],
                texts: [
                    MessageText(
                        text: String(repeating: #"{"speciesId":59}"#, count: 10_000),
                        sourceApp: "Pasteboard"
                    ),
                ]
            ),
        ]

        let result = await Task.detached {
            converter.convertToOpenAIMessages(
                messages,
                systemPrompt: "Keep the answer concise."
            )
        }.value

        #expect(result.count == 2)
        #expect(result[0].role == "system")
        #expect(result[1].role == "user")
        #expect(textContent(result[1].content)?.contains(#"{"speciesId":59}"#) == true)
    }

    @Test func nonEmptySystemPromptIsPrependedAsSystemMessage() {
        let previous = PersonaManager.shared.selectedPersona
        PersonaManager.shared.selectedPersona = Persona(name: "Test", prompt: "You are helpful.")
        defer { PersonaManager.shared.selectedPersona = previous }

        let result = converter.convertToOpenAIMessages([Message(role: .user, content: "hi", messageImages: [])])

        #expect(result.count == 2)
        #expect(result[0].role == "system")
        #expect(textContent(result[0].content) == "You are helpful.")
        #expect(result[1].role == "user")
    }

    // MARK: - Plain text content

    @Test func plainTextMessageProducesTextContent() {
        withNoPersona {
            let result = converter.convertToOpenAIMessages([Message(role: .user, content: "hello", messageImages: [])])

            #expect(result.count == 1)
            #expect(textContent(result[0].content) == "hello")
        }
    }

    @Test func emptyContentMessageProducesEmptyTextContent() {
        withNoPersona {
            let result = converter.convertToOpenAIMessages([Message(role: .user, content: "", messageImages: [])])

            #expect(result.count == 1)
            #expect(textContent(result[0].content) == "")
        }
    }

    // MARK: - Captured text wrapping

    @Test func capturedTextIsWrappedAndAppendedForUserMessages() {
        withNoPersona {
            let message = Message(
                role: .user,
                content: "Look at this",
                messageImages: [],
                texts: [MessageText(text: "captured body", sourceApp: "Safari")]
            )

            let result = converter.convertToOpenAIMessages([message])

            let expected = "Look at this\n\n" +
                "<captured_text><source_app>Safari</source_app>" +
                "<content>captured body</content></captured_text>"
            #expect(textContent(result[0].content) == expected)
        }
    }

    @Test func capturedTextWithoutLeadingContentHasNoSeparator() {
        withNoPersona {
            let message = Message(
                role: .user,
                content: "",
                messageImages: [],
                texts: [MessageText(text: "body", sourceApp: "Notes")]
            )

            let result = converter.convertToOpenAIMessages([message])

            let expected = "<captured_text><source_app>Notes</source_app>" +
                "<content>body</content></captured_text>"
            #expect(textContent(result[0].content) == expected)
        }
    }

    @Test func capturedTextEscapesSourceAppAndContent() {
        withNoPersona {
            let message = Message(
                role: .user,
                content: "",
                messageImages: [],
                texts: [MessageText(text: "a < b & c", sourceApp: "App<&>")]
            )

            let result = converter.convertToOpenAIMessages([message])

            let expected = "<captured_text><source_app>App&lt;&amp;&gt;</source_app>" +
                "<content>a &lt; b &amp; c</content></captured_text>"
            #expect(textContent(result[0].content) == expected)
        }
    }

    @Test func multipleCapturedTextsAreEachWrapped() {
        withNoPersona {
            let message = Message(
                role: .user,
                content: "",
                messageImages: [],
                texts: [
                    MessageText(text: "one", sourceApp: "A"),
                    MessageText(text: "two", sourceApp: "B"),
                ]
            )

            let result = converter.convertToOpenAIMessages([message])

            let expected = "<captured_text><source_app>A</source_app>" +
                "<content>one</content></captured_text>\n\n" +
                "<captured_text><source_app>B</source_app>" +
                "<content>two</content></captured_text>"
            #expect(textContent(result[0].content) == expected)
        }
    }

    @Test func capturedTextIsNotAppliedToAssistantMessages() {
        withNoPersona {
            let message = Message(
                role: .assistant,
                content: "answer",
                messageImages: [],
                texts: [MessageText(text: "ignored", sourceApp: "App")]
            )

            let result = converter.convertToOpenAIMessages([message])

            #expect(textContent(result[0].content) == "answer")
        }
    }

    // MARK: - Image / content array handling

    private func makeSolidImage() -> NSImage {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: 4,
            pixelsHigh: 4,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )!
        let image = NSImage(size: NSSize(width: 4, height: 4))
        image.addRepresentation(rep)
        return image
    }

    @Test func messageWithImageProducesContentArrayWithTextAndImage() {
        withNoPersona {
            let image = makeSolidImage()

            let message = Message(role: .user, content: "describe", images: [image])

            let result = converter.convertToOpenAIMessages([message])

            let array = arrayContent(result[0].content)
            #expect(array != nil)
            #expect(array?.count == 2)
            if case let .text(value)? = array?.first {
                #expect(value == "describe")
            } else {
                Issue.record("Expected first content element to be text")
            }
            if case .imageUrl? = array?.last {
                // ok
            } else {
                Issue.record("Expected last content element to be an image URL")
            }
        }
    }

    @Test func messageWithImageAndEmptyContentOmitsTextElement() {
        withNoPersona {
            let image = makeSolidImage()

            let message = Message(role: .user, content: "", images: [image])

            let result = converter.convertToOpenAIMessages([message])

            let array = arrayContent(result[0].content)
            #expect(array != nil)
            #expect(array?.count == 1)
            if case .imageUrl? = array?.first {
                // ok
            } else {
                Issue.record("Expected the only content element to be an image URL")
            }
        }
    }

    // MARK: - Ordering with system prompt + multiple messages

    @Test func systemPromptIsFirstFollowedByConvertedMessagesInOrder() {
        let previous = PersonaManager.shared.selectedPersona
        PersonaManager.shared.selectedPersona = Persona(name: "Test", prompt: "Be terse.")
        defer { PersonaManager.shared.selectedPersona = previous }

        let messages = [
            Message(role: .user, content: "first", messageImages: []),
            Message(role: .assistant, content: "second", messageImages: []),
        ]

        let result = converter.convertToOpenAIMessages(messages)

        #expect(result.count == 3)
        #expect(result[0].role == "system")
        #expect(result[1].role == "user")
        #expect(textContent(result[1].content) == "first")
        #expect(result[2].role == "assistant")
        #expect(textContent(result[2].content) == "second")
    }
}
