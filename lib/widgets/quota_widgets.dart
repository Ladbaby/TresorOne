import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/theme.dart';
import '../l10n/l10n.dart';
import '../models/downstream.dart';
import '../models/quota.dart';
import '../providers/api_client_provider.dart';
import '../providers/downstream_provider.dart';
import '../providers/quota_provider.dart';
import '../services/quota_service.dart';
import '../core/fonts.dart';

/// The allowance section of the provider detail pane, or nothing when there
/// is nothing to show.
///
/// Rendering nothing rather than a placeholder is deliberate: a provider that
/// reports no allowance gets no section, no divider and no explanatory text.
/// Someone who has not configured this must never learn it exists.
class QuotaSection extends ConsumerWidget {
  final Downstream downstream;

  const QuotaSection({required this.downstream, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reading = ref.watch(
      quotasProvider.select((readings) => readings[downstream.id]),
    );
    final console = downstream.console;
    if (reading == null || !reading.hasContent) {
      // A provider may publish a console page without reporting an allowance.
      // The link is still worth showing, and it is the only thing here, so no
      // card is implied.
      if (console == null || console.isEmpty) return const SizedBox.shrink();
      return _AllowanceFrame(
        label: context.l10n.quotaSectionAccount,
        consoleUrl: console,
        children: const [],
      );
    }
    final balance = reading.balance;
    return _AllowanceFrame(
      label: context.l10n.quotaSectionAllowance,
      consoleUrl: console,
      children: [
        if (balance != null && balance.text.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              balance.text,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: context.accent,
              ),
            ),
          ),
        for (final window in reading.windows) _WindowRow(window: window),
      ],
    );
  }
}

class _AllowanceFrame extends StatelessWidget {
  final String label;
  final String? consoleUrl;
  final List<Widget> children;

  const _AllowanceFrame({
    required this.label,
    required this.consoleUrl,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final url = consoleUrl;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: 1.0,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
            const Spacer(),
            if (url != null && url.isNotEmpty) _ConsoleLink(url: url),
          ],
        ),
        if (children.isNotEmpty) ...[const SizedBox(height: 8), ...children],
        const SizedBox(height: 20),
      ],
    );
  }
}

/// A "Console" link to the provider's account page. The URL travels with the
/// installed recipe, so a provider that declares none shows no link — never
/// a dead one.
class _ConsoleLink extends StatelessWidget {
  final String url;

  const _ConsoleLink({required this.url});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: () async {
        final uri = Uri.tryParse(url);
        if (uri == null) return;
        try {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        } catch (_) {
          // A browser that will not open is not worth a banner here.
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              context.l10n.quotaConsoleLink,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: context.accent,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 2),
            Icon(Icons.open_in_new, size: 12, color: context.accent),
          ],
        ),
      ),
    );
  }
}

/// One window row: label, meter track (when the share can be told), and the
/// server-rendered reading. A window with no meter (an uncapped counter)
/// still shows its reading where the track would have been.
class _WindowRow extends StatelessWidget {
  final QuotaWindow window;

