import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/downstream_oauth.dart';
import '../providers/connection_provider.dart';
import '../providers/downstream_provider.dart';
import 'confirm_dialog.dart';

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
      _status = null;
      _error = null;
      _busy = false;
      Future.microtask(_load);
    }
  }

  Future<void> _load() async {
    if (!mounted) return;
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
      }
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() => _error = 'Could not load provider OAuth status: $error');
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _busy = false);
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
        const Text(
          'Provider OAuth is separate from your Tresor admin session. '
          'Provider login or refresh errors do not mean the admin session expired. '
          'Tresor owns token storage, refresh, PKCE/state and callback handling; '
          'this app does not save provider access or refresh tokens.',
        ),
        if (_status != null) Text('Provider OAuth status: ${_status!.status}'),
        if (_status?.needsLogin == true)
          const Text('Provider login required')
        else if (_status?.hasToken == true)
          const Text(
            'Provider credential retained. Tresor refreshes tokens when needed; '
            'an expiry timestamp alone does not require login.',
          ),
        if (_error != null && _status != null)
          const Text(
            'Showing last confirmed provider state. A status-check failure '
            'does not remove the daemon credential.',
          ),
        if (_status?.error?.isNotEmpty == true) Text(_status!.error!),
        if (_error != null) Text(_error!),
        if (_busy) const LinearProgressIndicator(),
        Wrap(
          spacing: 8,
          children: [
            TextButton(
              onPressed: _busy ? null : _load,
              child: const Text('Refresh OAuth status'),
            ),
            if (_status?.hasToken == true)
              TextButton(
                onPressed: _busy ? null : _disconnect,
                child: const Text('Disconnect OAuth'),
              ),
          ],
        ),
      ],
    );
  }
}
