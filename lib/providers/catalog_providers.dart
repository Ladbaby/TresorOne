/// The Discover sections' state: what one catalog query answered, and how much
/// of it is on screen.
///
/// Hand-written providers like the two library providers: the catalogs are
/// plain HTTP, nothing here generates code.
///
/// Neither catalog is stored: a query is asked live, and each section's popular
/// list is kept for the session in memory. The MCP popular list is also
/// cached to disk by its client (see `McpRegistryClient.popularCachePath`).
library;

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/app_data_dir.dart';
import '../models/catalog.dart';
import '../services/catalog/mcp_registry.dart';
import '../services/catalog/skills_sh.dart';
import '../services/catalog/tresor_plugins.dart';

/// The MCP Registry client the Discover section asks.
///
/// The popular list is cached under `<exe dir>/Tresor/` so a second launch
/// with no network still lists the servers.
final mcpRegistryClientProvider = Provider<McpRegistryClient>((ref) {
  final path =
      '${tresorAppDataDir().path}${Platform.pathSeparator}$mcpPopularCacheFile';
  return McpRegistryClient(popularCachePath: path);
});

/// The skills.sh client the Discover section asks.
final skillsShClientProvider = Provider<SkillsShClient>(
  (ref) => SkillsShClient(),
);

/// The Tresor-plugins client the Rules tab's Discover section asks.
///
/// The resolved official catalog is cached under `<exe dir>/Tresor/` so a
/// second launch with no network still lists the plugins.
final tresorPluginsClientProvider = Provider<TresorPluginsClient>((ref) {
  final path =
      '${tresorAppDataDir().path}${Platform.pathSeparator}$pluginsCacheFile';
  return TresorPluginsClient(cachePath: path);
});

/// How many cards a catalog puts on one page of its grid (magpie's
/// `MARKET_PAGE`). The rest is a click away instead of a long scroll.
const int catalogPageSize = 60;

/// How many cards one page of the grid holds when the visible page is drawn:
/// a fixed 12, so a page is a glance rather than a scroll.
const int catalogGridPage = 12;

/// One catalog's answer, as the section renders it.
class CatalogState<T> {
  /// What the catalog listed.
  final List<T> items;

  /// True while a request is in flight.
  final bool loading;

  /// What [items] answers: a search string, or `''` for the popular list. Null
  /// when nothing was asked yet.
  final String? query;

  /// A machine tag when the last request failed: `offline` or `badResponse`.
  final String? error;

  /// How many of [items] are on the page being shown: its start index is
  /// [first], and it holds at most [shown] cards.
  final int shown;

  /// The index of the first card on the page.
  final int first;

  const CatalogState({
    this.items = const [],
    this.loading = false,
    this.query,
    this.error,
    this.shown = catalogGridPage,
    this.first = 0,
  });

  bool get asked => query != null;

  /// The part of [items] the section renders: one page of the grid.
  List<T> get visible {
    if (items.isEmpty) return items;
    final start = first.clamp(0, items.length - 1);
    final end = (start + shown).clamp(start, items.length);
    return items.sublist(start, end);
  }

  /// How many cards the catalog listed in all.
  int get total => items.length;

  /// The page number being shown, counting from 1.
  int get page => items.isEmpty ? 1 : (first ~/ shown) + 1;

  /// How many pages the catalog has.
  int get pages => items.isEmpty
      ? 1
      : ((items.length + shown - 1) ~/ shown).clamp(1, 1 << 30);

  bool get hasPrev => first > 0;

  bool get hasNext => items.isNotEmpty && first + shown < items.length;

  CatalogState<T> copyWith({
    List<T>? items,
    bool? loading,
    String? query,
    String? error,
    int? shown,
    int? first,
    bool clearError = false,
    bool clearQuery = false,
  }) => CatalogState<T>(
    items: items ?? this.items,
    loading: loading ?? this.loading,
    query: clearQuery ? null : (query ?? this.query),
    error: clearError ? null : (error ?? this.error),
    shown: shown ?? this.shown,
    first: first ?? this.first,
  );
}

/// Which tag a catalog failure is shown as.
String catalogErrorTag(Object error) {
  if (error is CatalogException) {
    return error.kind == 'offline' ? 'offline' : 'badResponse';
  }
  return 'badResponse';
}

final mcpCatalogProvider =
    NotifierProvider<McpCatalogNotifier, CatalogState<McpCatalogServer>>(
      McpCatalogNotifier.new,
    );

final skillsCatalogProvider =
    NotifierProvider<SkillsCatalogNotifier, CatalogState<SkillsCatalogEntry>>(
      SkillsCatalogNotifier.new,
    );

