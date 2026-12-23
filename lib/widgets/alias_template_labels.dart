import '../l10n/app_localizations.dart';
import '../models/alias_template.dart';

/// Localized name of a template.
///
/// The wire-side identifiers are the enum spelling (`steady`, `even`,
/// `thrifty`); only the copy is translated, so it lives beside the card that
/// renders it — the same split magpie's `TPL` table makes.
String aliasTemplateName(AppLocalizations l10n, AliasTemplateKind kind) =>
    switch (kind) {
      AliasTemplateKind.steady => l10n.aliasTemplateSteadyName,
      AliasTemplateKind.even => l10n.aliasTemplateEvenName,
      AliasTemplateKind.thrifty => l10n.aliasTemplateThriftyName,
    };

/// What a template does, in the user's language.
String aliasTemplateDescription(
  AppLocalizations l10n,
  AliasTemplateKind kind,
) => switch (kind) {
  AliasTemplateKind.steady => l10n.aliasTemplateSteadyDescription,
  AliasTemplateKind.even => l10n.aliasTemplateEvenDescription,
  AliasTemplateKind.thrifty => l10n.aliasTemplateThriftyDescription,
};

/// What a template the user's models can't make is missing.
String aliasTemplateNeedMessage(
  AppLocalizations l10n,
  AliasTemplate template,
) => switch (template.need) {
  AliasTemplateNeed.provider => l10n.aliasTemplateNeedProvider,
  AliasTemplateNeed.providers => l10n.aliasTemplateNeedProviders(
    template.needOf,
  ),
  AliasTemplateNeed.cheap => l10n.aliasTemplateNeedCheap(template.needOf),
  AliasTemplateNeed.shared => l10n.aliasTemplateNeedShared(template.needOf),
  null => '',
};
