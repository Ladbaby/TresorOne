import 'downstream.dart';

/// One endpoint choice of a provider that sells the same API at several
/// regions / plans.
///
/// Presentational only: a picker offers the id, and an install sends it back so
/// the daemon re-reads the recipe and resolves the endpoints there. A stale
/// index therefore costs a wrong label, never a wrong endpoint.
class ProviderRegion {
  /// Slug an install passes back to select this region.
  final String id;

  /// What a user reads ("US East (N. Virginia)"). Empty means [id] doubles as
  /// the label.
  final String name;

  const ProviderRegion({required this.id, this.name = ''});

  /// The label for a picker: the human name, or the id when the recipe has none.
  String get label => name.isEmpty ? id : name;

  factory ProviderRegion.fromJson(Map<String, dynamic> json) => ProviderRegion(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? '',
  );
}

/// Reader-facing group of a catalog entry: who operates the endpoint.
///
/// A recipe states its category; an absent or unrecognised value becomes
/// [other], so an entry written before the field existed is still listed rather
/// than hidden.
enum ProviderCategory {
  official('Official'),
  selfHosted('Self-hosted'),
  other('Others');

  const ProviderCategory(this.label);

  /// Section heading, matching the daemon web UI.
  final String label;

  /// Normalises the daemon's wire value, mirroring the daemon's
  /// `NormalizeCategory` (including the aliases it accepts).
  static ProviderCategory fromApi(Object? value) {
    final v = value is String ? value.trim().toLowerCase() : '';
    return switch (v) {
      'official' => official,
      'self-hosted' || 'selfhosted' || 'self_hosted' || 'local' => selfHosted,
      _ => other,
    };
  }
}

/// One entry of the daemon's provider catalog (`GET /api/provider-catalog`).
///
/// The catalog is served from a remote index and has **no compiled-in
/// fallback**, so an empty list is normal rather than an error — the response
/// carries `error` when the last refresh failed, and TresorOne must show that
/// instead of "no providers".
class ProviderCatalogEntry {
  final String id;
  final String name;
  final String? icon;

  /// Integer profile version. Comparing this against a stored provenance
  /// [ProviderProvenance.version] is what "update available" means.
  final int version;

  /// Localised summaries keyed by locale. A map, not a string: a missing locale
  /// falls back through [summaryFor].
  final Map<String, String> summary;

  /// HTTPS location of the full profile document.
  final String url;
  final List<String> features;
  final String? minVersion;

  /// The profile binds plugins, i.e. installing it pulls in executable code.
  /// Consent must be asked before installing.
  final bool needsPlugins;

  /// The recipe declares how to read the provider's remaining allowance, so
  /// the list can say "shows a balance" without downloading every recipe.
  final bool hasQuota;

  /// Who operates the endpoint, mirrored from the recipe so the catalog can be
  /// grouped without downloading it.
  final ProviderCategory category;

  /// Endpoint choices the profile offers, mirrored from the recipe so a picker
  /// can be shown before installing. Empty (or a single entry) means there is
  /// nothing to choose; one entry installs no region.
  final List<ProviderRegion> regions;

  /// Whether this daemon can run the profile (features/version).
  final bool available;
  final String? reason;

  /// Downstream ids already created from this entry. Repeat installs are normal
  /// (two accounts), so this is informational — clicking still installs a copy.
  final List<String> installed;

  const ProviderCatalogEntry({
    required this.id,
    required this.name,
    this.icon,
    this.version = 0,
    this.summary = const {},
    this.url = '',
    this.features = const [],
    this.minVersion,
    this.needsPlugins = false,
    this.hasQuota = false,
    this.category = ProviderCategory.other,
    this.regions = const [],
    this.available = true,
    this.reason,
    this.installed = const [],
  });

  /// A picker is offered only when there is a real choice: a provider sold at one
  /// endpoint has nothing to pick, and a picker would imply otherwise.
  bool get hasRegionChoice => regions.length > 1;

