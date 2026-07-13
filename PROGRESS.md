# TresorOne sync status

Last sync iteration: 2026-07-13 — TresorOne synced from v0.4.15 to v0.6.6
(third iteration lands in this commit: full Inspect modal parity, not
just raw bodies).

## Reviewed Tresor versions (in order)

- [x] v0.4.15 → v0.4.16 — web admin log reconnect fix only; no client impact.
- [x] v0.4.16 → v0.5.0 — Gemini API support + partial-update downstream PUT +
      `formats` field on `/api/fetch-models`. Synced (iteration 1, 5928cd7).
- [x] v0.5.0 → v0.5.1 — added `gemini` to rule form match formats (server-side
      web admin). Synced (rule form already supports sending the new id).
- [x] v0.5.1 → v0.5.2 — plugin fixes only.
- [x] v0.5.2 → v0.5.3 — reasoning/panic/plugin fixes only.
- [x] v0.5.3 → v0.6.0 — new `/api/logs/{id}/inspect` endpoint (traffic
      inspection feature) + `capture_payloads` runtime flag + `/v1` URL cleanup.
      Synced (this iteration).
- [x] v0.6.0 → v0.6.6 — render-order fixes + SSE log-entry sort fix
      (27a9d66: keep newest at top) + plugin fixes. Synced (iteration 2).
- [x] v0.6.0 → v0.6.6 — Inspect-view parity work (parsed/markdown/
      tools tabs, SSE reassembler, content-block normaliser,
      injected-wrapper detector). Synced (iteration 3, this commit).

## Files changed in this sync

### Iteration 1 (commit 5928cd7 — Gemini API support)

- `lib/services/downstream_service.dart` — `fetchModelsForNew` accepts
  optional `formats`.
- `lib/screens/downstreams/downstream_form.dart` — `Google Gemini` option,
  passes `formats` to fetch-models.
- `lib/screens/downstreams/downstream_detail.dart` — `Google Gemini` label.
- `lib/widgets/api_format_labels.dart` — added `gemini`.
- `lib/widgets/api_format_icons.dart` — added `gemini`.
- `lib/screens/rules/rule_form.dart` — `gemini` in `_formatOptions` (covers
  both match-input and match-downstream selectors).

### Iteration 2 (this commit — UI parity with upstream web admin)

Web UI parity focus: the upstream web admin is the reference for what
TresorOne must mirror.

- `assets/icons/gemini.svg` — NEW, copied from upstream. The old `google.svg`
  is deleted; upstream renamed the wire id from `google` → `gemini` and
  replaced the SVG (commit 42a3f80).
- `lib/widgets/api_format_labels.dart` — `gemini` now points at
  `assets/icons/gemini.svg` with green palette; old `google` id dropped.
- `lib/widgets/api_format_icons.dart` — same swap; old `google` id dropped.
- `lib/widgets/icon_registry.dart` — `gemini-color` slug now points at
  `assets/icons/gemini.svg`.
- `assets/icons/google.svg` — DELETED.
- `pubspec.yaml` — `gemini.svg` replaces `google.svg` in the asset list.

- `lib/models/runtime_config.dart` (+ generated `.g.dart`) — new
  `capturePayloads` field mapped to `capture_payloads`.
- `lib/services/config_service.dart` — PUT body sends `capture_payloads`.
- `lib/screens/settings/settings_screen.dart` — new "Payload Capture"
  section + `Capture Payloads` row in the Server Info card.
- `lib/providers/config_provider.dart` (+ generated `.g.dart`) — regenerated
  for the new field.

- `lib/models/log_inspect.dart` (+ generated `.g.dart`) — NEW model for the
  `/api/logs/{id}/inspect` response (id, timestamp, path, method, model,
  resolved_model, downstream_id, downstream_name, client_ip, status,
  request{content_type,body,truncated}, response{...}).
- `lib/services/log_service.dart` — new `getInspect(int id)` calling
  `GET /api/logs/{id}/inspect`.
- `lib/screens/logs/log_inspect_screen.dart` — NEW modal that mirrors the
  upstream web admin's inspect modal: meta grid (ID, Method, Path, Status,
  Model, Resolved, Downstream, Client IP, Captured at), Raw client request
  body, Raw downstream response body, JSON pretty-print with parse-failure
  fallback, copy buttons, 404 error view that detects capture-off state.
- `lib/app.dart` — new top-level `/logs/inspect/:id` route (fullscreen
  dialog) so the inspect modal can stack on any tab.

### Iteration 3 (this commit — Inspect view parity with upstream)

The previously shipped inspect modal only rendered raw bodies. The
upstream web admin's modal has a Parsed/Raw/Tools tabbed view that
walks the four LLM protocols (Anthropic, OpenAI Chat Completions,
OpenAI Responses, Gemini), reassembles SSE streams, normalises
content blocks, dispatches request sections in LLM order, and
detects Claude Code-style injected XML wrappers. This iteration
ports the same architecture into Flutter so the modal is no longer
raw-only.

- `pubspec.yaml` / `pubspec.lock` — `flutter_markdown: ^0.7.4+1` for
  rendered text-block content when the operator toggles markdown on.
