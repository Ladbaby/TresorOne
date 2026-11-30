import 'dart:io';

import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/secure_storage.dart';
import '../core/theme.dart';
import '../l10n/l10n.dart';
import '../models/remote_config.dart';
import '../providers/connection_provider.dart';
import '../providers/local_mode_provider.dart';
import '../providers/remote_connection_history_provider.dart';
import '../utils/haptic_feedback.dart';
import '../utils/default_tab.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/custom_window_title_bar.dart';
import '../widgets/local_mode_progress_dialog.dart';

/// True when running on a desktop OS (Windows, macOS, Linux).
///
/// The custom window title bar is only meaningful on desktop, where the
/// OS-native title bar has been removed via `windowManager.setAsFrameless()`
/// (see main.dart). On mobile platforms (Android, iOS) the OS already
/// provides a native title bar/app bar, so we must NOT render the
/// desktop-only [CustomWindowTitleBar] — otherwise the mobile UI shows
/// an empty drag region plus minimize/maximize/close buttons that are
/// no-ops, which is visually wrong and confusing.
///
/// Note: the dashboard screen gets this right via its
/// `_DashboardMobileLayout` (no [CustomWindowTitleBar], uses a Material
/// `AppBar` instead) and `_DashboardTabletLayout` (uses a Material
/// `AppBar`). Only the connect screen was unconditionally rendering the
/// custom title bar regardless of platform.
bool get _isDesktopOS =>
    Platform.isWindows || Platform.isLinux || Platform.isMacOS;

/// Phase 1 — Connection & Authentication screen.
///
/// Two modes:
/// - **Default**: One-click local mode (download binary, auto-start, auto-connect)
/// - **Advanced**: Remote connection with endpoint URL and optional password
class ConnectScreen extends ConsumerStatefulWidget {
  const ConnectScreen({super.key, this.localModeSupported});

  /// Optional capability override for isolated UI tests.
  final bool? localModeSupported;

  @override
  ConnectScreenState createState() => ConnectScreenState();
}

class ConnectScreenState extends ConsumerState<ConnectScreen> {
  bool get _supportsLocalMode =>
      widget.localModeSupported ?? ref.read(localModeSupportedProvider);

  // Mode selector: 'default' (local) or 'advanced' (remote)
  String _selectedMode = 'default';

  // Remote mode fields
  final _endpointController = TextEditingController(
    text: 'http://127.0.0.1:11510',
  );
  final _passwordController = TextEditingController();
  final _passwordFocusNode = FocusNode();