  /// The region an install sends when the user does not pick one: the first the
  /// recipe declares, which is what the daemon resolves an empty choice to.
  String? get defaultRegionId => regions.isEmpty ? null : regions.first.id;

  factory ProviderCatalogEntry.fromJson(Map<String, dynamic> json) {
    final rawSummary = json['summary'];
    return ProviderCatalogEntry(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      icon: json['icon'] as String?,
      version: switch (json['version']) {
        final int value => value,
        final String value => int.tryParse(value) ?? 0,
        _ => 0,
      },
      summary: rawSummary is Map
          ? {
              for (final entry in rawSummary.entries)
                if (entry.value is String)
                  entry.key.toString(): entry.value as String,
            }
          : const {},
      url: json['url'] as String? ?? '',
      features: switch (json['features']) {
        final List<dynamic> value => [
          for (final item in value)
            if (item is String) item,
        ],
        _ => const [],
      },
      minVersion: json['min_version'] as String?,
      needsPlugins: json['needs_plugins'] == true,
      hasQuota: json['has_quota'] == true,
      category: ProviderCategory.fromApi(json['category']),
      regions: switch (json['regions']) {
        final List<dynamic> value => [
          for (final item in value)
            if (item is Map)
              ProviderRegion.fromJson(Map<String, dynamic>.from(item)),
        ],
        _ => const [],
      },
      available: json['available'] != false,
      reason: json['reason'] as String?,
      installed: switch (json['installed']) {
        final List<dynamic> value => [
          for (final item in value)
            if (item is String) item,
        ],
        _ => const [],
      },
    );
  }

  /// Picks a summary for a locale, tolerating the daemon not shipping one: an
  /// exact match, then the language subtag, then English, then anything.
  String summaryFor(String locale) {
    if (summary.isEmpty) return '';
    final tag = locale.replaceAll('_', '-').toLowerCase();
    for (final candidate in [
      tag,
      tag.split('-').first,
      'en',
      'en-US'.toLowerCase(),
    ]) {
      final text = summary[candidate];
      if (text != null && text.isNotEmpty) return text;
    }
    return summary.values.first;
  }

  /// Escaped because a profile id is a path segment, not a raw string.
  String get encodedId => Uri.encodeComponent(id);
}

/// Provenance row for a downstream that came from a provider profile.
///
/// Returned beside the downstream by `GET /api/providers`, never inside it:
/// [Downstream.toJson] models the downstream API, and provenance is not part of
/// that contract, so this stays a separate block.
class ProviderProvenance {
  final String downstreamId;
  final String profileId;

  /// Integer version of the applied profile.
  final int version;
  final String source;

  /// The exact field set the profile wrote, as a JSON **string**.
  ///
  /// The daemon stores and returns a string, not an array. It is left
  /// undecoded here so an older or newer format cannot break the row; use
  /// [appliedFields] when the contents are needed.
  final String applied;

  const ProviderProvenance({
    required this.downstreamId,
    required this.profileId,
    required this.version,
    this.source = '',
    this.applied = '',
  });

  factory ProviderProvenance.fromJson(Map<String, dynamic> json) =>
      ProviderProvenance(
        downstreamId: json['downstream_id'] as String? ?? '',
        profileId: json['profile_id'] as String? ?? '',
        version: switch (json['version']) {
          final int value => value,
          final String value => int.tryParse(value) ?? 0,
          _ => 0,
        },
        source: json['source'] as String? ?? '',
        applied: switch (json['applied']) {
          final String value => value,
          // Defensive: an already-decoded shape is re-encoded rather than
          // dropped, so [appliedFields] still works.
          final List<dynamic> value => '${value.map((e) => e)}',
          _ => '',
        },
      );
}

/// A downstream plus its provenance, as `GET /api/providers` returns it.
class InstalledProvider {
  final Downstream downstream;
  final ProviderProvenance? profile;

  const InstalledProvider({required this.downstream, this.profile});