/// The Rules tab's official-plugin list: the newest release of
/// Tresor-plugins, filtered as the user types.
final pluginsCatalogProvider =
    NotifierProvider<PluginsCatalogNotifier, CatalogState<PluginCatalogEntry>>(
      PluginsCatalogNotifier.new,
    );

/// The MCP Registry's state: the popular list, or a search's results.
///
/// The list shown before anything is typed comes from the popular snapshot,
/// not from the registry (which answers no list, only a search).
class McpCatalogNotifier extends Notifier<CatalogState<McpCatalogServer>> {
  int _seq = 0;
  bool _disposed = false;

  /// The session's popular list, kept after it loads so reopening the section
  /// is instant.
  List<McpCatalogServer>? _popular;

  @override
  CatalogState<McpCatalogServer> build() {
    ref.onDispose(() {
      _disposed = true;
      _seq++;
    });
    return const CatalogState();
  }

  /// Loads the popular list, unless already loaded this session.
  Future<void> popular() async {
    if (_popular != null) {
      _seq++;
      state = CatalogState(items: _popular!, query: '');
      return;
    }
    final seq = ++_seq;
    state = state.copyWith(
      loading: true,
      clearError: true,
      query: '',
      shown: catalogGridPage,
      first: 0,
    );
    try {
      final items = await ref.read(mcpRegistryClientProvider).popular();
      if (_disposed || seq != _seq) return;
      _popular = items;
      state = CatalogState(items: items, loading: false, query: '');
    } catch (error) {
      if (_disposed || seq != _seq) return;
      state = state.copyWith(
        items: const [],
        loading: false,
        error: catalogErrorTag(error),
      );
    }
  }

  /// Searches the registry for [query]. A blank query goes back to the
  /// popular list.
  Future<void> search(String query) async {
    final q = query.trim();
    if (q.isEmpty) {
      _seq++;
      state = _popular == null
          ? const CatalogState()
          : CatalogState(items: _popular!, query: '');
      return;
    }
    final seq = ++_seq;
    state = state.copyWith(
      loading: true,
      clearError: true,
      query: q,
      shown: catalogGridPage,
      first: 0,
    );
    try {
      final items = await ref.read(mcpRegistryClientProvider).search(q);
      if (_disposed || seq != _seq) return;
      state = CatalogState(items: items, loading: false, query: q);
    } catch (error) {
      if (_disposed || seq != _seq) return;
      state = state.copyWith(
        items: const [],
        loading: false,
        error: catalogErrorTag(error),
      );
    }
  }

  /// Asks the last query (or the popular list) again.
  Future<void> retry() {
    final q = state.query;
    if (q == null) return Future.value();
    return q.isEmpty ? popular() : search(q);
  }

  /// Shows page [index], counting from 0.
  void goToPage(int index) {
    if (_disposed) return;
    final pages = state.pages;
    if (index < 0 || index >= pages) return;
    state = state.copyWith(first: index * state.shown);
  }
}

/// The skills.sh list's state: the popular list, or a search's results.
class SkillsCatalogNotifier extends Notifier<CatalogState<SkillsCatalogEntry>> {
  int _seq = 0;

  /// The session's popular list. Kept after it loads so reopening the section
  /// is instant.
  List<SkillsCatalogEntry>? _popular;

  /// Which popular entries already had their descriptions asked for.
  final Set<String> _described = {};

  bool _disposed = false;

  @override
  CatalogState<SkillsCatalogEntry> build() {
    ref.onDispose(() {
      _disposed = true;
      _seq++;
    });
    return const CatalogState();
  }

  /// Loads skills.sh's most-installed list, unless already loaded this session.
  Future<void> popular() async {
    if (_popular != null) {
      _seq++;
      state = CatalogState(items: _popular!, query: '');
      _describeLoaded();
      return;
    }
    final seq = ++_seq;
    state = state.copyWith(
      loading: true,
      clearError: true,
      query: '',
      shown: catalogGridPage,
      first: 0,
    );
    try {
      final items = await ref.read(skillsShClientProvider).popular();
      if (_disposed || seq != _seq) return;
      _popular = items;
      state = CatalogState(items: items, loading: false, query: '');
      _describeLoaded();
    } catch (error) {
      if (_disposed || seq != _seq) return;
      state = state.copyWith(
        items: const [],
        loading: false,
        error: catalogErrorTag(error),
      );
    }
  }

  /// Searches skills.sh for [query].
  Future<void> search(String query) async {
    final q = query.trim();
    if (q.isEmpty) {
      _seq++;
      state = _popular == null
          ? const CatalogState()
          : CatalogState(items: _popular!, query: '');
      if (_popular != null) _describeLoaded();
      return;
    }
    final seq = ++_seq;
    state = state.copyWith(
      loading: true,
      clearError: true,
      query: q,
      shown: catalogGridPage,
      first: 0,
    );
    try {
      final items = await ref.read(skillsShClientProvider).search(q);
      if (_disposed || seq != _seq) return;
      state = CatalogState(items: items, loading: false, query: q);
      _describeLoaded();
    } catch (error) {
      if (_disposed || seq != _seq) return;
      state = state.copyWith(
        items: const [],
        loading: false,
        error: catalogErrorTag(error),
      );
    }
  }

