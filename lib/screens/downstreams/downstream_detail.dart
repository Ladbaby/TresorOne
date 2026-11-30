import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_slidable/flutter_slidable.dart';

import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../l10n/l10n.dart';
import '../../models/downstream.dart';
import '../../widgets/extra_headers_editor.dart';
import '../../providers/connection_provider.dart';
import '../../providers/downstream_provider.dart';
import '../../services/downstream_service.dart';
import '../../utils/haptic_feedback.dart';
import '../../widgets/api_format_icons.dart';
import '../../widgets/alias_group_nudge.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/error_snackbar.dart';
import '../../widgets/downstream_oauth_status.dart';
import '../../widgets/fetch_models_dialog.dart';
import '../../widgets/help_icon.dart';
import '../../widgets/collapsible_section.dart';
import '../../widgets/model_icon.dart';
import '../../widgets/oauth_recipe_editor.dart';
import '../../widgets/quota_widgets.dart';
import '../../providers/quota_provider.dart';
import '../../core/fonts.dart';

/// Right pane of the master-detail Providers screen (and the only
/// screen on phone widths when a provider is selected). Every field is
/// inline-editable: toggling an API format chip, revealing/editing the
/// API key, editing the base URL, and adding/removing models all commit
/// directly to the server without bouncing through the form route.
class DownstreamDetail extends ConsumerStatefulWidget {
  /// Id of the downstream to render. We re-fetch via the provider on
  /// each build so create/update operations propagate without taking
  /// the user back to the form.
  final String downstreamId;

  const DownstreamDetail({required this.downstreamId, super.key});

  @override
  ConsumerState<DownstreamDetail> createState() => _DownstreamDetailState();
}

class _DownstreamDetailState extends ConsumerState<DownstreamDetail> {
  // ---- Local controllers (kept in sync with the selected row) --------
  late final TextEditingController _nameController;
  late final TextEditingController _baseUrlController;
  late final TextEditingController _apiKeyController;
  late final TextEditingController _addModelController;

  /// Commits a field when focus leaves it. Without these the only commit paths
  /// were Enter and `onEditingComplete`, so typing a value and clicking
  /// elsewhere silently lost the edit.
  late final FocusNode _nameFocus;
  late final FocusNode _hostFocus;
  late final FocusNode _apiKeyFocus;

  /// Last value each inline editor committed, keyed by a stable tag. Enter
  /// fires `onEditingComplete` and `onSubmitted` in the same frame, and the
  /// focus-loss listener fires right after, so without this latch one edit
  /// becomes several PUTs.
  final Map<String, String> _lastCommit = {};

  /// Row id owning the currently focused inline editor, if any. Selection can
  /// change while a field is focused; a pending edit must then be dropped
  /// rather than written onto the newly selected provider.
  String? _focusedRowId;

  // ---- Transient UI state --------------------------------------------
  bool _isApiKeyRevealed = false;
  bool _apiKeyJustRevealed = false; // guard: don't auto-save right after reveal
  String? _revealedApiKey; // last value the server returned via ?reveal=1
  bool _isTogglingEnabled = false;
  int _discoveryGeneration = 0;
  bool _isFetchingModels = false;
  bool _isAddingModel = false;
  // Manual add-model row is hidden by default to keep the section
  // compact; users tap "Add Model" to reveal it. Mirrors the upstream
  // Tresor web UI where the input row collapses until requested.
  DownstreamAuth? _oauthDraft;
  bool _showAddModelRow = false;

  /// Per-format URL override controllers, keyed by API format id
  /// (`openai`, `anthropic`, etc.). A controller is created on demand
  /// the first time the user edits a row, mirroring the lazy behavior
  /// of `_apiKeyController`. The Tresor web UI calls this same map
  /// "format_urls" and autosaves on blur (full-map replacement).
  final Map<String, TextEditingController> _formatUrlControllers = {};
  final Map<String, FocusNode> _formatUrlFocusNodes = {};
  final _pathControllers = <String, TextEditingController>{};
  final _dirtyPaths = <String>{};
  final _pathTimers = <String, Timer>{};
  Future<void> _pathWrites = Future.value();
  bool _advancedOpen = false;

  /// Custom request headers for either auth type. `extra_headers` lives in the
  /// auth block, so this edits that block in place; see
  /// [DownstreamService.saveHeaders] for the wholesale-replacement caveats.
  List<ExtraHeaderDraft> _headerDrafts = [];
  bool _headersOpen = false;
  bool _savingHeaders = false;
  String? _headersError;

