import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/downstream_oauth.dart';
import '../providers/connection_provider.dart';
import '../providers/downstream_provider.dart';
import 'confirm_dialog.dart';

final oauthBrowserLauncherProvider = Provider<Future<bool> Function(Uri)>((
  ref,
) {
  return (uri) => launchUrl(uri, mode: LaunchMode.externalApplication);
});

/// Loads persisted daemon credential metadata, never provider tokens.
class DownstreamOAuthStatus extends ConsumerStatefulWidget {
  final String downstreamId;
  const DownstreamOAuthStatus({required this.downstreamId, super.key});

  @override
  ConsumerState<DownstreamOAuthStatus> createState() => _OAuthStatusState();
}

class _OAuthStatusState extends ConsumerState<DownstreamOAuthStatus> {
  DownstreamOAuth? _status;
  String? _error;
  bool _busy = false;
  int _generation = 0;
  Timer? _pollTimer;
  bool _loginPending = false;
  DownstreamOAuth? _login;

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _loginPending = false;
  }

  @override
  void dispose() {
    _stopPolling();
    super.dispose();
  }

  void _schedulePoll() {
    _pollTimer?.cancel();
    if (mounted && _loginPending) {
      _pollTimer = Timer(const Duration(seconds: 2), _load);
    }
  }

  Future<void> _startLogin() async {
    if (_busy) return;
    final generation = ++_generation;
    _stopPolling();
    setState(() {
      _busy = true;
      _error = null;
      _login = null;
    });
    try {
      final login = await ref
          .read(downstreamsProvider.notifier)
          .startOAuth(widget.downstreamId);
      if (!mounted || generation != _generation) return;
      setState(() => _login = login);
      _loginPending = login.status == 'pending';
      final url = login.authorizeUrl ?? login.verificationUrl;
      final uri = url == null ? null : Uri.tryParse(url);
      if (uri == null ||
          !['http', 'https'].contains(uri.scheme) ||
          uri.host.isEmpty) {
        throw StateError('Daemon returned no valid browser login URL.');
      }
      final launched = await ref.read(oauthBrowserLauncherProvider)(uri);
      if (!mounted || generation != _generation) return;
      if (!launched) {
        throw StateError(
          'Could not open the system browser. Use the displayed login URL.',
        );
      }
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() => _error = 'Provider login: $error');
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _busy = false);
        _schedulePoll();
      }
    }
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  @override
  void didUpdateWidget(covariant DownstreamOAuthStatus oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.downstreamId != widget.downstreamId) {
      _generation++;
      _stopPolling();
      _login = null;
      _status = null;
      _error = null;
      _busy = false;
      Future.microtask(_load);
    }
  }

  Future<void> _load() async {
    if (!mounted || _busy) return;
    _pollTimer?.cancel();
    final generation = ++_generation;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final status = await ref
          .read(downstreamsProvider.notifier)
          .oauthStatus(widget.downstreamId);
      if (mounted && generation == _generation) {
        setState(() => _status = status);
        if (status.status != 'pending') {
          _stopPolling();
          setState(() => _login = null);
        }
      }
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() => _error = 'Could not load provider OAuth status: $error');
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _busy = false);
        _schedulePoll();
      }
    }
  }

  Future<void> _disconnect() async {
    final generation = _generation;
    final id = widget.downstreamId;
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Disconnect provider OAuth?',
      message:
          'This removes the daemon’s provider token and reverts this provider to API-key authentication.',
      confirmText: 'Disconnect',
    );
    if (!confirmed || !mounted || generation != _generation) return;
    _stopPolling();
    setState(() => _busy = true);
    try {
      await ref.read(downstreamsProvider.notifier).disconnectOAuth(id);
      if (mounted && generation == _generation) {
        setState(() {
          _status = null;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() => _error = 'Could not disconnect provider OAuth: $error');
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(connectionNotifierProvider, (previous, next) {
      if (previous != null &&
          (previous.isConnected != next.isConnected ||
              !identical(previous.config, next.config) ||
              previous.token != next.token)) {
        setState(() {
          _generation++;
          _stopPolling();
          _login = null;
          _status = null;
          _error = null;
          _busy = false;
        });
        if (next.isConnected) Future.microtask(_load);
      }
    });
    final connection = ref.watch(connectionNotifierProvider);
    if (!connection.isConnected ||
        !connection.daemonVersion.supportsV011Features) {
      return const Text(
        'Provider OAuth status requires a connected stable v0.11.x daemon.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton(
              style: FilledButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: _busy || _loginPending ? null : _startLogin,
              child: const Text('Connect'),
            ),
            if (_status?.connected == true ||
                _status?.hasToken == true ||
                _loginPending)
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: _busy ? null : _disconnect,
                child: const Text('Disconnect'),
              ),
            IconButton(
              tooltip: 'Refresh OAuth status',
              onPressed: _busy ? null : _load,
              icon: const Icon(Icons.refresh, size: 20),
            ),
          ],
        ),
        if (_status?.needsLogin == true) const Text('Provider login required'),
        if (_status != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              (_status!.connected ||
                          _status!.hasToken &&
                              _status!.status == 'connected') &&
                      !_status!.needsLogin
                  ? (_status!.flow == 'device'
                        ? 'Connected via device code'
                        : 'Connected')
                  : _status!.status == 'pending'
                  ? 'Waiting for you to complete login…'
                  : 'Provider OAuth status: ${_status!.status}',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color:
                    (_status!.connected ||
                            _status!.hasToken &&
                                _status!.status == 'connected') &&
                        !_status!.needsLogin
                    ? Colors.green
                    : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        if (_error != null && _status != null)
          const Text(
            'Showing last confirmed provider state. A status-check failure '
            'does not remove the daemon credential.',
          ),
        if (_status?.error?.isNotEmpty == true)
          Text(
            _status!.error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (_error != null)
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (_login?.userCode != null) ...[
          SelectableText('Device code: ${_login!.userCode}'),
          TextButton(
            onPressed: () =>
                Clipboard.setData(ClipboardData(text: _login!.userCode!)),
            child: const Text('Copy device code'),
          ),
        ],
        if ((_login?.authorizeUrl ?? _login?.verificationUrl) != null)
          SelectableText(_login!.authorizeUrl ?? _login!.verificationUrl!),
        if (_busy) const LinearProgressIndicator(),
      ],
    );
  }
}
