import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/downstream_oauth.dart';
import '../l10n/l10n.dart';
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
        throw StateError(context.l10n.oauthNoBrowserUrl);
      }
      final launched = await ref.read(oauthBrowserLauncherProvider)(uri);
      if (!mounted || generation != _generation) return;
      if (!launched) {
        throw StateError(context.l10n.oauthBrowserNotOpened);
      }
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() => _error = context.l10n.oauthLoginError('$error'));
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
        setState(() => _error = context.l10n.oauthStatusLoadFailed('$error'));
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _busy = false);
        _schedulePoll();
      }
    }
  }

  Future<void> _disconnect() async {
    final l10n = context.l10n;
    final generation = _generation;
    final id = widget.downstreamId;
    final confirmed = await showConfirmDialog(
      context: context,
      title: l10n.oauthDisconnectTitle,
      message: l10n.oauthDisconnectMessage,
      confirmText: l10n.oauthDisconnectConfirm,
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
        setState(() => _error = context.l10n.oauthDisconnectFailed('$error'));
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
    final l10n = context.l10n;
    if (!connection.isConnected) {
      return Text(l10n.oauthConnectToManage);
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
              child: Text(l10n.oauthConnect),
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
                child: Text(l10n.oauthDisconnectConfirm),
              ),
            IconButton(
              tooltip: l10n.oauthRefreshTooltip,
              onPressed: _busy ? null : _load,
              icon: const Icon(Icons.refresh, size: 20),
            ),
          ],
        ),
        if (_status?.needsLogin == true) Text(l10n.oauthLoginRequired),
        if (_status != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              (_status!.connected ||
                          _status!.hasToken &&
                              _status!.status == 'connected') &&
                      !_status!.needsLogin
                  ? (_status!.flow == 'device'
                        ? l10n.oauthConnectedDevice
                        : l10n.oauthConnected)
                  : _status!.status == 'pending'
                  ? l10n.oauthWaitingLogin
                  : l10n.oauthStatusLine(_status!.status),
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
        if (_error != null && _status != null) Text(l10n.oauthLastStateNote),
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
          SelectableText(l10n.oauthDeviceCode(_login!.userCode!)),
          TextButton(
            onPressed: () =>
                Clipboard.setData(ClipboardData(text: _login!.userCode!)),
            child: Text(l10n.oauthCopyDeviceCode),
          ),
        ],
        if ((_login?.authorizeUrl ?? _login?.verificationUrl) != null)
          SelectableText(_login!.authorizeUrl ?? _login!.verificationUrl!),
        if (_busy) const LinearProgressIndicator(),
      ],
    );
  }
}
