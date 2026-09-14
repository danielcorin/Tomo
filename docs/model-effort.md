# Model effort support

Researched against official provider documentation on September 5–7, 2026. See the [provider generality review](provider-generality-review.md) for fixes and remaining boundaries.

Tomo has one Effort picker above the composer, with selections saved separately for each provider/model pair. Default omits the setting. None explicitly requests no reasoning where supported; it is different from Default. Higher levels generally trade latency and output tokens for more work, but equal names do not imply equal budgets or quality across providers.

⌘E toggles the effort selector while idle; the same toggle is available as **Window → Show Effort Selector**. Visibility is remembered across launches. The selector is always hidden while a response is processing, and the shortcut is disabled until processing ends. The previous visibility choice then takes effect again. Models without supported effort levels still have no selector.

## Provider APIs

| Provider | API field | Model-specific behavior |
| --- | --- | --- |
| OpenAI | Chat Completions: `reasoning_effort`; Responses: `reasoning.effort` | GPT-5.2/5.4/5.5 accept none, low, medium, high, xhigh. GPT-5.1 lacks xhigh. GPT-5 uses minimal instead of none. GPT-6 Astra accepts low through max, without none. |
| Google | Compatibility API: `reasoning_effort`; native Generate Content: `generationConfig.thinkingConfig.thinkingLevel` or `thinkingBudget`; Interactions: `generation_config.thinking_level` | Gemini 3 levels vary by model, topping out at high. Gemini 2.5 uses token budgets in Generate Content. Google's compatibility API translates low/medium/high into those budgets. |
| Anthropic | Native Messages: `output_config.effort` | Opus 4.5 supports low/medium/high; Opus 4.6 and Sonnet 4.6 also support max; Opus 4.7/4.8 support xhigh and max. Adaptive thinking requires a separate `thinking` setting on Claude 4.6–4.8. |
| OpenRouter | Chat Completions: `reasoning.effort` | The picker uses each model's published `reasoning.supported_efforts`, including xhigh and max where accepted. Mandatory reasoning models cannot select None. |

