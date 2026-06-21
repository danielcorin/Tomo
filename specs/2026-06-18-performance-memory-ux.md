# Performance, Memory & UX Improvements

A prioritized set of improvements found while reviewing the codebase. Findings are
grouped by impact. Each item lists the location, the problem, and the intended fix.

## Tier 1 — Streaming render cascade (highest impact)

Streaming a response is the most-used path and currently does excessive work per token.

In `ChatStreamingController.startStreamingResponse()` each streamed chunk triggers:

```swift
await MainActor.run {
    if let index = viewModel.messages.firstIndex(where: { $0.id == assistantMessageId }) {
        viewModel.messages[index].content += content
    }
}
```

Per chunk this causes:
1. A hop to the main actor inside the `for try await` loop.
2. An O(n) `firstIndex` scan of the messages array (the message is always last).
3. `@Published messages` firing; `Message`'s synthesized `Equatable` compares the full
   `content` string on every change.
4. A full markdown re-parse of the entire accumulated text via
   `MarkdownView(content:)` in `MessageContentView`. A long answer re-parses markdown
   once per token over an ever-growing string.

### Fixes
- **Coalesce updates**: buffer incoming deltas and flush to `messages[i].content` on a
  timer (~30–60ms / display-refresh cadence) instead of per token.
- **Cache the assistant message index** once after `append` (`messages.count - 1`)
  instead of `firstIndex` per chunk.
- **Accumulate the buffer off the main actor**, hopping to main only at flush time.

Together these remove the great majority of streaming CPU and re-renders.

## Tier 1 — Search runs uncached on every keystroke

`SearchBar` calls `performSearch()` on every character with no debounce. `findRanges`
calls `content.lowercased()` on every message for every keystroke, allocating a fresh
lowercased copy of the whole transcript per keypress.

### Fixes
- **Debounce** ~200–300ms before searching.
- **Cache lowercased content** per message, rebuilt only when the transcript changes.

The model selector filter in `ModelSelector` has the same no-debounce + repeated
`.lowercased()` shape (lower severity since model lists are smaller); apply the same
treatment.

## Tier 2 — Memory: full uncompressed `NSImage` retained

`MessageImage` and `ImageAttachment` both store a raw `NSImage`. Screenshots can be tens
of MB uncompressed, and copies live in the attachment, the committed message, and again
as a base64 string when sent to the API. Nothing evicts them after send.

### Fixes
- Store **compressed JPEG `Data`** (using the existing `NSImage+Compression`) and expose
  `image` as a computed accessor.
- Cache the recompressed thumbnail in `ImagePreviewPopover.compressedImage`, which is
  currently recomputed every render.

## Tier 2 — Syntax highlighting on the main thread, never cached

`StandardHighlightedCode` already debounces (250ms `.task(id:)`), but
`HighlightrManager.highlight` is `@MainActor`, so large code blocks block the UI, and
results are not cached. Scrolling a block off/on-screen re-highlights from scratch.

### Fixes
- Run highlighting in a background context (`Task.detached`).
- Add a bounded LRU cache in `HighlightrManager` keyed by `(code hash, language, theme)`.

## Tier 3 — Smaller items

- **`DeepNestingDetector.detectDeeplyNestedLists`** runs in a computed `var` in
  `MessageView`, re-parsing content on every body eval. Cache by content hash.
- **Markdown theme rebuilt twice per render** in `MarkdownView` (both `if`/`else`
  branches call `MarkdownThemeBuilder.theme(...)`). Memoize per `(role, colorScheme)`.
- **`NSWorkspace+AppIcon`** does synchronous file-existence checks + icon loads,
  uncached, on every attachment display. Add an icon cache keyed by bundle id.
- **No debounce/loading/empty states** in search & model selector UI — typing feels
  laggy and "no results" is ambiguous.
- **`WindowManager.makeVisible()`** runs identical activation work in both branches —
  collapse to one path.
- **`ChatStreamingController` holds `viewModel` as `unowned`** — safe given current
  ownership, but `weak` + guard removes a teardown crash risk.

## Recommended order

1. Streaming coalescing + cached index (Tier 1) — fixes the dominant cost.
2. Search debounce + lowercased cache (Tier 1).
3. Compressed image storage (Tier 2, memory).
4. Background + cached highlighting (Tier 2).
5. Tier 3 cleanups.

Items 1–4 are the high-leverage set: smoother streaming, responsive search, and a large
drop in memory for image-heavy chats.