  bool _isLoading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    if (!_supportsLocalMode) _selectedMode = 'advanced';
    // Load known remotes on first build
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(remoteConnectionHistoryProvider.notifier).load();
    });
  }

  @override
  void dispose() {
    _endpointController.dispose();
    _passwordController.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  Future<void> _navigateAfterRecovery() async {
    final path = await resolveDefaultTabPath();
    if (!mounted || !ref.read(connectionNotifierProvider).isConnected) return;
    // Manual connect/local-start flows handle their own navigation.
    // Only leave this page if an automatic recovery completed here.
    if (GoRouter.of(context).routeInformationProvider.value.uri.path ==
        '/connect') {
      context.go(path);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(connectionNotifierProvider, (previous, next) {
      if (previous?.isConnected != true && next.isConnected && !_isLoading) {
        _navigateAfterRecovery();
      }
    });
    final theme = Theme.of(context);

    return Scaffold(
      body: Column(
        children: [
          // Custom window title bar is desktop-only. On mobile (Android,
          // iOS) the OS already provides a native title bar/app bar, and
          // rendering the desktop chrome here would show an empty drag
          // region plus no-op minimize/maximize/close buttons. The
          // dashboard correctly handles this via _DashboardMobileLayout
          // (no custom title bar, uses Material AppBar).
          ...(_isDesktopOS ? const [CustomWindowTitleBar()] : const <Widget>[]),
          Expanded(
            child: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24.0),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Branding
                        SizedBox(
                          width: 80,
                          height: 80,
                          child: Image.asset(
                            'assets/images/logo_TresorOne.png',
                            fit: BoxFit.contain,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          context.l10n.appTitle,
                          style: theme.textTheme.displaySmall?.copyWith(
                            color: context.accent,
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        Text(
                          context.l10n.connectLlmGatewayAdmin,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.6,
                            ),
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 32),

                        // Resume indicator — shown while the app is verifying
                        // a previously saved remote connection on startup.
                        Consumer(
                          builder: (context, ref, _) {
                            final connState = ref.watch(
                              connectionNotifierProvider,
                            );
                            if (!connState.isResuming &&
                                !connState.isReconnecting) {
                              return const SizedBox.shrink();
                            }

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 20),
                              child: Card(
                                elevation: 0,
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Text(
                                        connState.isReconnecting
                                            ? context.l10n.dashReconnecting
                                            : context
                                                  .l10n
                                                  .connectResumingLastConnection,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium
                                            ?.copyWith(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onSurface
                                                  .withValues(alpha: 0.7),
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),

                        // Mode selector and content (disabled during resume)
                        Consumer(
                          builder: (context, ref, _) {
                            final connState = ref.watch(
                              connectionNotifierProvider,
                            );
                            final isResuming =
                                connState.isResuming ||
                                connState.isReconnecting;
                            return Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (_supportsLocalMode) ...[
                                  _buildModeSelector(Theme.of(context)),
                                  const SizedBox(height: 24),
                                ],
                                if (_selectedMode == 'default')
                                  _buildDefaultMode(
                                    Theme.of(context),
                                    isResuming: isResuming,
                                  )
                                else
                                  _buildAdvancedMode(
                                    Theme.of(context),
                                    isResuming: isResuming,
                                  ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Segmented button to choose between Default (local) and Advanced (remote)
  Widget _buildModeSelector(ThemeData theme) {
    return Column(
      children: [
        SegmentedButton<String>(
          style: ButtonStyle(
            backgroundColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.selected)) {
                return context.accent.withValues(alpha: 0.15);
              }
              return theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.1,
              );
            }),
          ),
          segments: [
            ButtonSegment(
              enabled: _supportsLocalMode,
              value: 'default',
              label: Text(context.l10n.connectModeDefault),
              icon: const Icon(Icons.home_outlined),
            ),
            ButtonSegment(
              value: 'advanced',
              label: Text(context.l10n.connectModeAdvanced),
              icon: const Icon(Icons.settings_outlined),
            ),
          ],
          selected: {_selectedMode},
          onSelectionChanged: (selected) {
            feedBack();
            setState(() {
              _selectedMode = selected.first;
              _errorMessage = null;
            });
          },
        ),
      ],
    );
  }

  /// Default mode: one-click local daemon setup
  Widget _buildDefaultMode(ThemeData theme, {bool isResuming = false}) {
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Icon(Icons.download_rounded, size: 48, color: context.accent),
            const SizedBox(height: 12),
            Text(
              context.l10n.connectLocalMode,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: context.accent,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              context.l10n.connectLocalModeDescription,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),

            // Error message
            if (_errorMessage != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  _errorMessage!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),

            // Start local mode button
            FilledButton(
              onPressed: (_isLoading || isResuming)
                  ? null
                  : () async {
                      final notifier = ref.read(
                        localModeNotifierProvider.notifier,
                      );
                      setState(() {
                        _isLoading = true;
                        _errorMessage = null;
                      });

                      if (mounted) {
                        await showDialog(
                          context: context,
                          barrierDismissible: false,
                          builder: (ctx) => LocalModeProgressDialog(
                            localModeNotifier: notifier,
                          ),
                        );

                        if (mounted) {
                          setState(() => _isLoading = false);
                          final localState = ref.read(
                            localModeNotifierProvider,
                          );
                          if (localState.isRunning &&
                              ref
                                  .read(connectionNotifierProvider)
                                  .isConnected) {
                            context.go(await resolveDefaultTabPath());
                          } else if (localState.error != null) {
                            _errorMessage = localState.error;
                          }
                        }
                      }
                    },
              child: _isLoading
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 8),
                        Text(context.l10n.connectSettingUp),
                      ],
                    )
                  : Text(context.l10n.connectStartLocalMode),
            ),
          ],
        ),
      ),
    );
  }

  /// Advanced mode: known remotes list + remote connection form
  Widget _buildAdvancedMode(ThemeData theme, {bool isResuming = false}) {
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(Icons.cloud_outlined, size: 48, color: context.accent),
            const SizedBox(height: 12),
            Text(
              context.l10n.connectRemoteConnection,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: context.accent,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              context.l10n.connectRemoteConnectionDescription,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),

            // Known remotes list (if any)
            _buildKnownRemotes(theme, isResuming: isResuming),

            // Divider between known remotes and form
            Consumer(
              builder: (context, ref, _) {
                final history = ref.watch(remoteConnectionHistoryProvider);
                final remotes = history.value ?? [];
                if (remotes.isEmpty) return const SizedBox.shrink();
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Divider(),
                );
              },
            ),

            // Endpoint field
            TextFormField(
              controller: _endpointController,
              decoration: InputDecoration(
                labelText: context.l10n.connectEndpointLabel,
                hintText: context.l10n.connectEndpointHint,
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.language_outlined),
              ),
              keyboardType: TextInputType.url,
              onFieldSubmitted: (_) async {
                await _connectRemote();
              },
              validator: (v) {
                if (v == null || v.trim().isEmpty) {
                  return context.l10n.connectEndpointRequired;
                }
                // Must start with http:// or https://
                if (!v.trim().startsWith('http://') &&
                    !v.trim().startsWith('https://')) {
                  return context.l10n.connectEndpointMustStartHttp;
                }
                // Validate it's a valid URI
                try {
                  final uri = Uri.parse(v.trim());
                  if (uri.host.isEmpty) {
                    return context.l10n.connectEndpointMustIncludeHost;
                  }
                } on FormatException {
                  return context.l10n.connectEndpointInvalidUrl;
                }
                return null;
              },
            ),
            const SizedBox(height: 12),

            // Password field
            _PasswordField(
              controller: _passwordController,
              focusNode: _passwordFocusNode,
              onFieldSubmitted: (_) async {
                await _connectRemote();
              },
            ),
            const SizedBox(height: 8),

            // Error message
            AnimatedCrossFade(
              firstChild: const SizedBox.shrink(),
              secondChild: Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  _errorMessage ?? '',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
              crossFadeState: _errorMessage != null
                  ? CrossFadeState.showSecond
                  : CrossFadeState.showFirst,
              duration: const Duration(milliseconds: 200),
            ),

            const SizedBox(height: 12),

            // Connect button
            FilledButton(
              onPressed: (_isLoading || isResuming)
                  ? null
                  : () async {
                      await _connectRemote();
                    },
              child: _isLoading
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 8),
                        Text(context.l10n.connectConnecting),
                      ],
                    )
                  : Text(context.l10n.connectConnect),
            ),
          ],
        ),
      ),
    );
  }

  /// Scrollable list of known remotes.
  Widget _buildKnownRemotes(ThemeData theme, {bool isResuming = false}) {
    return Consumer(
      builder: (context, ref, _) {
        final history = ref.watch(remoteConnectionHistoryProvider);
        final connState = ref.watch(connectionNotifierProvider);
        return history.when(
          data: (remotes) {
            if (remotes.isEmpty) return const SizedBox.shrink();

            return SizedBox(
              height: 140,
              child: SingleChildScrollView(
                scrollDirection: Axis.vertical,
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: remotes
                        .map(
                          (remote) => _KnownRemoteTile(
                            remote: remote,
                            theme: theme,
                            isResuming:
                                connState.isResuming ||
                                connState.isReconnecting,
                          ),
                        )
                        .toList(),
                  ),
                ),
              ),
            );
          },
          loading: () => const SizedBox.shrink(),
          error: (e, st) => const SizedBox.shrink(),
        );
      },
    );
  }

  /// Connect to a remote Tresor daemon from the form fields.
  Future<void> _connectRemote() async {
    // Resolve strings up front: `_errorMessage` is set after awaits, where
    // reading `context` would be unsafe (use_build_context_synchronously).
    final l10n = context.l10n;
    final invalidEndpoint = l10n.connectInvalidEndpoint;
    final connectionFailed = l10n.connectConnectionFailed;
    final endpointText = _endpointController.text.trim();
    // Validate
    if (endpointText.isEmpty ||
        (!endpointText.startsWith('http://') &&
            !endpointText.startsWith('https://'))) {
      setState(() {
        _errorMessage = invalidEndpoint;
      });
      return;
    }

    final password = _passwordController.text.trim();

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await ref
          .read(connectionNotifierProvider.notifier)
          .connectAndLogin(
            endpoint: endpointText,
            adminPassword: password.isEmpty ? null : password,
          );

      setState(() => _isLoading = false);

      // Only navigate if connection actually succeeded
      if (mounted && ref.read(connectionNotifierProvider).isConnected) {
        context.go(await resolveDefaultTabPath());
      } else {
        _errorMessage = connectionFailed;
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
        _errorMessage = e.toString();
      });
    }
  }

  /// Quick-connect to a stored remote (fills form and connects).
  Future<void> _connectToRemote(RemoteConfig remote) async {
    // Resolve strings up front: `_errorMessage` is set after awaits, where
    // reading `context` would be unsafe (use_build_context_synchronously).
    final l10n = context.l10n;
    final passwordUnavailable = l10n.connectSavedPasswordUnavailable;
    final connectionFailed = l10n.connectConnectionFailed;
    // Fill form fields with endpoint first so the user can see what's about
    // to be connected to (and the password field can be focused for re-entry).
    setState(() {
      _endpointController.text = remote.endpoint;
      _passwordController.text = remote.adminPassword ?? '';
      _errorMessage = null;
    });

    // Resolve the password: use the in-memory [remote.adminPassword] if
    // present, otherwise retry secure storage. On Android, the initial
    // [RemoteConnectionHistory.load] may have failed to read the password
    // from Keystore (e.g. cold start after a device reboot, before the user
    // has unlocked the device). By the time the user taps a known-remote
    // tile, the device is unlocked and the retry is very likely to succeed.
    final password = await _getPasswordForRemote(remote);

    if (password == null || password.isEmpty) {
      // The password is genuinely unrecoverable from secure storage —
      // either the user explicitly removed it, or the Keystore is still
      // unavailable despite retries. Pre-fill the endpoint (already done)
      // and prompt for the password.
      setState(() {
        _passwordController.text = '';
        _errorMessage = passwordUnavailable;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _passwordFocusNode.requestFocus();
      });
      return;
    }

    setState(() {
      _passwordController.text = password;
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await ref
          .read(connectionNotifierProvider.notifier)
          .connectAndLogin(endpoint: remote.endpoint, adminPassword: password);

      setState(() => _isLoading = false);

      // Only navigate if connection actually succeeded
      if (mounted && ref.read(connectionNotifierProvider).isConnected) {
        context.go(await resolveDefaultTabPath());
      } else {
        _errorMessage = connectionFailed;
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
        _errorMessage = e.toString();
      });
    }
  }

  /// Resolve the admin password for a known-remote tap.
  ///
  /// First honors the in-memory value (if [RemoteConnectionHistory.load]
  /// already populated it). If that's missing — typically because the
  /// secure-storage read returned `null` due to transient Android Keystore
  /// unavailability on startup — retries the secure-storage read a few
  /// times before giving up. Returns `null` only when the password is
  /// truly not in storage.
  Future<String?> _getPasswordForRemote(RemoteConfig remote) async {
    final cached = remote.adminPassword;
    if (cached != null && cached.isNotEmpty) return cached;
    // Retry: on Android the Keystore can be temporarily unavailable.
    return SecureStorage().readWithRetry(
      remote.endpoint,
      maxAttempts: 3,
      delay: const Duration(milliseconds: 500),
    );
  }
}

