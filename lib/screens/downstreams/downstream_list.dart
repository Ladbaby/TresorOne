import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/theme.dart';
import '../../l10n/l10n.dart';
import '../../models/downstream.dart';
import '../../providers/downstream_provider.dart';
import '../../providers/quota_provider.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_snackbar.dart';
import '../../widgets/help_icon.dart';
import '../../widgets/model_icon.dart';
import 'downstream_detail.dart';
import 'provider_catalog_screen.dart';

/// Cherry-Studio style downstream screen — two-pane (master/detail) on
/// desktop and tablet widths, single-pane (list with tap-to-open detail)
/// on phone widths. Both panes share the same data provider so they
/// stay in sync.
class DownstreamScreen extends ConsumerStatefulWidget {
  const DownstreamScreen({super.key});

  @override
  ConsumerState<DownstreamScreen> createState() => _DownstreamScreenState();
}

class _DownstreamScreenState extends ConsumerState<DownstreamScreen> {
  String _searchQuery = '';
  String? _selectedId;

  /// The downstream currently shown in the right pane (desktop/tablet).
  /// Falls back to the first row when the saved selection no longer
  /// exists (e.g. the user just deleted it).
  Downstream? _resolveSelected(List<Downstream> list) {
    if (list.isEmpty) return null;
    if (_selectedId != null) {
      for (final d in list) {
        if (d.id == _selectedId) return d;
      }
    }
    return list.first;
  }

  void _select(Downstream d) {
    setState(() => _selectedId = d.id);
  }

