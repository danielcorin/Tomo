# Codebase Review — Bugs, Concerns & Maintainability

Date: 2026-06-17
Scope: Full pass over `Tomo/` (~12.6k lines of Swift) — services, view models, views, models, app lifecycle, and tests.

This document catalogs concrete issues found during a comprehensive review, prioritized by severity. Each item cites `file:line` and proposes a fix. Findings tagged **(verified)** were confirmed by reading the source directly; the rest were surfaced by subsystem review and are high-confidence but worth a quick double-check before fixing.

---

## Critical

### C1. API keys and full chat payloads are logged in release builds — `Services/OpenAIService.swift:60,66,86,92` (verified)
All four `OpenAIServiceFactory.service(...)` call sites pass `debugEnabled: true` unconditionally. SwiftOpenAI's debug mode logs request/response bodies (and typically the `Authorization: Bearer <key>` header) to the console/os_log — in **every** build, including shipped releases. This leaks user API keys and the entire conversation content to anyone who can read the system log.

Fix: gate behind `#if DEBUG`, or remove. e.g. `debugEnabled: { #if DEBUG true #else false #endif }()`.

### C2. Streaming writes can land in the wrong message — `ViewModels/ChatStreamingManager.swift:31,42-43` (verified)
`assistantMessageIndex` is captured as `messages.count - 1` at stream start (line 31), then used to index `messages[assistantMessageIndex]` inside each chunk's `MainActor.run` (lines 42-43). The guard `assistantMessageIndex < messages.count` only prevents an out-of-bounds crash — it does **not** prevent writing into a *different* message that now occupies that index. Any mutation of `messages` during streaming (delete pair, clear, regenerate, truncate) makes the index stale and corrupts an unrelated message.

Fix: track the assistant message by its `UUID` and re-resolve the index with `firstIndex(where:)` on each chunk.

### C3. Overlapping / cancelled streams are not awaited before `messages` is rebuilt — `ViewModels/ChatStreamingManager.swift:33,69-94,165-182` (verified)
`streamingTask?.cancel()` is asynchronous and the code never `await`s the task's termination before reassigning `messages` or starting a new stream. The streaming loop (line 38) has **no** `try Task.checkCancellation()` inside it — cancellation relies entirely on the underlying SwiftOpenAI stream throwing. Consequences:
- `truncateResponse()` (Stop button) cancels, then immediately removes/restores messages; a queued chunk write can still fire afterward and resurrect or corrupt the message.
- `regenerateResponse()` cancels then rebuilds `messages` in a new `Task`; the old task's pending chunk writes can land in the new conversation.

Fix: `await streamingTask?.value` before mutating `messages` or starting a new stream, add `try Task.checkCancellation()` at the top of the chunk loop, and gate writes with a generation token.

---

## High

### H1. NotificationCenter observer leaked + re-registered on every appearance — `Views/Main/ChatView.swift:75-77` and `ContentView.swift:71-78` (verified ChatView)
`onAppear` registers a closure observer for `.windowSettingsChanged`, never removes it, stores no token, and captures the view struct strongly. Each appearance adds another observer, so the handler runs N times after N appearances and the closures live for the app's lifetime. The adjacent `.opacitySettingsChanged` handler already uses the correct `.onReceive(publisher:)` pattern.

Fix: replace with `.onReceive(NotificationCenter.default.publisher(for: .windowSettingsChanged))`, or drive `hideTrafficLights` from `@AppStorage`.

### H2. Provider API keys are keyed on a lossy, collision-prone sanitized name — `Services/KeychainService.swift:141-151` + `Models/Provider.swift` (verified)
`sanitizeProviderName` lowercases and replaces disallowed chars with `_`, so distinct provider names collide: `"My-Key"`, `"my key"`, and `"my_key"` all map to keychain key `provider.my_key.apikey`, silently overwriting each other's secrets. `ProviderConfigurationManager.addProvider` only guards against exact-string name equality, not the sanitized form, so duplicates pass the check then clobber the same slot. A name of all-invalid chars (`"@@@"`) sanitizes to `""`, yielding `provider..apikey`.

Fix: key the keychain entry on the stable `provider.id.uuidString` (the UUID scheme already exists, labeled "legacy"), not the mutable display name. Validate non-empty.

### H3. `updateProvider` orphans the old keychain entry on rename — `Services/ProviderConfigurationManager.swift:92-103`
If a provider's `name` changes, the old sanitized-name keychain entry is never deleted (leaking the secret), and a rename can collide with another provider's sanitized key (see H2). Also silently no-ops if the id isn't found.

