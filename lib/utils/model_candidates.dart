/// Model choices offered by the LLM Apps page.
///
/// A user picking a model needs two different things, and conflating them made
/// the picker useless for anyone who knows the model they want:
///
///  * **alias** — a name the gateway routes (`claude-sonnet-4`). This is what the
///    client should be pointed at, because it is what the gateway advertises and
///    what an alias can remap later without editing the client again.
///  * **model id** — the upstream identifier the gateway forwards
///    (`claude-sonnet-4-20250514`). Tools that validate model names against their
///    own list only accept these.
///
/// Both are offered, aliases first, because an alias is the durable choice.
library;

import '../models/alias.dart';

/// One selectable model candidate.
class ModelCandidate {
  /// The value written into the client config.
  final String value;

  /// The alias this candidate came from, when it is an alias.
  final String? alias;

  /// The upstream model id, when known. For an alias candidate this is where the
  /// alias currently points.
  final String? modelId;

  /// Provider that serves this candidate, so the picker can be searched by vendor
  /// ("openrouter") as well as by model name.
  final String? providerName;

  const ModelCandidate({
    required this.value,
    this.alias,
    this.modelId,
    this.providerName,
  });

  /// True when [value] is an alias name rather than an upstream model id.
  bool get isAlias => alias != null;

  /// Secondary line in the picker.
  String? get detail {
    if (isAlias) {
      return modelId == null || modelId!.isEmpty ? null : modelId;
    }
    return alias;
  }

  /// Case-insensitive search haystack: both forms plus the provider name, so
  /// "openrouter claude" narrows to the entries routed there.
  String get haystack => [
    value,
    alias ?? '',
    modelId ?? '',
    providerName ?? '',
  ].join(' ').toLowerCase();
}

/// Every candidate the gateway can serve, de-duplicated by written value.
///
/// Ordering is what the picker shows: aliases alphabetically, then upstream model
/// ids alphabetically. Aliases come first because writing an alias survives an
/// upstream model change; a bare model id does not.
List<ModelCandidate> buildModelCandidates(List<AliasGroup> groups) {
  final byValue = <String, ModelCandidate>{};

  void addAlias(String name, String? modelId, String? provider) {
    if (name.isEmpty) return;
    final existing = byValue[name];
    if (existing != null) {
      // Prefer a candidate that knows where the alias currently points.
      if (existing.modelId == null && modelId != null) {
        byValue[name] = ModelCandidate(
          value: name,
          alias: name,
          modelId: modelId,
          providerName: existing.providerName ?? provider,
        );
      }
      return;
    }
    byValue[name] = ModelCandidate(
      value: name,
      alias: name,
      modelId: modelId,
      providerName: provider,
    );
  }

  void addModelId(String id, String? provider) {
    if (id.isEmpty || byValue.containsKey(id)) return;
    byValue[id] = ModelCandidate(
      value: id,
      modelId: id,
      providerName: provider,
    );
  }

  for (final group in groups) {
    // A regex group's input id is a pattern (`claude-.*`), not a routable name;
    // writing it into a client config would never resolve.
    final isPattern = group.options.any((o) => o.isRegex);
    if (!isPattern) {
      addAlias(group.inputModelId, _activeModelId(group), _providerOf(group));
    }
    // Announced names are routable aliases in their own right.
    for (final name in group.announcedNames) {
      addAlias(name, _activeModelId(group), _providerOf(group));
    }
  }

  // Upstream ids second, so every alias wins the de-duplication above.
  for (final group in groups) {
    for (final option in group.options) {
      addModelId(option.outputModelId, option.downstreamName);
    }
  }

  final aliases = byValue.values.where((c) => c.isAlias).toList()
    ..sort((a, b) => a.value.toLowerCase().compareTo(b.value.toLowerCase()));
  final ids = byValue.values.where((c) => !c.isAlias).toList()
    ..sort((a, b) => a.value.toLowerCase().compareTo(b.value.toLowerCase()));
  return [...aliases, ...ids];
}

/// Display name of the provider that serves [group], when known.
String? _providerOf(AliasGroup group) {
  for (final option in group.options) {
    final name = option.downstreamName;
    if (name != null && name.isNotEmpty) return name;
  }
  return null;
}

/// The model id the group's active option currently forwards to.
String? _activeModelId(AliasGroup group) {
  final active = group.activeId;
  for (final option in group.options) {
    if (option.id == active && option.outputModelId.isNotEmpty) {
      return option.outputModelId;
    }
  }
  for (final option in group.options) {
    if (option.isActive && option.outputModelId.isNotEmpty) {
      return option.outputModelId;
    }
  }
  return null;
}
