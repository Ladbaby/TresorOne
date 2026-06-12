import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/theme.dart';
import '../models/remote_config.dart';
import '../providers/api_client_provider.dart';
import '../providers/connection_provider.dart';
import '../providers/local_mode_provider.dart';
import '../providers/remote_connection_history_provider.dart';
import '../services/auth_service.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/local_mode_progress_dialog.dart';

/// Phase 1 — Connection & Authentication screen.
///
/// Two modes:
/// - **Default**: One-click local mode (download binary, auto-start, auto-connect)
/// - **Advanced**: Remote connection with endpoint URL and optional password
class ConnectScreen extends ConsumerStatefulWidget {
  const ConnectScreen({super.key});

  @override
  ConnectScreenState createState() => ConnectScreenState();
}

class ConnectScreenState extends ConsumerState<ConnectScreen> {
  // Mode selector: 'default' (local) or 'advanced' (remote)
  String _selectedMode = 'default';

  // Remote mode fields
  final _endpointController = TextEditingController(
    text: 'http://127.0.0.1:11510',
  );
  final _passwordController = TextEditingController();

  bool _isLoading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    // Load known remotes on first build
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(remoteConnectionHistoryProvider.notifier).load();
    });
  }

  @override
  void dispose() {
    _endpointController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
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
                  Icon(Icons.lock_outline, size: 72, color: tresorAccent),
                  const SizedBox(height: 8),
                  Text(
                    'Tresor One',
                    style: theme.textTheme.displaySmall?.copyWith(
                      color: tresorAccent,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  Text(
                    'LLM Gateway Admin',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.6,
                      ),
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 32),

                  // Mode selector
                  _buildModeSelector(theme),
                  const SizedBox(height: 24),

                  // Mode-specific content
                  if (_selectedMode == 'default')
                    _buildDefaultMode(theme)
                  else
                    _buildAdvancedMode(theme),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Segmented button to choose between Default (local) and Advanced (remote)
  Widget _buildModeSelector(ThemeData theme) {
    return SegmentedButton<String>(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return tresorAccent.withValues(alpha: 0.15);
          }
          return theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: 0.1,
          );
        }),
      ),
      segments: const [
        ButtonSegment(
          value: 'default',
          label: Text('Default'),
          icon: Icon(Icons.home_outlined),
        ),
        ButtonSegment(
          value: 'advanced',
          label: Text('Advanced'),
          icon: Icon(Icons.settings_outlined),
        ),
      ],
      selected: {_selectedMode},
      onSelectionChanged: (selected) {
        setState(() {
          _selectedMode = selected.first;
          _errorMessage = null;
        });
      },
    );
  }

  /// Default mode: one-click local daemon setup
  Widget _buildDefaultMode(ThemeData theme) {
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Icon(
              Icons.download_rounded,
              size: 48,
              color: tresorAccent,
            ),
            const SizedBox(height: 12),
            Text(
              'Local Mode',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: tresorAccent,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Download and run Tresor locally with automatic setup. '
              'No configuration required.',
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
              onPressed: _isLoading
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
                            context.go('/home');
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
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text('Setting up…'),
                      ],
                    )
                  : const Text('Start Local Mode'),
            ),
          ],
        ),
      ),
    );
  }

  /// Advanced mode: known remotes list + remote connection form
  Widget _buildAdvancedMode(ThemeData theme) {
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(
              Icons.cloud_outlined,
              size: 48,
              color: tresorAccent,
            ),
            const SizedBox(height: 12),
            Text(
              'Remote Connection',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: tresorAccent,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Connect to a Tresor daemon running on another machine.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),

            // Known remotes list (if any)
            _buildKnownRemotes(theme),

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
              decoration: const InputDecoration(
                labelText: 'Endpoint',
                hintText: 'http://127.0.0.1:11510',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.language_outlined),
              ),
              keyboardType: TextInputType.url,
              onFieldSubmitted: (_) async {
                await _connectRemote();
              },
              validator: (v) {
                if (v == null || v.trim().isEmpty) {
                  return 'Endpoint is required';
                }
                // Must start with http:// or https://
                if (!v.trim().startsWith('http://') &&
                    !v.trim().startsWith('https://')) {
                  return 'Endpoint must start with http:// or https://';
                }
                // Validate it's a valid URI
                try {
                  final uri = Uri.parse(v.trim());
                  if (uri.host.isEmpty) {
                    return 'Endpoint must include a host';
                  }
                } on FormatException {
                  return 'Enter a valid URL';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),

            // Password field
            _PasswordField(
              controller: _passwordController,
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
              onPressed: _isLoading
                  ? null
                  : () async {
                      await _connectRemote();
                    },
              child: _isLoading
                  ? const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        ),
                        SizedBox(width: 8),
                        Text('Connecting…'),
                      ],
                    )
                  : const Text('Connect'),
            ),
          ],
        ),
      ),
    );
  }

  /// Scrollable list of known remotes.
  Widget _buildKnownRemotes(ThemeData theme) {
    return Consumer(
      builder: (context, ref, _) {
        final history = ref.watch(remoteConnectionHistoryProvider);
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
                          (remote) =>
                              _KnownRemoteTile(remote: remote, theme: theme),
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
    final endpointText = _endpointController.text.trim();
    // Validate
    if (endpointText.isEmpty ||
        (!endpointText.startsWith('http://') &&
            !endpointText.startsWith('https://'))) {
      setState(() {
        _errorMessage = 'Enter a valid endpoint (e.g. http://host:port)';
      });
      return;
    }

    final password = _passwordController.text.trim();

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // Update connection config
      await ref
          .read(connectionNotifierProvider.notifier)
          .connectRemote(
            endpoint: endpointText,
            adminPassword: password.isEmpty ? null : password,
          );

      // Update API client base URL
      final conn = ref.read(connectionNotifierProvider);
      final client = ref.read(apiClientProvider);
      client.setBaseUrl(conn.config.baseUrl);

      // Attempt login if password provided
      if (password.isNotEmpty) {
        final authService = AuthService(client);
        final token = await authService.login(password);
        await ref
            .read(connectionNotifierProvider.notifier)
            .setToken(token);
      }

      // Save to known remotes on successful connection
      final remote = RemoteConfig(
        endpoint: endpointText,
        adminPassword: password.isEmpty ? null : password,
      );
      await ref
          .read(remoteConnectionHistoryProvider.notifier)
          .addOrUpdate(remote);

      setState(() => _isLoading = false);

      // Navigate to dashboard
      if (mounted) {
        context.go('/home');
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
    // Fill form fields
    setState(() {
      _endpointController.text = remote.endpoint;
      _passwordController.text = remote.adminPassword ?? '';
      _errorMessage = null;
    });

    // Use stored password for connection
    final password = remote.adminPassword;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // Update connection config
      await ref
          .read(connectionNotifierProvider.notifier)
          .connectRemote(
            endpoint: remote.endpoint,
            adminPassword: password,
          );

      // Update API client base URL
      final conn = ref.read(connectionNotifierProvider);
      final client = ref.read(apiClientProvider);
      client.setBaseUrl(conn.config.baseUrl);

      // Attempt login if password provided
      if (password != null && password.isNotEmpty) {
        final authService = AuthService(client);
        final token = await authService.login(password);
        await ref
            .read(connectionNotifierProvider.notifier)
            .setToken(token);
      }

      // Update last_connected timestamp
      await ref
          .read(remoteConnectionHistoryProvider.notifier)
          .addOrUpdate(remote);

      setState(() => _isLoading = false);

      // Navigate to dashboard
      if (mounted) {
        context.go('/home');
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
        _errorMessage = e.toString();
      });
    }
  }
}

