/// Alias templates: ready-made alias groups built from the user's own models.
///
/// The port of magpie's routing-group templates (`internal/provider/
/// grouptemplate.go`), reduced to what Tresor alias groups can actually do:
/// a group is an input model id plus an ordered list of (provider, model)
/// options and a routing mode. Tresor has no intent classifier, no reasoning
/// effort rules and no model pricing, so the templates rank models by what a
/// model id says about itself — the same id heuristics magpie uses for
/// "small" and "tiny" (`sizeOf`) — and only use `fallback` / `load_balance`.
library;

import 'alias.dart';
import 'downstream.dart';

/// Which of the three templates a card offers.
enum AliasTemplateKind {
  /// The strongest model of each provider, each behind the other.
  steady,

  /// One model, spread over every provider that serves it.
  even,

  /// A cheap model first, the strongest behind it.
  thrifty,
}

/// Parses the wire/query spelling of a template kind, or `null` when unknown.
AliasTemplateKind? parseAliasTemplateKind(String? raw) {
  for (final kind in AliasTemplateKind.values) {
    if (kind.name == raw) return kind;
  }
  return null;
}

/// One provider model a template puts in the group.
class AliasTemplatePick {
  final String downstreamId;
  final String providerName;
  final String modelId;

  const AliasTemplatePick({
    required this.downstreamId,
    required this.providerName,
    required this.modelId,
  });

  /// Identity of the pick inside a template: the same model id on two
  /// providers is two options.
  String get key => '$downstreamId\u0000$modelId';
}

/// What a template is missing when the user's models can't make it.
enum AliasTemplateNeed {
  /// No provider exposes a chat model at all.
  provider,

  /// Only one provider has models, so nothing can back anything else up.
  providers,

  /// No cheap model sits beside the strongest one.
  cheap,

  /// No single model is served by two or more providers.
  shared,
}

/// One template as the user's models make it right now.
class AliasTemplate {
  final AliasTemplateKind kind;

  /// The input model id the group is created under. Clients request this.
  final String inputModelId;

  /// The options, in priority order.
  final List<AliasTemplatePick> picks;

  final AliasRouteMode routeMode;

  /// Non-null when the template can't be made; [picks] is then empty.
  final AliasTemplateNeed? need;

  /// The provider or model [need] names, when the message mentions one.
  final String needOf;

  const AliasTemplate({
    required this.kind,
    required this.inputModelId,
    required this.picks,
    required this.routeMode,
    this.need,
    this.needOf = '',
  });

  bool get available => need == null && picks.isNotEmpty;
}

/// Words of a model id that isn't an agent's chat model: it draws, speaks,
/// listens, embeds or searches rather than answering a turn.
final _nonChat = RegExp(
  r'embed|rerank|image|imagen|dall-e|tts|whisper|audio|realtime|transcribe'
  r'|moderation|ocr|veo|sora|speech|research|guard|computer-use',
);

/// Words of a cheap model's id; [_tinyWords] those of one too small to be
/// trusted with an agent's turn when a larger cheap one is there. A size in
/// billions ("9b") is small up to 72b and tiny up to 15b. Words, not parts of
/// one: "gemini" is no "mini".
const _smallWords = [
  'mini',
  'nano',
  'flash',
  'haiku',
  'lite',
  'small',
  'air',
  'turbo',
  'fast',
  'instant',
  'tiny',
  'highspeed',
];
const _tinyWords = ['nano', 'lite', 'tiny'];
final _sizeWord = RegExp(r'^(\d+(?:\.\d+)?)b$');
final _versionToken = RegExp(r'^[a-z]*(\d+(?:\.\d+)?)o?$');
final _idSeparators = RegExp(r'[^a-z0-9.]+');

/// A model of the user's providers with what a template weighs it by.
class _Rated {
  final Downstream provider;
  final String modelId;
  final bool small;
  final bool tiny;
  final double version;

