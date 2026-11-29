/// Provider allowance ("quota") wire objects, mirroring the Tresor Go daemon.
///
/// Two directions live here:
///  * the **declaration** ([QuotaCfg], [QuotaWindowCfg]) — `config.QuotaCfg` in
///    `internal/config/quota.go` — describes what to ask and where in the reply
///    to look. It rides on the downstream (`quota` field) and on provider
///    recipes.
///  * the **reading** ([QuotaReading], [QuotaBalance], [QuotaWindow]) —
///    `quota.Reading` in `internal/quota/reading.go` — is what the daemon
///    resolved, with every display string already rendered server-side. The
///    client formats nothing.
///
/// The whole feature is deliberately quiet: a provider that declares no quota,
/// or whose declaration cannot be read, is simply absent from
/// `GET /api/quotas`. There is no "unsupported" flag and no error field, so a
/// provider nobody has described must render nothing — no chip, no section,
/// no placeholder.
library;

/// One closed path expression: a dotted route into a JSON reply, optionally
/// marked as money (`$…`) or a percentage (`…%`). Kept as a plain string; the
/// grammar is parsed and validated by the daemon at declare time.
typedef QuotaPath = String;

/// Declares how one authenticated GET reads a provider's remaining balance
/// and rate-limit windows. Mirrors `config.QuotaCfg`.
///
/// Round-trips unknown-free: only the fields the daemon defines are kept.
/// [toJson] omits empty fields the way Go's `omitempty` does, and an entirely
/// empty declaration encodes as `{}` — which is exactly how the API clears one.
class QuotaCfg {
  /// The quota endpoint: an absolute http(s) URL, or a root-relative path
  /// ("/api/user/self") resolved against the provider's base URL origin.
  final String url;

  /// Names the remaining balance in the reply. Empty means windows only.
  final QuotaPath balance;

  /// Labels a monetary balance ("CNY", "USD"), shown with its sign.
  final String currency;

  /// Divides the resolved balance before display (relay unit conversions).
  final double scale;

  /// Rolling allowances shown as meters.
  final List<QuotaWindowCfg> windows;

  const QuotaCfg({
    this.url = '',
    this.balance = '',
    this.currency = '',
    this.scale = 0,
    this.windows = const [],
  });

  /// A declaration that says nothing at all — the daemon normalizes it to nil.
  bool get isEmpty =>
      url.isEmpty &&
      balance.isEmpty &&
      currency.isEmpty &&
      scale == 0 &&
      windows.isEmpty;

  factory QuotaCfg.fromJson(Map<String, dynamic> json) {
    final windowsRaw = json['windows'];
    return QuotaCfg(
      url: json['url'] as String? ?? '',
      balance: json['balance'] as String? ?? '',
      currency: json['currency'] as String? ?? '',
      scale: _num(json['scale']) ?? 0,
      windows: windowsRaw is List
          ? [
              for (final item in windowsRaw)
                if (item is Map)
                  QuotaWindowCfg.fromJson(Map<String, dynamic>.from(item)),
            ]
          : const [],
    );
  }

  /// Lenient decode for the downstream's `quota` field: absent, null or
  /// malformed all read as "no declaration", never an error.
  static QuotaCfg? fromJsonNullable(Object? raw) {
    if (raw is! Map) return null;
    final cfg = QuotaCfg.fromJson(Map<String, dynamic>.from(raw));
    return cfg.isEmpty ? null : cfg;
  }

  Map<String, dynamic> toJson() => {
    if (url.isNotEmpty) 'url': url,
    if (balance.isNotEmpty) 'balance': balance,
    if (currency.isNotEmpty) 'currency': currency,
    if (scale != 0) 'scale': scale,
    if (windows.isNotEmpty)
      'windows': [for (final window in windows) window.toJson()],
  };

  QuotaCfg copyWith({
    String? url,
    QuotaPath? balance,
    String? currency,
    double? scale,
    List<QuotaWindowCfg>? windows,
  }) => QuotaCfg(
    url: url ?? this.url,
    balance: balance ?? this.balance,
    currency: currency ?? this.currency,
    scale: scale ?? this.scale,
    windows: windows ?? this.windows,
  );

  @override
  bool operator ==(Object other) =>
      other is QuotaCfg &&
      other.url == url &&
      other.balance == balance &&
      other.currency == currency &&
      other.scale == scale &&
      _listEq(other.windows, windows);