- `lib/services/inspect_parser.dart` — NEW (~1500 lines). Pure-Dart
  port of upstream's `sse-reassembler.js` + `content-normalise.js`
  + `wrapper-detect.js`:
  - `detectFormat(path, body)` — Anthropic / OpenAI Chat / OpenAI
    Responses / Gemini from URL path and body shape (URL path wins
    for Anthropic + Gemini; body shape for Chat / Responses).
  - `_normaliseRequest` / `_normaliseResponse` per format —
    lift system-role messages out of Chat, fold Gemini
    `systemInstruction.parts[]` into a system section, hoist
    Responses `instructions`, etc.
  - `extractTools` — normalised `{name, description, schema, raw}`
    pulling from `input_schema` (Anthropic), `function.parameters`
    (Chat/Responses), or `function_declarations[]` (Gemini).
  - `normaliseContentBlocks` — bare string, list of parts, or
    single object → `TextBlock` / `ThinkingBlock` / `ToolUseBlock`
    / `ToolResultBlock` / `ImageBlock` / `SystemReminderBlock`.
  - `_detectInjectedWrapper` — Claude Code XML tag detector
    (`<system-reminder>`, `<local-command-caveat>`, etc.). Anything
    not in the known-tag table passes through as plain text.
  - `SseReassembler` — feeds `text/event-stream` bytes, buffers
    partial frames, dispatches `_accumulate*` per detected format.
    Anthropic: message_start / content_block_start+delta+stop /
    message_delta. Responses: response.created / output_item.added /
    output_text.delta / response.completed. Chat: choices[0].delta
    with reasoning/tool_calls merge. Gemini: candidates[] with
    plain-text part coalescing + functionCall lift.
  - `normaliseUsage` — input/output/cache-read tokens from any of
    the 4 wire formats (`prompt_tokens` / `input_tokens` /
    `promptTokenCount` × `completion_tokens` / `output_tokens` /
    `candidatesTokenCount` × `cache_read_input_tokens` /
    `cached_tokens` / `cachedContentTokenCount`).
  - `buildRequestSections(parsed, format, path)` — emits sections
    in LLM order: Anthropic/Chat tools→system→messages, Responses
    tools→instructions→input[], Gemini systemInstruction→tools→contents.
    Operational keys (`model`, `temperature`, `top_p`, `stream`,
    `metadata`, etc.) suppressed; everything else falls through to
    a JSON section so operators still see them.
  - `buildParsedView` — entry point used by the screen.
- `lib/screens/logs/log_inspect_screen.dart` — replaces the raw-only
  body with a tabbed view:
  - Top-level `TabController(length: 3)` with Parsed / Raw / Tools.
  - `_ParsedViewRenderer` walks sections in canonical order, renders
    each section with its dedicated widget (`_MessageCard`,
    `_ToolCard`, `_JsonSection`, etc.).
  - Block dispatchers (`_TextBlockView`, `_ThinkingBlockView`,
    `_ToolUseBlockView`, `_ToolResultBlockView`, `_ImageBlockView`,
    `_SystemReminderBlockView`) handle the content-block variants
    the parser emits.
  - `_ToolCard` shows name + description + per-property schema
    rows so the operator can see what the downstream was given.
  - Truncation / incomplete notices surface above the Parsed tab
    when the daemon cut the body short or the SSE stream ended
    mid-flight.
  - Markdown toggle routes `_TextBlockView` through
    `flutter_markdown`; off by default to preserve upstream parity.
  - Copy buttons on every block level, matching upstream.

- `lib/widgets/log_entry_card.dart` — converted to `ConsumerWidget`; when
  `runtimeConfig.capturePayloads` is true the card becomes clickable and
  pushes `/logs/inspect/<id>`. Mirrors upstream's `capturePayloadsEnabled`
  guard.
- `lib/providers/log_provider.dart` (+ generated `.g.dart`) — SSE listener
  now uses sorted-descending-id binary insert with dedup, matching upstream
  27a9d66 (newest entry at the top, no duplicates).

- `lib/screens/downstreams/downstream_detail.dart` — regenerated by
  build_runner (partial-update fields).

### Tests

- `test/models/model_serialization_test.dart` — added
  `RuntimeConfig.capturePayloads` round-trip + missing-field-defaults-to-false
  test, and `LogInspect` v0.6.0+ schema deserialization test.
- `test/widgets/log_entry_card_test.dart` — wrapped `_host` in
  `ProviderScope` since `LogEntryCard` is now a `ConsumerWidget`.
- `test/widgets/api_format_icons_test.dart` — updated `google` →
  `gemini`.
- `test/widgets/icon_registry_test.dart` — updated `google` →
  `gemini`.

### Tests (iteration 3)

- `test/services/inspect_parser_test.dart` — NEW. 38 tests covering
  format detection (7), request parsing across the 4 formats (6),
  tool extraction (4), content-block normalisation (8), SSE
  reassembler per format (5), usage normalisation across all 4
  wire formats (4), first-SSE-data-line helpers (3). All green.

## Skipped (out of scope for current TresorOne surface)

- Upstream's log list "render-order" commits (`5450a58`, `ca886d2`,
  `e3f80dd`, `20f9d91`, `98625af`) all touch `app.js` and only matter
  inside the parsed-view feature; safely skipped.