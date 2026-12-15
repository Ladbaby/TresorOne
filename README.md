<div align="center">

**English** · [简体中文](README.zh-CN.md)

<img src="assets/images/logo_TresorOne.png" height="140">

# TresorOne

**Every model. Every app. One tap away.**

Your personal LLM gateway with a native app on every device.

[![Flutter](https://img.shields.io/badge/Flutter-3.45-blue)](https://flutter.dev/)
[![Dart](https://img.shields.io/badge/Dart-3.12-0175C2)](https://dart.dev/)
[![Platforms](https://img.shields.io/badge/platforms-Windows%20%7C%20macOS%20%7C%20Linux%20%7C%20iOS%20%7C%20Android-9abede)](https://github.com/Ladbaby/TresorOne/releases/latest)
[![License](https://img.shields.io/badge/License-MIT-green)](LICENSE)
[![Docs](https://img.shields.io/badge/docs-TresorOne-71bedf)](https://ladbaby.github.io/TresorOne-docs/)

<img src="assets/images/token_flow.svg" alt="Token flow: apps → TresorOne → providers → models" width="860">

*Your apps keep their model names. You pick what actually answers — and change it any time.*

</div>

---

## What it does

TresorOne sits between your apps (Claude Code, Codex, OpenCode, …) and your LLM providers. Set each app up once, then switch models, watch traffic, and check balances from your desktop or phone.

### Run it your way

<div align="center"><img src="assets/images/connection_modes.svg" alt="Local mode: a gateway on your computer. Remote mode: one gateway on a server, shared by every device." width="900"></div>

- 🚀 **Local** — one click sets up a gateway on your computer.
- 🌐 **Remote** — connect to a gateway on a server; desktop and phone share it.

### One alias, many backends

<div align="center"><img src="assets/images/alias_routing.svg" alt="Default: tap to choose. Load Balance: each chat sticks to one card. Fallback: try cards in order." width="900"></div>

- ⚡ **Hot-switch models** — your apps keep asking for `claude-sonnet`; you pick what answers. Three ways to route: **Default**, **Load Balance**, **Fallback**.

### Rewrite traffic live

<div align="center"><img src="assets/images/plugins_pipeline.svg" alt="The remove_thinking plugin deletes thinking blocks from a response while it streams." width="900"></div>

- 🧩 **Plugins** — small add-ons that change requests and responses as they pass through. Install from a file or a link; no restart.

### See everything

<div align="center"><img src="assets/images/inspect_log.svg" alt="Inspect Log: request details, the parsed conversation, and the raw request and response." width="900"></div>

- 🔍 **Inspector** — open any request and read the full conversation, tool calls, and the raw data before plugins touched it.
- 📊 **Dashboard** — token flow, usage charts, and top models over any date range.
- 💰 **Balances** — see each provider's remaining balance right in the list.
- 🛒 **Providers** — fetch providers from officially maintained list, or add your custom provider; sign in to ChatGPT / Grok with your subscription.
- 🎨 **Themes** — light, dark, pure black; accent colors and text size.

## Get it

Download the build for your platform from the [**latest release**](https://github.com/Ladbaby/TresorOne/releases/latest), then follow the [installation guide](https://ladbaby.github.io/TresorOne-docs/docs/user/getting-started/installation).

📚 **Full documentation:** [ladbaby.github.io/TresorOne-docs](https://ladbaby.github.io/TresorOne-docs/) — provider guides, LLM-app setup, and a tour of every screen.

> Warning: the program is heavily vibe-coded, but the author has tried the best to follow software engineering practices to ensure its quality. Use with caution.

## Development

Requires [Flutter SDK 3.45+](https://docs.flutter.dev/get-started) (Dart 3.12+).

```bash
git clone https://github.com/Ladbaby/TresorOne.git
cd TresorOne
flutter pub get
flutter run -d windows        # or macos / linux
```

| Task | Command |
|------|---------|
| Format | `dart format .` |
| Lint | `dart analyze --fatal-warnings` |
| Tests | `flutter test test/` |
| Codegen | `dart run build_runner build` |
| Localization | `flutter gen-l10n` |
| Real-daemon contract tests | `TRESOR_TEST_BINARY=/path/to/tresor flutter test test/services/real_daemon_routing_test.dart` |
| Release build | `flutter build windows --release` (or `macos` / `linux` / `apk`) |

Architecture and conventions: see [CLAUDE.md](CLAUDE.md).

## Acknowledgement

- [Tresor](https://github.com/Ladbaby/Tresor) — the gateway engine inside TresorOne.
- [magpie](https://github.com/yetone/magpie) - LLM Apps, Skills, and MCP servers management reference.
- [Cherry Studio](https://github.com/CherryHQ/cherry-studio) — UI design reference for the provider editor.
- [LobeHub](https://github.com/lobehub/lobehub) — icons for models and providers.
- [PiliPlus](https://github.com/p1lynx/PiliPlus) — color picker reference for the accent picker.