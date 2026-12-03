# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

TresorOne is a cross-platform Flutter desktop client (Windows, macOS, Linux, iOS, Android) for remotely managing the **Tresor LLM gateway**, a single-binary Go daemon. The app provides CRUD interfaces for providers (LLM provider endpoints), aliases (model routing rules), rules (request transformation pipelines), plugins (middleware catalog), settings, and real-time logs.

> **Naming:** the UI calls these **providers**, but the daemon's wire-level concept is still `downstream` — the REST paths (`/api/downstreams`), JSON fields (`downstream_id`, `match_downstreams`), config keys, and the `Downstream` Dart model all keep that spelling. Rename user-facing copy freely; never rename the wire names.

**Two operation modes:**
- **Remote**: Connect to any Tresor daemon by host:port + admin password (JWT auth)
- **Local**: Download the Tresor binary from GitHub Releases, auto-generate config, spawn as a child process, and auto-connect

## Commands

| Task | Command |
|------|---------|
| Get dependencies | `flutter pub get` |
| Format | `dart format .` |
| Lint | `dart analyze --fatal-warnings` |
| Run all tests | `flutter test test/` |
| Run a single test | `flutter test test/path/to/test.dart` |
| Run real daemon contract tests | `TRESOR_TEST_BINARY=/path/to/tresor flutter test test/services/real_daemon_routing_test.dart` |
| Generate code | `dart run build_runner build` |
| Regenerate l10n | `flutter gen-l10n` |
| Build Windows | `flutter build windows --release` |
| Build macOS | `flutter build macos --release` |
| Build Linux | `flutter build linux --release` |
| Build Android | `flutter build apk --release` |
| Build iOS (unsigned) | `flutter build ios --release --no-codesign` (macOS host required) |
| Run app | `flutter run -d windows` (or `macos`, `linux`) |

CI (`.github/workflows/ci.yaml`) runs format check, analyzer, and `flutter test test/` (unit, widget, provider, screen) on push/PR to `main`. Uses Flutter 3.44.1 stable.

## Architecture

### Layered structure

```
lib/
├── main.dart                # Entry point, initializes providers on startup
├── app.dart                 # MaterialApp.router, go_router config, auth redirect
├── core/
│   ├── constants.dart       # API paths, timeouts, backoff intervals
│   ├── http_client.dart     # ApiClient: HTTP wrapper with auth headers & 401 retry
│   ├── sse_client.dart      # SSE parser for real-time log streaming
│   └── theme.dart           # Light/dark Material themes
├── models/                  # Immutable data classes (@JsonSerializable)
│   ├── downstream.dart      # LLM provider endpoint
│   ├── alias.dart           # Model routing rule
│   ├── rule.dart            # Request transformation pipeline
│   ├── plugin.dart          # Pipeline middleware plugin
│   ├── log_entry.dart       # Log record
│   ├── runtime_config.dart  # Daemon runtime config
│   └── connection_config.dart # Connection settings (host, port, mode)
├── services/                # Stateless business logic (wrap ApiClient)
│   ├── auth_service.dart    # Login, refresh, auth status
│   ├── downstream_service.dart
│   ├── alias_service.dart
│   ├── rule_service.dart
│   ├── config_service.dart
│   ├── log_service.dart
│   ├── plugin_service.dart
│   └── local_mode_service.dart # Binary download, config gen, process lifecycle
├── providers/               # Riverpod providers (@riverpod, AsyncNotifier)
│   ├── api_client_provider.dart
│   ├── connection_provider.dart # Connection state, JWT refresh, health checks
│   ├── local_mode_provider.dart # Local mode lifecycle
│   ├── downstream_provider.dart
│   ├── alias_provider.dart
│   ├── rule_provider.dart
│   ├── plugin_provider.dart
│   ├── config_provider.dart
│   ├── icon_provider.dart    # Icon cache + remote-first/local-fallback resolver
│   └── log_provider.dart
├── screens/                 # Top-level pages
│   ├── connect_screen.dart  # Connection form (remote/local mode selector)
│   ├── dashboard_screen.dart # Tab-based dashboard shell
│   ├── downstreams/         # Master-detail downstream list, detail pane, tabbed form
│   ├── aliases/             # Alias list + form
│   ├── rules/               # Rule list + form
│   ├── plugins/             # Plugin list (read-only)
│   ├── logs/                # Log viewer (SSE stream)
│   ├── settings/            # Settings screen
│   └── about/               # About screen
└── widgets/                 # Shared UI components
    ├── connection_indicator.dart
    ├── status_badge.dart
    ├── section_header.dart
    ├── method_badge.dart
    ├── http_status_badge.dart
    ├── confirm_dialog.dart
    ├── empty_state.dart
    ├── error_snackbar.dart
    └── local_mode_progress_dialog.dart
```