Sources: [OpenAI reasoning guide](https://developers.openai.com/api/docs/guides/reasoning#reasoning-effort), [GPT-5.2](https://developers.openai.com/api/docs/models/gpt-5.2), [GPT-5.1](https://developers.openai.com/api/docs/models/gpt-5.1), [GPT-5](https://developers.openai.com/api/docs/models/gpt-5), [GPT-6 Astra](https://developers.openai.com/api/docs/models/gpt-6-astra), [Google compatibility](https://ai.google.dev/gemini-api/docs/openai#thinking), [Google Generate Content thinking](https://ai.google.dev/gemini-api/docs/generate-content/thinking), [Google Interactions thinking](https://ai.google.dev/gemini-api/docs/thinking), [Anthropic effort](https://platform.claude.com/docs/en/build-with-claude/effort).

## Implementation

`ReasoningEffort` supplies common names. `ModelEffortSupport` combines live Anthropic and OpenRouter metadata with documented direct-provider model aliases and dated snapshots, scoped to the actual provider host. The UI and both inference paths consume these capabilities. Models without discovered or documented capabilities, custom endpoints, and direct OpenAI models requiring Responses instead of Chat Completions do not get an automatic effort picker. Adding a catalog entry does not require changing the UI or transport.

Effort values preserve the provider's string names. Published new effort names can be displayed, saved, and sent without adding enum cases. OpenRouter's explicit lists determine the order and accepted values; null uses the currently documented gateway levels. The picker observes the shared capability layer rather than a particular discovery provider.

OpenRouter's credential-free `/api/v1/models` metadata is refreshed when selecting the provider or sending a request, cached for 24 hours, and retained if refresh fails. Model IDs are matched exactly; Tomo does not guess capabilities for variants or dynamic routers. An omitted `supported_efforts` hides the selector; null accepts all common levels, subject to `mandatory`. Without metadata, Default still works and explicit CLI effort is left for the gateway to validate. See [OpenRouter reasoning discovery](https://openrouter.ai/docs/guides/best-practices/reasoning-tokens#discovering-per-model-reasoning-options) and [Models API](https://openrouter.ai/docs/guides/overview/models).

Anthropic's authenticated `/v1/models` metadata uses the configured API key, with the same 24-hour cache lifetime. Paginated results replace the cache only after every page succeeds. Configured aliases missing from the list are resolved through `GET /v1/models/{model_id}`. Published per-level effort flags and adaptive-thinking support override the documented fallback, including explicit unsupported values; absent capability information retains that fallback. Failed refreshes keep cached data and briefly throttle retries, while a corrected key can retry immediately. Credentials are never persisted in the capability cache. Discovery refreshes the picker and request validation without changing the configured model list or treating a missing model as unavailable to an account. Saved selections survive loading and are validated before sending. Sources: [List Models](https://platform.claude.com/docs/en/api/models/list), [Get Model and alias resolution](https://platform.claude.com/docs/en/api/models/retrieve).

Anthropic capability metadata reports whether adaptive thinking is supported, not whether thinking is enabled by default. Tomo keeps documented default behavior for known models and does not infer defaults for newly discovered models. Selecting effort enables adaptive thinking where supported.

Headless OpenAI and Google prompts use Chat Completions by default. UI streaming and headless `--thinking` prompts use OpenAI Responses and native Gemini Generate Content for supported thinking models so their summaries can be displayed. Anthropic explicitly [ignores `reasoning_effort` in its compatibility layer](https://platform.claude.com/docs/en/cli-sdks-libraries/libraries/openai-sdk), so selecting effort routes Claude to native `/v1/messages`. The adapter sends `output_config.effort` and enables adaptive thinking on compatible models. Opus 4.5 gets output effort without adaptive thinking. Default leaves the effort field unspecified.

The native Gemini endpoint is an implementation choice: [Google also documents thought summaries through its Chat Completions compatibility endpoint](https://ai.google.dev/gemini-api/docs/openai#thinking), using Google-specific fields in `extra_body`. Either route still requires Google-specific thinking configuration.

Claude native requests support Tomo's text, system prompts, image attachments, and conversation history. Prior thinking blocks are not sent back; Anthropic [allows omitting them outside tool use](https://platform.claude.com/docs/en/build-with-claude/thinking#preserving-thinking-blocks). The adapter rejects tool options rather than silently dropping them. Native requests default to 16,000 output tokens, including thinking, and report exhausted output limits. CLI callers can set `max_tokens` to override the cap. Cancellation propagates to streaming requests.

## Thinking disclosure

Assistant messages show a small **Thinking** disclosure above the answer only when the provider returns thinking text. It starts collapsed, can be opened during generation, and shows an activity indicator until answer text arrives or the stream ends. Stopping a response preserves any displayed summary. Summaries live with the in-memory conversation, separate from answer text; ordinary copy, export, search, and subsequent prompts continue to use the answer.

- OpenAI: known GPT reasoning models, o3, and o4-mini use `/v1/responses` with `reasoning.summary: "auto"` and `store: false`. Summary deltas are separate from answer deltas. An explicit None keeps Chat Completions. A summary-specific HTTP 400/403 rejection is retried once without summaries, retaining effort; other errors are surfaced.
- Gemini: known thinking models use `streamGenerateContent` with `includeThoughts: true`. Parts marked `thought: true` populate the disclosure. Effort maps to `thinkingLevel` for Gemini 3 or the documented compatibility budgets for Gemini 2.5. Default leaves level/budget unspecified; None keeps Chat Completions.
- Claude: native UI streams and headless `--thinking` prompts request `thinking.display: "summarized"`. Claude 5 and Mythos Preview already think by default; on Claude 4.6–4.8, selecting an effort enables adaptive thinking. Default on those older models retains the previous behavior. Opaque signatures and redacted blocks are never displayed.
- OpenRouter: Chat Completions streams normalize `reasoning`, `reasoning_content`, and visible `reasoning_details` text/summary entries into the same disclosure. Duplicate representations within a chunk are displayed once; encrypted data and signatures are ignored. `reasoning.exclude` controls visibility independently of effort. Showing thinking does not enable reasoning for a model that has it disabled by default; select effort or explicitly enable it through CLI options. Models that do not return visible traces still show only their answer. See [OpenRouter reasoning](https://openrouter.ai/docs/guides/best-practices/reasoning-tokens) and [streaming](https://openrouter.ai/docs/api_reference/streaming).
- Every Chat Completions-compatible endpoint uses the same response normalizer for `reasoning_content`, `reasoning`, and typed `reasoning_details` text/summary entries, in both deltas and complete messages. No provider name or model allowlist is needed to display those fields. Visible text-part arrays are supported; encrypted details and signatures are ignored. Tomo does not inject provider-specific summary options into unknown endpoints.

UI and CLI streams share SSE framing and response-format parsers. The transport handles comments, UTF-8 boundaries, LF/CRLF/CR delimiters, multiline data events, provider errors, and JSON completions returned instead of a requested stream. Chat Completions ends at `[DONE]`, or at EOF after explicit finish reasons for all seen choices. Missing termination and malformed JSON are surfaced as errors. Native completion markers and usage mappings remain specific to their response formats.

These are provider-supplied summaries, not a guarantee that every reasoning token will be returned. A model can answer without producing a summary. Sources: [OpenAI summaries](https://developers.openai.com/api/docs/guides/reasoning#reasoning-summaries), [Gemini thought summaries](https://ai.google.dev/gemini-api/docs/generate-content/thinking#thought-summaries), [Claude thinking display](https://platform.claude.com/docs/en/build-with-claude/thinking#controlling-thinking-display).

CLI prompts inherit saved effort. An explicit option overrides it. Add `--thinking` to request summaries through the same adapters used by the UI. Text output streams summaries to stderr and the answer to stdout; `--no-stream` collects both before printing. `--json` keeps its existing single-final-object format and adds an optional `inference.thinking` field. IPC carries summaries in separate `thinkingChunk` frames.

Native summary adapters preserve system prompts, images, effort, token limits (`max_tokens` or `max_completion_tokens`), and sampling settings (`temperature`, `top_p`, where accepted by the model). Gemini also maps `stop`. Unmapped options fail with an explicit error when combined with `--thinking`, rather than being silently dropped. Unknown compatible endpoints preserve explicit request options and use the shared thinking response parser.

OpenRouter preserves Chat Completions options, including provider routing. Tomo maps `-o reasoning_effort xhigh` to `reasoning.effort`. An explicit `reasoning` object with effort, a token budget, or enabled state overrides the saved effort; display-only settings retain it. Effort and reasoning token budgets cannot be combined. Legacy `include_reasoning` is normalized to `reasoning.exclude`. Headless output still needs `--thinking` to display returned traces.

The conversation's interface owns its output. App chats stream thinking and answers in the app. `tomo ui` and `--ui` also stream everything in the app, with just a submission acknowledgment in the terminal. Headless prompts stream in the terminal, using `--thinking` to include summaries. JSON UI submissions return acknowledgment metadata rather than a live terminal stream.

Examples:

```sh
tomo --thinking -m openai/gpt-5.2 -o reasoning_effort xhigh "Review this approach"
tomo -m anthropic/claude-opus-4-8 -o reasoning_effort xhigh "Review this approach"
tomo -m google-gemini/gemini-3.5-flash -o reasoning_effort high "Review this approach"
tomo --thinking -m openrouter/openai/gpt-6-astra -o reasoning_effort xhigh "Review this approach"
tomo --thinking -m openrouter/qwen/qwen3-32b -o reasoning '{"enabled":true}' "Review this approach"
tomo -o reasoning_effort default "Use the model's default"
```

The optional loopback HTTP server remains an OpenAI-compatible pass-through. It does not inherit app effort settings or translate Claude effort into native Messages requests.

## How generic can discovery be?

There is no shared discovery schema across these APIs. [Anthropic's Models API](https://platform.claude.com/docs/en/api/models/list) exposes effort and thinking capabilities. [Google's Models API](https://ai.google.dev/api/models) exposes a thinking boolean but no list of supported thinking levels. Tomo automatically discovers Anthropic and OpenRouter capabilities through separate metadata adapters behind the shared capability layer. OpenAI and Google effort choices still use the documented local catalog; Anthropic retains it as a fallback.

Validation uses request serialization, persistence, model boundary, response parsing, streaming, and metadata discovery tests, including authentication, pagination, aliases, caching, and failure fallback. It does not make paid provider requests.