  @override
  int get hashCode =>
      Object.hash(url, balance, currency, scale, Object.hashAll(windows));
}

/// One rolling allowance of a provider's plan. Mirrors `config.QuotaWindowCfg`.
class QuotaWindowCfg {
  /// The window's label: "5h", "week", "video / day".
  final String name;

  /// Names how much of the window is spent (percentage points or a count).
  final QuotaPath used;

  /// An amount window's total. Optional; null at this path means uncapped.
  final QuotaPath limit;

  /// Names when the window starts again (Unix s/ms or RFC 3339).
  final QuotaPath resetsAt;

  /// The vendor reports what is LEFT rather than what is used.
  final bool invert;

  /// Labels an amount window's count: "requests", "videos".
  final String unit;

  const QuotaWindowCfg({
    this.name = '',
    this.used = '',
    this.limit = '',
    this.resetsAt = '',
    this.invert = false,
    this.unit = '',
  });

  factory QuotaWindowCfg.fromJson(Map<String, dynamic> json) => QuotaWindowCfg(
    name: json['name'] as String? ?? '',
    used: json['used'] as String? ?? '',
    limit: json['limit'] as String? ?? '',
    resetsAt: json['resets_at'] as String? ?? '',
    invert: json['invert'] == true,
    unit: json['unit'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    if (name.isNotEmpty) 'name': name,
    if (used.isNotEmpty) 'used': used,
    if (limit.isNotEmpty) 'limit': limit,
    if (resetsAt.isNotEmpty) 'resets_at': resetsAt,
    if (invert) 'invert': true,
    if (unit.isNotEmpty) 'unit': unit,
  };

  @override
  bool operator ==(Object other) =>
      other is QuotaWindowCfg &&
      other.name == name &&
      other.used == used &&
      other.limit == limit &&
      other.resetsAt == resetsAt &&
      other.invert == invert &&
      other.unit == unit;

  @override
  int get hashCode => Object.hash(name, used, limit, resetsAt, invert, unit);
}

/// A provider's remaining money or credits, as the daemon rendered it.
class QuotaBalance {
  final double value;
  final String currency;

  /// The figure as it is shown, with the currency's sign: "¥110.00". The
  /// daemon renders it; the client displays it verbatim. A prose balance
  /// carries only [text] (value 0).
  final String text;

  const QuotaBalance({this.value = 0, this.currency = '', required this.text});

  factory QuotaBalance.fromJson(Map<String, dynamic> json) => QuotaBalance(
    value: _num(json['value']) ?? 0,
    currency: json['currency'] as String? ?? '',
    text: json['text'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    'value': value,
    if (currency.isNotEmpty) 'currency': currency,
    'text': text,
  };
}

/// One rolling allowance reading. Every display string is server-rendered.
class QuotaWindow {
  final String name;

  /// The window as it is shown: "42% used · resets 14:30", "4 / 5 videos".
  final String text;

  /// How much of the window is spent, 0 to 1, for a progress bar. Null for a
  /// window whose share cannot be told (an uncapped counter).
  final double? meter;

  /// The share spent in percentage points, for percentage windows.
  final double? usedPercent;

  /// The counts of an amount window, and [unit] their label.
  final double? used;
  final double? limit;
  final String unit;

  /// When the window starts again; null when the vendor does not say.
  final DateTime? resetsAt;

  const QuotaWindow({
    required this.name,
    required this.text,
    this.meter,
    this.usedPercent,
    this.used,
    this.limit,
    this.unit = '',
    this.resetsAt,
  });

  factory QuotaWindow.fromJson(Map<String, dynamic> json) {
    final resetsRaw = json['resets_at'];
    return QuotaWindow(
      name: json['name'] as String? ?? '',
      text: json['text'] as String? ?? '',
      meter: _num(json['meter']),
      usedPercent: _num(json['used_percent']),
      used: _num(json['used']),
      limit: _num(json['limit']),
      unit: json['unit'] as String? ?? '',
      resetsAt: resetsRaw is String ? DateTime.tryParse(resetsRaw) : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'text': text,
    if (meter != null) 'meter': meter,
    if (usedPercent != null) 'used_percent': usedPercent,
    if (used != null) 'used': used,
    if (limit != null) 'limit': limit,
    if (unit.isNotEmpty) 'unit': unit,
    if (resetsAt != null) 'resets_at': resetsAt!.toUtc().toIso8601String(),
  };
}

/// One provider's allowance as of a moment. Mirrors `quota.Reading`.
class QuotaReading {
  /// When the reply this reading came from was read.
  final DateTime? fetchedAt;