### State management

**Riverpod** with code generation (`@riverpod` annotations). Resource providers extend `AsyncNotifier` and expose `refresh()`, `create()`, `update()`, `delete()` methods. Connection state is managed by `ConnectionNotifier` (plain `Notifier`) with JWT auto-refresh and periodic health checks.

### Routing

**go_router** with `StatefulShellRoute.indexedStack` for tab-based dashboard navigation. Auth redirect guard: unauthenticated users are redirected to `/connect`. Protected routes require either `ConnectionState.isConnected` or `LocalModeState.isRunning`.

### Code generation

- `json_serializable` generates `.g.dart` files for model JSON serialization
- `riverpod_generator` generates `.g.dart` files for provider definitions
- Run `dart run build_runner build` after adding/modelling models or providers
- IMPORTANT: DO NOT modify `.g.dart` files by hand. They are generated files!

### Key infrastructure

- **ApiClient**: Wraps `http` package. Configurable base URL, auth header injection, 10s request timeout, 401 auto-refresh callback.
- **IconService**: Token-bucket rate-limited fetcher for `/api/icons/{modelID}` SVG bytes; in-flight coalescing so duplicate model IDs only hit the network once. Backs `IconsByModelProvider` for `ModelIcon`. Index refresh via `POST /api/icons/refresh` updates the bundled icon catalog on the daemon.
- **IconRegistry**: Pure-Dart offline fallback that mirrors Tresor's `icons.Resolve` pattern table. Maps model IDs → bundled `assets/icons/*.svg` so disconnected daemons still render vendor icons.
- **ModelIcon**: `ConsumerWidget` that resolves a model ID through the daemon (`IconService.fetch`) and falls back to a bundled SVG asset (`IconRegistry.resolveLocal`). Renders `Icons.auto_awesome_outlined` when no source is available.
- **SseClient**: Parses Server-Sent Events for real-time log streaming. Exponential backoff reconnection (1s–30s). Note: uses polling via `http` package since it doesn't support streaming responses natively.
- **LocalModeService**: Platform detection, binary download from GitHub Releases, YAML config generation, daemon process lifecycle (start/stop with graceful shutdown via SIGTERM), health monitoring.

### Provider editor layout

The UI and file names disagree here on purpose: users see and manage **providers**, while the classes, files and REST paths keep the daemon's `downstream` spelling. Classes below are the real identifiers.

- `DownstreamScreen` (master pane on the left, detail pane on the right) uses `LayoutBuilder` to pick between two layouts at 720 logical px:
  - **Wide** (≥ 720): side-by-side master/detail, both always visible.
  - **Phone** (< 720): list-only pane; tapping a row pushes a route that hosts `DownstreamDetail` so the visual contract is identical between platforms.
- `DownstreamDetail` renders API FORMATS, masked API KEY, API HOST, and a `Wrap` of `ModelChip`s. Each chip is a `flutter_slidable` so users can swipe-to-delete a model without opening a form.
- After every CRUD operation that introduces new model IDs (alias create/update, provider create/update), the providers `kick off` an icon index refresh so newly-referenced models get their icons on the next render.

## Localization (i18n)