  /// Canonical encoding of the stored header block the drafts were built from,
  /// so an external change can be detected without comparing drafts to widgets.
  String? _headerSource;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _baseUrlController = TextEditingController();
    _apiKeyController = TextEditingController();
    _addModelController = TextEditingController();
    _nameFocus = _focusThatCommits(
      (ds) => _commitName(ds, _nameController.text),
    );
    _hostFocus = _focusThatCommits(
      (ds) => _commitHost(ds, _baseUrlController.text),
    );
    _apiKeyFocus = _focusThatCommits(_commitApiKey);
    _syncControllersFromCurrent();
  }

  /// Builds a [FocusNode] that runs [commit] against the *latest* cached row
  /// whenever the field loses focus. Re-reading the provider list here (rather
  /// than closing over the `ds` from `build`) keeps a stale snapshot from
  /// deciding whether an edit is a no-op.
  ///
  /// A focus loss is only a commit when the row it belongs to is still the one
  /// on screen. Selecting another provider moves focus away asynchronously, and
  /// the text in the field at that moment belongs to the row being left.
  FocusNode _focusThatCommits(void Function(Downstream) commit) {
    final node = FocusNode();
    node.addListener(() {
      if (node.hasFocus) {
        _focusedRowId = widget.downstreamId;
        return;
      }
      final committedFor = _focusedRowId;
      _focusedRowId = null;
      if (committedFor != null && committedFor != widget.downstreamId) return;
      final ds = _currentDownstream(
        ref.read(downstreamsProvider).valueOrNull ?? const [],
      );
      if (ds != null) commit(ds);
    });
    return node;
  }

  /// Drops focus from every inline editor without committing; callers switch
  /// rows first so the focus listener sees a neighbour id and stays quiet.
  void _dropInlineFocus() {
    final focus = FocusManager.instance.primaryFocus;
    if (focus != null && _ownsInlineFocus(focus)) focus.unfocus();
  }

  bool _ownsInlineFocus(FocusNode focus) =>
      identical(focus, _nameFocus) ||
      identical(focus, _hostFocus) ||
      identical(focus, _apiKeyFocus) ||
      _formatUrlFocusNodes.values.any((node) => identical(node, focus));

  /// True while [node] holds focus for the row currently on screen. Focus that
  /// belongs to the provider we just navigated away from does not protect the
  /// controller text — that text is no longer being edited here.
  bool _isEditingCurrentRow(FocusNode node) =>
      node.hasFocus &&
      (_focusedRowId ?? widget.downstreamId) == widget.downstreamId;

  /// Claims the inline editor identified by [tag] for [value], returning false
  /// when that exact value is already being committed. Enter delivers
  /// `onEditingComplete` and `onSubmitted` in the same frame and the
  /// focus-loss listener follows immediately, so one edit would otherwise
  /// become several PUTs. Callers release the claim in a `finally`.
  bool _beginCommit(String tag, String value) {
    if (_lastCommit[tag] == value) return false;
    _lastCommit[tag] = value;
    return true;
  }

  @override
  void didUpdateWidget(covariant DownstreamDetail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.downstreamId != widget.downstreamId) {
      // Any pending edit belongs to the row we are leaving; dropping focus
      // without committing keeps it from landing on the new selection.
      _dropInlineFocus();
      _isApiKeyRevealed = false;
      _revealedApiKey = null;
      _apiKeyJustRevealed = false;
      _apiKeyController.clear();
      _oauthDraft = null;
      _advancedOpen = false;
      _disposeHeaderDrafts();
      _headersOpen = false;
      _headersError = null;
      // The drafts are empty now, so the source they were built from no longer
      // applies. Without this, switching to a row whose headers happen to encode
      // identically would skip the reload below and leave the button reading "Add
      // custom headers" — and a save would then write a block containing only the
      // headers the user just added, silently dropping the stored ones.
      _headerSource = null;
      for (final timer in _pathTimers.values) {
        timer.cancel();
      }
      _pathTimers.clear();
      _dirtyPaths.clear();
      _discoveryGeneration++;
      _isFetchingModels = false;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _nameFocus.dispose();
    _hostFocus.dispose();
    _apiKeyFocus.dispose();
    _baseUrlController.dispose();
    _apiKeyController.dispose();
    _addModelController.dispose();
    for (final node in _formatUrlFocusNodes.values) {
      node.dispose();
    }
    for (final c in _formatUrlControllers.values) {
      c.dispose();
    }
    for (final timer in _pathTimers.values) {
      timer.cancel();
    }
    for (final controller in _pathControllers.values) {
      controller.dispose();
    }
    _disposeHeaderDrafts();
    super.dispose();
  }

  void _disposeHeaderDrafts() {
    for (final draft in _headerDrafts) {
      draft.dispose();
    }
    _headerDrafts = [];
  }

  /// Find the currently-rendered downstream and copy its values into
  /// the local controllers. Called on init and whenever the selected
  /// downstream id changes (or the list refreshes with a new value).
  void _syncControllersFromCurrent() {
    final list = ref.read(downstreamsProvider).valueOrNull ?? const [];
    Downstream? ds;
    for (final d in list) {
      if (d.id == widget.downstreamId) {
        ds = d;
        break;
      }
    }
    if (ds == null) return;

    // A field the user is currently editing owns its text: a background
    // refresh (the dashboard re-fetches every 60s, and every CRUD in this pane
    // refreshes too) must not overwrite what they typed. Losing focus commits
    // the edit, so skipping the sync while focused never strands a stale value.
    if (!_isEditingCurrentRow(_nameFocus) && _nameController.text != ds.name) {
      _nameController.text = ds.name;
    }
    if (!_isEditingCurrentRow(_hostFocus) &&
        _baseUrlController.text != ds.baseUrl) {
      _baseUrlController.text = ds.baseUrl;
    }
    // The api key controller is only populated when the user reveals it
    // or types into it. The masked sentinel "***" never belongs here.
    final key = ds.apiKey ?? '';
    if (!_isEditingCurrentRow(_apiKeyFocus) &&
        !_isApiKeyRevealed &&
        key.isNotEmpty &&
        key != Constants.maskedApiKey &&
        _revealedApiKey == null) {
      // We have a real key but the user hasn't revealed it; the input
      // stays empty (placeholder explains what to do).
      _apiKeyController.text = '';
    }

    // Sync per-format URL controllers. We mirror the host/api-key
    // controllers' lifecycle: controllers are created on demand when
    // the user interacts with a format row (see
    // [_buildFormatUrlRow]) and disposed only in [dispose]. We never
    // dispose a controller here — Flutter reuses TextField elements
    // across rebuilds and disposing while a widget still references
    // the controller triggers a use-after-dispose assertion
    // ("A TextEditingController was used after being disposed") at
    // `didUpdateWidget` time. The trade-off is a tiny in-memory leak
    // (one controller per format the user has ever edited), bounded
    // by the size of [apiFormatOptions] (4 today) and reclaimed when
    // the user navigates away from the detail pane.
    for (final entry in _pathControllers.entries) {
      if (!entry.key.startsWith('${ds.id}:') ||
          _dirtyPaths.contains(entry.key)) {
        continue;
      }
      final format = entry.key.substring(ds.id.length + 1);
      final text = ds.formatPaths[format] ?? '';
      if (entry.value.text != text) entry.value.text = text;
    }
    for (final entry in ds.formatUrls.entries) {
      final existing = _formatUrlControllers[entry.key];
      if (existing == null) {
        _formatUrlControllers[entry.key] = TextEditingController(
          text: entry.value,
        );
      } else if (!_isEditingCurrentRow(_formatUrlFocusNodes[entry.key]!) &&
          existing.text != entry.value) {
        existing.text = entry.value;
      }
    }
  }

  Future<void> _editAuthentication(Downstream ds, String mode) async {
    final original = ref.read(connectionNotifierProvider);
    final id = ds.id;
    final l10n = context.l10n;
    void checkDraft() {
      final current = ref.read(connectionNotifierProvider);
      if (!mounted ||
          widget.downstreamId != id ||
          !current.isConnected ||
          !identical(current.config, original.config) ||
          current.token != original.token) {
        throw StateError(l10n.downstreamConnectionChangedReopen);
      }
    }

    if (mode == 'oauth') {
      if (ds.auth?.isOAuth != true) {
        setState(
          () => _oauthDraft = DownstreamAuth.fromJson({
            'type': 'oauth',
            'flow': 'auth_code',
          }),
        );
      }
    } else if (_oauthDraft != null && ds.auth?.isOAuth != true) {
      setState(() => _oauthDraft = null);
    } else if (ds.auth?.isOAuth == true) {
      var draftKey = '';
      try {
        final key = await showDialog<String>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(l10n.downstreamSwitchToApiKeyTitle),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(l10n.downstreamSwitchToApiKeyMessage),
                TextField(
                  onChanged: (value) => draftKey = value,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: l10n.downstreamNewApiKeyLabel,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(l10n.actionCancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, draftKey),
                child: Text(l10n.downstreamSaveApiKeyMode),
              ),
            ],
          ),
        );
        if (key != null) {
          checkDraft();
          await ref
              .read(downstreamsProvider.notifier)
              .saveApiKey(
                id,
                key,
                // Keep a declared header block from being cleared by a key edit.
                preserveFrom: _currentDownstream(
                  ref.read(downstreamsProvider).value ?? const [],
                )?.auth,
              );
        }
      } catch (error) {
        if (mounted) {
          _showSnack(
            context.l10n.downstreamAuthNotSaved('$error'),
            error: true,
          );
        }
      }
    }
  }

  Downstream? _currentDownstream(List<Downstream> list) {
    for (final d in list) {
      if (d.id == widget.downstreamId) return d;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    ref.listen(connectionNotifierProvider, (previous, next) {
      if (previous != null &&
          (previous.isConnected != next.isConnected ||
              !identical(previous.config, next.config) ||
              previous.token != next.token)) {
        setState(() {
          _oauthDraft = null;
          _discoveryGeneration++;
          _isFetchingModels = false;
        });
      }
    });
    final downstreamsAsync = ref.watch(downstreamsProvider);

    return downstreamsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(context.l10n.downstreamLoadFailed('$e')),
        ),
      ),
      data: (list) {
        final ds = _currentDownstream(list);
        if (ds == null) {
          // The selected downstream no longer exists (e.g. it was
          // deleted). On the phone-width detail route this means we're
          // stranded on an empty page; pop back to the list. On the
          // wide layout the parent `_MasterDetail` resolves to the next
          // available row before this builds, so we'd only land here
          // if the list is fully empty — in which case popping is also
          // safe (it just unwinds the route stack).
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            final nav = Navigator.of(context);
            if (nav.canPop()) {
              nav.pop();
            }
          });
          return Center(child: Text(context.l10n.downstreamNotFound));
        }
        // Sync controllers after the latest list value; cheap and
        // idempotent (the methods bail when text matches).
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _syncControllersFromCurrent();
        });
        return _buildContent(theme, ds);
      },
    );
  }

  Widget _buildContent(ThemeData theme, Downstream ds) {
    final l10n = context.l10n;
    final authSession = ref.watch(connectionNotifierProvider);
    final oauthRecipe =
        _oauthDraft ?? (ds.auth?.isOAuth == true ? ds.auth : null);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(theme, ds),
          if (!ds.isEnabled)
            Semantics(
              liveRegion: true,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.pause_circle_outline,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Text(l10n.downstreamDisabledBanner)),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 24),
          // Allowance (or just the Console link) when the provider reports
          // one; nothing at all otherwise — no placeholder, no divider.
          QuotaSection(downstream: ds),
          _SectionLabel(
            label: l10n.downstreamSectionApiFormats,
            tooltip: l10n.downstreamApiFormatsTooltip,
          ),
          const SizedBox(height: 8),
          _buildFormatChips(ds),
          const SizedBox(height: 20),
          _SectionLabel(
            label: l10n.downstreamSectionAuthentication,
            tooltip: l10n.downstreamAuthenticationTooltip,
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              style: ButtonStyle(
                shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                backgroundColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.selected)
                      ? context.accent
                      : null,
                ),
                foregroundColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.selected)
                      ? (ThemeData.estimateBrightnessForColor(context.accent) ==
                                Brightness.dark
                            ? Colors.white
                            : Colors.black)
                      : null,
                ),
              ),
              segments: [
                ButtonSegment(
                  value: 'api_key',
                  label: Text(l10n.downstreamAuthModeApiKey),
                ),
                ButtonSegment(
                  value: 'oauth',
                  label: Text(l10n.downstreamAuthModeOauth),
                ),
              ],
              selected: {oauthRecipe != null ? 'oauth' : 'api_key'},
              onSelectionChanged: authSession.isConnected
                  ? (selection) => _editAuthentication(ds, selection.single)
                  : null,
            ),
          ),
          const SizedBox(height: 16),
          if (oauthRecipe != null) ...[
            OAuthRecipeEditor(
              key: ValueKey('oauth-recipe-${ds.id}:$_discoveryGeneration'),
              recipe: oauthRecipe,
              enabled: authSession.isConnected,
              // The recipe PUT replaces the whole auth block, so hand it the live
              // header block this pane owns instead of letting it re-send a
              // stale copy from its own initState.
              storedHeaders: _storedHeaders(ds),
              onSave: (recipe, secret) async {
                if (!mounted) {
                  throw StateError(l10n.downstreamEditorClosed);
                }
                final session = ref.read(connectionNotifierProvider);
                if (!session.isConnected ||
                    widget.downstreamId != ds.id ||
                    !identical(session.config, authSession.config) ||
                    session.token != authSession.token) {
                  throw StateError(l10n.downstreamConnectionChangedReopen);
                }
                await ref
                    .read(downstreamsProvider.notifier)
                    .saveOAuthRecipe(ds.id, recipe, clientSecret: secret);
                if (mounted) setState(() => _oauthDraft = null);
              },
            ),
            const SizedBox(height: 12),
            if (ds.auth?.isOAuth == true)
              DownstreamOAuthStatus(
                key: ValueKey('${ds.id}:$_discoveryGeneration'),
                downstreamId: ds.id,
              ),
          ] else ...[
            _SectionLabel(
              label: l10n.downstreamSectionApiKey,
              tooltip: l10n.downstreamApiKeyTooltip,
            ),
            const SizedBox(height: 8),
            _buildApiKeyField(ds),
          ],
          const SizedBox(height: 20),
          _SectionLabel(
            label: l10n.downstreamSectionApiHost,
            tooltip: l10n.downstreamApiHostTooltip,
          ),
          const SizedBox(height: 8),
          _buildHostField(ds),
          const SizedBox(height: 20),
          CollapsibleSection(
            label: l10n.downstreamSectionAdvancedRequest,
            open: _advancedOpen,
            onToggle: () => setState(() => _advancedOpen = !_advancedOpen),
            children: [
              _buildFormatUrlsSection(theme, ds),
              const SizedBox(height: 20),
              _buildFormatPathsSection(theme, ds),
              // `extra_headers` applies to both auth types and lives in the auth
              // block either way, so the editor is the same one last in this
              // block — API key and OAuth paths alike.
              const SizedBox(height: 20),
              _buildHeadersSection(ds, theme, authSession.isConnected),
              // Editing the allowance declaration is an advanced concern, so
              // it sits with the other wire-shaping knobs — always present
              // but collapsed with the block.
              const SizedBox(height: 20),
              QuotaEndpointEditor(downstream: ds),
            ],
          ),
          const SizedBox(height: 20),
          _buildModelsSection(theme, ds),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  /// Custom request headers for a downstream, on either auth path.
  ///
  /// `extra_headers` reaches the daemon for both auth types and lives inside the
  /// auth block, so this edits that block in place and PUTs it back. `auth` is
  /// replaced wholesale, which is why [DownstreamService.saveHeaders] re-reads
  /// the row first: the echoed credential is the daemon's `***` mask, and PUT
  /// restores the real one on sight.
  Widget _buildHeadersSection(Downstream ds, ThemeData theme, bool connected) {
    final l10n = context.l10n;
    final canEdit = connected && !_savingHeaders;
    // Track which row the drafts belong to, and re-read them whenever the stored
    // block changes underneath a closed editor (another admin, or our own save
    // returning fresh state). While the editor is open the drafts are the user's
    // work in progress and are left alone.
    final stored = jsonEncode(
      _canonicalAuthHeaders(ds.auth?.toJson()['extra_headers']),
    );
    if (!_headersOpen && stored != _headerSource) {
      _headerSource = stored;
      _loadHeaderDrafts(ds);
    }
    if (!_headersOpen) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionLabel(
            label: l10n.downstreamSectionCustomHeaders,
            tooltip: l10n.downstreamCustomHeadersTooltip,
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: canEdit
                ? () => setState(() => _headersOpen = true)
                : null,
            icon: const Icon(Icons.tune, size: 18),
            label: Text(
              _headerDrafts.isEmpty
                  ? l10n.downstreamAddCustomHeaders
                  : l10n.downstreamEditCustomHeaders(_headerDrafts.length),
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _SectionLabel(
                label: l10n.downstreamSectionCustomHeaders,
                tooltip: l10n.downstreamCustomHeadersTooltipShort,
              ),
            ),
            TextButton(
              onPressed: canEdit
                  ? () => setState(() {
                      _headerDrafts.add(ExtraHeaderDraft());
                      _headersError = null;
                    })
                  : null,
              child: Text(l10n.widgetAddInline),
            ),
            TextButton(
              onPressed: () => setState(() {
                _disposeHeaderDrafts();
                _headersOpen = false;
                _headersError = null;
              }),
              child: Text(l10n.widgetDone),
            ),
          ],
        ),
        const SizedBox(height: 4),
        if (_headerDrafts.isEmpty)
          Text(
            l10n.widgetNone,
            style: theme.textTheme.bodySmall?.copyWith(
              fontStyle: FontStyle.italic,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        for (final draft in _headerDrafts)
          ExtraHeaderRowField(
            key: ObjectKey(draft),
            draft: draft,
            enabled: canEdit,
            onChanged: () => setState(() => _headersError = null),
            onBlur: () {},
            onRemove: () => setState(() {
              _headerDrafts.remove(draft);
              _headersError = null;
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => draft.dispose(),
              );
            }),
            decorationBuilder: (context, {hint}) => InputDecoration(
              isDense: true,
              hintText: hint,
              filled: true,
              fillColor: theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.4,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: theme.colorScheme.outlineVariant),
              ),
            ),
          ),
        if (_headersError != null) ...[
          const SizedBox(height: 8),
          Text(
            _headersError!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ],
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            onPressed: canEdit ? () => _saveHeaders(ds) : null,
            child: Text(
              _savingHeaders ? l10n.widgetSaving : l10n.downstreamSaveHeaders,
            ),
          ),
        ),
      ],
    );
  }

  /// Sorted-key rendering so two equal header blocks compare equal regardless of
  /// the order the daemon emitted them in.
  Object? _canonicalAuthHeaders(Object? value) {
    if (value is Map) {
      final keys = value.keys.map((k) => k.toString()).toList()..sort();
      return {for (final key in keys) key: _canonicalAuthHeaders(value[key])};
    }
    if (value is List) return value.map(_canonicalAuthHeaders).toList();
    return value;
  }

  /// The header block as currently stored on the daemon for [ds], independent of
  /// any unsaved draft in this pane. The OAuth recipe editor re-sends it on every
  /// save because its PUT replaces the whole auth block.
  Map<String, Object?>? _storedHeaders(Downstream ds) {
    final stored = ds.auth?.toJson()['extra_headers'];
    if (stored is! Map) return null;
    return {
      for (final entry in stored.entries) entry.key.toString(): entry.value,
    };
  }

  void _loadHeaderDrafts(Downstream ds) {
    _disposeHeaderDrafts();
    _headerDrafts = ExtraHeaderDraft.decode(ds.auth?.toJson()['extra_headers']);
  }

  Future<void> _saveHeaders(Downstream ds) async {
    final built = buildExtraHeaders(_headerDrafts, l10n: context.l10n);
    if (built.error != null) {
      setState(() => _headersError = built.error);
      return;
    }
    setState(() {
      _savingHeaders = true;
      _headersError = null;
    });
    try {
      await ref
          .read(downstreamsProvider.notifier)
          .saveHeaders(ds.id, built.headers);
      if (!mounted) return;
      setState(() {
        _savingHeaders = false;
        _headersOpen = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _savingHeaders = false;
        _headersError = context.l10n.downstreamHeadersNotSaved('$error');
      });
    }
  }

  /// Per-format request paths, inside ADVANCED REQUEST.
  Widget _buildFormatPathsSection(ThemeData theme, Downstream ds) {
    final l10n = context.l10n;
    final formats = {...ds.apiFormats, ...ds.formatPaths.keys};
    final canEdit = ref.watch(connectionNotifierProvider).isConnected;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionLabel(
          label: l10n.downstreamSectionPerFormatPaths,
          tooltip: l10n.downstreamPerFormatPathsTooltip,
        ),
        const SizedBox(height: 8),
        for (final format in formats)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.4,
                ),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: Row(
                children: [
                  ApiFormatIcons(formats: [format], size: 18, spacing: 0),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 110,
                    child: Text(
                      apiFormatOptions
                              .where((o) => o.id == format)
                              .firstOrNull
                              ?.label ??
                          format,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      key: ValueKey('path-${ds.id}-$format'),
                      controller: _pathControllers.putIfAbsent(
                        '${ds.id}:$format',
                        () => TextEditingController(
                          text: ds.formatPaths[format] ?? '',
                        ),
                      ),
                      enabled: canEdit,
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      validator: (value) => (value ?? '').trim().isEmpty
                          ? null
                          : validateFormatPath(value!.trim()),
                      onChanged: (value) =>
                          _schedulePathSave(ds.id, format, value),
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 12,
                        ),
                        hintText:
                            const {
                              'openai': '/v1/chat/completions',
                              'openai_responses': '/v1/responses',
                              'anthropic': '/v1/messages',
                              'gemini': '/v1beta/models',
                            }[format] ??
                            '',
                        hintStyle: TextStyle(
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.4,
                          ),
                          fontFamily: monoFontFamily,
                          fontFamilyFallback: kMonoFontFamilyFallback,
                        ),
                      ),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontFamily: monoFontFamily,
                        fontFamilyFallback: kMonoFontFamilyFallback,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.copy, size: 16),
                    tooltip: l10n.downstreamCopyRequestPath,
                    onPressed: (ds.formatPaths[format] ?? '').isEmpty
                        ? null
                        : () async {
                            try {
                              final path = ds.formatPaths[format]!;
                              await Clipboard.setData(
                                ClipboardData(text: path),
                              );
                              if (mounted) {
                                _showSnack(l10n.downstreamCopied(path));
                              }
                            } catch (error) {
                              if (mounted) {
                                _showSnack(
                                  l10n.downstreamCopyFailed('$error'),
                                  error: true,
                                );
                              }
                            }
                          },
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  void _schedulePathSave(String id, String format, String value) {
    final key = '$id:$format';
    _dirtyPaths.add(key);
    _pathTimers.remove(key)?.cancel();
    final path = value.trim();
    if (path.isNotEmpty && validateFormatPath(path) != null) return;
    final session = ref.read(connectionNotifierProvider);
    _pathTimers[key] = Timer(const Duration(milliseconds: 400), () {
      _pathTimers.remove(key);
      _pathWrites = _pathWrites.then((_) async {
        if (!mounted || widget.downstreamId != id) return;
        final current = ref.read(connectionNotifierProvider);
        if (!current.isConnected ||
            !identical(current.config, session.config) ||
            current.token != session.token) {
          return;
        }
        final ds = _currentDownstream(
          ref.read(downstreamsProvider).value ?? [],
        );
        if (ds == null || (ds.formatPaths[format] ?? '') == path) return;
        final paths = Map<String, String>.from(ds.formatPaths);
        if (path.isEmpty) {
          paths.remove(format);
        } else {
          paths[format] = path;
        }
        try {
          await ref
              .read(downstreamsProvider.notifier)
              .saveFormatPaths(id, paths);
          if (_pathControllers[key]?.text.trim() == path) {
            _dirtyPaths.remove(key);
          }
        } catch (error) {
          if (mounted) {
            _showSnack(
              context.l10n.downstreamPathSaveFailed('$error'),
              error: true,
            );
          }
        }
      });
    });
  }

  Future<void> _toggleEnabled(Downstream ds, bool enabled) async {
    if (_isTogglingEnabled) return;
    setState(() => _isTogglingEnabled = true);
    try {
      await ref.read(downstreamsProvider.notifier).setEnabled(ds.id, enabled);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          ErrorSnackbar(message: context.l10n.downstreamToggleFailed('$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isTogglingEnabled = false);
    }
  }

  // ---- Header (inline-editable name + delete) ------------------------

  Widget _buildHeader(ThemeData theme, Downstream ds) =>
      _buildHeaderRow(theme, ds);

  Widget _buildHeaderRow(ThemeData theme, Downstream ds) {
    final l10n = context.l10n;
    final connected = ref.watch(connectionNotifierProvider).isConnected;
    return Row(
      children: [
        ModelIcon.forDeclared(icon: ds.icon, fallbackName: ds.name, size: 36),
        const SizedBox(width: 14),
        Expanded(
          child: TextFormField(
            controller: _nameController,
            focusNode: _nameFocus,
            decoration: InputDecoration(
              border: InputBorder.none,
              isDense: true,
              contentPadding: EdgeInsets.zero,
              hintText: l10n.downstreamNameHint,
            ),
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurface,
            ),
            textCapitalization: TextCapitalization.words,
            onFieldSubmitted: (value) => _commitName(ds, value),
            onEditingComplete: () => _commitName(ds, _nameController.text),
          ),
        ),
        Tooltip(
          message: ds.isEnabled
              ? l10n.downstreamDisableProvider
              : l10n.downstreamEnableProvider,
          child: Switch(
            value: ds.isEnabled,
            onChanged:
                !_isTogglingEnabled &&
                    ref.watch(connectionNotifierProvider).isConnected
                ? (enabled) => _toggleEnabled(ds, enabled)
                : null,
          ),
        ),
        IconButton(
          icon: const Icon(Icons.delete_outline, size: 22),
          tooltip: l10n.actionDelete,
          color: theme.colorScheme.error,
          onPressed: connected ? () => _handleDelete(ds) : null,
        ),
      ],
    );
  }

  /// Commits the inline-editable name. Called from Enter and from the field
  /// losing focus, so a rename is never lost by clicking away.
  Future<void> _commitName(Downstream ds, String value) async {
    final trimmed = value.trim();
    if (trimmed.isEmpty || trimmed == ds.name) return;
    if (!_beginCommit('name', trimmed)) return;
    try {
      await ref.read(downstreamsProvider.notifier).patch(ds.id, {
        'name': trimmed,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.downstreamRenamed(trimmed)),
          backgroundColor: context.accent,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        ErrorSnackbar(
          message: context.l10n.downstreamRenameFailed('$e'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      _lastCommit.remove('name');
    }
  }

  // ---- API FORMATS — toggleable FilterChips --------------------------

  Widget _buildFormatChips(Downstream ds) {
    final selected = ds.apiFormats.toSet();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: apiFormatOptions.map((option) {
        final isSelected = selected.contains(option.id);
        return FilterChip(
          showCheckmark: false,
          avatar: ApiFormatIcons(formats: [option.id], size: 18, spacing: 0),
          label: Text(option.label),
          labelStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
            // Use the dark-mode-aware accent surface roles so the
            // selected chip stays a darker, tonally-consistent tint of
            // the user's seed color in dark mode rather than a bright
            // neon pill.
            color: isSelected
                ? context.onAccentSurface
                : Theme.of(context).colorScheme.onSurface,
            fontWeight: FontWeight.w600,
          ),
          selected: isSelected,
          selectedColor: context.accentSurface,
          backgroundColor: Theme.of(context).colorScheme.surface,
          side: BorderSide(
            color: isSelected
                ? context.accentSurface
                : Theme.of(context).colorScheme.outline,
          ),
          onSelected: (value) {
            final next = Set<String>.from(selected);
            if (value) {
              next.add(option.id);
            } else {
              next.remove(option.id);
            }
            _commitFormats(ds, next.toList());
          },
        );
      }).toList(),
    );
  }

  Future<void> _commitFormats(Downstream ds, List<String> next) async {
    // Sort so identical sets produce identical server payloads (helps
    // the optimistic local cache stay stable across re-renders).
    next.sort();
    final current = List<String>.from(ds.apiFormats)..sort();
    if (_listEq(current, next)) return;
    try {
      await ref.read(downstreamsProvider.notifier).patch(ds.id, {
        'api_formats': next,
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        ErrorSnackbar(
          message: context.l10n.downstreamFormatChangeFailed('$e'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  // ---- API KEY — revealable + editable TextField ---------------------

  Widget _buildApiKeyField(Downstream ds) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final savedKey = ds.apiKey ?? '';
    final connection = ref.watch(connectionNotifierProvider);
    final canEdit = connection.isConnected;
    // The server masks real keys with the sentinel "***". From the
    // user's perspective, "***" means "there's a key, you just can't
    // see it" — so the placeholder should still advertise that.
    final hasSavedKey = savedKey.isNotEmpty;

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: TextFormField(
              key: const ValueKey('downstream-api-key-field'),
              controller: _apiKeyController,
              focusNode: _apiKeyFocus,
              readOnly: !canEdit,
              obscureText: !_isApiKeyRevealed,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                helperText: canEdit ? null : l10n.downstreamConnectToEditKey,
                hintText: hasSavedKey
                    ? l10n.downstreamApiKeySavedHint
                    : l10n.downstreamApiKeyMissingHint,
                hintStyle: TextStyle(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                  fontFamily: monoFontFamily,
                  fontFamilyFallback: kMonoFontFamilyFallback,
                ),
              ),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontFamily: monoFontFamily,
                fontFamilyFallback: kMonoFontFamilyFallback,
              ),
              onChanged: (_) {
                // Any keystroke means the user is editing — clear the
                // post-reveal guard so blur will commit the change.
                _apiKeyJustRevealed = false;
              },
              onFieldSubmitted: (_) => _commitApiKey(ds),
              onEditingComplete: () => _commitApiKey(ds),
            ),
          ),
          IconButton(
            icon: _isFetchingModels
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    _isApiKeyRevealed
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 18,
                  ),
            tooltip: _isApiKeyRevealed
                ? l10n.downstreamHideKey
                : l10n.downstreamRevealKey,
            onPressed: _isFetchingModels ? null : () => _toggleReveal(ds),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline, size: 18),
            tooltip: l10n.downstreamClearSavedKey,
            onPressed: canEdit && hasSavedKey ? () => _clearApiKey(ds) : null,
          ),
        ],
      ),
    );
  }

  Future<void> _clearApiKey(Downstream ds) async {
    final l10n = context.l10n;
    final originalConnection = ref.read(connectionNotifierProvider);
    final confirmed = await showConfirmDialog(
      context: context,
      title: l10n.downstreamClearKeyTitle,
      message: l10n.downstreamClearKeyMessage(ds.name),
      confirmText: l10n.downstreamClearKeyConfirm,
    );
    if (!confirmed || !mounted) return;
    final currentConnection = ref.read(connectionNotifierProvider);
    final current = _currentDownstream(
      ref.read(downstreamsProvider).valueOrNull ?? [],
    );
    if (widget.downstreamId != ds.id ||
        current == null ||
        current.auth?.isOAuth == true ||
        (current.apiKey ?? '').isEmpty ||
        !currentConnection.isConnected ||
        !identical(originalConnection.config, currentConnection.config) ||
        originalConnection.token != currentConnection.token) {
      _showSnack(l10n.downstreamClearCancelled, error: true);
      return;
    }
    try {
      await ref
          .read(downstreamsProvider.notifier)
          .saveApiKey(ds.id, '', preserveFrom: ds.auth);
      if (!mounted) return;
      setState(() {
        _isApiKeyRevealed = false;
        _revealedApiKey = null;
        _apiKeyJustRevealed = false;
        _apiKeyController.clear();
      });
      _showSnack(l10n.downstreamApiKeyCleared);
    } catch (e) {
      if (mounted) {
        _showSnack(l10n.downstreamClearFailed('$e'), error: true);
      }
    }
  }

  Future<void> _toggleReveal(Downstream ds) async {
    if (_isApiKeyRevealed) {
      // Hide: clear the input and revert to the masked placeholder.
      setState(() {
        _isApiKeyRevealed = false;
        _revealedApiKey = null;
        _apiKeyJustRevealed = false;
        _apiKeyController.clear();
      });
      return;
    }
    final savedKey = ds.apiKey ?? '';
    if (savedKey.isEmpty) {
      // Truly no key — focus the input so the user can type one.
      _showSnack(context.l10n.downstreamNoKeyYet);
      return;
    }
    // The server masks real keys with the sentinel "***". Either form
    // (raw key or masked sentinel) means a key exists; ask the server
    // for the unmasked version.
    setState(() => _isFetchingModels = true);
    try {
      final real = await ref
          .read(downstreamsProvider.notifier)
          .revealApiKey(ds.id);
      if (!mounted) return;
      if (real == null || real.isEmpty) {
        _showSnack(context.l10n.downstreamServerReturnedNoKey);
        return;
      }
      setState(() {
        _isApiKeyRevealed = true;
        _revealedApiKey = real;
        _apiKeyJustRevealed = true; // skip the next blur auto-save
        _apiKeyController.text = real;
      });
    } catch (e) {
      if (!mounted) return;
      _showSnack(context.l10n.downstreamRevealFailed('$e'), error: true);
    } finally {
      if (mounted) setState(() => _isFetchingModels = false);
    }
  }

  Future<void> _commitApiKey(Downstream ds) async {
    if (_apiKeyJustRevealed) {
      // The user just hit "reveal"; don't echo the same value back to
      // the server. The next real edit will commit normally.
      setState(() => _apiKeyJustRevealed = false);
      return;
    }
    final typed = _apiKeyController.text;
    // Empty input after a non-revealed state = "keep what's there".
    if (typed.isEmpty) return;
    // No change vs. what we revealed last? Nothing to commit.
    if (_isApiKeyRevealed && typed == _revealedApiKey) return;
    if (!_beginCommit('api-key', typed)) return;
    try {
      await ref
          .read(downstreamsProvider.notifier)
          .saveApiKey(ds.id, typed, preserveFrom: ds.auth);
      if (!mounted) return;
      // Reset to masked state and clear the controller so the server's
      // masked placeholder takes over again.
      setState(() {
        _isApiKeyRevealed = false;
        _revealedApiKey = null;
        _apiKeyJustRevealed = false;
        _apiKeyController.clear();
      });
      _showSnack(context.l10n.downstreamApiKeySaved);
      // A new key points at an account the previous reading knows nothing
      // about, and the save just dropped that reading daemon-side. Read this
      // provider back now so the allowance matches the key instead of
      // sitting blank until the next background poll. The per-provider read
      // is deliberate: a provider that failed recently sits in the daemon's
      // retry hold, which a read-all would skip. Silent on failure: the
      // provider may legitimately report nothing, rendered as silence.
      await ref.read(quotasProvider.notifier).refreshOne(ds.id);
    } catch (e) {
      if (!mounted) return;
      _showSnack(context.l10n.downstreamSaveFailed('$e'), error: true);
    } finally {
      _lastCommit.remove('api-key');
    }
  }

  // ---- API HOST — inline-editable TextField --------------------------

  Widget _buildHostField(Downstream ds) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Row(
        children: [
          const Icon(Icons.link, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: TextFormField(
              key: const ValueKey('downstream-host-field'),
              controller: _baseUrlController,
              focusNode: _hostFocus,
              keyboardType: TextInputType.url,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                hintText: l10n.downstreamHostHint,
              ),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontFamily: monoFontFamily,
                fontFamilyFallback: kMonoFontFamilyFallback,
              ),
              onFieldSubmitted: (value) => _commitHost(ds, value),
              onEditingComplete: () => _commitHost(ds, _baseUrlController.text),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.copy, size: 16),
            tooltip: l10n.downstreamCopyUrl,
            onPressed: () async {
              final url = _baseUrlController.text.trim();
              if (url.isEmpty) return;
              try {
                await Clipboard.setData(ClipboardData(text: url));
                _showSnack(l10n.downstreamCopied(url));
              } catch (e) {
                _showSnack(l10n.downstreamCopyFailed('$e'), error: true);
              }
            },
          ),
        ],
      ),
    );
  }

  Future<void> _commitHost(Downstream ds, String value) async {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      // Don't blank the URL silently — restore the cached value.
      setState(() => _baseUrlController.text = ds.baseUrl);
      _showSnack(context.l10n.downstreamBaseUrlEmpty, error: true);
      return;
    }
    if (trimmed == ds.baseUrl) return;
    if (Uri.tryParse(trimmed)?.hasScheme != true) {
      _showSnack(context.l10n.downstreamInvalidUrl, error: true);
      return;
    }
    if (!_beginCommit('host', trimmed)) return;
    try {
      await ref.read(downstreamsProvider.notifier).patch(ds.id, {
        'base_url': trimmed,
      });
      if (!mounted) return;
      _showSnack(context.l10n.downstreamBaseUrlUpdated);
    } catch (e) {
      if (!mounted) return;
      _showSnack(context.l10n.downstreamSaveFailed('$e'), error: true);
    } finally {
      _lastCommit.remove('host');
    }
  }

  // ---- PER-FORMAT URLS — one inline row per selected format ---------

  /// Per-format base URL overrides, inside ADVANCED REQUEST.
  /// Mirrors the `detail-format-urls` block in Tresor's web UI: one
  /// inline URL TextField per selected API format, autosaving on blur
  /// with the FULL map replacement semantics the server requires
  /// (sending an empty string removes that format's override so the
  /// engine falls back to the base URL). Pre-feature daemons never
  /// return `format_urls`; the model coerces that to an empty map and
  /// the section still renders — the empty-state message asks the user
  /// to pick a format first when no formats are selected.
  Widget _buildFormatUrlsSection(ThemeData theme, Downstream ds) {
    final l10n = context.l10n;
    if (ds.apiFormats.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionLabel(
            label: l10n.downstreamSectionPerFormatUrls,
            tooltip: l10n.downstreamPerFormatUrlsTooltip,
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              border: Border.all(color: theme.colorScheme.outlineVariant),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              l10n.downstreamPickFormatsFirst,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ),
        ],
      );
    }
    // Render rows in the canonical order from `apiFormatOptions` so
    // the layout is stable across builds (saved edits don't reshuffle
    // the order on every refresh).
    final rendered = ds.apiFormats
        .map(
          (id) =>
              apiFormatOptions.where((o) => o.id == id).firstOrNull ??
              ApiFormatOption(id, id),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionLabel(
          label: l10n.downstreamSectionPerFormatUrls,
          tooltip: l10n.downstreamPerFormatUrlsTooltip,
        ),
        const SizedBox(height: 8),
        for (final option in rendered) ...[
          _buildFormatUrlRow(ds, option, theme),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  /// A single per-format URL row. Format icon on the left, label, then
  /// the editable TextField with a copy shortcut. The full row matches
  /// the styled-Container pattern used by [\_buildHostField]. The hint
  /// text uses the current API HOST as the fallback reference — it
  /// updates whenever the user changes API HOST (mirroring the web
  /// UI's `setAttribute('placeholder', newUrl)` behavior).
  Widget _buildFormatUrlRow(
    Downstream ds,
    ApiFormatOption option,
    ThemeData theme,
  ) {
    final l10n = context.l10n;
    final controller = _formatUrlControllers.putIfAbsent(
      option.id,
      () => TextEditingController(text: ds.formatUrls[option.id] ?? ''),
    );
    // Same lazy lifecycle as [controller]: created the first time the format
    // renders, disposed only with the pane. The listener re-reads the latest
    // row, so only `option.id` and `controller` (both stable) are captured.
    final focusNode = _formatUrlFocusNodes.putIfAbsent(
      option.id,
      () => _focusThatCommits(
        (latest) =>
            _commitFormatUrl(latest, option.id, controller, controller.text),
      ),
    );
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Row(
        children: [
          ApiFormatIcons(formats: [option.id], size: 18, spacing: 0),
          const SizedBox(width: 8),
          SizedBox(
            width: 110,
            child: Text(
              option.label,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextFormField(
              key: ValueKey('downstream-format-url-${option.id}'),
              controller: controller,
              focusNode: focusNode,
              keyboardType: TextInputType.url,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                hintText: ds.baseUrl.isEmpty
                    ? l10n.downstreamHostHint
                    : ds.baseUrl,
                hintStyle: TextStyle(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
                  fontFamily: monoFontFamily,
                  fontFamilyFallback: kMonoFontFamilyFallback,
                ),
              ),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontFamily: monoFontFamily,
                fontFamilyFallback: kMonoFontFamilyFallback,
              ),
              onFieldSubmitted: (v) =>
                  _commitFormatUrl(ds, option.id, controller, v),
              onEditingComplete: () =>
                  _commitFormatUrl(ds, option.id, controller, controller.text),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.copy, size: 16),
            tooltip: l10n.downstreamCopyUrl,
            onPressed: () async {
              final url = controller.text.trim();
              if (url.isEmpty) return;
              try {
                await Clipboard.setData(ClipboardData(text: url));
                _showSnack(l10n.downstreamCopied(url));
              } catch (e) {
                _showSnack(l10n.downstreamCopyFailed('$e'), error: true);
              }
            },
          ),
        ],
      ),
    );
  }

  /// Persist a single per-format URL override. Builds the next full map
  /// (the server replaces the entire map on PUT) by removing the key
  /// when the user cleared the field, and updating it when they typed
  /// a new URL. Validation matches the API HOST field: must be parseable
  /// as a URL with http/https scheme, or empty (which means "clear").
  Future<void> _commitFormatUrl(
    Downstream ds,
    String formatId,
    TextEditingController controller,
    String raw,
  ) async {
    final trimmed = raw.trim();
    if (trimmed.isNotEmpty && Uri.tryParse(trimmed)?.hasScheme != true) {
      _showSnack(context.l10n.downstreamInvalidUrl, error: true);
      return;
    }
    final next = Map<String, String>.from(ds.formatUrls);
    if (trimmed.isEmpty) {
      next.remove(formatId);
    } else {
      next[formatId] = trimmed;
    }
    if (_formatUrlsEq(next, ds.formatUrls)) return;
    if (!_beginCommit('url:$formatId', trimmed)) return;
    try {
      await ref.read(downstreamsProvider.notifier).patch(ds.id, {
        'format_urls': next,
      });
      if (!mounted) return;
      _showSnack(
        trimmed.isEmpty
            ? context.l10n.downstreamOverrideCleared
            : context.l10n.downstreamOverrideSaved,
      );
    } catch (e) {
      if (!mounted) return;
      _showSnack(context.l10n.downstreamSaveFailed('$e'), error: true);
    } finally {
      _lastCommit.remove('url:$formatId');
    }
  }

  /// Order-independent map equality for format override maps. The map
  /// identity we compare against (`ds.formatUrls`) comes from the server
  /// while the input map (`next`) is rebuilt from the UI on every edit;
  /// the key order can differ even when the contents are identical, so
  /// we compare by membership.
  bool _formatUrlsEq(Map<String, String> a, Map<String, String> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }

  // ---- MODELS — visible × per chip + add-model input + fetch button --

  Widget _buildModelsSection(ThemeData theme, Downstream ds) {
    final l10n = context.l10n;
    final models = ds.outputModelIds;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              l10n.downstreamModelsCount(models.length),
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: 1.0,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(width: 8),
            HelpIcon(message: l10n.downstreamModelsHelp),
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 4,
                children: [
                  OutlinedButton.icon(
                    icon: _isFetchingModels
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.cloud_download_outlined, size: 14),
                    label: Text(
                      _isFetchingModels
                          ? l10n.downstreamFetching
                          : l10n.downstreamFetchModels,
                      style: const TextStyle(fontSize: 12),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: context.accent,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      side: BorderSide(
                        color: context.accent.withValues(alpha: 0.5),
                      ),
                      minimumSize: const Size(0, 32),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      visualDensity: VisualDensity.standard,
                      tapTargetSize: MaterialTapTargetSize.padded,
                    ),
                    onPressed:
                        _isFetchingModels ||
                            !ref.watch(connectionNotifierProvider).isConnected
                        ? null
                        : () => _fetchModels(ds),
                  ),
                  OutlinedButton.icon(
                    icon: Icon(
                      _showAddModelRow ? Icons.close : Icons.add,
                      size: 14,
                    ),
                    label: Text(
                      _showAddModelRow
                          ? l10n.actionCancel
                          : l10n.downstreamAddModel,
                      style: const TextStyle(fontSize: 12),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: context.accent,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      side: BorderSide(
                        color: context.accent.withValues(alpha: 0.5),
                      ),
                      minimumSize: const Size(0, 32),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      visualDensity: VisualDensity.standard,
                      tapTargetSize: MaterialTapTargetSize.padded,
                    ),
                    onPressed: () {
                      setState(() {
                        _showAddModelRow = !_showAddModelRow;
                        if (!_showAddModelRow) {
                          _addModelController.clear();
                        }
                      });
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (models.isEmpty)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              border: Border.all(color: theme.colorScheme.outlineVariant),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              l10n.downstreamNoModelsConfigured,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          )
        else
          _ModelGrid(
            models: models,
            onRemove: (modelId) => _removeModel(ds, modelId),
          ),
        if (_showAddModelRow) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _addModelController,
                  autofocus: true,
                  decoration: InputDecoration(
                    border: const OutlineInputBorder(),
                    isDense: true,
                    hintText: l10n.downstreamAddModelHint,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontFamily: monoFontFamily,
                    fontFamilyFallback: kMonoFontFamilyFallback,
                  ),
                  onSubmitted: (_) => _addModel(ds),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: _isAddingModel ? null : () => _addModel(ds),
                icon: _isAddingModel
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.add, size: 16),
                label: Text(l10n.widgetAdd),
                style: FilledButton.styleFrom(backgroundColor: context.accent),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Future<void> _addModel(Downstream ds) async {
    final id = _addModelController.text.trim();
    if (id.isEmpty) return;
    setState(() => _isAddingModel = true);
    var added = false;
    try {
      await ref.read(downstreamsProvider.notifier).addModelId(ds.id, id);
      added = true;
      if (!mounted) return;
      _addModelController.clear();
      // Collapse the input row after a successful add so the user is
      // returned to the compact view; they can re-open it if they want
      // to add more.
      setState(() => _showAddModelRow = false);
      _showSnack(context.l10n.downstreamModelAdded(id));
    } catch (e) {
      if (!mounted) return;
      _showSnack(context.l10n.downstreamAddFailed('$e'), error: true);
    } finally {
      if (mounted) setState(() => _isAddingModel = false);
    }
    // After the add is committed: offer to disambiguate the model if another
    // provider already lists it. Mirrors the Go reference's placement.
    if (!added || !mounted) return;
    await maybeOfferModelAliasGroup(
      context: context,
      ref: ref,
      downstreamId: ds.id,
      modelId: id,
    );
  }

  Future<void> _removeModel(Downstream ds, String modelId) async {
    final l10n = context.l10n;
    final confirmed = await showConfirmDialog(
      context: context,
      title: l10n.downstreamRemoveModelTitle,
      message: l10n.downstreamRemoveModelMessage(modelId),
      confirmText: l10n.downstreamRemoveModelConfirm,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    feedBack();
    try {
      await ref
          .read(downstreamsProvider.notifier)
          .removeModelId(ds.id, modelId);
      if (!mounted) return;
      _showSnack(l10n.downstreamModelRemoved(modelId));
    } catch (e) {
      if (!mounted) return;
      _showSnack(l10n.downstreamRemoveFailed('$e'), error: true);
    }
  }

  Future<void> _fetchModels(Downstream ds) async {
    if (!ref.read(connectionNotifierProvider).isConnected) return;
    final generation = ++_discoveryGeneration;
    setState(() => _isFetchingModels = true);
    try {
      final ids = await ref
          .read(downstreamsProvider.notifier)
          .fetchModels(ds.id);
      if (!mounted || generation != _discoveryGeneration) return;
      setState(() => _isFetchingModels = false);
      // Mirror the Tresor Go reference: the server returns the
      // discovered IDs without auto-persisting them, so we open a
      // modal picker that lets the user choose which to commit. Each
      // `+ Add` row fires a separate POST /models so the chip list in
      // the detail pane updates incrementally.
      final catalog = ref.read(downstreamsProvider);
      if (catalog.hasError || catalog.isLoading) return;
      final rows = catalog.valueOrNull;
      if (rows == null) return;
      final matches = rows.where((d) => d.id == ds.id);
      if (matches.isEmpty) return;
      final current = matches.first;
      await showDialog<void>(
        context: context,
        barrierDismissible: true,
        builder: (ctx) => FetchModelsDialog(downstream: current, modelIds: ids),
      );
    } catch (e) {
      if (!mounted || generation != _discoveryGeneration) return;
      setState(() => _isFetchingModels = false);
      // An error from a removed or currently unverified resource is no
      // longer actionable here, just like a successful obsolete catalog.
      final catalog = ref.read(downstreamsProvider);
      if (catalog.hasError || catalog.isLoading) return;
      if (!(catalog.valueOrNull ?? const <Downstream>[]).any(
        (d) => d.id == ds.id,
      )) {
        return;
      }
      // 1.8s — matches the Tresor Go reference's toast lifetime.
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.downstreamFetchFailed('$e')),
          backgroundColor: Theme.of(context).colorScheme.error,
          duration: const Duration(milliseconds: 1800),
        ),
      );
    }
  }

  Future<void> _handleDelete(Downstream ds) async {
    final l10n = context.l10n;
    final confirmed = await showConfirmDialog(
      context: context,
      title: l10n.downstreamDeleteTitle,
      message: l10n.downstreamDeleteMessage(ds.name),
      confirmText: l10n.actionDelete,
      cancelText: l10n.actionCancel,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    feedBack();

    try {
      await ref.read(downstreamsProvider.notifier).delete(ds.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.downstreamDeleted(ds.name))),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        ErrorSnackbar(
          message: l10n.downstreamDeleteFailed('$e'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  // ---- Helpers --------------------------------------------------------

  void _showSnack(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      error
          ? ErrorSnackbar(
              message: message,
              backgroundColor: Theme.of(context).colorScheme.error,
            )
          : SnackBar(content: Text(message), backgroundColor: context.accent),
    );
  }

  bool _listEq(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// Responsive grid for model chips — cards have uniform width, columns
/// adapt to available space. Uses a LayoutBuilder to determine how many
/// cards fit per row, then lays them out in a Wrap with fixed widths.
class _ModelGrid extends StatelessWidget {
  final List<String> models;
  final void Function(String modelId) onRemove;

  const _ModelGrid({required this.models, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return _ModelGridContent(
          models: models,
          onRemove: onRemove,
          availableWidth: constraints.maxWidth,
        );
      },
    );
  }
}

/// Internal widget that arranges model chips into a fixed-width grid
/// based on the available width from LayoutBuilder.
class _ModelGridContent extends StatelessWidget {
  static const _minCardWidth = 240.0;
  static const _spacing = 12.0;

  final List<String> models;
  final void Function(String modelId) onRemove;
  final double availableWidth;

  const _ModelGridContent({
    required this.models,
    required this.onRemove,
    required this.availableWidth,
  });

  @override
  Widget build(BuildContext context) {
    final columns = (availableWidth / (_minCardWidth + _spacing)).floor().clamp(
      1,
      4,
    );
    final cardWidth = (availableWidth - _spacing * (columns - 1)) / columns;

    final rows = <List<String>>[];
    var currentRow = <String>[];
    for (final m in models) {
      currentRow.add(m);
      if (currentRow.length == columns) {
        rows.add(List.unmodifiable(currentRow));
        currentRow = <String>[];
      }
    }
    if (currentRow.isNotEmpty) {
      rows.add(List.unmodifiable(currentRow));
    }

    final children = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      if (i > 0) {
        children.add(SizedBox(height: _spacing));
      }
      final row = rows[i];
      final rowChildren = <Widget>[];
      for (var j = 0; j < row.length; j++) {
        if (j > 0) {
          rowChildren.add(SizedBox(width: _spacing));
        }
        rowChildren.add(
          SizedBox(
            width: cardWidth,
            child: _ModelChip(
              modelId: row[j],
              onRemove: () => onRemove(row[j]),
            ),
          ),
        );
      }
      if (row.length < columns) {
        rowChildren.add(const Spacer());
      }
      children.add(Row(children: rowChildren));
    }

    return Column(mainAxisSize: MainAxisSize.min, children: children);
  }
}

/// Model chip with a visible × remove button (primary affordance) and
/// a Slidable action (power-user path). The × is small but tappable;
/// the Slidable swipe stays available for users who prefer it.
class _ModelChip extends ConsumerWidget {
  final String modelId;
  final VoidCallback onRemove;

  const _ModelChip({required this.modelId, required this.onRemove});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.max,
        children: [
          ModelIcon(modelId: modelId, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              modelId,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontFamily: monoFontFamily,
                fontFamilyFallback: kMonoFontFamilyFallback,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 2),
          IconButton(
            onPressed: () {
              feedBack();
              onRemove();
            },
            icon: Icon(
              Icons.close,
              size: 16,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
            ),
            tooltip: context.l10n.downstreamRemoveModelTitle,
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
          ),
        ],
      ),
    );
    return Slidable(
      endActionPane: ActionPane(
        motion: const BehindMotion(),
        extentRatio: 0.25,
        children: [
          SlidableAction(
            onPressed: (_) {
              feedBack();
              onRemove();
            },
            backgroundColor: theme.colorScheme.error,
            foregroundColor: Colors.white,
            icon: Icons.delete_outline,
            label: context.l10n.downstreamRemoveModelConfirm,
          ),
        ],
      ),
      child: chip,
    );
  }
}

/// Section label with optional tooltip — matches the all-caps labels
/// (e.g. "API FORMATS") rendered in the screenshot.
class _SectionLabel extends StatelessWidget {
  final String label;
  final String? tooltip;
  const _SectionLabel({required this.label, this.tooltip});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: 1.0,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
          ),
        ),
        if (tooltip != null) ...[
          const SizedBox(width: 4),
          HelpIcon(message: tooltip!),
        ],
      ],
    );
  }
}

/// Helper for [DownstreamDetail] — looks up the id of the downstream
/// that owns [modelId] by scanning the cached list. Returns null when
/// the model isn't currently known.
final downstreamIdOfModelProvider = Provider.family<String?, String>((
  ref,
  modelId,
) {
  final list = ref.watch(downstreamsProvider).valueOrNull ?? const [];
  for (final d in list) {
    if (d.outputModelIds.contains(modelId)) return d.id;
  }
  return null;
});