  /// Older than the refresh interval: still shown, a refresh is on its way.
  final bool stale;
  final QuotaBalance? balance;
  final List<QuotaWindow> windows;

  const QuotaReading({
    this.fetchedAt,
    this.stale = false,
    this.balance,
    this.windows = const [],
  });

  /// A reading with neither a balance nor a window is nothing to show.
  bool get hasContent =>
      (balance != null && balance!.text.isNotEmpty) || windows.isNotEmpty;

  factory QuotaReading.fromJson(Map<String, dynamic> json) {
    final fetchedRaw = json['fetched_at'];
    final balanceRaw = json['balance'];
    final windowsRaw = json['windows'];
    return QuotaReading(
      fetchedAt: fetchedRaw is String ? DateTime.tryParse(fetchedRaw) : null,
      stale: json['stale'] == true,
      balance: balanceRaw is Map
          ? QuotaBalance.fromJson(Map<String, dynamic>.from(balanceRaw))
          : null,
      windows: windowsRaw is List
          ? [
              for (final item in windowsRaw)
                if (item is Map)
                  QuotaWindow.fromJson(Map<String, dynamic>.from(item)),
            ]
          : const [],
    );
  }

  Map<String, dynamic> toJson() => {
    if (fetchedAt != null) 'fetched_at': fetchedAt!.toUtc().toIso8601String(),
    if (stale) 'stale': true,
    if (balance != null) 'balance': balance!.toJson(),
    if (windows.isNotEmpty)
      'windows': [for (final window in windows) window.toJson()],
  };

  /// Decodes the `{"quotas": {id: reading}}` envelope of `GET/POST /api/quotas`.
  /// A malformed entry is dropped rather than poisoning the rest: an
  /// unreadable allowance must look exactly like an absent one.
  static Map<String, QuotaReading> mapFromJson(Object? raw) {
    if (raw is! Map) return const {};
    final out = <String, QuotaReading>{};
    for (final entry in raw.entries) {
      final value = entry.value;
      if (entry.key is! String || value is! Map) continue;
      final reading = QuotaReading.fromJson(Map<String, dynamic>.from(value));
      if (reading.hasContent) out[entry.key as String] = reading;
    }
    return out;
  }
}

/// One figure discovery found, phrased as what it would show. The user picks
/// by [label]; the [path] rides back into the declaration unseen.
class QuotaCandidate {
  final String path;
  final double value;
  final String currency;

  /// What a picker shows: "total_balance · ¥110.25".
  final String label;

  const QuotaCandidate({
    required this.path,
    this.value = 0,
    this.currency = '',
    required this.label,
  });

  factory QuotaCandidate.fromJson(Map<String, dynamic> json) => QuotaCandidate(
    path: json['path'] as String? ?? '',
    value: _num(json['value']) ?? 0,
    currency: json['currency'] as String? ?? '',
    label: json['label'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    'path': path,
    'value': value,
    if (currency.isNotEmpty) 'currency': currency,
    'label': label,
  };
}

/// What a discovery run found. Mirrors `quota.DiscoverResult`.
class QuotaDiscoverResult {
  /// The daemon filled the declaration in itself and read it: no choice needed.
  final bool adopted;

  /// Present when a balance was adopted and read.
  final QuotaReading? reading;

  /// A ranked choice, present when the reply held several plausible figures.
  final List<QuotaCandidate> candidates;

  const QuotaDiscoverResult({
    this.adopted = false,
    this.reading,
    this.candidates = const [],
  });

  factory QuotaDiscoverResult.fromJson(Map<String, dynamic> json) {
    final readingRaw = json['reading'];
    final candidatesRaw = json['candidates'];
    return QuotaDiscoverResult(
      adopted: json['adopted'] == true,
      reading: readingRaw is Map
          ? QuotaReading.fromJson(Map<String, dynamic>.from(readingRaw))
          : null,
      candidates: candidatesRaw is List
          ? [
              for (final item in candidatesRaw)
                if (item is Map)
                  QuotaCandidate.fromJson(Map<String, dynamic>.from(item)),
            ]
          : const [],
    );
  }
}

bool _listEq<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Lenient numeric read: a value that is not a number reads as absent rather
/// than throwing, the way the daemon's web UI coerces. A malformed figure
/// must look like no figure, never crash the pane.
double? _num(Object? raw) => raw is num ? raw.toDouble() : null;
