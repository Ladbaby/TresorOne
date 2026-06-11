import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/theme.dart';
import '../providers/api_client_provider.dart';
import '../providers/connection_provider.dart';
import '../providers/local_mode_provider.dart';
import '../services/auth_service.dart';
import '../widgets/local_mode_progress_dialog.dart';

/// Phase 1 — Connection & Authentication screen.
class ConnectScreen extends ConsumerStatefulWidget {
  const ConnectScreen({super.key});

  @override
  ConnectScreenState createState() => ConnectScreenState();
}

class ConnectScreenState extends ConsumerState<ConnectScreen> {
  final _formKey = GlobalKey<FormState>();
  final _hostController = TextEditingController();
  final _portController = TextEditingController(text: '11510');
  final _passwordController = TextEditingController();
  final _useTlsController = ValueNotifier<bool>(false);

  bool _isLoading = false;
  String? _errorMessage;
  bool _passwordRequired = false;

  @override
  void dispose() {
    _hostController.dispose();
    _portController.dispose();
    _passwordController.dispose();
    _useTlsController.dispose();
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
              child: Form(
                key: _formKey,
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
                    const SizedBox(height: 40),

                    // Server Address
                    TextFormField(
                      controller: _hostController,
                      decoration: const InputDecoration(
                        labelText: 'Host',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.dns_outlined),
                      ),
                      keyboardType: TextInputType.text,
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) {
                          return 'Host is required';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _portController,
                      decoration: const InputDecoration(
                        labelText: 'Port',
                        border: OutlineInputBorder(),
                        prefixIcon: const Icon(Icons.numbers),
                      ),
                      keyboardType: TextInputType.number,
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) {
                          return 'Port is required';
                        }
                        final p = int.tryParse(v.trim());
                        if (p == null || p < 1 || p > 65535) {
                          return 'Enter a valid port (1–65535)';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),

                    // TLS toggle
                    ValueListenableBuilder<bool>(
                      valueListenable: _useTlsController,
                      builder: (context, useTls, _) {
                        return CheckboxListTile(
                          title: const Text('Use TLS (HTTPS)'),
                          value: useTls,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                          ),
                          controlAffinity: ListTileControlAffinity.leading,
                          onChanged: (v) =>
                              _useTlsController.value = v ?? false,
                        );
                      },
                    ),
                    const SizedBox(height: 12),

                    // Password (shown when auth is required)
                    AnimatedCrossFade(
                      firstChild: const SizedBox.shrink(),
                      secondChild: _PasswordField(
                        controller: _passwordController,
                      ),
                      crossFadeState: _passwordRequired
                          ? CrossFadeState.showSecond
                          : CrossFadeState.showFirst,
                      duration: const Duration(milliseconds: 200),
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

                    // Connect button
                    ValueListenableBuilder<bool>(
                      valueListenable: _useTlsController,
                      builder: (context, useTls, _) {
                        return FilledButton(
                          onPressed: _isLoading
                              ? null
                              : () async {
                                  if (!_formKey.currentState!.validate())
                                    return;

                                  setState(() {
                                    _isLoading = true;
                                    _errorMessage = null;
                                  });

                                  final host = _hostController.text.trim();
                                  final port = int.parse(
                                    _portController.text.trim(),
                                  );
                                  final password = _passwordController.text
                                      .trim();

                                  try {
                                    // Update connection config
                                    await ref
                                        .read(
                                          connectionNotifierProvider.notifier,
                                        )
                                        .connectRemote(
                                          host: host,
                                          port: port,
                                          useTls: useTls,
                                          adminPassword: password.isEmpty
                                              ? null
                                              : password,
                                        );

                                    // Update API client base URL
                                    final conn = ref.read(
                                      connectionNotifierProvider,
                                    );
                                    final client = ref.read(apiClientProvider);
                                    client.setBaseUrl(conn.config.baseUrl);

                                    // Attempt login if password provided
                                    if (password.isNotEmpty) {
                                      final authService = AuthService(client);
                                      final token = await authService.login(
                                        password,
                                      );
                                      await ref
                                          .read(
                                            connectionNotifierProvider.notifier,
                                          )
                                          .setToken(token);
                                    }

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
                        );
                      },
                    ),
                    const SizedBox(height: 12),

                    // Check auth status button
                    TextButton(
                      onPressed: () async {
                        setState(() {
                          _isLoading = true;
                          _errorMessage = null;
                        });

                        try {
                          final conn = ref.read(connectionNotifierProvider);
                          final client = ref.read(apiClientProvider);
                          client.setBaseUrl(conn.config.baseUrl);
                          final authService = AuthService(client);
                          final requiresAuth = await authService
                              .checkAuthStatus();

                          setState(() {
                            _isLoading = false;
                            _passwordRequired = requiresAuth;
                          });
                        } catch (e) {
                          setState(() {
                            _isLoading = false;
                            _errorMessage = 'Could not check auth status: $e';
                          });
                        }
                      },
                      child: const Text('Check auth status'),
                    ),
                    const SizedBox(height: 8),

                    // Divider
                    Row(
                      children: [
                        Expanded(
                          child: Divider(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text(
                            'or',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.5,
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: Divider(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Local Mode button
                    OutlinedButton.icon(
                      onPressed: () async {
                        final notifier = ref.read(
                          localModeNotifierProvider.notifier,
                        );
                        if (mounted) {
                          await showDialog(
                            context: context,
                            barrierDismissible: false,
                            builder: (ctx) => LocalModeProgressDialog(
                              localModeNotifier: notifier,
                            ),
                          );
                          // Navigate to dashboard after successful local mode start
                          if (mounted &&
                              notifier.isRunning &&
                              ref
                                  .read(connectionNotifierProvider)
                                  .isConnected) {
                            context.go('/home');
                          }
                        }
                      },
                      icon: const Icon(Icons.download_rounded, size: 18),
                      label: const Text('Start local mode'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Password text field with visibility toggle.
class _PasswordField extends StatefulWidget {
  final TextEditingController controller;

  const _PasswordField({required this.controller});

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
    );
  }
}
