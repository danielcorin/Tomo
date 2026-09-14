import Foundation

/// Keeps thinking off stdout so a streamed answer can still be piped to another command.
struct CLIStreamOutput {
  let streamAnswer: Bool
  let showThinking: Bool
  var standardOutput: FileHandle = .standardOutput
  var standardError: FileHandle = .standardError
  private(set) var printedAnswer = false
  private var printedThinking = false
  private var thinkingIsOpen = false
  private var answerNeedsNewline = false

  init(streamAnswer: Bool, showThinking: Bool, standardOutput: FileHandle = .standardOutput, standardError: FileHandle = .standardError) {
    self.streamAnswer = streamAnswer
    self.showThinking = showThinking
    self.standardOutput = standardOutput
    self.standardError = standardError
  }

  mutating func receive(_ response: TomoResponse) {
    if showThinking, let thinking = response.thinkingChunk, !thinking.isEmpty {
      writeThinking(thinking)
    }
    if let answer = response.outputChunk, !answer.isEmpty {
      closeThinking()
      if streamAnswer {
        standardOutput.write(Data(answer.utf8))
        printedAnswer = true
        answerNeedsNewline = true
      }
    }
    if response.isFinal {
      if showThinking, !printedThinking, let thinking = response.inference?.thinking, !thinking.isEmpty {
        writeThinking(thinking)
      }
      finish()
    }
  }

  mutating func finish() {
    closeThinking()
    if answerNeedsNewline {
      standardOutput.write(Data("\n".utf8))
      answerNeedsNewline = false
    }
  }

  private mutating func writeThinking(_ text: String) {
    if !thinkingIsOpen {
      standardError.write(Data("Thinking:\n".utf8))
      thinkingIsOpen = true
    }
    standardError.write(Data(text.utf8))
    printedThinking = true
  }

  private mutating func closeThinking() {
    if thinkingIsOpen {
      standardError.write(Data("\n\n".utf8))
      thinkingIsOpen = false
    }
  }
}
