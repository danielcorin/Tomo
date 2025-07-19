import Foundation
import SwiftUI

@MainActor
class SearchService: ObservableObject {
    @Published var isSearchVisible = false
    @Published var searchQuery = ""
    @Published var searchMatches: [(messageId: UUID, ranges: [NSRange])] = []
    @Published var currentMatchIndex = 0

    private var messages: [Message] = []
    private var lastSearchQuery = ""

    func showSearch(messages: [Message]) {
        guard !messages.isEmpty else { return }
        self.messages = messages
        isSearchVisible = true
        // Post notification to focus search input (whether opening or refocusing)
        NotificationCenter.default.post(name: NSNotification.Name("FocusSearchInput"), object: nil)
    }

    func hideSearch() {
        isSearchVisible = false
        clearSearch()
    }

    func clearSearch() {
        searchQuery = ""
        searchMatches = []
        currentMatchIndex = 0
        lastSearchQuery = ""
    }

    func performSearch() {
        guard !searchQuery.isEmpty else {
            searchMatches = []
            currentMatchIndex = 0
            lastSearchQuery = ""
            return
        }

        let queryChanged = searchQuery != lastSearchQuery
        lastSearchQuery = searchQuery

        var matches: [(messageId: UUID, ranges: [NSRange])] = []

        for message in messages {
            let content = message.content
            let searchText = searchQuery.lowercased()
            let messageText = content.lowercased()

            var searchRange = NSRange(location: 0, length: messageText.count)
            var ranges: [NSRange] = []

            while searchRange.location < messageText.count {
                let foundRange = (messageText as NSString).range(of: searchText, options: [], range: searchRange)
                if foundRange.location != NSNotFound {
                    ranges.append(foundRange)
                    searchRange = NSRange(location: foundRange.location + foundRange.length, length: messageText.count - (foundRange.location + foundRange.length))
                } else {
                    break
                }
            }

            if !ranges.isEmpty {
                matches.append((messageId: message.id, ranges: ranges))
            }
        }

        searchMatches = matches

        // Reset currentMatchIndex only if the query changed or if we have no matches or if the current index is out of bounds
        let newTotalMatchCount = matches.reduce(0) { $0 + $1.ranges.count }
        if queryChanged || newTotalMatchCount == 0 || currentMatchIndex >= newTotalMatchCount {
            currentMatchIndex = 0
        }
    }

    func navigateToNextMatch() {
        guard totalMatchCount > 0 else { return }
        currentMatchIndex = (currentMatchIndex + 1) % totalMatchCount
        scrollToCurrentMatch()
    }

    func navigateToPreviousMatch() {
        guard totalMatchCount > 0 else { return }
        currentMatchIndex = currentMatchIndex == 0 ? totalMatchCount - 1 : currentMatchIndex - 1
        scrollToCurrentMatch()
    }