  const _Rated({
    required this.provider,
    required this.modelId,
    required this.small,
    required this.tiny,
    required this.version,
  });

  AliasTemplatePick get pick => AliasTemplatePick(
    downstreamId: provider.id,
    providerName: providerLabel(provider),
    modelId: modelId,
  );
}

/// The provider's display name, falling back to its id so a nameless
/// downstream never produces a blank message.
String providerLabel(Downstream d) => d.name.trim().isEmpty ? d.id : d.name;

/// How small a model's id says it is: small, and tiny.
(bool, bool) _sizeOf(String model) {
  var small = false;
  var tiny = false;
  for (final word in model.toLowerCase().split(_idSeparators)) {
    if (word.isEmpty) continue;
    final size = _sizeWord.firstMatch(word);
    if (size != null) {
      final billions = double.tryParse(size.group(1)!) ?? 0;
      if (billions > 0) {
        if (billions <= 72) small = true;
        if (billions <= 15) tiny = true;
      }
      continue;
    }
    if (_smallWords.contains(word)) small = true;
    if (_tinyWords.contains(word)) tiny = true;
  }
  return (small, tiny);
}

/// The generation number a model id carries ("gpt-5" → 5, "gemini-3.5-flash"
/// → 3.5), 0 when the id names none. Size tokens ("27b") and date stamps are
/// skipped: they say how big or when, not how new.
double _versionOf(String model) {
  for (final word in model.toLowerCase().split(_idSeparators)) {
    if (word.isEmpty) continue;
    if (_sizeWord.hasMatch(word)) continue;
    final match = _versionToken.firstMatch(word);
    if (match == null) continue;
    final value = double.tryParse(match.group(1)!) ?? 0;
    if (value > 0 && value < 100) return value;
  }
  return 0;
}

/// A model's id without a router's vendor before it: "openai/gpt-6" → "gpt-6".
String _bareModel(String model) =>
    model.substring(model.lastIndexOf('/') + 1).toLowerCase();

/// The chat models the user's enabled providers serve.
List<_Rated> _ratedModels(List<Downstream> downstreams) {
  final out = <_Rated>[];
  for (final provider in downstreams) {
    if (!provider.isEnabled) continue;
    for (final modelId in provider.outputModelIds) {
      final id = modelId.trim();
      if (id.isEmpty) continue;
      if (_nonChat.hasMatch(id.toLowerCase())) continue;
      final (small, tiny) = _sizeOf(id);
      out.add(
        _Rated(
          provider: provider,
          modelId: id,
          small: small,
          tiny: tiny,
          version: _versionOf(id),
        ),
      );
    }
  }
  return out;
}

/// Strongest first: not a small model, then the newest generation, then the
/// id itself so the order is stable between rebuilds.
int _byStrength(_Rated a, _Rated b) {
  var c = (a.small ? 1 : 0).compareTo(b.small ? 1 : 0);
  if (c != 0) return c;
  c = (a.tiny ? 1 : 0).compareTo(b.tiny ? 1 : 0);
  if (c != 0) return c;
  c = b.version.compareTo(a.version);
  if (c != 0) return c;
  return a.modelId.compareTo(b.modelId);
}

/// Best cheap model first: the able ones before the tiny ones, then newest.
int _byCheap(_Rated a, _Rated b) {
  var c = (a.tiny ? 1 : 0).compareTo(b.tiny ? 1 : 0);
  if (c != 0) return c;
  c = b.version.compareTo(a.version);
  if (c != 0) return c;
  return a.modelId.compareTo(b.modelId);
}

/// The three templates as the user's models make them now.
List<AliasTemplate> buildAliasTemplates(List<Downstream> downstreams) {
  final rated = _ratedModels(downstreams);
  final strong = [...rated]..sort(_byStrength);
  return [_steady(strong), _even(strong), _thrifty(rated, strong)];
}