  /// Asks the last query (or the popular list) again.
  Future<void> retry() {
    final q = state.query;
    if (q == null) return Future.value();
    return q.isEmpty ? popular() : search(q);
  }

  /// Shows page [index], counting from 0.
  void goToPage(int index) {
    if (_disposed) return;
    final pages = state.pages;
    if (index < 0 || index >= pages) return;
    state = state.copyWith(first: index * state.shown);
    // The new page's entries need their descriptions read too.
    _describeLoaded();
  }

  /// Reads the descriptions of what is on screen, once per batch.
  ///
  /// Not awaited: the rows are usable with just their name and install count,
  /// and the descriptions fill in a moment later.
  void _describeLoaded() {
    final visible = state.visible;
    final ids = [
      for (final e in visible)
        if (e.description.isEmpty && _described.add(e.id)) e.id,
    ];
    if (ids.isEmpty) return;
    final seq = _seq;
    final client = ref.read(skillsShClientProvider);
    client
        .descriptions(ids)
        .then((found) {
          if (_disposed || seq != _seq || found.isEmpty) return;
          List<SkillsCatalogEntry> fill(List<SkillsCatalogEntry> rows) => [
            for (final e in rows)
              found[e.id] == null ? e : e.copyWith(description: found[e.id]!),
          ];
          state = state.copyWith(items: fill(state.items));
          // Keep the session cache in step so coming back to the popular list
          // does not lose the descriptions it already read.
          if (_popular != null) _popular = fill(_popular!);
        })
        .catchError((Object _) {
          // Descriptions are a nicety; a failure leaves rows as they were.
        });
  }
}

/// The official-plugin list's state: Tresor-plugins' newest release, narrowed
/// locally by the search field.
///
/// The repository has no search API, and a release holds a handful of plugins,
/// so the search filters the list already loaded instead of asking anyone.
class PluginsCatalogNotifier
    extends Notifier<CatalogState<PluginCatalogEntry>> {
  int _seq = 0;
  bool _disposed = false;

  /// The session's official list, kept after it loads so reopening the section
  /// is instant.
  List<PluginCatalogEntry>? _official;

  @override
  CatalogState<PluginCatalogEntry> build() {
    ref.onDispose(() {
      _disposed = true;
      _seq++;
    });
    return const CatalogState();
  }

  /// Loads the newest release's plugin list, unless already loaded this session.
  Future<void> official() async {
    if (_official != null) {
      _seq++;
      state = CatalogState(items: _official!, query: '');
      return;
    }
    final seq = ++_seq;
    state = state.copyWith(
      loading: true,
      clearError: true,
      query: '',
      shown: catalogGridPage,
      first: 0,
    );
    try {
      final items = await ref.read(tresorPluginsClientProvider).official();
      if (_disposed || seq != _seq) return;
      final sorted = [...items]..sort((a, b) => a.id.compareTo(b.id));
      _official = sorted;
      state = CatalogState(items: sorted, loading: false, query: '');
    } catch (error) {
      if (_disposed || seq != _seq) return;
      state = state.copyWith(
        items: const [],
        loading: false,
        error: catalogErrorTag(error),
      );
    }
  }

  /// Narrows the official list to what matches [query]. A blank query shows the
  /// whole list again.
  void search(String query) {
    final q = query.trim();
    if (q.isEmpty) {
      _seq++;
      state = _official == null
          ? const CatalogState()
          : CatalogState(items: _official!, query: '');
      return;
    }
    final base = _official ?? state.items;
    final needle = q.toLowerCase();
    final matches = [
      for (final e in base)
        if (e.id.toLowerCase().contains(needle) ||
            e.description.toLowerCase().contains(needle))
          e,
    ];
    state = CatalogState(items: matches, query: q, first: 0);
  }

  /// Asks the official list again, keeping the search the user typed.
  Future<void> retry() async {
    final q = state.query;
    await official();
    if (q != null && q.isNotEmpty && state.error == null) search(q);
  }

  /// Asks the newest release again — the Rules tab's Refresh — keeping the
  /// search the user typed.
  Future<void> refresh() async {
    _official = null;
    await retry();
  }

  /// Shows page [index], counting from 0.
  void goToPage(int index) {
    if (_disposed) return;
    final pages = state.pages;
    if (index < 0 || index >= pages) return;
    state = state.copyWith(first: index * state.shown);
  }
}