    /// Scrolls to the current search match with precise positioning
    private func scrollToCurrentMatch() {
        guard let matchInfo = getCurrentMatch() else { return }

        // Validate bounds before proceeding
        guard let message = messages.first(where: { $0.id == matchInfo.messageId }),
              let matchData = searchMatches.first(where: { $0.messageId == matchInfo.messageId }),
              matchInfo.rangeIndex >= 0,
              matchInfo.rangeIndex < matchData.ranges.count
        else {
            // Fallback to simple center positioning if validation fails
            NotificationCenter.default.post(
                name: NSNotification.Name("ScrollToSearchMatch"),
                object: SearchMatchScrollInfo(
                    messageId: matchInfo.messageId,
                    matchRange: NSRange(location: 0, length: 0),
                    messageContent: "",
                    containerWidth: 600, // Safe fallback
                    viewportHeight: 400, // Safe fallback
                    useFallbackPositioning: true
                )
            )
            return
        }

        let matchRange = matchData.ranges[matchInfo.rangeIndex]

        // Validate match range against message content
        guard matchRange.location >= 0,
              matchRange.location + matchRange.length <= message.content.count
        else {
            // Invalid range, use fallback positioning
            NotificationCenter.default.post(
                name: NSNotification.Name("ScrollToSearchMatch"),
                object: SearchMatchScrollInfo(
                    messageId: matchInfo.messageId,
                    matchRange: NSRange(location: 0, length: 0),
                    messageContent: message.content,
                    containerWidth: 600,
                    viewportHeight: 400,
                    useFallbackPositioning: true
                )
            )
            return
        }

        // Constants for viewport estimation with more conservative values
        let defaultWindowWidth: CGFloat = 1000
        let defaultWindowHeight: CGFloat = 700
        let uiElementsWidth: CGFloat = 250 // More conservative estimate
        let uiElementsHeight: CGFloat = 350 // More conservative estimate
        let minContainerWidth: CGFloat = 400
        let minViewportHeight: CGFloat = 300

        // Get current window dimensions with better error handling
        let window = NSApplication.shared.mainWindow
        let windowWidth = window?.frame.width ?? defaultWindowWidth
        let windowHeight = window?.frame.height ?? defaultWindowHeight

        // Validate window dimensions
        guard windowWidth > 0 && windowHeight > 0 else {
            // Use fallback if window dimensions are invalid
            NotificationCenter.default.post(
                name: NSNotification.Name("ScrollToSearchMatch"),
                object: SearchMatchScrollInfo(
                    messageId: matchInfo.messageId,
                    matchRange: matchRange,
                    messageContent: message.content,
                    containerWidth: 600,
                    viewportHeight: 400,
                    useFallbackPositioning: true
                )
            )
            return
        }

        // Calculate container dimensions with bounds checking
        let estimatedContainerWidth = max(minContainerWidth, min(windowWidth - uiElementsWidth, windowWidth * 0.8))
        let estimatedViewportHeight = max(minViewportHeight, min(windowHeight - uiElementsHeight, windowHeight * 0.7))

        let scrollInfo = SearchMatchScrollInfo(
            messageId: matchInfo.messageId,
            matchRange: matchRange,
            messageContent: message.content,
            containerWidth: estimatedContainerWidth,
            viewportHeight: estimatedViewportHeight,
            useFallbackPositioning: false
        )

        // Use a more reliable approach than arbitrary delay
        if Thread.isMainThread {
            // Small delay to ensure UI state consistency
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                NotificationCenter.default.post(
                    name: NSNotification.Name("ScrollToSearchMatch"),
                    object: scrollInfo
                )
            }
        } else {
            DispatchQueue.main.async {
                NotificationCenter.default.post(
                    name: NSNotification.Name("ScrollToSearchMatch"),
                    object: scrollInfo
                )
            }
        }
    }

    private var totalMatchCount: Int {
        searchMatches.reduce(0) { $0 + $1.ranges.count }
    }

    func getCurrentMatch() -> (messageId: UUID, rangeIndex: Int)? {
        guard totalMatchCount > 0, currentMatchIndex >= 0, currentMatchIndex < totalMatchCount else { return nil }

        var currentCount = 0
        for (messageId, ranges) in searchMatches {
            if currentMatchIndex < currentCount + ranges.count {
                let rangeIndex = currentMatchIndex - currentCount
                return (messageId: messageId, rangeIndex: rangeIndex)
            }
            currentCount += ranges.count
        }
        return nil
    }

    func getCurrentMatchInfo() -> (current: Int, total: Int) {
        return (current: searchMatches.isEmpty ? 0 : currentMatchIndex + 1, total: totalMatchCount)
    }

    func updateMessages(_ messages: [Message]) {
        self.messages = messages
        if isSearchVisible && !searchQuery.isEmpty {
            performSearch()
        }
    }
}

/// Information needed to precisely scroll to a search match
struct SearchMatchScrollInfo {
    let messageId: UUID
    let matchRange: NSRange
    let messageContent: String
    let containerWidth: CGFloat
    let viewportHeight: CGFloat
    let useFallbackPositioning: Bool

    init(messageId: UUID, matchRange: NSRange, messageContent: String, containerWidth: CGFloat, viewportHeight: CGFloat, useFallbackPositioning: Bool = false) {
        self.messageId = messageId
        self.matchRange = matchRange
        self.messageContent = messageContent
        self.containerWidth = containerWidth
        self.viewportHeight = viewportHeight
        self.useFallbackPositioning = useFallbackPositioning
    }
}