/// List tile for a known remote connection.
class _KnownRemoteTile extends ConsumerWidget {
  final RemoteConfig remote;
  final ThemeData theme;
  final bool isResuming;

  const _KnownRemoteTile({
    required this.remote,
    required this.theme,
    this.isResuming = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListTile(
      leading: Icon(
        Icons.cloud_outlined,
        size: 24,
        color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
      ),
      title: Text(
        remote.displayName,
        style: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w500,
        ),
      ),
      subtitle: Text(
        remote.endpoint,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: isResuming
          ? null
          : () async {
              final state = context
                  .findAncestorStateOfType<ConnectScreenState>();
              if (state != null) {
                // Brief loading indicator on the tile
                await state._connectToRemote(remote);
              }
            },
      trailing: IconButton(
        icon: Icon(
          Icons.delete_outline,
          size: 20,
          color: theme.colorScheme.error.withValues(alpha: 0.7),
        ),
        tooltip: context.l10n.connectActionRemove,
        onPressed: () async {
          final confirmed = await showConfirmDialog(
            context: context,
            title: context.l10n.connectRemoveRemoteTitle,
            message: context.l10n.connectRemoveRemoteMessage(
              remote.displayName,
            ),
            confirmText: context.l10n.connectActionRemove,
            destructive: true,
          );
          if (confirmed) {
            feedBack();
            ref
                .read(remoteConnectionHistoryProvider.notifier)
                .remove(remote.endpoint);
          }
        },
      ),
    );
  }
}

/// Password text field with visibility toggle.
class _PasswordField extends StatefulWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;
  final ValueChanged<String>? onFieldSubmitted;

  const _PasswordField({
    required this.controller,
    this.focusNode,
    this.onFieldSubmitted,
  });

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  bool _obscured = true;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      focusNode: widget.focusNode,
      obscureText: _obscured,
      decoration: InputDecoration(
        labelText: context.l10n.connectPasswordLabel,
        hintText: context.l10n.connectPasswordHint,
        border: const OutlineInputBorder(),
        prefixIcon: const Icon(Icons.key_outlined),
        suffixIcon: IconButton(
          icon: Icon(
            _obscured
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
          ),
          onPressed: () => setState(() => _obscured = !_obscured),
          tooltip: _obscured
              ? context.l10n.connectShowPassword
              : context.l10n.connectHidePassword,
        ),
      ),
      keyboardType: TextInputType.visiblePassword,
      onFieldSubmitted: widget.onFieldSubmitted,
    );
  }
}