- Source strings live in `lib/l10n/app_en.arb`; translations in `lib/l10n/app_zh.arb`. These two ARB files are the **hand-edited** source of truth — add a key to both, keeping `@`-metadata (`description`, `placeholders`) in the English file only.
- `flutter gen-l10n` then regenerates `lib/l10n/app_localizations*.dart`, which are checked in like the other generated sources.
- In widgets use `context.l10n.<key>` from `lib/l10n/l10n.dart`. That accessor falls back to English when no delegate is in scope, so widget tests that pump a bare `MaterialApp` keep working; the generated `AppLocalizations.of(context)` throws in that case.
- Language preference is `localeSettingsProvider` (`lib/providers/locale_settings_provider.dart`): follow system, English or Chinese, persisted under SharedPreferences key `app_language` and seeded before `runApp`. `TresorApp` applies the override with `Localizations.override` inside the `builder:` so the navigator subtree is never rebuilt.
- Do not localize wire values: `downstream*` JSON keys and REST paths, provider ids, API format ids, log levels, HTTP methods, or the tab labels in `lib/utils/default_tab.dart` (those are persisted preference values; the UI localizes them for display only).

## Test structure

- **Unit tests** (`test/services/`): Mock HTTP client with `mocktail`, verify correct API calls
- **Provider tests** (`test/providers/`): Test provider logic, connection state transitions
- **Widget tests** (`test/widgets/`, `test/screens/`): Test UI components in isolation
- **Model tests** (`test/models/`): JSON round-trip serialization for all models
- **Screen tests** (`test/screens/`): Widget tests for full screens with faked providers
- **Real daemon contract tests** (`test/services/real_daemon_routing_test.dart`, `test/services/config_service_test.dart`): Opt-in via `TRESOR_TEST_BINARY` (and `TRESOR_LEGACY_TEST_BINARY`); auto-skip when unset, so they never download binaries or touch a live daemon in CI.

Test JSON responses use **snake_case** keys to match `.g.dart` deserializers.


## End-to-End Testing

The Windows/macOS/Linux builds cannot easily exercise the full GUI through automation — there is no headless display or layout tree introspection available out of the box. The Android build provides a practical E2E surface because the `android` CLI (installed at `~\AppData\AndroidCLI\android.exe`) can:

- Deploy the APK to a managed emulator
- Drive UI via `adb` (`input tap`, `input swipe`, `input text`)
- Capture pixel screenshots (`screen capture`)
- Dump the semantic UI tree (`layout`) for assertions
- Stream logcat for error correlation

This makes Android the lowest-friction way to run real "click through the app and observe" verification on Windows.

### Workflow

1. **Start the emulator** (runs in the background; can take 30–60s to become `device`):

   ```bash
   android emulator start MyEmulator
   ```

   List configured AVDs with `android emulator list`. Wait until `adb devices` shows `emulator-5554 device`.

2. **Build the APK** (debug skips Flutter's debug-banner, release matches what users run):

   ```bash
   flutter build apk --release
   ```

   Output: `build/app/outputs/flutter-apk/app-release.apk` (~60 MB).

3. **Install and launch**:

   ```bash
   android run --device=emulator-5554 --apks=build/app/outputs/flutter-apk/app-release.apk
   ```

   The CLI picks the only `MAIN`/`LAUNCHER` activity (`com.tresor.tresorone.MainActivity`) and reports `Activation completed successfully`.

4. **Observe the result** with a screenshot:

   ```bash
   sleep 10
   android screen capture --device=emulator-5554   # writes ./screenshot.png
   ```

   Read `screenshot.png` to visually verify the rendered UI.

5. **Locate a tappable element** via the semantic tree (returns center coordinates in `[x,y]`):

   ```bash
   android layout --device=emulator-5554 --pretty
   ```

   Filter for the element you need: `android layout --pretty | grep -A6 '"content-desc": "Show menu"'`.

6. **Drive the app** with `adb shell input`:

   Re-capture with `android screen capture` after each step to verify.

7. **Check logcat for runtime errors** when something looks wrong:

   ```bash
   adb logcat -d | grep -iE "(flutter|error|exception|tresorone)"
   ```


## Agent skills

The `.agents/skills/` directory contains 10 Flutter-specific skill definitions (SKILL.md files) for common tasks: adding widget tests, integration tests, widget previews, JSON serialization, routing, localization, responsive layouts, fixing layout issues, using the `http` package, and applying architecture best practices.
