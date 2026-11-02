<div align="center">

# TresorOne

> **Native Desktop Client for the Tresor LLM Gateway**

**Two modes, One app, Full Control**

<img src="assets\images\logo_TresorOne.png" height=200>

[![Flutter](https://img.shields.io/badge/Flutter-3.45-blue)](https://flutter.dev/)
[![Dart](https://img.shields.io/badge/Dart-3.12-0175C2)](https://dart.dev/)
[![License](https://img.shields.io/badge/License-MIT-green)](LICENSE)

</div>


---


## 🤔 What Is This?

TresorOne is a native desktop client for [Tresor](https://github.com/Ladbaby/Tresor) — the single-binary LLM gateway that lets you switch model providers for any app without reconfiguring them.

Think of it as the **admin app** for Tresor, but one that runs natively on your desktop instead of in a browser.

```
┌──────────────┐     ┌──────────────┐     ┌──────────────┐
│   Your App   │────>│    Tresor    │────>│  LLM Provider│
│              │     │    (gateway) │     │  (OpenAI,    │
│              │<────│              │<────│  Anthropic..)│
└──────────────┘     └──────────────┘     └──────────────┘
                         │
                         ├── TresorOne (this project)
                         └── Embedded Web UI
```


---


## ⚡ Two Operation Modes

| Mode | What It Does |
|------|-------------|
| **Local** | 📥 Download the Tresor binary from GitHub Releases, auto-generate config, and spawn the daemon as a child process — all from within the app. No terminal needed. |
| **Remote** | ☁️ Connect to any Tresor daemon running elsewhere on your network. Enter endpoint URL + admin password. Previously connected remotes are remembered for one-click reconnect. |


---


## ✨ Features

- 📡 **Downstreams** — Add, edit, and remove LLM provider endpoints (API key, host, formats, supported models). Master-detail layout with swipe-to-delete model chips.
- 🏷️ **Aliases** — Create model routing rules that map one model name to any backend model. Hot-switch between providers without restarting apps.
- 🔧 **Rules** — Configure request transformation pipelines with plugin chains (header injection, format conversion, image fixing).
- 🔌 **Plugins** — Browse the built-in middleware catalog (14+ plugins covering all common format combinations).
- 📋 **Logs** — Real-time log stream via Server-Sent Events with auto-reconnection. Click any entry to inspect raw request/response payloads.
- ⚙️ **Settings** — Manage proxy mode, log level, admin password, proxy authentication keys, and payload capture.
- 🖥️ **System Tray** — Minimize to tray instead of closing. Right-click for Show/Exit menu. Auto-cleans up local daemon on exit.
- 🎨 **Customizable Theme** — Light / dark / system theme with a palette of accent colors.
- 📐 **Responsive Layout** — Desktop sidebar, tablet collapsible sidebar, and mobile bottom navigation.
- 🎯 **Model Icons** — CDN-backed vendor icons with offline SVG fallback. Automatically refreshes when you add new models.


---


## 🚀 Installation

> Warning: the program is heavily vibe-coded, but the author has tried the best to follow software engineering practices to ensure its quality. Use with caution.

Download from the [Latest Release](https://github.com/Ladbaby/TresorOne/releases/latest). 

## Development

### Prerequisites

- [Flutter SDK 3.45+](https://docs.flutter.dev/get-started) (or Dart 3.12+)

### Build & Run

```bash
# Clone the repo
git clone https://github.com/Ladbaby/TresorOne.git
cd TresorOne

# Get dependencies
flutter pub get

# Run the debug build on your platform
flutter run -d windows --debug
flutter run -d macos --debug
flutter run -d linux --debug
```

### Build Release Binaries

```bash
flutter build windows --release   # → build/windows/x64/runner/Release/
flutter build macos --release     # → build/macos/Build/Products/Release/
flutter build linux --release     # → build/linux/x64/release/bundle/
```

### Development Workflow

| Task | Command |
|------|---------|
| Format | `dart format .` |
| Lint | `dart analyze --fatal-warnings` |
| Run all tests | `flutter test test/` |
| Run a single test | `flutter test test/path/to/test.dart` |
| Real daemon contract tests | `TRESOR_TEST_BINARY=/path/to/tresor flutter test test/services/real_daemon_routing_test.dart` |


---


## 📚 Documentation

- [Tresor Docs](https://ladbaby.github.io/Tresor-docs/) — Full Tresor gateway documentation
- [Tresor README](https://github.com/Ladbaby/Tresor) — Gateway install, configure, and run


---


## 📜 Acknowledgement

- [Tresor](https://github.com/Ladbaby/Tresor): The LLM gateway this client manages.
- [Cherry Studio](https://github.com/CherryHQ/cherry-studio): UI design reference for downstream editor.
- [LobeHub](https://github.com/lobehub/lobehub): Icons for models and providers.
- [PiliPlus](https://github.com/p1lynx/PiliPlus): Color picker reference for accent picker.