  /// A hand-made downstream has no provenance, so it cannot be updated or
  /// uninstalled through the provider API.
  bool get isInstalledFromProfile => profile != null;

  factory InstalledProvider.fromJson(Map<String, dynamic> json) {
    final raw = json['profile'];
    return InstalledProvider(
      downstream: Downstream.fromJson(json),
      profile: raw is Map
          ? ProviderProvenance.fromJson(Map<String, dynamic>.from(raw))
          : null,
    );
  }
}

/// One plugin package an install actually downloaded and enabled.
class InstalledPackageRecord {
  final String id;
  final String version;

  const InstalledPackageRecord({required this.id, this.version = ''});

  factory InstalledPackageRecord.fromJson(Map<String, dynamic> json) =>
      InstalledPackageRecord(
        id: json['id'] as String? ?? '',
        version: json['version'] as String? ?? '',
      );
}

/// Outcome of an install or update.
///
/// [applied] and [kept] are the interesting part of an update: the profile is
/// applied field by field and non-destructively, so a locally edited field is
/// kept and reported here instead of being overwritten.
class ProviderInstallResult {
  final String downstreamId;
  final String profileId;
  final int version;

  /// Fields the profile wrote.
  final List<String> applied;

  /// Fields a local edit kept, so the profile did not win.
  final List<String> kept;

  /// What could not be applied (e.g. plugin bindings without consent).
  final List<String> conflicts;
  final List<InstalledPackageRecord> installedPackages;

  const ProviderInstallResult({
    required this.downstreamId,
    required this.profileId,
    this.version = 0,
    this.applied = const [],
    this.kept = const [],
    this.conflicts = const [],
    this.installedPackages = const [],
  });

  factory ProviderInstallResult.fromJson(Map<String, dynamic> json) =>
      ProviderInstallResult(
        downstreamId: json['downstream_id'] as String? ?? '',
        profileId: json['profile_id'] as String? ?? '',
        version: switch (json['version']) {
          final int value => value,
          final String value => int.tryParse(value) ?? 0,
          _ => 0,
        },
        applied: _stringList(json['applied']),
        kept: _stringList(json['kept']),
        conflicts: _stringList(json['conflicts']),
        installedPackages: switch (json['installed_packages']) {
          final List<dynamic> value => [
            for (final item in value)
              if (item is Map)
                InstalledPackageRecord.fromJson(
                  Map<String, dynamic>.from(item),
                ),
          ],
          _ => const [],
        },
      );
}

List<String> _stringList(Object? raw) => switch (raw) {
  final List<dynamic> value => [
    for (final item in value)
      if (item is String) item,
  ],
  _ => const [],
};

/// `GET /api/provider-catalog` envelope.
///
/// [error] is the reason the last refresh failed. It must be shown: the catalog
/// has no compiled-in fallback, so an empty [entries] with an error means the
/// feature is working but the index could not be fetched, which is a very
/// different message from "there are no providers".
class ProviderCatalog {
  final List<ProviderCatalogEntry> entries;
  final String source;
  final bool ready;
  final String? error;

  /// Explanatory note, present when the build disabled the catalog entirely
  /// (source `unavailable`) — that is "feature absent", not a failure.
  final String? note;

  const ProviderCatalog({
    this.entries = const [],
    this.source = '',
    this.ready = false,
    this.error,
    this.note,
  });

  factory ProviderCatalog.fromJson(Map<String, dynamic> json) =>
      ProviderCatalog(
        entries: switch (json['entries']) {
          final List<dynamic> value => [
            for (final item in value)
              if (item is Map)
                ProviderCatalogEntry.fromJson(Map<String, dynamic>.from(item)),
          ],
          _ => const [],
        },
        source: json['source'] as String? ?? '',
        ready: json['ready'] == true,
        error: json['error'] as String?,
        note: json['note'] as String?,
      );

  /// The build has no catalog at all; the UI should hide the feature rather than
  /// report a failure.
  bool get isDisabled => source == 'unavailable';
}