AliasTemplate _unavailable(
  AliasTemplateKind kind,
  String inputModelId,
  AliasRouteMode routeMode,
  AliasTemplateNeed need, {
  String of = '',
}) => AliasTemplate(
  kind: kind,
  inputModelId: inputModelId,
  picks: const [],
  routeMode: routeMode,
  need: need,
  needOf: of,
);

/// Never stuck: the strongest model of each provider, up to three, each behind
/// the other, so one provider down or out of quota doesn't stop the agent.
AliasTemplate _steady(List<_Rated> strong) {
  const kind = AliasTemplateKind.steady;
  const input = 'never-stuck';
  const mode = AliasRouteMode.fallback;
  if (strong.isEmpty) {
    return _unavailable(kind, input, mode, AliasTemplateNeed.provider);
  }
  final seen = <String>{};
  final picks = <AliasTemplatePick>[];
  for (final model in strong) {
    if (picks.length == 3) break;
    if (seen.add(model.provider.id)) picks.add(model.pick);
  }
  if (picks.length < 2) {
    return _unavailable(
      kind,
      input,
      mode,
      AliasTemplateNeed.providers,
      of: providerLabel(strong.first.provider),
    );
  }
  return AliasTemplate(
    kind: kind,
    inputModelId: input,
    picks: picks,
    routeMode: mode,
  );
}

/// Spread evenly: the strongest model, taken in turn over every provider that
/// serves it, up to four.
AliasTemplate _even(List<_Rated> strong) {
  const kind = AliasTemplateKind.even;
  const mode = AliasRouteMode.loadBalance;
  if (strong.isEmpty) {
    return _unavailable(
      kind,
      'spread-evenly',
      mode,
      AliasTemplateNeed.provider,
    );
  }
  final best = strong.first;
  final bare = _bareModel(best.modelId);
  final seen = <String>{};
  final picks = <AliasTemplatePick>[];
  for (final model in strong) {
    if (picks.length == 4) break;
    if (_bareModel(model.modelId) != bare) continue;
    if (seen.add(model.provider.id)) picks.add(model.pick);
  }
  if (picks.length < 2) {
    return _unavailable(
      kind,
      bare,
      mode,
      AliasTemplateNeed.shared,
      of: best.modelId,
    );
  }
  return AliasTemplate(
    kind: kind,
    inputModelId: bare,
    picks: picks,
    routeMode: mode,
  );
}

/// Cheap first: a cheap model first, a second cheap one from another provider
/// when there is one, the strongest last so a failing cheap model still gets an
/// answer.
AliasTemplate _thrifty(List<_Rated> rated, List<_Rated> strong) {
  const kind = AliasTemplateKind.thrifty;
  const input = 'cheap-first';
  const mode = AliasRouteMode.fallback;
  if (strong.isEmpty) {
    return _unavailable(kind, input, mode, AliasTemplateNeed.provider);
  }
  final best = strong.first;
  // Only a model its id says is small counts as cheap, and only beside a
  // strong model that isn't small itself — otherwise "cheap first" would just
  // be the strongest model twice.
  final cheap =
      rated
          .where(
            (m) =>
                m.small &&
                !best.small &&
                !(m.provider.id == best.provider.id &&
                    m.modelId == best.modelId),
          )
          .toList()
        ..sort(_byCheap);
  if (cheap.isEmpty) {
    return _unavailable(
      kind,
      input,
      mode,
      AliasTemplateNeed.cheap,
      of: best.modelId,
    );
  }
  final low = cheap.first;
  final picks = <AliasTemplatePick>[low.pick];
  // A second cheap model from another provider, before the dear one: a model
  // that fails on one provider for what was asked likely fails on the next too.
  for (final other in cheap) {
    if (other.provider.id == low.provider.id) continue;
    if (_bareModel(other.modelId) == _bareModel(low.modelId)) continue;
    picks.add(other.pick);
    break;
  }
  picks.add(best.pick);
  return AliasTemplate(
    kind: kind,
    inputModelId: input,
    picks: picks,
    routeMode: mode,
  );
}
