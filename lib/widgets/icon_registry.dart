/// Maps model IDs (and downstream provider names) to local SVG asset paths.
///
/// The local table is the offline fallback for [ModelIcon] when the daemon
/// isn't reachable. The mapping strategy mirrors Tresor's `icons.Resolve`
/// pattern table on the server side — see
/// `C:\Users\Firefly\Apps\E\VS_Code\VS_Code_Go\2026\Tresor\internal\icons\patterns.go`
/// for the canonical regex table. Whenever the server's resolver grows a new
/// pattern we ship the matching entry here too, otherwise users on disconnected
/// daemons lose the vendor icon.
class IconRegistry {
  const IconRegistry._();

  /// Vendors bundled as local SVG assets. The key is the slug returned by
  /// the server's `icons.Resolve()` and also used as our local fallback
  /// key — keeping them identical makes the two systems interchangeable.
  static const Map<String, String> vendorSlugs = {
    'openai': 'assets/icons/openai-completions.svg',
    'claude-color': 'assets/icons/anthropic.svg',
    'gemini-color': 'assets/icons/gemini.svg',
    'openai-responses': 'assets/icons/openai-responses.svg',
    // Bundled from @lobehub/icons-static-svg, matching the daemon CDN slug.
    'minimax-color': 'assets/icons/minimax-color.svg',
  };

  /// Pattern → local vendor slug. Kept order-sensitive: the first regex
  /// that matches wins. Aligned with the server's `modelPatterns` slice
  /// for vendors that have a bundled SVG. Anything outside this list
  /// falls through to [_firstSegmentFallback] for a vendor slug.
  ///
  /// Built lazily on first use — Dart's regex engine doesn't support
  /// `(?i)` inline modifiers the way the Go regex does, so we use the
  /// `caseSensitive: false` constructor flag instead.
  static final List<MapEntry<RegExp, String>> modelPatterns = [
    // This client-specific icon must precede the broader OpenAI brand match.
    MapEntry(
      RegExp('openai_responses|openai-responses', caseSensitive: false),
      'openai-responses',
    ),
    MapEntry(
      RegExp(
        'gpt-|o1-|o3-|o4-|chatgpt|dall-e|whisper|tts-|text-embedding-|openai',
        caseSensitive: false,
      ),
      'openai',
    ),
    MapEntry(RegExp('claude|anthropic', caseSensitive: false), 'claude-color'),
    MapEntry(RegExp('gemini|veo|imagen', caseSensitive: false), 'gemini-color'),
    MapEntry(RegExp('minimax', caseSensitive: false), 'minimax-color'),
  ];

  /// Resolve [modelId] against the local pattern table.
  ///
  /// Returns the asset path of the matching vendor, or null when no
  /// pattern hits AND no first-segment fallback exists.
  static String? resolveLocal(String modelId) {
    if (modelId.isEmpty) return null;
    for (final entry in modelPatterns) {
      if (entry.key.hasMatch(modelId)) {
        final slug = entry.value;
        return vendorSlugs[slug];
      }
    }
    final fb = _firstSegmentFallback(modelId);
    if (fb == null) return null;
    return vendorSlugs['$fb-color'] ?? vendorSlugs[fb];
  }

  /// Slug fallback for IDs that don't match any hard-coded pattern.
  ///
  /// Mirrors `icons.firstSegmentFallback` in the Go daemon: take the
  /// substring up to the first `-`, `:`, or whitespace, strip trailing version
  /// digits, return lowercase. Returns null when no useful letters
  /// remain (e.g. empty input or a bare number).
  static String? _firstSegmentFallback(String modelId) {
    var s = modelId.trim();
    if (s.isEmpty) return null;
    final cutIdx = s.indexOf(RegExp(r'[-:\s]'));
    if (cutIdx >= 0) {
      s = s.substring(0, cutIdx);
    }
    s = s.replaceAll(RegExp(r'[0-9]+(?:[\.-][0-9]+)*$'), '');
    while (s.isNotEmpty) {
      final c = s.codeUnitAt(s.length - 1);
      final isAlnum =
          (c >= 0x30 && c <= 0x39) || // 0-9
          (c >= 0x41 && c <= 0x5A) || // A-Z
          (c >= 0x61 && c <= 0x7A); // a-z
      if (isAlnum) break;
      s = s.substring(0, s.length - 1);
    }
    s = s.toLowerCase().trim();
    if (s.isEmpty) return null;
    if (!RegExp(r'[a-z]').hasMatch(s)) return null;
    return s;
  }
}