Fix: detect name change, migrate/delete the old key, throw on not-found. (Resolved for free by H2's UUID keying.)

### H4. Keychain item not pinned to data-protection keychain; save is non-atomic — `Services/KeychainService.swift:34-64` (verified)
`save` sets `kSecAttrAccessibleWhenUnlocked` but not `kSecUseDataProtectionKeychain: true` or `kSecAttrSynchronizable: false`, so the key may land in the legacy file keychain and/or sync via iCloud Keychain. `SecItemDelete` then `SecItemAdd` (lines 57-60) is non-atomic — a crash between them loses the key — and the delete status is ignored. The `SecAccessControlCreateWithFlags` uses empty flags `[]` (no biometric/presence requirement), making the `LAContext` and `kSecUseAuthenticationContext` (lines 43-53) pure overhead that enforces nothing; the force-cast `access as Any` silently inserts `nil` if creation fails.

Fix: add `kSecUseDataProtectionKeychain: true` and `kSecAttrSynchronizable: false`; prefer `SecItemUpdate` with add-on-not-found; drop the no-op access-control/LAContext or make it enforce real `.userPresence`.

### H5. NSRange / `String.count` mismatch breaks search for non-ASCII text — `Views/Components/Search/SearchService.swift:52,59,119-120` and `SearchScrollHandler.swift:54`
Ranges are built with `NSRange(location: 0, length: messageText.count)` (Swift Character count) then passed to `NSString.range(of:options:range:)`, which expects UTF-16 code-unit offsets. For emoji/combining marks the two disagree, so matches are missed, mis-located, or rejected by the bounds check. `SearchScrollHandler` then mixes a UTF-16 offset with Character-based `prefix(...)`. Can also feed an invalid range into the force-unwrapped `AttributedString.Index` conversion in `HighlightedText.swift:28` → crash.

Fix: use `(content as NSString).length` and NSString-based slicing consistently, or convert to `Range<String.Index>` once and stay in String space.

### H6. Network/state reads race against `reload()` — `Services/OpenAIService.swift` (verified)
`reload()`/`loadOpenAIService()` are `@MainActor` and write `openAIService`/`currentModel`, but `chat`/`streamChat`/`getService`/`isConfigured`/`model` are non-isolated and read those same non-`Sendable` stored properties. A `reload()` concurrent with an in-flight `chat()` is a data race. The class also keeps a dead `private var service: OpenAIService?` (line 7) and an unsynchronized `static var sharedService` lazy singleton (lines 5-15) that will break under Swift 6 strict concurrency.

Fix: isolate the whole class to `@MainActor` (or back it with an actor); replace `shared()` with `@MainActor static let shared`; delete the unused `service` property.

---

## Medium

### M1. Synchronous syntax highlighting runs inside `body` — `Views/Components/Message/CodeBlockViews.swift:87-91`
`HighlightrManager.shared.highlight(...)` (JavaScriptCore-backed, slow) runs synchronously in `body` and re-runs on every unrelated re-render (hover, color scheme, theme) once streaming stops. `HighlightrManager` is a non-`Sendable` shared singleton whose mutable `currentTheme` is thrashed when two visible code blocks use different themes.

Fix: compute the highlighted `AttributedString` in a `@State`/`.task` keyed on `(codeText, language, theme, colorScheme)`; mark `HighlightrManager` `@MainActor` and cache one instance per theme. (Note: commit history shows prior lag work — "Address lag with large text attachments" — confirming perf sensitivity here.)

### M2. Pasteboard text capture is racy and clobbers the user's clipboard — `Services/TextCaptureService.swift:171-231`
Synthesizes Cmd+C, then `usleep(50000)` (a 50 ms **blocking** sleep on the `@MainActor`, freezing the UI), then reads the pasteboard. It cannot tell "copy produced new text" from "stale clipboard contents," so it may capture whatever was already there; it restores only `.string`, dropping any image/RTF the user had copied.

Fix: compare `NSPasteboard.changeCount` with a bounded async poll instead of a fixed sleep; preserve all pasteboard item types on restore.

### M3. Five parallel attachment arrays kept in manual lockstep — `ViewModels/ChatViewModel.swift:10-13`, `MessageAttachmentManager.swift:117-121`
`selectedImages`, `selectedImageTimestamps`, `selectedSourceApps`, `selectedBundleIdentifiers`, `selectedTexts` are mutated independently. `buildMessageImages` uses nested `zip`, which silently truncates to the shortest array — any length divergence permanently drops images.

Fix: collapse into a single `[ImageAttachment]` struct array (the codebase already has `ImageWithTimestamp`/`MessageImage` to model this).

### M4. `WindowManager.mainWindow` can point at the Settings window — `Services/WindowManager.swift:64-79,182-202`
`windowDidBecomeMain` assigns `mainWindow` to *any* window that becomes main; the `title == "Tomo"` check only gates delegate/config, not the assignment. `makeVisible` then keys/orders-front whatever `mainWindow` holds — potentially the Settings window.

Fix: only assign `mainWindow` when `window.title == "Tomo"`.

### M5. Stale animation completion handlers reset shared state — `Services/WindowPositioningService.swift:105-151`
Both `startWindowAnimation` and `updateAnimationTarget` schedule completions that call `resetAnimationState()`. When a new move supersedes an in-flight animation, the original completion still fires and clobbers `isAnimating`/frames mid-animation, producing jumpy windows.

Fix: tag each animation with an incrementing id; ignore completions whose id is stale.

### M6. ScreenshotService can hang forever if the process fails to spawn — `Services/ScreenshotService.swift:71-101`
A detached `Task` busy-waits every 10 ms on `task.isRunning`. If `task.launch()` fails (e.g. `screencapture` missing), no `terminationHandler` fires and the `withCheckedContinuation` never resumes — the `await` hangs permanently. The poll loop also retains `self` via `logger` with no `[weak self]` or iteration cap.

Fix: `try task.run()` inside `do/catch` that resumes the continuation on failure; cap the poll loop.

### M7. `OpenAIURLParser` mishandles scheme-less URLs and drops query/version inconsistently — `Models/OpenAIURLParser.swift:8-42`
A bare host like `localhost:11434` (no scheme) parses such that `scheme == "localhost"` and `host == nil`, producing a malformed base URL. Query strings are silently discarded. The returned version is `nil` in one branch and `""` in another (lines 36 vs 40), which can yield URLs like `https://host//chat`.

Fix: validate scheme presence (default to `https://`), preserve needed components, use a consistent `nil`/value for version. Note: `OpenAIURLParserTests.swift` exists (85 lines) — extend it with these cases.

### M8. Persona load can permanently destroy a recoverable-but-corrupt store — `Services/PersonaManager.swift:17-52`
In the migration branch a decode failure sets `personas = []` then `savePersonas()` overwrites the (possibly recoverable) corrupt blob; the non-migration branch leaves `personas` untouched on failure. Inconsistent and lossy.

Fix: handle decode errors explicitly; never overwrite the persisted blob on a decode failure.

### M9. Settings save-on-disappear loses edits and duplicates state — `Views/Main/SettingsView.swift:110-114,134,144-203`
All 9 UI settings are mirrored into `@State` and written only in `onDisappear`. Terminating with Settings open loses changes. `loadSettings` uses `?? false` for a key that `saveSettings` defaults to `?? true` (lines 134 vs 154) — inconsistent defaults for the same key. The load/save/diff boilerplate over `UserDefaults` mirrors is exactly what `@AppStorage` eliminates.

Fix: migrate these settings to `@AppStorage` (or a settings store); reconcile the default mismatch.

### M10. Errors flattened to `NSError` code 1 — `Services/OpenAIService.swift:124-161,169-207` (verified)
Every failure (not configured, API error, transport error) collapses to `domain: "OpenAIService", code: 1`. Callers can't distinguish "no API key" from "rate limited."

Fix: define a typed `enum OpenAIServiceError: LocalizedError` with distinct cases (the project's own rules call for `LocalizedError`).

---

## Low

- **L1. Captured text is interpolated into pseudo-XML without escaping** — `ViewModels/ChatStreamingManager.swift:126-128` (verified). Content containing `</content>` or `</captured_text>` breaks the structure sent to the model. Escape or use a delimiter that can't appear in content.
- **L2. Force-unwrap `NSApp.windows.first!`** — `Services/ChatExportService.swift:64`. Traps if no window exists when exporting. Present the save panel without a parent (`panel.begin { }`) when none is found.
- **L3. `unsafeBitCast` to `AXUIElement`** — `Services/TextCaptureService.swift:159`. After the `CFGetTypeID` check, prefer the checked bridge cast `element as! AXUIElement`.
- **L4. `LaunchAtLoginManager` persists the flag even when (un)register throws** — `Services/LaunchAtLoginManager.swift:13-16,26-34`. Stored state diverges from actual `SMAppService.mainApp.status`. Persist only on success, or read status as source of truth.
- **L5. Redundant `Task { @MainActor in ... }` wrappers on an already-`@MainActor` class** — `ChatViewModel.swift:71,102-117,173-178`, `MessageAttachmentManager`, `ProviderConfigurationManager.swift:176-180`, `TomoApp.swift:111-152`. These add a runloop hop, turning synchronous ops async and creating ordering hazards (e.g. `sendMessage` doesn't append synchronously). Call directly.
- **L6. Magic-delay coordination** — `TomoApp.swift` (`asyncAfter(0.1)` between `.stopStreaming` and `.clearChat`), `AppDelegate.swift:45-68` (`asyncAfter(0.2)` after activation-policy toggle, window matched by title/subview). Replace timers with awaited cancellation; identify windows by a stable property, not localized title.
- **L7. `ForEach(..., id: \.offset)`** — `SelectorModelsList.swift:23,114`, `AddProviderView.swift:178`. Array offset as identity mis-animates and can mis-attach `@State` on filter/reorder. Use stable IDs (`provider.id`, model string).
- **L8. Dead `colorScheme` ternaries returning the same value in both branches** — `MessageView.swift:215,219,230,233`, `MarkdownTheme.swift:52-54,118-120`. Either supply the intended dark/light values or remove the conditional.
- **L9. Broken/pointless attachment memoization** — `MessageView.swift:24,97-100,143,177-179`. `cachedAttachments` is set once in `onAppear`, never invalidated when `message` changes, and falls back to recompute anyway. Make it a plain computed property keyed off the `let message`.
- **L10. Accessibility gaps** — icon-only buttons rely on `.help()` (not a VoiceOver label) in `CodeBlockViews.swift:168-190`, `ProviderCard.swift:78-98`, `MessageActionButtons`; hover-only affordances (copy button, message actions) are keyboard/VoiceOver-unreachable; selection/active state is color-only. Add `accessibilityLabel`/traits; make hover affordances focusable.

---

## Cross-cutting / Maintainability

### X1. Near-zero test coverage
`TomoTests/TomoTests.swift` is an empty stub (`func example()` with no assertions). The only real tests are `OpenAIURLParserTests.swift` (85 lines). None of the high-risk logic — keychain key derivation, streaming lifecycle, message conversion, provider config, search range math — is tested. The project's own rules call for unit tests on business logic with DI and mocks. **Recommendation:** add tests for C2/C3 (streaming), H2 (keychain keying), H5/M7 (range + URL parsing) first — they're pure-logic and high-severity.

### X2. Design-system duplication — `Design/DesignSystem.swift` vs `Design/DesignSystemRawRepresentable.swift`
`Spacing.value`/`Radius.value`/`Duration.value` (computed switches) are re-defined byte-for-byte as `rawValue` in the RawRepresentable file. Call sites use both interchangeably (e.g. `ChatView` `.rawValue` vs `SelectorModelsList` `.value`), so every constant is maintained twice. Pick `RawRepresentable` (gives `rawValue` for free) and delete the `value` properties. Separately, many raw literals bypass the design system entirely (`ChatView.swift:41-42,104`, `ModelSelector.swift:76-78`, `ProviderCard.swift`, etc.).

### X3. Duplicated selection/index logic across the ModelSelector — `ModelSelector.swift:184-237` vs `SelectorModelsList.swift:9-95`
`allFilteredModels`, `findCurrentlySelectedModelIndex()`, and `getGlobalIndex` are implemented near-identically in both files (and twice within `SelectorModelsList`). The keyboard-nav index and the scroll-to index can drift out of sync. Extract one helper owning the provider→flat-model mapping.

### X4. Repeated `DispatchQueue.main.asyncAfter` focus/scroll hacks
Focus and scroll are driven by ad-hoc delays tied to animation constants across `ModelSelector.swift:81,121,215,279`, `ChatInputView.swift:129`, `ScreenshotHelperView.swift:82,105,118`, `SelectorModelsList.swift:56`. Timing-dependent and duplicated. Centralize focus management (e.g. a single focus coordinator) rather than scattering magic delays.

### X5. `ChatViewModel` is one fat `@MainActor` type split across three files
`ChatViewModel` + `ChatStreamingManager` + `MessageAttachmentManager` (~515 lines total) are extensions on a single type, satisfying the 300-line-per-file rule by mechanics rather than by separating concerns. The streaming lifecycle (C2/C3) and attachment state (M3) are strong candidates for genuinely separate types/actors with clear ownership.

### X6. Component-per-file rule violations — `SelectorModelsList.swift` (4 view structs), `CodeBlockViews.swift` (5 structs), `PersonaEditView.swift` (bundles a `NativeTextEditor` `NSViewRepresentable` that a comment says is "reused"/duplicated from `SystemPromptSettingsView`). Split out and dedupe the shared `NativeTextEditor`.

---

## Suggested fix order

1. **C1** (key/chat logging) — one-line security fix, ship immediately.
2. **C2 + C3** (streaming correctness) — together; they share the generation-token/await fix.
3. **H2 + H3 + H4** (keychain keying & hardening) — switch to UUID keys, add data-protection attrs.
4. **H1** (observer leak) — trivial `.onReceive` swap.
5. **H5 + M7** (range/URL correctness) — pure logic, add tests alongside (X1).
6. **H6** (OpenAIService isolation) — `@MainActor` the class.
7. Remaining Medium/Low and the cross-cutting cleanups as capacity allows.