/// List tile for a known remote connection.
class _KnownRemoteTile extends ConsumerWidget {
  final RemoteConfig remote;
  final ThemeData theme;

  const _KnownRemoteTile({required this.remote, required this.theme});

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
      onTap: () async {
        final state = context.findAncestorStateOfType<ConnectScreenState>();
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
        tooltip: 'Remove',
        onPressed: () async {
          final confirmed = await showConfirmDialog(
            context: context,
            title: 'Remove Remote',
            message: 'Remove "${remote.displayName}" from known remotes?',
            confirmText: 'Remove',
            destructive: true,
          );
          if (confirmed) {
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
  final ValueChanged<String>? onFieldSubmitted;

  const _PasswordField({
    required this.controller,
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
      obscureText: _obscured,
      decoration: InputDecoration(
        labelText: 'Password',
        hintText: 'Optional unless required by server',
        border: const OutlineInputBorder(),
        prefixIcon: const Icon(Icons.key_outlined),
        suffixIcon: IconButton(
          icon: Icon(
            _obscured
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
          ),
          onPressed: () => setState(() => _obscured = !_obscured),
          tooltip: _obscured ? 'Show password' : 'Hide password',
        ),
      ),
      keyboardType: TextInputType.visiblePassword,
      onFieldSubmitted: widget.onFieldSubmitted,
    );
  }
}
