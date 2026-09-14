# Provider generality review

Reviewed September 7, 2026. Scope: effort selection, thinking response handling, and app/companion CLI inference. The optional loopback HTTP proxy remains a pass-through.

## Findings fixed

| Priority | Finding | Change |
| --- | --- | --- |
| P1 | Compatible endpoints lost thinking unless they used `reasoning_content`; aliases and structured reasoning were restricted to OpenRouter. | `ChatCompletionsAdapter` now normalizes `reasoning_content`, `reasoning`, and visible typed `reasoning_details` for every compatible endpoint. Both complete messages and streamed deltas use it. |
| P2 | App and CLI had different compatible response transports, and Claude SSE framing was duplicated. Generic CLI streaming could silently skip malformed JSON and accept an interrupted stream as complete. | All app and CLI streams use one SSE decoder and transport, with separate parsers for Chat Completions, Responses, Generate Content, and Messages. JSON fallback, multiline events, usage, cancellation, and termination are handled consistently. |
| P2 | An enum silently dropped new effort names published in model metadata. | Effort values now preserve provider strings. Discovered values retain their order, labels, persistence, and request encoding; native adapters still validate against their supported model capabilities. Existing saved data remains compatible. |
| P3 | The picker and composer directly depended on OpenRouter's metadata service. | Views now observe and refresh `ModelEffortSupport`. Provider discovery stays behind that capability boundary. |
| P2 | New Claude models required a documented catalog entry before their effort choices and adaptive-thinking support were recognized. | Anthropic Models API discovery now feeds the shared capability layer, including configured aliases, arbitrary published effort names, authenticated pagination, caching, and documented fallback. UI and CLI requests refresh capabilities before validation. Thinking defaults remain documented because support flags do not establish default behavior. |

Shared request encoding preserves explicit compatible API options, including unknown provider options. Reading thinking text does not automatically set reasoning effort or enable flags. Streaming output ownership remains unchanged: app and CLI-launched app requests display in the app; headless CLI requests display in the terminal, with `--thinking` controlling thinking output.

## Where a universal implementation is not possible

These conclusions follow from differences in the documented APIs; they do not prevent sharing UI, transport, or an internal capability representation.

| Boundary | Why provider-specific behavior remains |
| --- | --- |
| Request controls and activation | OpenAI Chat Completions uses `reasoning_effort`; Responses uses `reasoning.effort` and a summary opt-in. Google has thinking levels/budgets and summary options. Anthropic's compatibility endpoint ignores `reasoning_effort`, so effort needs native `output_config.effort`. OpenRouter uses its gateway `reasoning` object. One unchanged request cannot configure all four. Sources: [OpenAI summaries](https://developers.openai.com/api/docs/guides/reasoning#reasoning-summaries), [Google compatibility](https://ai.google.dev/gemini-api/docs/openai#thinking), [Anthropic compatibility](https://platform.claude.com/docs/en/cli-sdks-libraries/libraries/openai-sdk), [OpenRouter reasoning](https://openrouter.ai/docs/guides/best-practices/reasoning-tokens). |
| Effort meaning | Matching names are not equal token budgets, latency, or quality. Some models prohibit disabling reasoning; others expose budgets instead of named levels. Tomo preserves the requested name and the provider's declared choices rather than claiming equivalent computation. Sources: [Google's effort mappings](https://ai.google.dev/gemini-api/docs/openai#thinking), [OpenRouter model reasoning options](https://openrouter.ai/docs/guides/best-practices/reasoning-tokens#discovering-per-model-reasoning-options). |
| Universal capability discovery | The model endpoints have different schemas: OpenRouter lists accepted efforts, Anthropic exposes per-level capability flags, and Google exposes a thinking boolean without a list of levels. Chat Completions compatibility alone supplies no common discovery contract across these APIs. Sources: [OpenRouter models](https://openrouter.ai/docs/guides/overview/models), [Anthropic models](https://platform.claude.com/docs/en/api/models/list), [Google models](https://ai.google.dev/api/models). |
| Hidden or encrypted reasoning | Tomo can only display visible text returned by the provider. OpenAI exposes summaries rather than raw internal reasoning, and OpenRouter can return opaque encrypted details. Enabling a disclosure cannot recover unavailable text. Sources: [OpenAI summaries](https://developers.openai.com/api/docs/guides/reasoning#reasoning-summaries), [OpenRouter detail types](https://openrouter.ai/docs/guides/best-practices/reasoning-tokens#reasoning-detail-types). |
| Native response formats | Responses, Generate Content, and Messages use distinct event names, content structures, completion markers, and usage fields. Their adapters remain explicit; framing and normalized app/CLI output are shared. |

## Remaining Tomo limitations, not API impossibilities

| Limitation | What could extend it |
| --- | --- |
| OpenAI and Google effort choices and native summary opt-in still use documented model lists. Unknown thinking defaults cannot be inferred from Anthropic's support flags. | Anthropic and OpenRouter now have automatic capability discovery. Other APIs need additional published metadata or explicit configured capabilities. Generic returned thinking fields are already displayed without a model allowlist. |
| Native request adapters are selected by known provider host. A custom proxy serving a native protocol is treated as Chat Completions-compatible. | An explicit provider protocol/profile setting would let proxy URLs select the appropriate adapter. A model name alone cannot establish the endpoint's protocol. Compatible proxies already benefit from generic thinking parsing. |
| Gemini summaries currently use native Generate Content. | The compatibility API also supports summaries through Google-specific `extra_body` settings. Retaining native Generate Content is an implementation choice, not a requirement of Google's API. |
| Native adapters support a bounded set of text/image request options. Tool flows and complete reasoning-history replay are not implemented. | Extend the corresponding request and history adapters. Opaque signed/encrypted blocks would need preservation in their original form; visible summary text is insufficient for every tool continuation. [OpenRouter reasoning preservation](https://openrouter.ai/docs/guides/best-practices/reasoning-tokens#preserving-reasoning) describes this requirement. |
| Unknown thinking schemas and inline `<think>` tags are not interpreted. | Add a documented format parser when needed. Automatically splitting arbitrary answer text could misclassify examples, quoted text, or code as thinking. |

## Validation

The macOS test suite passes. Coverage includes arbitrary compatible hosts, raw request option preservation, legacy effort persistence, newly discovered effort names, all supported thinking fields, duplicate representations, opaque details, buffered and streaming CLI responses, JSON fallback, multiline SSE with UTF-8 boundaries, provider failures, termination, and actual app streaming/cancellation against a local fixture server. Anthropic discovery tests cover authenticated pagination, alias resolution, request coalescing, cache persistence, rejected and corrected keys, incomplete refreshes, saved selections during loading, and applying discovered capabilities to buffered and streaming inference. Existing native-provider and UI/CLI output-routing tests also pass. No paid inference requests were used.