  const _WindowRow({required this.window});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final meter = window.meter;
    final warn = meter != null && meter >= 0.9;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 72,
            child: Text(
              window.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (meter != null)
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: meter.clamp(0.0, 1.0),
                  minHeight: 6,
                  backgroundColor: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.4,
                  ),
                  valueColor: AlwaysStoppedAnimation(
                    warn ? theme.colorScheme.error : context.accent,
                  ),
                ),
              ),
            )
          else
            const Spacer(),
          const SizedBox(width: 8),
          Text(
            window.text,
            style: theme.textTheme.bodySmall?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// The balance-endpoint editor for the ADVANCED REQUEST block.
///
/// One field: an endpoint. Nothing else is asked for, because asking somebody
/// to author a path expression into a vendor's JSON is not a reasonable
/// request — the daemon reads the reply and finds the figure itself. On blur
/// the endpoint is discovered, saved and read in one step, so the balance
/// appears without any further action.
///
/// Everything else about an allowance (windows, scale, a currency override)
/// is config-file territory and is deliberately absent here rather than shown
/// read-only: a field nobody can edit is a field nobody should have to look at.
class QuotaEndpointEditor extends ConsumerStatefulWidget {
  final Downstream downstream;

  const QuotaEndpointEditor({required this.downstream, super.key});

  @override
  ConsumerState<QuotaEndpointEditor> createState() =>
      _QuotaEndpointEditorState();
}

class _QuotaEndpointEditorState extends ConsumerState<QuotaEndpointEditor> {
  late final TextEditingController _controller;
  late final FocusNode _focus;

  /// A commit re-renders the section; this latch keeps a re-entered blur from
  /// saving twice.
  bool _committing = false;
  bool _reading = false;
  String? _note;
  bool _noteIsWarning = false;
  String _endpointForCandidates = '';
  List<QuotaCandidate> _candidates = const [];

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.downstream.quota?.url ?? '',
    );
    _focus = FocusNode();
    _focus.addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(covariant QuotaEndpointEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    final stored = widget.downstream.quota?.url ?? '';
    // While the field is focused the text is the user's work in progress;
    // otherwise follow the stored declaration (our own save, or another
    // admin's edit).
    if (!_focus.hasFocus && _controller.text != stored) {
      _controller.text = stored;
    }
    if (oldWidget.downstream.id != widget.downstream.id) {
      _resetTransient();
      _controller.text = stored;
    }
  }

  void _resetTransient() {
    _reading = false;
    _note = null;
    _noteIsWarning = false;
    _candidates = const [];
    _endpointForCandidates = '';
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocusChange);
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    if (!_focus.hasFocus) _commit();
  }

  /// Save the endpoint and let the daemon find the balance. This is the whole
  /// interaction: type an endpoint, tab away.
  Future<void> _commit() async {
    if (_committing) return;
    _committing = true;
    try {
      await _commitLocked();
    } finally {
      _committing = false;
    }
  }

  Future<void> _commitLocked() async {
    final id = widget.downstream.id;
    final url = _controller.text.trim();
    final existing = widget.downstream.quota?.url ?? '';
    if (url == existing) return;

    // Clearing the endpoint removes the declaration, which is how a provider
    // stops reporting a balance at all.
    if (url.isEmpty) {
      try {
        await ref.read(downstreamsProvider.notifier).patch(id, {
          'quota': const <String, dynamic>{},
        });
        ref.read(quotasProvider.notifier).forget(id);
        if (!mounted) return;
        setState(_resetTransient);
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _note = context.l10n.quotaClearFailed;
          _noteIsWarning = true;
        });
      }
      return;
    }

    // Discover before saving: an endpoint on its own is not a valid
    // declaration (it would read nothing), so the endpoint is sent with the
    // request and the complete declaration is written once a balance has
    // been found.
    setState(() {
      _reading = true;
      _note = null;
      _noteIsWarning = false;
      _candidates = const [];
    });
    final QuotaDiscoverResult result;
    try {
      result = await QuotaService(
        ref.read(apiClientProvider),
      ).discover(id, url);
    } catch (_) {
      // The endpoint may simply report no balance, which is an ordinary
      // state rather than something to alarm somebody about.
      if (!mounted) return;
      setState(() {
        _reading = false;
        _note = context.l10n.quotaNoBalanceThere;
        _noteIsWarning = true;
      });
      return;
    }
    if (!mounted) return;

    if (result.adopted) {
      // One clear figure: nothing to choose, so it was saved and read
      // already. Show the reading that came with the response right away —
      // the daemon forgets its cache after adopting, so a plain GET would
      // miss it until a later read. Then pull the row so the editor shows
      // the saved declaration.
      final reading = result.reading;
      if (reading != null) {
        ref.read(quotasProvider.notifier).put(id, reading);
      }
      setState(_resetTransient);
      await ref.read(downstreamsProvider.notifier).refresh();
      if (reading == null) {
        await ref.read(quotasProvider.notifier).refreshOne(id);
      }
      return;
    }
    setState(() {
      _reading = false;
      _endpointForCandidates = url;
      _candidates = result.candidates;
      _note = result.candidates.isEmpty
          ? context.l10n.quotaNoBalanceEndpoint
          : context.l10n.quotaWhichIsBalance;
      _noteIsWarning = result.candidates.isEmpty;
    });
  }

  /// Adopt the figure the user picked. The choice is phrased as what it would
  /// show; the path rides into the declaration unseen.
  Future<void> _choose(QuotaCandidate candidate) async {
    final id = widget.downstream.id;
    final base = widget.downstream.quota;
    var quota = (base ?? const QuotaCfg()).copyWith(
      url: _endpointForCandidates,
      balance: candidate.path,
    );
    if (quota.currency.isEmpty && candidate.currency.isNotEmpty) {
      quota = quota.copyWith(currency: candidate.currency);
    }
    try {
      await ref.read(downstreamsProvider.notifier).patch(id, {
        'quota': quota.toJson(),
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _note = context.l10n.quotaSaveChoiceFailed;
        _noteIsWarning = true;
      });
      return;
    }
    if (!mounted) return;
    setState(_resetTransient);
    // The patch dropped the daemon's cached reading; read this provider now
    // so the figure appears immediately. A plain GET could miss it: a
    // provider that failed recently sits in the daemon's retry hold.
    await ref.read(quotasProvider.notifier).refreshOne(id);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              context.l10n.quotaBalanceEndpoint,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: 1.0,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(width: 4),
            const _EndpointHelp(),
          ],
        ),
        const SizedBox(height: 8),
        // Same chrome as the pane's other inline fields (API HOST, per-format
        // URLs): a bordered surface container around a dense borderless field.
        Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest.withValues(
              alpha: 0.4,
            ),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            children: [
              const Icon(Icons.link, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  key: const ValueKey('quota-endpoint-field'),
                  controller: _controller,
                  focusNode: _focus,
                  autocorrect: false,
                  enableSuggestions: false,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 12),
                    hintText: '/user/balance',
                  ),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontFamily: monoFontFamily,
                    fontFamilyFallback: kMonoFontFamilyFallback,
                  ),
                  onSubmitted: (_) => _commit(),
                ),
              ),
              if (_reading)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
            ],
          ),
        ),
        if (_note != null) ...[
          const SizedBox(height: 6),
          Text(
            _note!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: _noteIsWarning
                  ? theme.colorScheme.error
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        if (_candidates.isNotEmpty) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final candidate in _candidates)
                ActionChip(
                  label: Text(candidate.label),
                  onPressed: () => _choose(candidate),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _EndpointHelp extends StatelessWidget {
  const _EndpointHelp();

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: context.l10n.quotaEndpointHelp,
      child: Icon(
        Icons.help_outline,
        size: 14,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }
}