  /// Opens the catalog and, when a provider was installed, lands on it: the
  /// user asked to add a provider, so the detail pane is what they want next.
  Future<void> _openCatalog() async {
    final installedId = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(builder: (_) => const ProviderCatalogScreen()),
    );
    if (!mounted || installedId == null) return;
    setState(() => _selectedId = installedId);
    if (MediaQuery.sizeOf(context).width < 720) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _DetailOnlyRoute(downstreamId: installedId),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final downstreamsAsync = ref.watch(downstreamsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Text(l10n.navProviders),
            const SizedBox(width: 8),
            HelpIcon(message: l10n.downstreamListHelp),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: l10n.widgetRefresh,
            onPressed: () {
              ref.read(downstreamsProvider.notifier).refresh();
              // Readings ride along with the list so a chip appears with the
              // row it belongs to rather than a moment later.
              ref.read(quotasProvider.notifier).load();
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: downstreamsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyState(
          title: l10n.downstreamErrorLoading,
          message: error.toString(),
          icon: Icons.error_outline,
        ),
        data: (list) => LayoutBuilder(
          builder: (context, constraints) {
            final selected = _resolveSelected(list);
            final filtered = _filterList(list);
            // On wide screens keep both panes side-by-side. On phone
            // widths use a one-pane pattern: list always, detail only
            // when something is selected.
            if (constraints.maxWidth >= 720) {
              return _MasterDetail(
                theme: theme,
                downstreams: filtered,
                allCount: list.length,
                selected: selected,
                onSelect: _select,
                onAdd: _openNew,
                onFetch: _openCatalog,
                showMaster: true,
                searchQuery: _searchQuery,
                onSearchChanged: (v) => setState(() => _searchQuery = v),
              );
            }
            if (selected == null) {
              return _ListOnly(
                theme: theme,
                downstreams: filtered,
                allCount: list.length,
                onSelect: (d) {
                  _select(d);
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => _DetailOnlyRoute(downstreamId: d.id),
                    ),
                  );
                },
                onAdd: _openNew,
                onFetch: _openCatalog,
                searchQuery: _searchQuery,
                onSearchChanged: (v) => setState(() => _searchQuery = v),
              );
            }
            return _ListOnly(
              theme: theme,
              downstreams: filtered,
              allCount: list.length,
              onSelect: (d) {
                _select(d);
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => _DetailOnlyRoute(downstreamId: d.id),
                  ),
                );
              },
              onAdd: _openNew,
              onFetch: _openCatalog,
              searchQuery: _searchQuery,
              onSearchChanged: (v) => setState(() => _searchQuery = v),
            );
          },
        ),
      ),
    );
  }

  List<Downstream> _filterList(List<Downstream> list) {
    if (_searchQuery.trim().isEmpty) return list;
    final q = _searchQuery.trim().toLowerCase();
    return list
        .where(
          (d) =>
              d.name.toLowerCase().contains(q) ||
              d.baseUrl.toLowerCase().contains(q),
        )
        .toList();
  }

  void _openNew() async {
    // Mirror the Tresor Go reference: create a placeholder row on the
    // server first, then select it so the detail pane opens in-place.
    // The backend's `name and base_url are required` rule means we
    // have to send something valid; the user can edit both inline.
    final placeholder = Downstream(
      id: const Uuid().v4(),
      name: context.l10n.downstreamNewProviderName,
      baseUrl: 'https://',
      apiFormats: const [],
      outputModelIds: const [],
      createdAt: DateTime.now(),
    );
    try {
      await ref.read(downstreamsProvider.notifier).create(placeholder);
      if (!mounted) return;
      // Auto-select the brand-new row. The list refresh inside `create`
      // populates the cache before this resolves, so the lookup below
      // will find it.
      final list = ref.read(downstreamsProvider).valueOrNull ?? const [];
      for (final d in list) {
        if (d.id == placeholder.id) {
          _select(d);
          break;
        }
      }
      // Fallback: if the server replaced our client id with its own
      // (rare), fall back to the freshly-created first row.
      if (_selectedId != placeholder.id && list.isNotEmpty) {
        _select(list.first);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        ErrorSnackbar(
          message: context.l10n.downstreamAddFailed('$e'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  /// Used by test-friendly legacy deletes. Keeps the selectedId sane.
  void onDownstreamRemoved(String id) {
    if (_selectedId == id) {
      setState(() => _selectedId = null);
    }
  }
}

/// Two-pane layout: scrollable search-backed provider list on the left,
/// selected provider detail on the right. Both panes are always visible
/// at >= 720 logical px.
class _MasterDetail extends StatelessWidget {
  final ThemeData theme;
  final List<Downstream> downstreams;
  final int allCount;
  final Downstream? selected;
  final ValueChanged<Downstream> onSelect;
  final VoidCallback onAdd;
  final VoidCallback onFetch;
  final bool showMaster;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;

  const _MasterDetail({
    required this.theme,
    required this.downstreams,
    required this.allCount,
    required this.selected,
    required this.onSelect,
    required this.onAdd,
    required this.onFetch,
    required this.showMaster,
    required this.searchQuery,
    required this.onSearchChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 280,
          child: _ProviderListPane(
            theme: theme,
            downstreams: downstreams,
            allCount: allCount,
            selectedId: selected?.id,
            onSelect: onSelect,
            onAdd: onAdd,
            onFetch: onFetch,
            searchQuery: searchQuery,
            onSearchChanged: onSearchChanged,
          ),
        ),
        Container(
          width: 1,
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.3),
        ),
        Expanded(
          child: selected == null
              ? const _EmptyDetail()
              : DownstreamDetail(downstreamId: selected!.id),
        ),
      ],
    );
  }
}

/// Phone-width single pane. Tapping a provider opens a route that hosts
/// [_DetailOnlyRoute]. The list pane re-uses [_ProviderListPane] but
/// without showing the (non-existent) detail column.
class _ListOnly extends StatelessWidget {
  final ThemeData theme;
  final List<Downstream> downstreams;
  final int allCount;
  final ValueChanged<Downstream> onSelect;
  final VoidCallback onAdd;
  final VoidCallback onFetch;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;

  const _ListOnly({
    required this.theme,
    required this.downstreams,
    required this.allCount,
    required this.onSelect,
    required this.onAdd,
    required this.onFetch,
    required this.searchQuery,
    required this.onSearchChanged,
  });

  @override
  Widget build(BuildContext context) {
    return _ProviderListPane(
      theme: theme,
      downstreams: downstreams,
      allCount: allCount,
      selectedId: null,
      onSelect: onSelect,
      onAdd: onAdd,
      onFetch: onFetch,
      searchQuery: searchQuery,
      onSearchChanged: onSearchChanged,
    );
  }
}

/// Scrollable search + scrollable provider list + sticky "Add Provider"
/// button at the bottom of the pane. The left side of the master-detail
/// layout and the only pane on phone widths.
class _ProviderListPane extends StatelessWidget {
  final ThemeData theme;
  final List<Downstream> downstreams;
  final int allCount;
  final String? selectedId;
  final ValueChanged<Downstream> onSelect;
  final VoidCallback onAdd;
  final VoidCallback onFetch;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;

  const _ProviderListPane({
    required this.theme,
    required this.downstreams,
    required this.allCount,
    required this.selectedId,
    required this.onSelect,
    required this.onAdd,
    required this.onFetch,
    required this.searchQuery,
    required this.onSearchChanged,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: TextField(
            decoration: InputDecoration(
              hintText: l10n.downstreamSearchHint,
              prefixIcon: const Icon(Icons.search, size: 18),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                vertical: 8,
                horizontal: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: theme.colorScheme.outlineVariant),
              ),
            ),
            onChanged: onSearchChanged,
            controller: TextEditingController(text: searchQuery)
              ..selection = TextSelection.collapsed(offset: searchQuery.length),
          ),
        ),
        if (downstreams.isEmpty)
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  allCount == 0
                      ? l10n.downstreamEmptyNone
                      : l10n.downstreamEmptyNoMatch(searchQuery),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
              ),
            ),
          )
        else
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              itemCount: downstreams.length,
              itemBuilder: (context, i) {
                final d = downstreams[i];
                return _ProviderRow(
                  downstream: d,
                  selected: d.id == selectedId,
                  onTap: () => onSelect(d),
                );
              },
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: SizedBox(
            width: double.infinity,
            // Above the manual add, because fetching a ready-made provider is
            // the shorter path than filling the form by hand.
            child: OutlinedButton.icon(
              icon: const Icon(Icons.cloud_download_outlined, size: 16),
              label: Text(l10n.downstreamFetchProviders),
              onPressed: onFetch,
              style: OutlinedButton.styleFrom(
                foregroundColor: context.accent,
                side: BorderSide(color: context.accent.withValues(alpha: 0.5)),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.add, size: 16),
              label: Text(l10n.downstreamAddProvider),
              onPressed: onAdd,
              style: OutlinedButton.styleFrom(
                foregroundColor: context.accent,
                side: BorderSide(color: context.accent.withValues(alpha: 0.5)),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Single search-result / list row: leading icon, name, ON/OFF indicator.
class _ProviderRow extends ConsumerWidget {
  final Downstream downstream;
  final bool selected;
  final VoidCallback onTap;

  const _ProviderRow({
    required this.downstream,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    // Only a balance gets a chip. A provider that reports windows but no
    // balance has no single figure to show at a glance, and inventing one
    // from "42% used" would be misleading next to an actual currency amount.
    final reading = ref.watch(
      quotasProvider.select((readings) => readings[downstream.id]),
    );
    final balanceText = reading?.balance?.text ?? '';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: selected
            ? context.accent.withValues(alpha: 0.15)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                ModelIcon.forDeclared(
                  icon: downstream.icon,
                  fallbackName: downstream.name,
                  size: 18,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    downstream.name,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: !downstream.isEnabled
                          ? theme.colorScheme.onSurface.withValues(alpha: 0.5)
                          : selected
                          ? context.accent
                          : theme.colorScheme.onSurface,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (balanceText.isNotEmpty) ...[
                  _BalancePill(
                    text: balanceText,
                    stale: reading?.stale ?? false,
                    theme: theme,
                  ),
                  const SizedBox(width: 6),
                ],
                Tooltip(
                  message: downstream.isEnabled
                      ? context.l10n.downstreamRowEnabled
                      : context.l10n.downstreamRowDisabled,
                  child: _OnChip(active: downstream.isEnabled, theme: theme),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact balance chip for the provider list. The figure is server-rendered;
/// a stale reading is dimmed rather than hidden — it is still shown, and a
/// refresh is on its way.
class _BalancePill extends StatelessWidget {
  final String text;
  final bool stale;
  final ThemeData theme;

  const _BalancePill({
    required this.text,
    required this.stale,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    final color = context.accent;
    return Opacity(
      opacity: stale ? 0.55 : 1,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ),
    );
  }
}

/// Compact ON/OFF indicator mirroring the screenshot's filled chip.
class _OnChip extends StatelessWidget {
  final bool active;
  final ThemeData theme;
  const _OnChip({required this.active, required this.theme});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: active
            ? const Color(0xFF1F8B4C).withValues(alpha: 0.18)
            : theme.colorScheme.outlineVariant.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        active ? context.l10n.downstreamChipOn : context.l10n.downstreamChipOff,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: active
              ? const Color(0xFF1F8B4C)
              : theme.colorScheme.onSurface.withValues(alpha: 0.5),
        ),
      ),
    );
  }
}

/// Placeholder shown on desktop widths when nothing is selected yet.
class _EmptyDetail extends StatelessWidget {
  const _EmptyDetail();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.cloud_outlined,
            size: 48,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.3),
          ),
          const SizedBox(height: 12),
          Text(
            context.l10n.downstreamSelectToView,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
        ],
      ),
    );
  }
}

/// Phone-only route: pushes a [DownstreamDetail] for [downstreamId] on
/// top of the list. Re-uses the same widget so desktop & phone visuals
/// stay consistent.
class _DetailOnlyRoute extends ConsumerWidget {
  final String downstreamId;
  const _DetailOnlyRoute({required this.downstreamId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.downstreamDetailTitle)),
      body: DownstreamDetail(downstreamId: downstreamId),
    );
  }
}

// Kept so the old public API (DownstreamListScreen) doesn't break callers
// that imported it directly. New code uses DownstreamScreen.
class DownstreamListScreen extends DownstreamScreen {
  const DownstreamListScreen({super.key});
}
