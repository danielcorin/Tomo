//
//  SearchScrollHandler.swift
//  Tomo
//
//  Created by AI on 4/15/25.
//

import SwiftUI

/// Handles search result scrolling and positioning logic
enum SearchScrollHandler {
    /// Handles scroll to search match notifications and performs the scrolling
    /// - Parameter scrollProxy: The ScrollViewReader proxy for scrolling
    /// - Returns: A view modifier that handles the scroll notification
    static func handleScrollToMatch(scrollProxy: ScrollViewProxy) -> some View {
        EmptyView()
            .onReceive(NotificationCenter.default.publisher(for: .scrollToSearchMatch)) { notification in
                guard let scrollInfo = notification.object as? SearchMatchScrollInfo else { return }

                // Use fallback positioning if requested or if calculations fail
                if scrollInfo.useFallbackPositioning {
                    scrollProxy.scrollTo(scrollInfo.messageId, anchor: .center)
                    return
                }

                // Robust font metrics calculation with fallbacks
                let font = NSFont.monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
                let glyph = font.glyph(withName: "m")

                guard glyph != 0 else {
                    // Fallback to simple center positioning if font metrics fail
                    scrollProxy.scrollTo(scrollInfo.messageId, anchor: .center)
                    return
                }

                let charWidth = font.advancement(forGlyph: glyph).width
                guard charWidth > 0 else {
                    // Fallback if character width is invalid
                    scrollProxy.scrollTo(scrollInfo.messageId, anchor: .center)
                    return
                }

                let charactersPerLine = max(1, Int(scrollInfo.containerWidth / charWidth))

                // Validate match range before calculating text position (UTF-16 units)
                let messageContent = scrollInfo.messageContent
                let contentUTF16Length = (messageContent as NSString).length
                guard scrollInfo.matchRange.location >= 0,
                      scrollInfo.matchRange.location <= contentUTF16Length
                else {
                    scrollProxy.scrollTo(scrollInfo.messageId, anchor: .center)
                    return
                }

                let matchStartIndex = String.Index(
                    utf16Offset: scrollInfo.matchRange.location,
                    in: messageContent
                )
                guard matchStartIndex <= messageContent.endIndex else {
                    scrollProxy.scrollTo(scrollInfo.messageId, anchor: .center)
                    return
                }

                // Calculate actual wrapped lines up to the match
                let textBeforeMatch = String(messageContent[..<matchStartIndex])
                let actualLineNumber = calculateWrappedLineNumber(text: textBeforeMatch, charactersPerLine: charactersPerLine)

                // Calculate total wrapped lines in the message
                let totalWrappedLines = calculateWrappedLineNumber(text: scrollInfo.messageContent, charactersPerLine: charactersPerLine)

                // Validate line calculations
                guard actualLineNumber >= 0, totalWrappedLines > 0 else {
                    scrollProxy.scrollTo(scrollInfo.messageId, anchor: .center)
                    return
                }

                // Calculate precise anchor to make the match line visible
                let anchor = calculatePreciseAnchor(
                    matchLineNumber: actualLineNumber,
                    totalLines: totalWrappedLines,
                    containerWidth: scrollInfo.containerWidth,
                    viewportHeight: scrollInfo.viewportHeight
                )

                scrollProxy.scrollTo(scrollInfo.messageId, anchor: anchor)
            }
    }

    /// Calculates the precise anchor point needed to position a search match at a consistent viewport position
    /// - Parameters:
    ///   - matchLineNumber: The line number where the match appears (0-based)
    ///   - totalLines: Total number of lines in the message after text wrapping
    ///   - containerWidth: Width of the message container (used for line calculation)
    ///   - viewportHeight: Height of the visible viewport area
    /// - Returns: A UnitPoint representing the anchor position for scrolling
    private static func calculatePreciseAnchor(matchLineNumber: Int, totalLines: Int, containerWidth: CGFloat, viewportHeight: CGFloat) -> UnitPoint {
        // Input validation
        guard totalLines > 0, matchLineNumber >= 0, matchLineNumber < totalLines,
              containerWidth > 0, viewportHeight > 0
        else {
            return .center
        }

        guard totalLines > 1 else { return .center }

        // Constants for scroll positioning with validation
        let estimatedLineHeight: CGFloat = max(16, min(30, 20)) // Reasonable line height bounds
        let targetViewportPosition = 0.25 // 25% down from top (slightly more conservative)
        let minSafeAnchor = 0.1 // More conservative bounds
        let maxSafeAnchor = 0.9

        let viewportCapacityInLines = max(1, Int(viewportHeight / estimatedLineHeight))

        // If the entire message fits in the viewport, just center it
        if totalLines <= viewportCapacityInLines {
            return .center
        }

        let linesFromTop = Double(matchLineNumber)
        let totalLinesDouble = Double(totalLines)
        let viewportCapacityDouble = Double(viewportCapacityInLines)

        // Additional validation
        guard totalLinesDouble > 0 else { return .center }

        // Check if the match is in the last viewport worth of content
        let linesFromBottom = totalLinesDouble - linesFromTop
        let isNearBottom = linesFromBottom <= viewportCapacityDouble

        // If the match is near the bottom, prefer bottom positioning to avoid unnecessary scrolling up
        if isNearBottom {
            return .bottom
        }

        // Check if the match is in the first viewport worth of content
        let isNearTop = linesFromTop <= viewportCapacityDouble

        // If the match is near the top, prefer top positioning
        if isNearTop {
            return .top
        }

        // For matches in the middle of long content, use the calculated anchor to position at target viewport position
        let targetViewportLines = viewportCapacityDouble * targetViewportPosition
        let calculatedAnchor = (linesFromTop - targetViewportLines) / totalLinesDouble

        // Apply bounds and fallbacks to prevent extreme positions
        let clampedAnchor = max(minSafeAnchor, min(maxSafeAnchor, calculatedAnchor))

        // Final validation of the anchor value
        guard clampedAnchor.isFinite, !clampedAnchor.isNaN else {
            return .center
        }

        return UnitPoint(x: 0.5, y: clampedAnchor)
    }

    /// Calculates the number of wrapped lines in text based on container width
    /// - Parameters:
    ///   - text: The text to analyze
    ///   - charactersPerLine: Maximum characters per line before wrapping
    /// - Returns: Total number of lines including wrapped lines
    private static func calculateWrappedLineNumber(text: String, charactersPerLine: Int) -> Int {
        // Input validation
        guard !text.isEmpty, charactersPerLine > 0 else {
            return max(0, text.isEmpty ? 0 : 1)
        }

        // Ensure reasonable bounds for characters per line
        let safeCharactersPerLine = max(10, min(1000, charactersPerLine))

        var lineCount = 0
        var currentLineLength = 0

        for char in text {
            if char == "\n" {
                lineCount += 1
                currentLineLength = 0
            } else {
                currentLineLength += 1
                if currentLineLength >= safeCharactersPerLine {
                    lineCount += 1
                    currentLineLength = 0
                }
            }
        }

        // If we have content but no lines counted yet, we have at least one line
        if lineCount == 0 && !text.isEmpty {
            lineCount = 1
        }

        return max(1, lineCount) // Always return at least 1 line for non-empty text
    }
}
