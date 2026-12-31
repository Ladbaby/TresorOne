import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh'),
  ];

  /// No description provided for @aboutBuildInformation.
  ///
  /// In en, this message translates to:
  /// **'Build Information'**
  String get aboutBuildInformation;

  /// No description provided for @aboutConnectedDaemon.
  ///
  /// In en, this message translates to:
  /// **'Connected Daemon'**
  String get aboutConnectedDaemon;

  /// No description provided for @aboutDaemonBuildTimeLabel.
  ///
  /// In en, this message translates to:
  /// **'Daemon build time'**
  String get aboutDaemonBuildTimeLabel;

  /// No description provided for @aboutDaemonVersionLabel.
  ///
  /// In en, this message translates to:
  /// **'Daemon version'**
  String get aboutDaemonVersionLabel;

  /// No description provided for @aboutEndpointLabel.
  ///
  /// In en, this message translates to:
  /// **'Endpoint'**
  String get aboutEndpointLabel;

  /// No description provided for @aboutLicenseNotice.
  ///
  /// In en, this message translates to:
  /// **'Built with Flutter. TresorOne is licensed under MIT.'**
  String get aboutLicenseNotice;

  /// No description provided for @aboutLinks.
  ///
  /// In en, this message translates to:
  /// **'Links'**
  String get aboutLinks;

  /// No description provided for @aboutNoDaemonConnected.
  ///
  /// In en, this message translates to:
  /// **'No daemon connected'**
  String get aboutNoDaemonConnected;

  /// No description provided for @aboutProviderDialectsLabel.
  ///
  /// In en, this message translates to:
  /// **'Provider dialects'**
  String get aboutProviderDialectsLabel;

  /// No description provided for @aboutRoutingLabel.
  ///
  /// In en, this message translates to:
  /// **'Routing'**
  String get aboutRoutingLabel;

  /// No description provided for @aboutSdkLabel.
  ///
  /// In en, this message translates to:
  /// **'SDK'**
  String get aboutSdkLabel;

  /// No description provided for @aboutStateManagementLabel.
  ///
  /// In en, this message translates to:
  /// **'State Management'**
  String get aboutStateManagementLabel;

  /// No description provided for @aboutTagline.
  ///
  /// In en, this message translates to:
  /// **'Cross-platform client for Tresor LLM gateway'**
  String get aboutTagline;

  /// No description provided for @aboutTresorGithub.
  ///
  /// In en, this message translates to:
  /// **'Tresor on GitHub'**
  String get aboutTresorGithub;

  /// No description provided for @aboutTresorOneGithub.
  ///
  /// In en, this message translates to:
  /// **'TresorOne on GitHub'**
  String get aboutTresorOneGithub;

  /// No description provided for @aboutUnknownUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Unknown / unavailable'**
  String get aboutUnknownUnavailable;

  /// No description provided for @aboutVersion.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String aboutVersion(String version);

  /// No description provided for @actionCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get actionCancel;

  /// No description provided for @actionClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get actionClose;

  /// No description provided for @actionConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get actionConfirm;

  /// No description provided for @actionCreate.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get actionCreate;

  /// No description provided for @actionDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get actionDelete;

  /// No description provided for @actionDismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get actionDismiss;

  /// No description provided for @actionEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get actionEdit;

  /// No description provided for @actionRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get actionRefresh;

  /// No description provided for @actionRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get actionRetry;

  /// No description provided for @actionSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get actionSave;

  /// No description provided for @aliasAddGroupTooltip.
  ///
  /// In en, this message translates to:
  /// **'Add alias group'**
  String get aliasAddGroupTooltip;

  /// No description provided for @aliasAddToGroup.
  ///
  /// In en, this message translates to:
  /// **'Add to Group'**
  String get aliasAddToGroup;

  /// No description provided for @aliasAddedToGroup.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Added 1 alias to group \"{inputModelId}\"} other{Added {count} aliases to group \"{inputModelId}\"}}'**
  String aliasAddedToGroup(int count, String inputModelId);

  /// No description provided for @aliasAlreadyInGroup.
  ///
  /// In en, this message translates to:
  /// **'Already in group (hidden): {names}'**
  String aliasAlreadyInGroup(String names);

  /// No description provided for @aliasAnnouncedAddName.
  ///
  /// In en, this message translates to:
  /// **'Add Name'**
  String get aliasAnnouncedAddName;

  /// No description provided for @aliasAnnouncedDuplicateError.
  ///
  /// In en, this message translates to:
  /// **'\"{raw}\" is already in the list'**
  String aliasAnnouncedDuplicateError(String raw);

  /// No description provided for @aliasAnnouncedEmptyError.
  ///
  /// In en, this message translates to:
  /// **'Name must not be empty'**
  String get aliasAnnouncedEmptyError;

  /// No description provided for @aliasAnnouncedHint.
  ///
  /// In en, this message translates to:
  /// **'Type an announced name'**
  String get aliasAnnouncedHint;

  /// No description provided for @aliasAnnouncedLabel.
  ///
  /// In en, this message translates to:
  /// **'(Optional) Announced names'**
  String get aliasAnnouncedLabel;

  /// No description provided for @aliasAnnouncedTooltip.
  ///
  /// In en, this message translates to:
  /// **'The regex pattern will not appear in LLM Apps\' \"Fetch Available Models\" results (i.e., /v1/models results). Instead, you can specify concrete model IDs here that will appear in available models. (e.g., regex pattern \"claude-sonnet.*\" is not discoverable, but its announced names \"claude-sonnet-4-6\" and \"claude-sonnet-5\" are discoverable.)  Each name must match the regex pattern above, and must not collide with existing provider model IDs or other aliases.'**
  String get aliasAnnouncedTooltip;

  /// No description provided for @aliasAnnouncedUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to update announced names: {error}'**
  String aliasAnnouncedUpdateFailed(String error);

  /// No description provided for @aliasCardActiveUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Configured active • target unavailable'**
  String get aliasCardActiveUnavailable;

  /// No description provided for @aliasCardSelected.
  ///
  /// In en, this message translates to:
  /// **'Selected'**
  String get aliasCardSelected;

  /// No description provided for @aliasCardTapToSelect.
  ///
  /// In en, this message translates to:
  /// **'Tap to select'**
  String get aliasCardTapToSelect;

  /// No description provided for @aliasCardTargetUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Target unavailable'**
  String get aliasCardTargetUnavailable;

  /// No description provided for @aliasCreatedFor.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Created 1 alias for \"{inputModelId}\"} other{Created {count} aliases for \"{inputModelId}\"}}'**
  String aliasCreatedFor(int count, String inputModelId);

  /// No description provided for @aliasDeleteAliasMessage.
  ///
  /// In en, this message translates to:
  /// **'Delete alias \"{outputModelId}\" for \"{inputModelId}\"?'**
  String aliasDeleteAliasMessage(String outputModelId, String inputModelId);

  /// No description provided for @aliasDeleteAliasTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete Alias'**
  String get aliasDeleteAliasTitle;

  /// No description provided for @aliasDeleteGroupConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete Group'**
  String get aliasDeleteGroupConfirm;

  /// No description provided for @aliasDeleteGroupMessage.
  ///
  /// In en, this message translates to:
  /// **'Delete all aliases for input model \"{inputModelId}\"? This cannot be undone.'**
  String aliasDeleteGroupMessage(String inputModelId);

  /// No description provided for @aliasDeleteGroupTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete Group'**
  String get aliasDeleteGroupTitle;

  /// No description provided for @aliasDeleteGroupTooltip.
  ///
  /// In en, this message translates to:
  /// **'Delete group'**
  String get aliasDeleteGroupTooltip;

  /// No description provided for @aliasDisabledSuffix.
  ///
  /// In en, this message translates to:
  /// **' (disabled)'**
  String get aliasDisabledSuffix;

  /// No description provided for @aliasEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Create your first alias group to map input models to providers.'**
  String get aliasEmptyMessage;

  /// No description provided for @aliasEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No aliases yet'**
  String get aliasEmptyTitle;

  /// No description provided for @aliasErrorLoading.
  ///
  /// In en, this message translates to:
  /// **'Error loading aliases'**
  String get aliasErrorLoading;

  /// No description provided for @aliasGraphFailedToNext.
  ///
  /// In en, this message translates to:
  /// **'failed → try next'**
  String get aliasGraphFailedToNext;

  /// No description provided for @aliasGraphNoOptions.
  ///
  /// In en, this message translates to:
  /// **'This group has no options yet'**
  String get aliasGraphNoOptions;

  /// No description provided for @aliasGraphPillLabel.
  ///
  /// In en, this message translates to:
  /// **'ALIAS'**
  String get aliasGraphPillLabel;

  /// No description provided for @aliasGraphStageDefault.
  ///
  /// In en, this message translates to:
  /// **'Tap an option to choose it. Every request goes there.'**
  String get aliasGraphStageDefault;

  /// No description provided for @aliasGraphStageFallback.
  ///
  /// In en, this message translates to:
  /// **'Try each option in order until one answers.'**
  String get aliasGraphStageFallback;

  /// No description provided for @aliasGraphStageLoadBalance.
  ///
  /// In en, this message translates to:
  /// **'Requests spread across all model options.'**
  String get aliasGraphStageLoadBalance;

  /// No description provided for @aliasInputHintPlain.
  ///
  /// In en, this message translates to:
  /// **'e.g. gpt-4, claude-sonnet-4-20250514'**
  String get aliasInputHintPlain;

  /// No description provided for @aliasInputHintRegex.
  ///
  /// In en, this message translates to:
  /// **'e.g. claude-opus.*, gpt-.*'**
  String get aliasInputHintRegex;

  /// No description provided for @aliasInputModelField.
  ///
  /// In en, this message translates to:
  /// **'Input Model ID'**
  String get aliasInputModelField;

  /// No description provided for @aliasInputModelHelp.
  ///
  /// In en, this message translates to:
  /// **'Model name requested by client apps. Resolution checks an active non-regex exact alias first, then a directly registered provider model, then a regex alias or its announced name. A broad catch-all regex does not override an exact provider model, even when its group is ordered earlier. Disabled providers are unavailable; the daemon owns routing resolution.'**
  String get aliasInputModelHelp;

  /// No description provided for @aliasInputModelPrefilled.
  ///
  /// In en, this message translates to:
  /// **'Pre-filled from the group'**
  String get aliasInputModelPrefilled;

  /// No description provided for @aliasInputModelSubtitle.
  ///
  /// In en, this message translates to:
  /// **'The model name clients request'**
  String get aliasInputModelSubtitle;

  /// No description provided for @aliasInputModelTitle.
  ///
  /// In en, this message translates to:
  /// **'Input Model'**
  String get aliasInputModelTitle;

  /// No description provided for @aliasInputRequired.
  ///
  /// In en, this message translates to:
  /// **'Input model ID is required'**
  String get aliasInputRequired;

  /// No description provided for @aliasInvalidRegex.
  ///
  /// In en, this message translates to:
  /// **'Invalid regular expression'**
  String get aliasInvalidRegex;

  /// No description provided for @aliasListHelp.
  ///
  /// In en, this message translates to:
  /// **'Change the actual model in use for client apps. e.g., In order to let Claude Code (the client app) use Deepseek V4 Flash (the provider\'s model), create a new alias group named \'claude.*\', enable regex pattern such that it matches \'claude-opus\', \'claude-sonnet\', and \'claude-haiku\', then add \'deepseek-v4-flash\' in output model IDs.'**
  String get aliasListHelp;

  /// No description provided for @aliasMoveDown.
  ///
  /// In en, this message translates to:
  /// **'Move down {modelId}'**
  String aliasMoveDown(String modelId);

  /// No description provided for @aliasMoveUp.
  ///
  /// In en, this message translates to:
  /// **'Move up {modelId}'**
  String aliasMoveUp(String modelId);

  /// No description provided for @aliasNewAlias.
  ///
  /// In en, this message translates to:
  /// **'New Alias'**
  String get aliasNewAlias;

  /// No description provided for @aliasNoProvidersMessage.
  ///
  /// In en, this message translates to:
  /// **'Create a provider first before adding aliases.'**
  String get aliasNoProvidersMessage;

  /// No description provided for @aliasNoProvidersTitle.
  ///
  /// In en, this message translates to:
  /// **'No providers configured'**
  String get aliasNoProvidersTitle;

  /// No description provided for @aliasOptionButton.
  ///
  /// In en, this message translates to:
  /// **'Option'**
  String get aliasOptionButton;

  /// No description provided for @aliasOptionsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 option} other{{count} options}}'**
  String aliasOptionsCount(int count);

  /// No description provided for @aliasOutputHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. gpt-4o, claude-sonnet-4-20250514'**
  String get aliasOutputHint;

  /// No description provided for @aliasOutputModelSubtitle.
  ///
  /// In en, this message translates to:
  /// **'The model ID used when calling this provider'**
  String get aliasOutputModelSubtitle;

  /// No description provided for @aliasOutputModelTitle.
  ///
  /// In en, this message translates to:
  /// **'Output Model ID'**
  String get aliasOutputModelTitle;

  /// No description provided for @aliasOutputModelTooltip.
  ///
  /// In en, this message translates to:
  /// **'Model(s) you actually want to use, from the provider. Tresor will route requests to the selected provider model instead.'**
  String get aliasOutputModelTooltip;

  /// No description provided for @aliasOutputRequired.
  ///
  /// In en, this message translates to:
  /// **'Output model ID is required'**
  String get aliasOutputRequired;

  /// No description provided for @aliasPriority.
  ///
  /// In en, this message translates to:
  /// **'Priority {index}'**
  String aliasPriority(int index);

  /// No description provided for @aliasProviderSection.
  ///
  /// In en, this message translates to:
  /// **'Provider'**
  String get aliasProviderSection;

  /// No description provided for @aliasProviderUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Selected provider is unavailable or disabled'**
  String get aliasProviderUnavailable;

  /// No description provided for @aliasRegexPattern.
  ///
  /// In en, this message translates to:
  /// **'Regex Pattern'**
  String get aliasRegexPattern;

  /// No description provided for @aliasRegexPatternSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Treat the input model ID as a regular expression that matches whole model families (RE2 syntax).'**
  String get aliasRegexPatternSubtitle;

  /// No description provided for @aliasRegexPill.
  ///
  /// In en, this message translates to:
  /// **'regex'**
  String get aliasRegexPill;

  /// No description provided for @aliasRouteModeDefault.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get aliasRouteModeDefault;

  /// No description provided for @aliasRouteModeFallback.
  ///
  /// In en, this message translates to:
  /// **'Fallback'**
  String get aliasRouteModeFallback;

  /// No description provided for @aliasRouteModeLoadBalance.
  ///
  /// In en, this message translates to:
  /// **'Load Balance'**
  String get aliasRouteModeLoadBalance;

  /// No description provided for @aliasRoutingLabel.
  ///
  /// In en, this message translates to:
  /// **'Routing'**
  String get aliasRoutingLabel;

  /// No description provided for @aliasRoutingModeFor.
  ///
  /// In en, this message translates to:
  /// **'Routing mode for {inputModelId}'**
  String aliasRoutingModeFor(String inputModelId);

  /// No description provided for @aliasSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Save failed: {error}'**
  String aliasSaveFailed(String error);

  /// No description provided for @aliasSaveRoutingFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save routing: {error}'**
  String aliasSaveRoutingFailed(String error);

  /// No description provided for @aliasSelectModelsAbove.
  ///
  /// In en, this message translates to:
  /// **'Select one or more models above'**
  String get aliasSelectModelsAbove;

  /// No description provided for @aliasSelectProvider.
  ///
  /// In en, this message translates to:
  /// **'Select a provider'**
  String get aliasSelectProvider;

  /// No description provided for @aliasSelectProviderRequired.
  ///
  /// In en, this message translates to:
  /// **'Please select a provider'**
  String get aliasSelectProviderRequired;

  /// No description provided for @aliasSelectedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} selected: {names}'**
  String aliasSelectedCount(int count, String names);

  /// No description provided for @aliasTemplateAdded.
  ///
  /// In en, this message translates to:
  /// **'Added alias group \"{name}\"'**
  String aliasTemplateAdded(String name);

  /// No description provided for @aliasTemplateEditFirst.
  ///
  /// In en, this message translates to:
  /// **'Edit first'**
  String get aliasTemplateEditFirst;

  /// No description provided for @aliasTemplateEvenDescription.
  ///
  /// In en, this message translates to:
  /// **'The strongest model, taken in turn over every provider that serves it'**
  String get aliasTemplateEvenDescription;

  /// No description provided for @aliasTemplateEvenName.
  ///
  /// In en, this message translates to:
  /// **'Spread evenly'**
  String get aliasTemplateEvenName;

  /// No description provided for @aliasTemplateFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not add alias template: {error}'**
  String aliasTemplateFailed(String error);

  /// No description provided for @aliasTemplateIntro.
  ///
  /// In en, this message translates to:
  /// **'Start from an alias template: made of your own models, added in a click'**
  String get aliasTemplateIntro;

  /// No description provided for @aliasTemplateRemoveOption.
  ///
  /// In en, this message translates to:
  /// **'Remove {modelId} from this template'**
  String aliasTemplateRemoveOption(String modelId);

  /// No description provided for @aliasTemplateNeedCheap.
  ///
  /// In en, this message translates to:
  /// **'Needs a model cheap beside {name}'**
  String aliasTemplateNeedCheap(String name);

  /// No description provided for @aliasTemplateNeedProvider.
  ///
  /// In en, this message translates to:
  /// **'Add a provider first'**
  String get aliasTemplateNeedProvider;

  /// No description provided for @aliasTemplateNeedProviders.
  ///
  /// In en, this message translates to:
  /// **'Needs models from two providers: {name} is the only one'**
  String aliasTemplateNeedProviders(String name);

  /// No description provided for @aliasTemplateNeedShared.
  ///
  /// In en, this message translates to:
  /// **'Needs one model from two providers: {name} is the only one that serves it'**
  String aliasTemplateNeedShared(String name);

  /// No description provided for @aliasTemplateSteadyDescription.
  ///
  /// In en, this message translates to:
  /// **'The strongest model of each provider, each behind the other: one down doesn\'t stop the agent'**
  String get aliasTemplateSteadyDescription;

  /// No description provided for @aliasTemplateSteadyName.
  ///
  /// In en, this message translates to:
  /// **'Never stuck'**
  String get aliasTemplateSteadyName;

  /// No description provided for @aliasTemplateThriftyDescription.
  ///
  /// In en, this message translates to:
  /// **'A cheap model first, the strongest behind it'**
  String get aliasTemplateThriftyDescription;

  /// No description provided for @aliasTemplateThriftyName.
  ///
  /// In en, this message translates to:
  /// **'Cheap first'**
  String get aliasTemplateThriftyName;

  /// No description provided for @aliasViewCards.
  ///
  /// In en, this message translates to:
  /// **'Cards'**
  String get aliasViewCards;

  /// No description provided for @aliasViewGraph.
  ///
  /// In en, this message translates to:
  /// **'Routing graph'**
  String get aliasViewGraph;

  /// No description provided for @appNotFoundBody.
  ///
  /// In en, this message translates to:
  /// **'Page not found'**
  String get appNotFoundBody;

  /// No description provided for @appNotFoundTitle.
  ///
  /// In en, this message translates to:
  /// **'Not Found'**
  String get appNotFoundTitle;

  /// Product name shown in the window title.
  ///
  /// In en, this message translates to:
  /// **'TresorOne'**
  String get appTitle;

  /// No description provided for @catalogCategoryOfficial.
  ///
  /// In en, this message translates to:
  /// **'Official'**
  String get catalogCategoryOfficial;

  /// No description provided for @catalogCategoryOthers.
  ///
  /// In en, this message translates to:
  /// **'Others'**
  String get catalogCategoryOthers;

  /// No description provided for @catalogCategorySelfHosted.
  ///
  /// In en, this message translates to:
  /// **'Self-hosted'**
  String get catalogCategorySelfHosted;

  /// No description provided for @catalogClearSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get catalogClearSearch;

  /// No description provided for @catalogEndpointFor.
  ///
  /// In en, this message translates to:
  /// **'Endpoint for {name}'**
  String catalogEndpointFor(String name);

  /// No description provided for @catalogIndexEmpty.
  ///
  /// In en, this message translates to:
  /// **'The provider index is empty. Pull down to read it again.'**
  String get catalogIndexEmpty;

  /// No description provided for @catalogInstall.
  ///
  /// In en, this message translates to:
  /// **'Install'**
  String get catalogInstall;

  /// No description provided for @catalogInstallFailed.
  ///
  /// In en, this message translates to:
  /// **'Install failed: {error}'**
  String catalogInstallFailed(String error);

  /// No description provided for @catalogInstallPluginsMessage.
  ///
  /// In en, this message translates to:
  /// **'{name} includes plugins — executable code that runs inside your daemon to shape requests. Install them?\n\nIf you decline, the provider is still created but its plugin bindings are skipped and reported afterwards.'**
  String catalogInstallPluginsMessage(String name);

  /// No description provided for @catalogInstallPluginsTitle.
  ///
  /// In en, this message translates to:
  /// **'Install plugin code?'**
  String get catalogInstallPluginsTitle;

  /// No description provided for @catalogInstallWithPlugins.
  ///
  /// In en, this message translates to:
  /// **'Install with plugins'**
  String get catalogInstallWithPlugins;

  /// No description provided for @catalogInstallWithoutPlugins.
  ///
  /// In en, this message translates to:
  /// **'Install without plugins'**
  String get catalogInstallWithoutPlugins;

  /// No description provided for @catalogInstalledWithSkips.
  ///
  /// In en, this message translates to:
  /// **'{name} was added, but some parts were skipped: {conflicts}'**
  String catalogInstalledWithSkips(String name, String conflicts);

  /// No description provided for @catalogNoMatch.
  ///
  /// In en, this message translates to:
  /// **'No provider matches “{query}”.'**
  String catalogNoMatch(String query);

  /// No description provided for @catalogNoProvidersToShow.
  ///
  /// In en, this message translates to:
  /// **'No providers to show'**
  String get catalogNoProvidersToShow;

  /// No description provided for @catalogNotConnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get catalogNotConnected;

  /// No description provided for @catalogNotConnectedMessage.
  ///
  /// In en, this message translates to:
  /// **'Connect to a daemon to browse provider profiles.'**
  String get catalogNotConnectedMessage;

  /// No description provided for @catalogSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search providers'**
  String get catalogSearchHint;

  /// No description provided for @catalogTitle.
  ///
  /// In en, this message translates to:
  /// **'Provider catalog'**
  String get catalogTitle;

  /// No description provided for @catalogUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Provider catalog not available'**
  String get catalogUnavailable;

  /// No description provided for @catalogUnavailableMessage.
  ///
  /// In en, this message translates to:
  /// **'This daemon build does not serve provider profiles. Add a provider from the Providers tab instead.'**
  String get catalogUnavailableMessage;

  /// No description provided for @connectActionRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get connectActionRemove;

  /// No description provided for @connectConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get connectConnect;

  /// No description provided for @connectConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting…'**
  String get connectConnecting;

  /// No description provided for @connectConnectionFailed.
  ///
  /// In en, this message translates to:
  /// **'Connection failed. Please check your credentials.'**
  String get connectConnectionFailed;

  /// No description provided for @connectEndpointHint.
  ///
  /// In en, this message translates to:
  /// **'http://127.0.0.1:11510'**
  String get connectEndpointHint;

  /// No description provided for @connectEndpointInvalidUrl.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid URL'**
  String get connectEndpointInvalidUrl;

  /// No description provided for @connectEndpointLabel.
  ///
  /// In en, this message translates to:
  /// **'Endpoint'**
  String get connectEndpointLabel;

  /// No description provided for @connectEndpointMustIncludeHost.
  ///
  /// In en, this message translates to:
  /// **'Endpoint must include a host'**
  String get connectEndpointMustIncludeHost;

  /// No description provided for @connectEndpointMustStartHttp.
  ///
  /// In en, this message translates to:
  /// **'Endpoint must start with http:// or https://'**
  String get connectEndpointMustStartHttp;

  /// No description provided for @connectEndpointRequired.
  ///
  /// In en, this message translates to:
  /// **'Endpoint is required'**
  String get connectEndpointRequired;

  /// No description provided for @connectHidePassword.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get connectHidePassword;

  /// No description provided for @connectInvalidEndpoint.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid endpoint (e.g. http://host:port)'**
  String get connectInvalidEndpoint;

  /// No description provided for @connectLlmGatewayAdmin.
  ///
  /// In en, this message translates to:
  /// **'LLM Gateway Admin'**
  String get connectLlmGatewayAdmin;

  /// No description provided for @connectLocalMode.
  ///
  /// In en, this message translates to:
  /// **'Local Mode'**
  String get connectLocalMode;

  /// No description provided for @connectLocalModeDescription.
  ///
  /// In en, this message translates to:
  /// **'Download and run Tresor locally with automatic setup. No configuration required.'**
  String get connectLocalModeDescription;

  /// No description provided for @connectModeAdvanced.
  ///
  /// In en, this message translates to:
  /// **'Advanced'**
  String get connectModeAdvanced;

  /// No description provided for @connectModeDefault.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get connectModeDefault;

  /// No description provided for @connectPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'Optional unless required by server'**
  String get connectPasswordHint;

  /// No description provided for @connectPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get connectPasswordLabel;

  /// No description provided for @connectRemoteConnection.
  ///
  /// In en, this message translates to:
  /// **'Remote Connection'**
  String get connectRemoteConnection;

  /// No description provided for @connectRemoteConnectionDescription.
  ///
  /// In en, this message translates to:
  /// **'Connect to a Tresor daemon running on another machine.'**
  String get connectRemoteConnectionDescription;

  /// No description provided for @connectRemoveRemoteMessage.
  ///
  /// In en, this message translates to:
  /// **'Remove \"{name}\" from known remotes?'**
  String connectRemoveRemoteMessage(String name);

  /// No description provided for @connectRemoveRemoteTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove Remote'**
  String get connectRemoveRemoteTitle;

  /// No description provided for @connectResumingLastConnection.
  ///
  /// In en, this message translates to:
  /// **'Resuming last connection…'**
  String get connectResumingLastConnection;

  /// No description provided for @connectSavedPasswordUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Saved password unavailable. Please re-enter and click Connect.'**
  String get connectSavedPasswordUnavailable;

  /// No description provided for @connectSettingUp.
  ///
  /// In en, this message translates to:
  /// **'Setting up…'**
  String get connectSettingUp;

  /// No description provided for @connectShowPassword.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get connectShowPassword;

  /// No description provided for @connectStartLocalMode.
  ///
  /// In en, this message translates to:
  /// **'Start Local Mode'**
  String get connectStartLocalMode;

  /// No description provided for @dashActionSwitch.
  ///
  /// In en, this message translates to:
  /// **'Switch'**
  String get dashActionSwitch;

  /// No description provided for @dashConnectionLost.
  ///
  /// In en, this message translates to:
  /// **'Connection lost. Tap to reconnect.'**
  String get dashConnectionLost;

  /// No description provided for @dashLocalModeTooltip.
  ///
  /// In en, this message translates to:
  /// **'Local mode'**
  String get dashLocalModeTooltip;

  /// No description provided for @dashModeLabel.
  ///
  /// In en, this message translates to:
  /// **'Mode'**
  String get dashModeLabel;

  /// No description provided for @dashModeLocal.
  ///
  /// In en, this message translates to:
  /// **'Local'**
  String get dashModeLocal;

  /// No description provided for @dashModeRemote.
  ///
  /// In en, this message translates to:
  /// **'Remote'**
  String get dashModeRemote;

  /// No description provided for @dashReconnect.
  ///
  /// In en, this message translates to:
  /// **'Reconnect'**
  String get dashReconnect;

  /// No description provided for @dashReconnecting.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting…'**
  String get dashReconnecting;

  /// No description provided for @dashRemoteModeTooltip.
  ///
  /// In en, this message translates to:
  /// **'Remote mode'**
  String get dashRemoteModeTooltip;

  /// No description provided for @dashSwitchRemoteConnectionMessage.
  ///
  /// In en, this message translates to:
  /// **'This will disconnect from the current remote. Are you sure?'**
  String get dashSwitchRemoteConnectionMessage;

  /// No description provided for @dashSwitchRemoteConnectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Switch Remote Connection'**
  String get dashSwitchRemoteConnectionTitle;

  /// No description provided for @dashSwitchToLocalModeMessage.
  ///
  /// In en, this message translates to:
  /// **'This will disconnect from the current remote and start a local Tresor daemon. Are you sure?'**
  String get dashSwitchToLocalModeMessage;

  /// No description provided for @dashSwitchToLocalModeTitle.
  ///
  /// In en, this message translates to:
  /// **'Switch to Local Mode'**
  String get dashSwitchToLocalModeTitle;

  /// No description provided for @dashSwitchToRemoteModeMessage.
  ///
  /// In en, this message translates to:
  /// **'This will stop the local Tresor daemon. Are you sure?'**
  String get dashSwitchToRemoteModeMessage;

  /// No description provided for @dashSwitchToRemoteModeTitle.
  ///
  /// In en, this message translates to:
  /// **'Switch to Remote Mode'**
  String get dashSwitchToRemoteModeTitle;

  /// No description provided for @downstreamAddCustomHeaders.
  ///
  /// In en, this message translates to:
  /// **'Add custom headers'**
  String get downstreamAddCustomHeaders;

  /// No description provided for @downstreamAddFailed.
  ///
  /// In en, this message translates to:
  /// **'Add failed: {error}'**
  String downstreamAddFailed(String error);

  /// No description provided for @downstreamAddModel.
  ///
  /// In en, this message translates to:
  /// **'Add Model'**
  String get downstreamAddModel;

  /// No description provided for @downstreamAddModelHint.
  ///
  /// In en, this message translates to:
  /// **'Add model ID (e.g. gpt-4, claude-3-opus)'**
  String get downstreamAddModelHint;

  /// No description provided for @downstreamAddProvider.
  ///
  /// In en, this message translates to:
  /// **'Add Provider'**
  String get downstreamAddProvider;

  /// No description provided for @downstreamApiFormatsTooltip.
  ///
  /// In en, this message translates to:
  /// **'Which protocols this provider accepts (Claude models use \'Anthropic\', OpenAI uses \'OpenAI Responses\', llama.cpp accepts both \'OpenAI\' and \'Anthropic\').'**
  String get downstreamApiFormatsTooltip;

  /// No description provided for @downstreamApiHostTooltip.
  ///
  /// In en, this message translates to:
  /// **'Endpoint of the provider\'s API. Don\'t need to include \'/v1\' or \'/v1beta\' at tail.'**
  String get downstreamApiHostTooltip;

  /// No description provided for @downstreamApiKeyCleared.
  ///
  /// In en, this message translates to:
  /// **'API key cleared'**
  String get downstreamApiKeyCleared;

  /// No description provided for @downstreamApiKeyMissingHint.
  ///
  /// In en, this message translates to:
  /// **'No API key set — type one to add'**
  String get downstreamApiKeyMissingHint;

  /// No description provided for @downstreamApiKeySaved.
  ///
  /// In en, this message translates to:
  /// **'API key saved'**
  String get downstreamApiKeySaved;

  /// No description provided for @downstreamApiKeySavedHint.
  ///
  /// In en, this message translates to:
  /// **'••••••••••••••••••••••••  (saved — type to replace)'**
  String get downstreamApiKeySavedHint;

  /// No description provided for @downstreamApiKeyTooltip.
  ///
  /// In en, this message translates to:
  /// **'Authentication credential for this provider. Click the eye to reveal the saved value; type a new value to replace it.'**
  String get downstreamApiKeyTooltip;

  /// No description provided for @downstreamAuthModeApiKey.
  ///
  /// In en, this message translates to:
  /// **'API key'**
  String get downstreamAuthModeApiKey;

  /// No description provided for @downstreamAuthModeOauth.
  ///
  /// In en, this message translates to:
  /// **'OAuth'**
  String get downstreamAuthModeOauth;

  /// No description provided for @downstreamAuthNotSaved.
  ///
  /// In en, this message translates to:
  /// **'Authentication not saved: {error}'**
  String downstreamAuthNotSaved(String error);

  /// No description provided for @downstreamAuthenticationTooltip.
  ///
  /// In en, this message translates to:
  /// **'Whether the provider is authenticated using API key or OAuth. e.g., Deepseek is API key, while ChatGPT subscription is OAuth. '**
  String get downstreamAuthenticationTooltip;

  /// No description provided for @downstreamBaseUrlEmpty.
  ///
  /// In en, this message translates to:
  /// **'Base URL cannot be empty'**
  String get downstreamBaseUrlEmpty;

  /// No description provided for @downstreamBaseUrlUpdated.
  ///
  /// In en, this message translates to:
  /// **'Base URL updated'**
  String get downstreamBaseUrlUpdated;

  /// No description provided for @downstreamChipOff.
  ///
  /// In en, this message translates to:
  /// **'OFF'**
  String get downstreamChipOff;

  /// No description provided for @downstreamChipOn.
  ///
  /// In en, this message translates to:
  /// **'ON'**
  String get downstreamChipOn;

  /// No description provided for @downstreamClearCancelled.
  ///
  /// In en, this message translates to:
  /// **'Connection or provider changed; clear cancelled.'**
  String get downstreamClearCancelled;

  /// No description provided for @downstreamClearFailed.
  ///
  /// In en, this message translates to:
  /// **'Clear failed: {error}'**
  String downstreamClearFailed(String error);

  /// No description provided for @downstreamClearKeyConfirm.
  ///
  /// In en, this message translates to:
  /// **'Clear key'**
  String get downstreamClearKeyConfirm;

  /// No description provided for @downstreamClearKeyMessage.
  ///
  /// In en, this message translates to:
  /// **'Remove the credential for {name}? Requests requiring this key will fail until you save a replacement.'**
  String downstreamClearKeyMessage(String name);

  /// No description provided for @downstreamClearKeyTitle.
  ///
  /// In en, this message translates to:
  /// **'Clear saved API key?'**
  String get downstreamClearKeyTitle;

  /// No description provided for @downstreamClearSavedKey.
  ///
  /// In en, this message translates to:
  /// **'Clear saved key'**
  String get downstreamClearSavedKey;

  /// No description provided for @downstreamConnectToEditKey.
  ///
  /// In en, this message translates to:
  /// **'Connect to edit this key.'**
  String get downstreamConnectToEditKey;

  /// No description provided for @downstreamConnectionChangedReopen.
  ///
  /// In en, this message translates to:
  /// **'Provider or connection changed; reopen authentication settings.'**
  String get downstreamConnectionChangedReopen;

  /// No description provided for @downstreamCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied \"{value}\"'**
  String downstreamCopied(String value);

  /// No description provided for @downstreamCopyFailed.
  ///
  /// In en, this message translates to:
  /// **'Copy failed: {error}'**
  String downstreamCopyFailed(String error);

  /// No description provided for @downstreamCopyRequestPath.
  ///
  /// In en, this message translates to:
  /// **'Copy request path'**
  String get downstreamCopyRequestPath;

  /// No description provided for @downstreamCopyUrl.
  ///
  /// In en, this message translates to:
  /// **'Copy URL'**
  String get downstreamCopyUrl;

  /// No description provided for @downstreamCustomHeadersTooltip.
  ///
  /// In en, this message translates to:
  /// **'Extra HTTP headers sent with every request to this provider. Values can be fixed text, a claim copied from the OAuth token, or a template over this machine’s platform.'**
  String get downstreamCustomHeadersTooltip;

  /// No description provided for @downstreamCustomHeadersTooltipShort.
  ///
  /// In en, this message translates to:
  /// **'Extra HTTP headers sent with every request to this provider.'**
  String get downstreamCustomHeadersTooltipShort;

  /// No description provided for @downstreamDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to delete: {error}'**
  String downstreamDeleteFailed(String error);

  /// No description provided for @downstreamDeleteMessage.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete \"{name}\"? This action cannot be undone.'**
  String downstreamDeleteMessage(String name);

  /// No description provided for @downstreamDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete Provider'**
  String get downstreamDeleteTitle;

  /// No description provided for @downstreamDeleted.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" deleted'**
  String downstreamDeleted(String name);

  /// No description provided for @downstreamDetailTitle.
  ///
  /// In en, this message translates to:
  /// **'Provider'**
  String get downstreamDetailTitle;

  /// No description provided for @downstreamDisableProvider.
  ///
  /// In en, this message translates to:
  /// **'Disable provider'**
  String get downstreamDisableProvider;

  /// No description provided for @downstreamDisabledBanner.
  ///
  /// In en, this message translates to:
  /// **'This provider is disabled and unavailable for gateway routing. '**
  String get downstreamDisabledBanner;

  /// No description provided for @downstreamDisabledName.
  ///
  /// In en, this message translates to:
  /// **'{name} (disabled)'**
  String downstreamDisabledName(String name);

  /// No description provided for @downstreamEditCustomHeaders.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Edit 1 custom header} other{Edit {count} custom headers}}'**
  String downstreamEditCustomHeaders(int count);

  /// No description provided for @downstreamEditorClosed.
  ///
  /// In en, this message translates to:
  /// **'Authentication editor closed.'**
  String get downstreamEditorClosed;

  /// No description provided for @downstreamEmptyNoMatch.
  ///
  /// In en, this message translates to:
  /// **'No providers match \"{query}\".'**
  String downstreamEmptyNoMatch(String query);

  /// No description provided for @downstreamEmptyNone.
  ///
  /// In en, this message translates to:
  /// **'No providers yet. Click Fetch Providers below.'**
  String get downstreamEmptyNone;

  /// No description provided for @downstreamEnableProvider.
  ///
  /// In en, this message translates to:
  /// **'Enable provider'**
  String get downstreamEnableProvider;

  /// No description provided for @downstreamErrorLoading.
  ///
  /// In en, this message translates to:
  /// **'Error loading providers'**
  String get downstreamErrorLoading;

  /// No description provided for @downstreamFetchFailed.
  ///
  /// In en, this message translates to:
  /// **'Fetch failed: {error}'**
  String downstreamFetchFailed(String error);

  /// No description provided for @downstreamFetchModels.
  ///
  /// In en, this message translates to:
  /// **'Fetch Models'**
  String get downstreamFetchModels;

  /// No description provided for @downstreamFetchProviders.
  ///
  /// In en, this message translates to:
  /// **'Fetch Providers'**
  String get downstreamFetchProviders;

  /// No description provided for @downstreamFetching.
  ///
  /// In en, this message translates to:
  /// **'Fetching…'**
  String get downstreamFetching;

  /// No description provided for @downstreamFormatChangeFailed.
  ///
  /// In en, this message translates to:
  /// **'Format change failed: {error}'**
  String downstreamFormatChangeFailed(String error);

  /// No description provided for @downstreamHeadersNotSaved.
  ///
  /// In en, this message translates to:
  /// **'Headers not saved: {error}'**
  String downstreamHeadersNotSaved(String error);

  /// No description provided for @downstreamHideKey.
  ///
  /// In en, this message translates to:
  /// **'Hide key'**
  String get downstreamHideKey;

  /// No description provided for @downstreamHostHint.
  ///
  /// In en, this message translates to:
  /// **'https://api.example.com'**
  String get downstreamHostHint;

  /// No description provided for @downstreamInvalidUrl.
  ///
  /// In en, this message translates to:
  /// **'Must be a valid URL (include http:// or https://)'**
  String get downstreamInvalidUrl;

  /// No description provided for @downstreamListHelp.
  ///
  /// In en, this message translates to:
  /// **'Manage the LLM providers and your API keys here (e.g., OpenAI, Claude, Deepseek).'**
  String get downstreamListHelp;

  /// No description provided for @downstreamLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load provider: {error}'**
  String downstreamLoadFailed(String error);

  /// No description provided for @downstreamModelAdded.
  ///
  /// In en, this message translates to:
  /// **'Added {id}'**
  String downstreamModelAdded(String id);

  /// No description provided for @downstreamModelRemoved.
  ///
  /// In en, this message translates to:
  /// **'Removed {modelId}'**
  String downstreamModelRemoved(String modelId);

  /// No description provided for @downstreamModelsCount.
  ///
  /// In en, this message translates to:
  /// **'MODELS ({count})'**
  String downstreamModelsCount(int count);

  /// No description provided for @downstreamModelsHelp.
  ///
  /// In en, this message translates to:
  /// **'Model IDs client apps can access through this provider. Click \"Add Model\" or \"Fetch Models\", or × on a chip to remove it.'**
  String get downstreamModelsHelp;

  /// No description provided for @downstreamNameHint.
  ///
  /// In en, this message translates to:
  /// **'Provider name'**
  String get downstreamNameHint;

  /// No description provided for @downstreamNewApiKeyLabel.
  ///
  /// In en, this message translates to:
  /// **'New API key'**
  String get downstreamNewApiKeyLabel;

  /// No description provided for @downstreamNewProviderName.
  ///
  /// In en, this message translates to:
  /// **'New Provider'**
  String get downstreamNewProviderName;

  /// No description provided for @downstreamNoKeyYet.
  ///
  /// In en, this message translates to:
  /// **'No API key set yet — type one to add'**
  String get downstreamNoKeyYet;

  /// No description provided for @downstreamNoModelsConfigured.
  ///
  /// In en, this message translates to:
  /// **'No models configured. Click \"Add Model\" or \"Fetch Models\".'**
  String get downstreamNoModelsConfigured;

  /// No description provided for @downstreamNotFound.
  ///
  /// In en, this message translates to:
  /// **'Provider not found'**
  String get downstreamNotFound;

  /// No description provided for @downstreamOverrideCleared.
  ///
  /// In en, this message translates to:
  /// **'Override cleared'**
  String get downstreamOverrideCleared;

  /// No description provided for @downstreamOverrideSaved.
  ///
  /// In en, this message translates to:
  /// **'Override saved'**
  String get downstreamOverrideSaved;

  /// No description provided for @downstreamPathSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Path save failed: {error}'**
  String downstreamPathSaveFailed(String error);

  /// No description provided for @downstreamPerFormatPathsTooltip.
  ///
  /// In en, this message translates to:
  /// **'Per-format URL + Path will determine the request\'s destination. Leave blank to use each API format\'s default path.'**
  String get downstreamPerFormatPathsTooltip;

  /// No description provided for @downstreamPerFormatUrlsTooltip.
  ///
  /// In en, this message translates to:
  /// **'Override the base URL for specific API formats. Some providers (e.g. DeepSeek) serve Anthropic requests at a sub-path of their base URL. Leave blank to fall back to the base URL above.'**
  String get downstreamPerFormatUrlsTooltip;

  /// No description provided for @downstreamPickFormatsFirst.
  ///
  /// In en, this message translates to:
  /// **'Pick API formats above to configure per-format URLs.'**
  String get downstreamPickFormatsFirst;

  /// No description provided for @downstreamRemoveFailed.
  ///
  /// In en, this message translates to:
  /// **'Remove failed: {error}'**
  String downstreamRemoveFailed(String error);

  /// No description provided for @downstreamRemoveModelConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get downstreamRemoveModelConfirm;

  /// No description provided for @downstreamRemoveModelMessage.
  ///
  /// In en, this message translates to:
  /// **'Remove \"{modelId}\" from this provider on the server?'**
  String downstreamRemoveModelMessage(String modelId);

  /// No description provided for @downstreamRemoveModelTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove model'**
  String get downstreamRemoveModelTitle;

  /// No description provided for @downstreamRenameFailed.
  ///
  /// In en, this message translates to:
  /// **'Rename failed: {error}'**
  String downstreamRenameFailed(String error);

  /// No description provided for @downstreamRenamed.
  ///
  /// In en, this message translates to:
  /// **'Renamed to \"{name}\"'**
  String downstreamRenamed(String name);

  /// No description provided for @downstreamRevealFailed.
  ///
  /// In en, this message translates to:
  /// **'Reveal failed: {error}'**
  String downstreamRevealFailed(String error);

  /// No description provided for @downstreamRevealKey.
  ///
  /// In en, this message translates to:
  /// **'Reveal saved key'**
  String get downstreamRevealKey;

  /// No description provided for @downstreamRowDisabled.
  ///
  /// In en, this message translates to:
  /// **'Provider disabled — select to manage'**
  String get downstreamRowDisabled;

  /// No description provided for @downstreamRowEnabled.
  ///
  /// In en, this message translates to:
  /// **'Provider enabled'**
  String get downstreamRowEnabled;

  /// No description provided for @downstreamSaveApiKeyMode.
  ///
  /// In en, this message translates to:
  /// **'Save API-key mode'**
  String get downstreamSaveApiKeyMode;

  /// No description provided for @downstreamSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Save failed: {error}'**
  String downstreamSaveFailed(String error);

  /// No description provided for @downstreamSaveHeaders.
  ///
  /// In en, this message translates to:
  /// **'Save headers'**
  String get downstreamSaveHeaders;

  /// No description provided for @downstreamSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search providers…'**
  String get downstreamSearchHint;

  /// No description provided for @downstreamSectionAdvancedRequest.
  ///
  /// In en, this message translates to:
  /// **'ADVANCED REQUEST'**
  String get downstreamSectionAdvancedRequest;

  /// No description provided for @downstreamSectionApiFormats.
  ///
  /// In en, this message translates to:
  /// **'API FORMATS'**
  String get downstreamSectionApiFormats;

  /// No description provided for @downstreamSectionApiHost.
  ///
  /// In en, this message translates to:
  /// **'API HOST'**
  String get downstreamSectionApiHost;

  /// No description provided for @downstreamSectionApiKey.
  ///
  /// In en, this message translates to:
  /// **'API KEY'**
  String get downstreamSectionApiKey;

  /// No description provided for @downstreamSectionAuthentication.
  ///
  /// In en, this message translates to:
  /// **'AUTHENTICATION'**
  String get downstreamSectionAuthentication;

  /// No description provided for @downstreamSectionCustomHeaders.
  ///
  /// In en, this message translates to:
  /// **'CUSTOM HEADERS'**
  String get downstreamSectionCustomHeaders;

  /// No description provided for @downstreamSectionPerFormatPaths.
  ///
  /// In en, this message translates to:
  /// **'PER-FORMAT REQUEST PATHS'**
  String get downstreamSectionPerFormatPaths;

  /// No description provided for @downstreamSectionPerFormatUrls.
  ///
  /// In en, this message translates to:
  /// **'PER-FORMAT URLS'**
  String get downstreamSectionPerFormatUrls;

  /// No description provided for @downstreamSelectToView.
  ///
  /// In en, this message translates to:
  /// **'Select a provider to view details'**
  String get downstreamSelectToView;

  /// No description provided for @downstreamServerReturnedNoKey.
  ///
  /// In en, this message translates to:
  /// **'Server returned no key'**
  String get downstreamServerReturnedNoKey;

  /// No description provided for @downstreamSwitchToApiKeyMessage.
  ///
  /// In en, this message translates to:
  /// **'Saving replaces the OAuth recipe. Leave the key empty only for a public provider. This does not preserve OAuth authentication.'**
  String get downstreamSwitchToApiKeyMessage;

  /// No description provided for @downstreamSwitchToApiKeyTitle.
  ///
  /// In en, this message translates to:
  /// **'Switch to API-key authentication?'**
  String get downstreamSwitchToApiKeyTitle;

  /// No description provided for @downstreamToggleFailed.
  ///
  /// In en, this message translates to:
  /// **'Toggle failed: {error}'**
  String downstreamToggleFailed(String error);

  /// No description provided for @fetchAddFailedRetry.
  ///
  /// In en, this message translates to:
  /// **'Add failed: {error}\nTap + to retry.'**
  String fetchAddFailedRetry(String error);

  /// No description provided for @fetchAddToProvider.
  ///
  /// In en, this message translates to:
  /// **'Add to this provider'**
  String get fetchAddToProvider;

  /// No description provided for @fetchAddedBadge.
  ///
  /// In en, this message translates to:
  /// **'{count} added'**
  String fetchAddedBadge(int count);

  /// No description provided for @fetchAddedPill.
  ///
  /// In en, this message translates to:
  /// **'Added'**
  String get fetchAddedPill;

  /// No description provided for @fetchConnectionChanged.
  ///
  /// In en, this message translates to:
  /// **'Connection changed or unavailable. Close this picker and fetch models again. Already-sent additions may still complete on the original daemon.'**
  String get fetchConnectionChanged;

  /// No description provided for @fetchEmptyState.
  ///
  /// In en, this message translates to:
  /// **'No models returned by the provider.'**
  String get fetchEmptyState;

  /// No description provided for @fetchNoModelsToShow.
  ///
  /// In en, this message translates to:
  /// **'No models to show'**
  String get fetchNoModelsToShow;

  /// No description provided for @fetchSubtitleAdded.
  ///
  /// In en, this message translates to:
  /// **'{total} found · {newlyAdded} added this session'**
  String fetchSubtitleAdded(int total, int newlyAdded);

  /// No description provided for @fetchSubtitleAlready.
  ///
  /// In en, this message translates to:
  /// **'{total} found · {alreadyPresent} already on this downstream'**
  String fetchSubtitleAlready(int total, int alreadyPresent);

  /// No description provided for @fetchSubtitleFound.
  ///
  /// In en, this message translates to:
  /// **'{total} found from upstream'**
  String fetchSubtitleFound(int total);

  /// No description provided for @fetchTitle.
  ///
  /// In en, this message translates to:
  /// **'Fetch Models from Provider'**
  String get fetchTitle;

  /// No description provided for @getStartedTitle.
  ///
  /// In en, this message translates to:
  /// **'Get started'**
  String get getStartedTitle;

  /// No description provided for @getStartedProgress.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total} done'**
  String getStartedProgress(int done, int total);

  /// No description provided for @getStartedHide.
  ///
  /// In en, this message translates to:
  /// **'Hide Get started'**
  String get getStartedHide;

  /// No description provided for @getStartedDoneLabel.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get getStartedDoneLabel;

  /// No description provided for @getStartedStepSourceTitle.
  ///
  /// In en, this message translates to:
  /// **'Add a model source'**
  String get getStartedStepSourceTitle;

  /// No description provided for @getStartedStepSourceBody.
  ///
  /// In en, this message translates to:
  /// **'A provider, a subscription you already pay for, or an API key'**
  String get getStartedStepSourceBody;

  /// No description provided for @getStartedStepSourceDone.
  ///
  /// In en, this message translates to:
  /// **'{n} models ready to use'**
  String getStartedStepSourceDone(int n);

  /// No description provided for @getStartedAddProvider.
  ///
  /// In en, this message translates to:
  /// **'Add provider'**
  String get getStartedAddProvider;

  /// No description provided for @getStartedStepAppsTitle.
  ///
  /// In en, this message translates to:
  /// **'Configure LLM Apps'**
  String get getStartedStepAppsTitle;

  /// No description provided for @getStartedStepAppsBody.
  ///
  /// In en, this message translates to:
  /// **'Point the LLM apps installed on this machine at this gateway'**
  String get getStartedStepAppsBody;

  /// No description provided for @getStartedStepAppsAction.
  ///
  /// In en, this message translates to:
  /// **'Open LLM Apps'**
  String get getStartedStepAppsAction;

  /// No description provided for @getStartedStepAliasTitle.
  ///
  /// In en, this message translates to:
  /// **'Set up alias (optional)'**
  String get getStartedStepAliasTitle;

  /// No description provided for @getStartedStepAliasBody.
  ///
  /// In en, this message translates to:
  /// **'Route requests across providers, or fall back when a model fails'**
  String get getStartedStepAliasBody;

  /// No description provided for @getStartedStepAliasAction.
  ///
  /// In en, this message translates to:
  /// **'Open Aliases'**
  String get getStartedStepAliasAction;

  /// No description provided for @headerAvailableVars.
  ///
  /// In en, this message translates to:
  /// **'Available variables: {vars}'**
  String headerAvailableVars(String vars);

  /// No description provided for @headerClaimPathHelp.
  ///
  /// In en, this message translates to:
  /// **'Read from the access token: a dotted claim route, or a single name found at any depth.'**
  String get headerClaimPathHelp;

  /// No description provided for @headerDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate header: {name}'**
  String headerDuplicate(String name);

  /// No description provided for @headerEnterNameOrRemove.
  ///
  /// In en, this message translates to:
  /// **'Enter a header name or remove the row.'**
  String get headerEnterNameOrRemove;

  /// No description provided for @headerFormFromClaim.
  ///
  /// In en, this message translates to:
  /// **'Token claim'**
  String get headerFormFromClaim;

  /// No description provided for @headerFormInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid — edit or remove'**
  String get headerFormInvalid;

  /// No description provided for @headerFormLiteral.
  ///
  /// In en, this message translates to:
  /// **'Literal'**
  String get headerFormLiteral;

  /// No description provided for @headerFormTemplate.
  ///
  /// In en, this message translates to:
  /// **'Template'**
  String get headerFormTemplate;

  /// No description provided for @headerHintClaimPath.
  ///
  /// In en, this message translates to:
  /// **'Claim path, e.g. auth.tenant_id'**
  String get headerHintClaimPath;

  /// Example custom header value. The placeholders receive the literal variable braces, e.g. {os}, so the hint shows the template syntax.
  ///
  /// In en, this message translates to:
  /// **'e.g. pi ({os} {os_release}; {arch})'**
  String headerHintTemplate(String os, String os_release, String arch);

  /// No description provided for @headerHintUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Unsupported value'**
  String get headerHintUnsupported;

  /// No description provided for @headerInvalidHelp.
  ///
  /// In en, this message translates to:
  /// **'This value does not match a supported form. Replace it or remove the header before saving.'**
  String get headerInvalidHelp;

  /// No description provided for @headerName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get headerName;

  /// No description provided for @headerRemoveTooltip.
  ///
  /// In en, this message translates to:
  /// **'Remove header'**
  String get headerRemoveTooltip;

  /// No description provided for @headerValue.
  ///
  /// In en, this message translates to:
  /// **'Value'**
  String get headerValue;

  /// No description provided for @inspectImageDecodeError.
  ///
  /// In en, this message translates to:
  /// **'image data could not be decoded'**
  String get inspectImageDecodeError;

  /// No description provided for @inspectImageDecodeFailed.
  ///
  /// In en, this message translates to:
  /// **'(image — {reason})'**
  String inspectImageDecodeFailed(String reason);

  /// No description provided for @inspectImageKilobytes.
  ///
  /// In en, this message translates to:
  /// **'{size} KB'**
  String inspectImageKilobytes(int size);

  /// No description provided for @inspectImageNoData.
  ///
  /// In en, this message translates to:
  /// **'(image — no image data in this part)'**
  String get inspectImageNoData;

  /// No description provided for @inspectImageNoDataShort.
  ///
  /// In en, this message translates to:
  /// **'no data'**
  String get inspectImageNoDataShort;

  /// No description provided for @inspectImagePixelSize.
  ///
  /// In en, this message translates to:
  /// **'{width} × {height} px · {size}'**
  String inspectImagePixelSize(int width, int height, String size);

  /// No description provided for @inspectImageSemanticLabel.
  ///
  /// In en, this message translates to:
  /// **'Inline image from captured payload'**
  String get inspectImageSemanticLabel;

  /// No description provided for @inspectImageUndecodable.
  ///
  /// In en, this message translates to:
  /// **'cannot decode'**
  String get inspectImageUndecodable;

  /// No description provided for @inspectImageViewFullSize.
  ///
  /// In en, this message translates to:
  /// **'View full size'**
  String get inspectImageViewFullSize;

  /// No description provided for @inspectMarkdownCopyAll.
  ///
  /// In en, this message translates to:
  /// **'Copy complete source'**
  String get inspectMarkdownCopyAll;

  /// No description provided for @inspectMarkdownNextPage.
  ///
  /// In en, this message translates to:
  /// **'Next page'**
  String get inspectMarkdownNextPage;

  /// No description provided for @inspectMarkdownPreviousPage.
  ///
  /// In en, this message translates to:
  /// **'Previous page'**
  String get inspectMarkdownPreviousPage;

  /// No description provided for @languageChinese.
  ///
  /// In en, this message translates to:
  /// **'简体中文'**
  String get languageChinese;

  /// No description provided for @languageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @languageSystem.
  ///
  /// In en, this message translates to:
  /// **'Follow system'**
  String get languageSystem;

  /// No description provided for @languageTitle.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get languageTitle;

  /// No description provided for @localModeContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get localModeContinue;

  /// No description provided for @localModeDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading Tresor binary...'**
  String get localModeDownloading;

  /// No description provided for @localModeErrorBinaryNotFound.
  ///
  /// In en, this message translates to:
  /// **'Binary not found'**
  String get localModeErrorBinaryNotFound;

  /// No description provided for @localModeErrorDaemonFailedToStart.
  ///
  /// In en, this message translates to:
  /// **'Daemon failed to start'**
  String get localModeErrorDaemonFailedToStart;

  /// No description provided for @localModeErrorDownloadFailed.
  ///
  /// In en, this message translates to:
  /// **'Download failed'**
  String get localModeErrorDownloadFailed;

  /// No description provided for @localModeErrorFailedToStart.
  ///
  /// In en, this message translates to:
  /// **'Failed to start local mode'**
  String get localModeErrorFailedToStart;

  /// No description provided for @localModeErrorNoAvailablePort.
  ///
  /// In en, this message translates to:
  /// **'No available port found'**
  String get localModeErrorNoAvailablePort;

  /// No description provided for @localModeProcessOutput.
  ///
  /// In en, this message translates to:
  /// **'Process output:\n{output}'**
  String localModeProcessOutput(String output);

  /// No description provided for @localModeStartedSuccessfully.
  ///
  /// In en, this message translates to:
  /// **'Tresor daemon started successfully'**
  String get localModeStartedSuccessfully;

  /// No description provided for @localModeStarting.
  ///
  /// In en, this message translates to:
  /// **'Starting Tresor...'**
  String get localModeStarting;

  /// No description provided for @localModeWaitingForDaemon.
  ///
  /// In en, this message translates to:
  /// **'Waiting for daemon to become ready'**
  String get localModeWaitingForDaemon;

  /// No description provided for @logClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get logClear;

  /// No description provided for @logClearTooltip.
  ///
  /// In en, this message translates to:
  /// **'Clear log buffer'**
  String get logClearTooltip;

  /// No description provided for @logEntryCacheHit.
  ///
  /// In en, this message translates to:
  /// **'cache {percent}%'**
  String logEntryCacheHit(int percent);

  /// No description provided for @logEntryCacheTooltip.
  ///
  /// In en, this message translates to:
  /// **'Cache hit rate from the downstream\'s usage block. Anthropic uses cache_read_input_tokens over the total prompt; OpenAI/Gemini uses cached_tokens over input_tokens.'**
  String get logEntryCacheTooltip;

  /// No description provided for @logEntryCacheUnavailable.
  ///
  /// In en, this message translates to:
  /// **'cache N/A'**
  String get logEntryCacheUnavailable;

  /// No description provided for @logEntryErrorChip.
  ///
  /// In en, this message translates to:
  /// **'ERR: {reason}'**
  String logEntryErrorChip(String reason);

  /// No description provided for @logFilterHint.
  ///
  /// In en, this message translates to:
  /// **'Filter logs (model, path, provider, status, error)...'**
  String get logFilterHint;

  /// No description provided for @logInspectAvailableTools.
  ///
  /// In en, this message translates to:
  /// **'Available Tools ({count})'**
  String logInspectAvailableTools(int count);

  /// No description provided for @logInspectBackToLogs.
  ///
  /// In en, this message translates to:
  /// **'Back to Logs'**
  String get logInspectBackToLogs;

  /// No description provided for @logInspectCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get logInspectCopied;

  /// No description provided for @logInspectCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get logInspectCopy;

  /// No description provided for @logInspectCopyFullText.
  ///
  /// In en, this message translates to:
  /// **'Copy full text'**
  String get logInspectCopyFullText;

  /// No description provided for @logInspectDecodeSuffix.
  ///
  /// In en, this message translates to:
  /// **' token/s decode'**
  String get logInspectDecodeSuffix;

  /// No description provided for @logInspectEmptyBlock.
  ///
  /// In en, this message translates to:
  /// **'(empty)'**
  String get logInspectEmptyBlock;

  /// No description provided for @logInspectEmptyResult.
  ///
  /// In en, this message translates to:
  /// **'(empty result)'**
  String get logInspectEmptyResult;

  /// No description provided for @logInspectEventCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 event} other{{count} events}}'**
  String logInspectEventCount(int count);

  /// No description provided for @logInspectFlowTruncated.
  ///
  /// In en, this message translates to:
  /// **'Flow capture limit reached. Some payloads or later events were omitted; execution was not interrupted.'**
  String get logInspectFlowTruncated;

  /// No description provided for @logInspectHint.
  ///
  /// In en, this message translates to:
  /// **'Click to inspect raw request and response'**
  String get logInspectHint;

  /// No description provided for @logInspectIncompleteNotice.
  ///
  /// In en, this message translates to:
  /// **'SSE stream ended before completion. Reconstructed output is partial.'**
  String get logInspectIncompleteNotice;

  /// No description provided for @logInspectInputSchema.
  ///
  /// In en, this message translates to:
  /// **'Input schema'**
  String get logInspectInputSchema;

  /// No description provided for @logInspectIntegrationDetails.
  ///
  /// In en, this message translates to:
  /// **'Integration details'**
  String get logInspectIntegrationDetails;

  /// No description provided for @logInspectLabelRequest.
  ///
  /// In en, this message translates to:
  /// **'Request'**
  String get logInspectLabelRequest;

  /// No description provided for @logInspectLabelResponse.
  ///
  /// In en, this message translates to:
  /// **'Response'**
  String get logInspectLabelResponse;

  /// No description provided for @logInspectLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load: {message}'**
  String logInspectLoadFailed(String message);

  /// No description provided for @logInspectMetaCapturedAt.
  ///
  /// In en, this message translates to:
  /// **'Captured at'**
  String get logInspectMetaCapturedAt;

  /// No description provided for @logInspectMetaClientIp.
  ///
  /// In en, this message translates to:
  /// **'Client IP'**
  String get logInspectMetaClientIp;

  /// No description provided for @logInspectMetaMethod.
  ///
  /// In en, this message translates to:
  /// **'Method'**
  String get logInspectMetaMethod;

  /// No description provided for @logInspectMetaModel.
  ///
  /// In en, this message translates to:
  /// **'Model'**
  String get logInspectMetaModel;

  /// No description provided for @logInspectMetaPath.
  ///
  /// In en, this message translates to:
  /// **'Path'**
  String get logInspectMetaPath;

  /// No description provided for @logInspectMetaProvider.
  ///
  /// In en, this message translates to:
  /// **'Provider'**
  String get logInspectMetaProvider;

  /// No description provided for @logInspectMetaResolved.
  ///
  /// In en, this message translates to:
  /// **'Resolved'**
  String get logInspectMetaResolved;

  /// No description provided for @logInspectMetaStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get logInspectMetaStatus;

  /// No description provided for @logInspectMetaTask.
  ///
  /// In en, this message translates to:
  /// **'Task'**
  String get logInspectMetaTask;

  /// No description provided for @logInspectNextPage.
  ///
  /// In en, this message translates to:
  /// **'Next text page'**
  String get logInspectNextPage;

  /// No description provided for @logInspectNoBody.
  ///
  /// In en, this message translates to:
  /// **'(no body captured)'**
  String get logInspectNoBody;

  /// No description provided for @logInspectNoErrorDetail.
  ///
  /// In en, this message translates to:
  /// **'(no error detail captured)'**
  String get logInspectNoErrorDetail;

  /// No description provided for @logInspectNoEvents.
  ///
  /// In en, this message translates to:
  /// **'No generation events were captured for this execution.'**
  String get logInspectNoEvents;

  /// No description provided for @logInspectNoParsedContent.
  ///
  /// In en, this message translates to:
  /// **'No parsed content reconstructed. Showing raw.'**
  String get logInspectNoParsedContent;

  /// No description provided for @logInspectNoPayload.
  ///
  /// In en, this message translates to:
  /// **'No captured payload for this log entry.'**
  String get logInspectNoPayload;

  /// No description provided for @logInspectNoPayloadHint.
  ///
  /// In en, this message translates to:
  /// **'Either capture is disabled (Settings → Payload Capture), or this entry has aged out of the in-memory cache.'**
  String get logInspectNoPayloadHint;

  /// No description provided for @logInspectNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'N/A'**
  String get logInspectNotAvailable;

  /// No description provided for @logInspectPageOf.
  ///
  /// In en, this message translates to:
  /// **'Page {page} of {total}'**
  String logInspectPageOf(int page, int total);

  /// No description provided for @logInspectParserUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Parser unavailable for this body. Showing raw.'**
  String get logInspectParserUnavailable;

  /// No description provided for @logInspectPreviousPage.
  ///
  /// In en, this message translates to:
  /// **'Previous text page'**
  String get logInspectPreviousPage;

  /// No description provided for @logInspectRawClientRequest.
  ///
  /// In en, this message translates to:
  /// **'Raw client request (before plugins)'**
  String get logInspectRawClientRequest;

  /// No description provided for @logInspectRawClientResponse.
  ///
  /// In en, this message translates to:
  /// **'Raw client response'**
  String get logInspectRawClientResponse;

  /// No description provided for @logInspectRawProviderResponse.
  ///
  /// In en, this message translates to:
  /// **'Raw provider response (before plugins)'**
  String get logInspectRawProviderResponse;

  /// No description provided for @logInspectReload.
  ///
  /// In en, this message translates to:
  /// **'Reload'**
  String get logInspectReload;

  /// No description provided for @logInspectRenderMarkdown.
  ///
  /// In en, this message translates to:
  /// **'Render text blocks as Markdown'**
  String get logInspectRenderMarkdown;

  /// No description provided for @logInspectRequestFailed.
  ///
  /// In en, this message translates to:
  /// **'Request failed'**
  String get logInspectRequestFailed;

  /// No description provided for @logInspectRequestMetadata.
  ///
  /// In en, this message translates to:
  /// **'Request Metadata'**
  String get logInspectRequestMetadata;

  /// No description provided for @logInspectRequestParsed.
  ///
  /// In en, this message translates to:
  /// **'Request (parsed)'**
  String get logInspectRequestParsed;

  /// No description provided for @logInspectResponseParsed.
  ///
  /// In en, this message translates to:
  /// **'Response (parsed)'**
  String get logInspectResponseParsed;

  /// No description provided for @logInspectRound.
  ///
  /// In en, this message translates to:
  /// **'Round {number}'**
  String logInspectRound(int number);

  /// No description provided for @logInspectTabParsed.
  ///
  /// In en, this message translates to:
  /// **'Parsed'**
  String get logInspectTabParsed;

  /// No description provided for @logInspectTabRaw.
  ///
  /// In en, this message translates to:
  /// **'Raw'**
  String get logInspectTabRaw;

  /// No description provided for @logInspectThinking.
  ///
  /// In en, this message translates to:
  /// **'Thinking'**
  String get logInspectThinking;

  /// No description provided for @logInspectTitle.
  ///
  /// In en, this message translates to:
  /// **'Inspect Log #{id}'**
  String logInspectTitle(int id);

  /// No description provided for @logInspectToolCall.
  ///
  /// In en, this message translates to:
  /// **'Tool call: {name}'**
  String logInspectToolCall(String name);

  /// No description provided for @logInspectToolResult.
  ///
  /// In en, this message translates to:
  /// **'Tool result'**
  String get logInspectToolResult;

  /// No description provided for @logInspectToolResultError.
  ///
  /// In en, this message translates to:
  /// **'Tool result (error)'**
  String get logInspectToolResultError;

  /// No description provided for @logInspectToolResults.
  ///
  /// In en, this message translates to:
  /// **'Tool results ({count})'**
  String logInspectToolResults(int count);

  /// No description provided for @logInspectTruncated.
  ///
  /// In en, this message translates to:
  /// **'truncated'**
  String get logInspectTruncated;

  /// No description provided for @logInspectTruncatedNotice.
  ///
  /// In en, this message translates to:
  /// **'Captured body was truncated by the daemon. Raw payload is complete up to the buffer limit.'**
  String get logInspectTruncatedNotice;

  /// No description provided for @logInspectUnnamedTool.
  ///
  /// In en, this message translates to:
  /// **'(unnamed)'**
  String get logInspectUnnamedTool;

  /// No description provided for @logInspectUsageCached.
  ///
  /// In en, this message translates to:
  /// **'cached'**
  String get logInspectUsageCached;

  /// No description provided for @logInspectUsageIn.
  ///
  /// In en, this message translates to:
  /// **'in'**
  String get logInspectUsageIn;

  /// No description provided for @logInspectUsageOut.
  ///
  /// In en, this message translates to:
  /// **'out'**
  String get logInspectUsageOut;

  /// No description provided for @logInspectUsageTaskTotal.
  ///
  /// In en, this message translates to:
  /// **'Usage is a task total'**
  String get logInspectUsageTaskTotal;

  /// No description provided for @logLive.
  ///
  /// In en, this message translates to:
  /// **'Live'**
  String get logLive;

  /// No description provided for @logNoEntries.
  ///
  /// In en, this message translates to:
  /// **'No log entries'**
  String get logNoEntries;

  /// No description provided for @logNoEntriesFiltered.
  ///
  /// In en, this message translates to:
  /// **'No entries match the current filters'**
  String get logNoEntriesFiltered;

  /// No description provided for @logNoEntriesMessage.
  ///
  /// In en, this message translates to:
  /// **'Logs will appear here when requests are processed'**
  String get logNoEntriesMessage;

  /// No description provided for @logNotConnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get logNotConnected;

  /// No description provided for @logNotConnectedMessage.
  ///
  /// In en, this message translates to:
  /// **'Connect to a Tresor daemon to view logs'**
  String get logNotConnectedMessage;

  /// No description provided for @logOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get logOffline;

  /// No description provided for @logPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get logPause;

  /// No description provided for @logPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get logPaused;

  /// No description provided for @logResume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get logResume;

  /// No description provided for @navAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get navAbout;

  /// No description provided for @navAliases.
  ///
  /// In en, this message translates to:
  /// **'Aliases'**
  String get navAliases;

  /// No description provided for @navDashboard.
  ///
  /// In en, this message translates to:
  /// **'Dashboard'**
  String get navDashboard;

  /// No description provided for @navLogs.
  ///
  /// In en, this message translates to:
  /// **'Logs'**
  String get navLogs;

  /// No description provided for @navProviders.
  ///
  /// In en, this message translates to:
  /// **'Providers'**
  String get navProviders;

  /// No description provided for @navRules.
  ///
  /// In en, this message translates to:
  /// **'Rules'**
  String get navRules;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// No description provided for @nudgeAdded.
  ///
  /// In en, this message translates to:
  /// **'Added to alias group {modelId}'**
  String nudgeAdded(String modelId);

  /// No description provided for @nudgeCreateMessage.
  ///
  /// In en, this message translates to:
  /// **'Duplicated model name detected: \"{modelId}\" is also provided by {labels}.\n\nCreate an alias group \"{modelId}\" in Aliases tab?\n'**
  String nudgeCreateMessage(String labels, String modelId);

  /// No description provided for @nudgeCreateTitle.
  ///
  /// In en, this message translates to:
  /// **'Create alias group?'**
  String get nudgeCreateTitle;

  /// No description provided for @nudgeCreated.
  ///
  /// In en, this message translates to:
  /// **'Created alias group {modelId}'**
  String nudgeCreated(String modelId);

  /// No description provided for @nudgeExtendMessage.
  ///
  /// In en, this message translates to:
  /// **'Duplicated model name detected: {labels} also provides \"{modelId}\", but the alias group \"{modelId}\" does not include it yet\n\nAdd it as a new option to the alias group?'**
  String nudgeExtendMessage(String labels, String modelId);

  /// No description provided for @nudgeExtendTitle.
  ///
  /// In en, this message translates to:
  /// **'Add to alias group?'**
  String get nudgeExtendTitle;

  /// No description provided for @nudgeUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Alias group not updated: {error}'**
  String nudgeUpdateFailed(String error);

  /// No description provided for @oauthAllowedHostsHelp.
  ///
  /// In en, this message translates to:
  /// **'Leave empty to allow any host. An OAuth endpoint outside this list is rejected when the recipe is saved.'**
  String get oauthAllowedHostsHelp;

  /// No description provided for @oauthAllowedHostsHint.
  ///
  /// In en, this message translates to:
  /// **'one host per line, *.example.com allowed'**
  String get oauthAllowedHostsHint;

  /// No description provided for @oauthAllowedHostsLabel.
  ///
  /// In en, this message translates to:
  /// **'Allowed endpoint hosts'**
  String get oauthAllowedHostsLabel;

  /// No description provided for @oauthAuthCodeRequires.
  ///
  /// In en, this message translates to:
  /// **'Auth-code flow requires authorization_url and token_url, or discovery_url.'**
  String get oauthAuthCodeRequires;

  /// No description provided for @oauthBrowserNotOpened.
  ///
  /// In en, this message translates to:
  /// **'Could not open the system browser. Use the displayed login URL.'**
  String get oauthBrowserNotOpened;

  /// No description provided for @oauthChooseFlow.
  ///
  /// In en, this message translates to:
  /// **'Choose auth_code or device flow.'**
  String get oauthChooseFlow;

  /// No description provided for @oauthClientSecretLabel.
  ///
  /// In en, this message translates to:
  /// **'Client Secret'**
  String get oauthClientSecretLabel;

  /// No description provided for @oauthConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get oauthConnect;

  /// No description provided for @oauthConnectToManage.
  ///
  /// In en, this message translates to:
  /// **'Connect to a daemon to manage provider OAuth.'**
  String get oauthConnectToManage;

  /// No description provided for @oauthConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get oauthConnected;

  /// No description provided for @oauthConnectedDevice.
  ///
  /// In en, this message translates to:
  /// **'Connected via device code'**
  String get oauthConnectedDevice;

  /// No description provided for @oauthCopyDeviceCode.
  ///
  /// In en, this message translates to:
  /// **'Copy device code'**
  String get oauthCopyDeviceCode;

  /// No description provided for @oauthDeviceCode.
  ///
  /// In en, this message translates to:
  /// **'Device code: {code}'**
  String oauthDeviceCode(String code);

  /// No description provided for @oauthDeviceRequires.
  ///
  /// In en, this message translates to:
  /// **'Device flow requires device_auth_url and device_token_url. Supply token_url too when the provider exchanges a code.'**
  String get oauthDeviceRequires;

  /// No description provided for @oauthDialogIntro.
  ///
  /// In en, this message translates to:
  /// **'Draft only. Save the complete recipe before login. Scopes use a JSON array; extra_authorize_params uses a JSON object of strings. A custom header value is a bare string, or one of the from_claim / template / literal object forms. Unknown recipe fields are retained.'**
  String get oauthDialogIntro;

  /// No description provided for @oauthDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit OAuth recipe'**
  String get oauthDialogTitle;

  /// No description provided for @oauthDisconnectConfirm.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get oauthDisconnectConfirm;

  /// No description provided for @oauthDisconnectFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not disconnect provider OAuth: {error}'**
  String oauthDisconnectFailed(String error);

  /// No description provided for @oauthDisconnectMessage.
  ///
  /// In en, this message translates to:
  /// **'This removes the daemon’s provider token and reverts this provider to API-key authentication.'**
  String get oauthDisconnectMessage;

  /// No description provided for @oauthDisconnectTitle.
  ///
  /// In en, this message translates to:
  /// **'Disconnect provider OAuth?'**
  String get oauthDisconnectTitle;

  /// No description provided for @oauthDuplicateName.
  ///
  /// In en, this message translates to:
  /// **'Duplicate name: {key}'**
  String oauthDuplicateName(String key);

  /// No description provided for @oauthEnterNameOrRemove.
  ///
  /// In en, this message translates to:
  /// **'Enter a name or remove the empty row.'**
  String get oauthEnterNameOrRemove;

  /// No description provided for @oauthEnterNewSecret.
  ///
  /// In en, this message translates to:
  /// **'Enter a new client secret.'**
  String get oauthEnterNewSecret;

  /// No description provided for @oauthExtraAuthorizeParams.
  ///
  /// In en, this message translates to:
  /// **'Extra Authorize Params'**
  String get oauthExtraAuthorizeParams;

  /// No description provided for @oauthExtraParamsInvalid.
  ///
  /// In en, this message translates to:
  /// **'extra_authorize_params must contain nonempty keys and string values.'**
  String get oauthExtraParamsInvalid;

  /// No description provided for @oauthFieldAbsoluteUrl.
  ///
  /// In en, this message translates to:
  /// **'{field} must be an absolute HTTP(S) URL without credentials or a fragment.'**
  String oauthFieldAbsoluteUrl(String field);

  /// No description provided for @oauthFieldAuthorizationUrl.
  ///
  /// In en, this message translates to:
  /// **'Authorization URL'**
  String get oauthFieldAuthorizationUrl;

  /// No description provided for @oauthFieldClientId.
  ///
  /// In en, this message translates to:
  /// **'Client ID'**
  String get oauthFieldClientId;

  /// No description provided for @oauthFieldDefaultLifetime.
  ///
  /// In en, this message translates to:
  /// **'Default token lifetime (seconds)'**
  String get oauthFieldDefaultLifetime;

  /// No description provided for @oauthFieldDeviceAuthUrl.
  ///
  /// In en, this message translates to:
  /// **'Device Auth URL'**
  String get oauthFieldDeviceAuthUrl;

  /// No description provided for @oauthFieldDeviceRedirectUri.
  ///
  /// In en, this message translates to:
  /// **'Device Redirect URI'**
  String get oauthFieldDeviceRedirectUri;

  /// No description provided for @oauthFieldDeviceTokenUrl.
  ///
  /// In en, this message translates to:
  /// **'Device Token URL'**
  String get oauthFieldDeviceTokenUrl;

  /// No description provided for @oauthFieldDiscoveryUrl.
  ///
  /// In en, this message translates to:
  /// **'Discovery URL'**
  String get oauthFieldDiscoveryUrl;

  /// No description provided for @oauthFieldJsonObject.
  ///
  /// In en, this message translates to:
  /// **'{field} must be a JSON object.'**
  String oauthFieldJsonObject(String field);

  /// No description provided for @oauthFieldJsonStringObject.
  ///
  /// In en, this message translates to:
  /// **'{field} must be a JSON object of string values'**
  String oauthFieldJsonStringObject(String field);

  /// No description provided for @oauthFieldNonnegativeInteger.
  ///
  /// In en, this message translates to:
  /// **'{field} must be a nonnegative integer'**
  String oauthFieldNonnegativeInteger(String field);

  /// No description provided for @oauthFieldRedirectPath.
  ///
  /// In en, this message translates to:
  /// **'Redirect path'**
  String get oauthFieldRedirectPath;

  /// No description provided for @oauthFieldRedirectPort.
  ///
  /// In en, this message translates to:
  /// **'Redirect port'**
  String get oauthFieldRedirectPort;

  /// No description provided for @oauthFieldRefreshSkew.
  ///
  /// In en, this message translates to:
  /// **'Refresh skew (seconds)'**
  String get oauthFieldRefreshSkew;

  /// No description provided for @oauthFieldScopes.
  ///
  /// In en, this message translates to:
  /// **'Scopes'**
  String get oauthFieldScopes;

  /// No description provided for @oauthFieldTokenUrl.
  ///
  /// In en, this message translates to:
  /// **'Token URL'**
  String get oauthFieldTokenUrl;

  /// No description provided for @oauthFieldVerifyUrl.
  ///
  /// In en, this message translates to:
  /// **'Verify URL'**
  String get oauthFieldVerifyUrl;

  /// No description provided for @oauthFlowAuthCode.
  ///
  /// In en, this message translates to:
  /// **'Auth Code + PKCE'**
  String get oauthFlowAuthCode;

  /// No description provided for @oauthFlowDevice.
  ///
  /// In en, this message translates to:
  /// **'Device Code (RFC 8628)'**
  String get oauthFlowDevice;

  /// No description provided for @oauthFlowLabel.
  ///
  /// In en, this message translates to:
  /// **'Flow'**
  String get oauthFlowLabel;

  /// No description provided for @oauthHostEmpty.
  ///
  /// In en, this message translates to:
  /// **'the host is empty.'**
  String get oauthHostEmpty;

  /// No description provided for @oauthHostInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid allowed endpoint host \"{raw}\": {problem}'**
  String oauthHostInvalid(String raw, String problem);

  /// No description provided for @oauthHostLabelChars.
  ///
  /// In en, this message translates to:
  /// **'labels may only contain a-z, 0-9 and hyphens.'**
  String get oauthHostLabelChars;

  /// No description provided for @oauthHostLabelEmpty.
  ///
  /// In en, this message translates to:
  /// **'labels cannot be empty.'**
  String get oauthHostLabelEmpty;

  /// No description provided for @oauthHostLabelHyphen.
  ///
  /// In en, this message translates to:
  /// **'labels cannot start or end with a hyphen.'**
  String get oauthHostLabelHyphen;

  /// No description provided for @oauthHostLabelTooLong.
  ///
  /// In en, this message translates to:
  /// **'labels cannot exceed 63 characters.'**
  String get oauthHostLabelTooLong;

  /// No description provided for @oauthHostNoPortsPaths.
  ///
  /// In en, this message translates to:
  /// **'hosts cannot contain ports, paths, backslashes, underscores or spaces.'**
  String get oauthHostNoPortsPaths;

  /// No description provided for @oauthHostWildcardOnce.
  ///
  /// In en, this message translates to:
  /// **'a wildcard may only appear once, as a leading *.'**
  String get oauthHostWildcardOnce;

  /// No description provided for @oauthHostsMustBeList.
  ///
  /// In en, this message translates to:
  /// **'Allowed endpoint hosts must be a list of hosts.'**
  String get oauthHostsMustBeList;

  /// No description provided for @oauthHostsNonemptyStrings.
  ///
  /// In en, this message translates to:
  /// **'Endpoint host entries must be nonempty strings.'**
  String get oauthHostsNonemptyStrings;

  /// No description provided for @oauthLastStateNote.
  ///
  /// In en, this message translates to:
  /// **'Showing last confirmed provider state. A status-check failure does not remove the daemon credential.'**
  String get oauthLastStateNote;

  /// No description provided for @oauthLoginError.
  ///
  /// In en, this message translates to:
  /// **'Provider login: {error}'**
  String oauthLoginError(String error);

  /// No description provided for @oauthLoginRequired.
  ///
  /// In en, this message translates to:
  /// **'Provider login required'**
  String get oauthLoginRequired;

  /// No description provided for @oauthNewSecret.
  ///
  /// In en, this message translates to:
  /// **'New secret'**
  String get oauthNewSecret;

  /// No description provided for @oauthNoBrowserUrl.
  ///
  /// In en, this message translates to:
  /// **'Daemon returned no valid browser login URL.'**
  String get oauthNoBrowserUrl;

  /// No description provided for @oauthPolicyNonce.
  ///
  /// In en, this message translates to:
  /// **'Send a request nonce'**
  String get oauthPolicyNonce;

  /// No description provided for @oauthPolicyPersistEndpoints.
  ///
  /// In en, this message translates to:
  /// **'Remember discovered endpoints'**
  String get oauthPolicyPersistEndpoints;

  /// No description provided for @oauthPolicyRefreshUnknown.
  ///
  /// In en, this message translates to:
  /// **'Refresh when expiry is unknown'**
  String get oauthPolicyRefreshUnknown;

  /// No description provided for @oauthPolicyRequireRefresh.
  ///
  /// In en, this message translates to:
  /// **'Require a refresh token'**
  String get oauthPolicyRequireRefresh;

  /// No description provided for @oauthPresetHintCodex.
  ///
  /// In en, this message translates to:
  /// **'Auth draft only. Also configure base URL https://chatgpt.com/backend-api/codex, format openai_responses and request path /responses in the provider editor.'**
  String get oauthPresetHintCodex;

  /// No description provided for @oauthPresetHintGrok.
  ///
  /// In en, this message translates to:
  /// **'Auth draft only. Provider base URL: https://api.x.ai/v1; format: openai.'**
  String get oauthPresetHintGrok;

  /// No description provided for @oauthPresetLabel.
  ///
  /// In en, this message translates to:
  /// **'Apply editable recipe preset'**
  String get oauthPresetLabel;

  /// No description provided for @oauthProviderDialect.
  ///
  /// In en, this message translates to:
  /// **'Provider dialect'**
  String get oauthProviderDialect;

  /// No description provided for @oauthProviderDialectHelp.
  ///
  /// In en, this message translates to:
  /// **'This provider is served by the \"{name}\" dialect from its plugin package. It is set by the provider profile and cannot be edited here.'**
  String oauthProviderDialectHelp(String name);

  /// No description provided for @oauthRecipeNotSaved.
  ///
  /// In en, this message translates to:
  /// **'Recipe not saved: {error}'**
  String oauthRecipeNotSaved(String error);

  /// No description provided for @oauthRedirectPathInvalid.
  ///
  /// In en, this message translates to:
  /// **'redirect_path must be a relative path starting with /, not //.'**
  String get oauthRedirectPathInvalid;

  /// No description provided for @oauthRedirectPortInvalid.
  ///
  /// In en, this message translates to:
  /// **'redirect_port must be 0 (default) or a port between 1 and 65535.'**
  String get oauthRedirectPortInvalid;

  /// No description provided for @oauthRefreshTooltip.
  ///
  /// In en, this message translates to:
  /// **'Refresh OAuth status'**
  String get oauthRefreshTooltip;

  /// No description provided for @oauthRemoveEntry.
  ///
  /// In en, this message translates to:
  /// **'Remove {label} entry'**
  String oauthRemoveEntry(String label);

  /// No description provided for @oauthSaveRecipe.
  ///
  /// In en, this message translates to:
  /// **'Save recipe'**
  String get oauthSaveRecipe;

  /// No description provided for @oauthScopesHint.
  ///
  /// In en, this message translates to:
  /// **'space-separated, optional'**
  String get oauthScopesHint;

  /// No description provided for @oauthScopesJsonArray.
  ///
  /// In en, this message translates to:
  /// **'scopes must be a JSON array of strings'**
  String get oauthScopesJsonArray;

  /// No description provided for @oauthScopesLabel.
  ///
  /// In en, this message translates to:
  /// **'Scopes'**
  String get oauthScopesLabel;

  /// No description provided for @oauthSecretChange.
  ///
  /// In en, this message translates to:
  /// **'Change secret'**
  String get oauthSecretChange;

  /// No description provided for @oauthSecretClear.
  ///
  /// In en, this message translates to:
  /// **'Public client / clear'**
  String get oauthSecretClear;

  /// No description provided for @oauthSecretIntentLabel.
  ///
  /// In en, this message translates to:
  /// **'client_secret intent'**
  String get oauthSecretIntentLabel;

  /// No description provided for @oauthSecretPreserve.
  ///
  /// In en, this message translates to:
  /// **'Preserve stored secret'**
  String get oauthSecretPreserve;

  /// No description provided for @oauthSecretPublicClear.
  ///
  /// In en, this message translates to:
  /// **'Clear / public client'**
  String get oauthSecretPublicClear;

  /// No description provided for @oauthSectionAdvanced.
  ///
  /// In en, this message translates to:
  /// **'ADVANCED OAUTH'**
  String get oauthSectionAdvanced;

  /// No description provided for @oauthStatusLine.
  ///
  /// In en, this message translates to:
  /// **'Provider OAuth status: {status}'**
  String oauthStatusLine(String status);

  /// No description provided for @oauthStatusLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load provider OAuth status: {error}'**
  String oauthStatusLoadFailed(String error);

  /// No description provided for @oauthTokenUrlCodeExchange.
  ///
  /// In en, this message translates to:
  /// **'Token URL (code exchange)'**
  String get oauthTokenUrlCodeExchange;

  /// No description provided for @oauthWaitingLogin.
  ///
  /// In en, this message translates to:
  /// **'Waiting for you to complete login…'**
  String get oauthWaitingLogin;

  /// No description provided for @pluginBundleHint.
  ///
  /// In en, this message translates to:
  /// **'Choose a JSON bundle produced by tresor plugin pack. Maximum 8 MiB; not a ZIP or server directory.'**
  String get pluginBundleHint;

  /// No description provided for @pluginBundleUrlLabel.
  ///
  /// In en, this message translates to:
  /// **'HTTPS bundle URL'**
  String get pluginBundleUrlLabel;

  /// No description provided for @pluginCachedUnusable.
  ///
  /// In en, this message translates to:
  /// **'Unavailable: this cached version cannot execute.'**
  String get pluginCachedUnusable;

  /// No description provided for @pluginChooseFile.
  ///
  /// In en, this message translates to:
  /// **'Choose file'**
  String get pluginChooseFile;

  /// No description provided for @pluginColumnDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get pluginColumnDescription;

  /// No description provided for @pluginColumnEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get pluginColumnEnabled;

  /// No description provided for @pluginColumnPlugin.
  ///
  /// In en, this message translates to:
  /// **'Plugin'**
  String get pluginColumnPlugin;

  /// No description provided for @pluginDeleteConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete {package}?'**
  String pluginDeleteConfirmTitle(String package);

  /// No description provided for @pluginDeleteTooltip.
  ///
  /// In en, this message translates to:
  /// **'Delete {package}'**
  String pluginDeleteTooltip(String package);

  /// No description provided for @pluginDisable.
  ///
  /// In en, this message translates to:
  /// **'Disable'**
  String get pluginDisable;

  /// No description provided for @pluginDisableConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'Rule references are not deleted. Pipelines using this plugin may fail on future requests. In-flight requests keep their pinned package snapshot.'**
  String get pluginDisableConfirmMessage;

  /// No description provided for @pluginDisableConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Disable {package}?'**
  String pluginDisableConfirmTitle(String package);

  /// No description provided for @pluginDiscoverAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get pluginDiscoverAdd;

  /// No description provided for @pluginDiscoverAdded.
  ///
  /// In en, this message translates to:
  /// **'Installed'**
  String get pluginDiscoverAdded;

  /// No description provided for @pluginDiscoverAdding.
  ///
  /// In en, this message translates to:
  /// **'Adding…'**
  String get pluginDiscoverAdding;

  /// No description provided for @pluginDiscoverBadResponse.
  ///
  /// In en, this message translates to:
  /// **'Tresor-plugins sent something TresorOne could not read.'**
  String get pluginDiscoverBadResponse;

  /// No description provided for @pluginDiscoverEmpty.
  ///
  /// In en, this message translates to:
  /// **'No official plugin matches \"{query}\".'**
  String pluginDiscoverEmpty(String query);

  /// No description provided for @pluginDiscoverHint.
  ///
  /// In en, this message translates to:
  /// **'Search the official plugins — streaming, thinking, masking…'**
  String get pluginDiscoverHint;

  /// No description provided for @pluginDiscoverInstalled.
  ///
  /// In en, this message translates to:
  /// **'{id} {version} installed and enabled.'**
  String pluginDiscoverInstalled(String id, String version);

  /// No description provided for @pluginDiscoverOffline.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the Tresor-plugins repository.'**
  String get pluginDiscoverOffline;

  /// No description provided for @pluginDiscoverOfficialTooltip.
  ///
  /// In en, this message translates to:
  /// **'Official — published in the Tresor-plugins repository'**
  String get pluginDiscoverOfficialTooltip;

  /// No description provided for @pluginDiscoverOpen.
  ///
  /// In en, this message translates to:
  /// **'Open {id} on GitHub'**
  String pluginDiscoverOpen(String id);

  /// No description provided for @pluginDiscoverPrompt.
  ///
  /// In en, this message translates to:
  /// **'Showing the official plugins. Type to filter the list.'**
  String get pluginDiscoverPrompt;

  /// No description provided for @pluginDiscoverRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get pluginDiscoverRetry;

  /// No description provided for @pluginDiscoverTitle.
  ///
  /// In en, this message translates to:
  /// **'Discover plugins'**
  String get pluginDiscoverTitle;

  /// No description provided for @pluginDiscoverTooltip.
  ///
  /// In en, this message translates to:
  /// **'The official plugins published in the Tresor-plugins repository. Adding one installs its pinned release bundle and enables it.'**
  String get pluginDiscoverTooltip;

  /// No description provided for @pluginDiscoverVersion.
  ///
  /// In en, this message translates to:
  /// **'v{version}'**
  String pluginDiscoverVersion(String version);

  /// No description provided for @pluginEnableSemantics.
  ///
  /// In en, this message translates to:
  /// **'Enable {package}'**
  String pluginEnableSemantics(String package);

  /// No description provided for @pluginFromFile.
  ///
  /// In en, this message translates to:
  /// **'From file'**
  String get pluginFromFile;

  /// No description provided for @pluginFromUrl.
  ///
  /// In en, this message translates to:
  /// **'From URL'**
  String get pluginFromUrl;

  /// No description provided for @pluginInstall.
  ///
  /// In en, this message translates to:
  /// **'Install plugin'**
  String get pluginInstall;

  /// No description provided for @pluginInstallAndEnable.
  ///
  /// In en, this message translates to:
  /// **'Install and enable'**
  String get pluginInstallAndEnable;

  /// No description provided for @pluginInstallConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'Install code only from a source you trust. Installation immediately enables this version, including reinstalling an identical disabled version. Other versions of the same ID are disabled. A digest alone does not prove publisher trust.'**
  String get pluginInstallConfirmMessage;

  /// No description provided for @pluginInstallConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Install trusted plugin?'**
  String get pluginInstallConfirmTitle;

  /// No description provided for @pluginInstallFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not read or install the bundle. Check input and refresh package state before retrying.'**
  String get pluginInstallFailed;

  /// No description provided for @pluginInstallSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Install a plugin'**
  String get pluginInstallSectionTitle;

  /// No description provided for @pluginInstallWarning.
  ///
  /// In en, this message translates to:
  /// **'Install only from sources you trust.'**
  String get pluginInstallWarning;

  /// No description provided for @pluginManagedSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Tresor managed plugins ({count})'**
  String pluginManagedSectionTitle(int count);

  /// No description provided for @pluginManagedSectionWarning.
  ///
  /// In en, this message translates to:
  /// **'DANGER ZONE: Plugins installed and enabled by a provider.'**
  String get pluginManagedSectionWarning;

  /// No description provided for @pluginManagedSwitchTooltip.
  ///
  /// In en, this message translates to:
  /// **'Enabled by the provider that installed it. Remove the provider to remove the plugin.'**
  String get pluginManagedSwitchTooltip;

  /// No description provided for @pluginManagedTooltip.
  ///
  /// In en, this message translates to:
  /// **'Installed by a provider. Removing the provider removes the plugin.'**
  String get pluginManagedTooltip;

  /// No description provided for @pluginManagedVia.
  ///
  /// In en, this message translates to:
  /// **'via {owners}'**
  String pluginManagedVia(String owners);

  /// No description provided for @pluginNoDescription.
  ///
  /// In en, this message translates to:
  /// **'No description'**
  String get pluginNoDescription;

  /// No description provided for @pluginNoneInstalled.
  ///
  /// In en, this message translates to:
  /// **'No plugin installed'**
  String get pluginNoneInstalled;

  /// No description provided for @pluginOnlyManagedInstalled.
  ///
  /// In en, this message translates to:
  /// **'No user-installed plugins. The provider-managed ones are listed below.'**
  String get pluginOnlyManagedInstalled;

  /// No description provided for @pluginRetryLoading.
  ///
  /// In en, this message translates to:
  /// **'Retry loading plugins'**
  String get pluginRetryLoading;

  /// No description provided for @pluginSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Plugins'**
  String get pluginSectionTitle;

  /// No description provided for @quotaBalanceEndpoint.
  ///
  /// In en, this message translates to:
  /// **'BALANCE ENDPOINT'**
  String get quotaBalanceEndpoint;

  /// No description provided for @quotaClearFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not clear the endpoint. Check the connection.'**
  String get quotaClearFailed;

  /// No description provided for @quotaConsoleLink.
  ///
  /// In en, this message translates to:
  /// **'Console'**
  String get quotaConsoleLink;

  /// No description provided for @quotaEndpointHelp.
  ///
  /// In en, this message translates to:
  /// **'The URL that reports this provider\'s remaining balance, e.g. /user/balance.'**
  String get quotaEndpointHelp;

  /// No description provided for @quotaNoBalanceEndpoint.
  ///
  /// In en, this message translates to:
  /// **'No balance found at that endpoint.'**
  String get quotaNoBalanceEndpoint;

  /// No description provided for @quotaNoBalanceThere.
  ///
  /// In en, this message translates to:
  /// **'No balance found there. Check the endpoint, or leave it empty.'**
  String get quotaNoBalanceThere;

  /// No description provided for @quotaSaveChoiceFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the choice. Check the connection.'**
  String get quotaSaveChoiceFailed;

  /// No description provided for @quotaSectionAccount.
  ///
  /// In en, this message translates to:
  /// **'ACCOUNT'**
  String get quotaSectionAccount;

  /// No description provided for @quotaSectionAllowance.
  ///
  /// In en, this message translates to:
  /// **'ALLOWANCE'**
  String get quotaSectionAllowance;

  /// No description provided for @quotaWhichIsBalance.
  ///
  /// In en, this message translates to:
  /// **'Which of these is the balance?'**
  String get quotaWhichIsBalance;

  /// No description provided for @ruleAdd.
  ///
  /// In en, this message translates to:
  /// **'Add rule'**
  String get ruleAdd;

  /// No description provided for @ruleAddStep.
  ///
  /// In en, this message translates to:
  /// **'Add Step'**
  String get ruleAddStep;

  /// No description provided for @ruleAllProviders.
  ///
  /// In en, this message translates to:
  /// **'All providers'**
  String get ruleAllProviders;

  /// No description provided for @ruleAllProvidersShort.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get ruleAllProvidersShort;

  /// No description provided for @ruleBasicConfiguration.
  ///
  /// In en, this message translates to:
  /// **'Basic Configuration'**
  String get ruleBasicConfiguration;

  /// No description provided for @ruleColumnActions.
  ///
  /// In en, this message translates to:
  /// **'Actions'**
  String get ruleColumnActions;

  /// No description provided for @ruleColumnEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get ruleColumnEnabled;

  /// No description provided for @ruleColumnModel.
  ///
  /// In en, this message translates to:
  /// **'Model'**
  String get ruleColumnModel;

  /// No description provided for @ruleColumnName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get ruleColumnName;

  /// No description provided for @ruleColumnPath.
  ///
  /// In en, this message translates to:
  /// **'Path'**
  String get ruleColumnPath;

  /// No description provided for @ruleColumnProviders.
  ///
  /// In en, this message translates to:
  /// **'Providers'**
  String get ruleColumnProviders;

  /// No description provided for @ruleConfiguration.
  ///
  /// In en, this message translates to:
  /// **'Configuration'**
  String get ruleConfiguration;

  /// No description provided for @ruleConfigurationHelp.
  ///
  /// In en, this message translates to:
  /// **'Values are validated by the daemon against the plugin\'s declared schema. Secrets are stored as plain text in the daemon database and config file.'**
  String get ruleConfigurationHelp;

  /// No description provided for @ruleCreated.
  ///
  /// In en, this message translates to:
  /// **'{name} created'**
  String ruleCreated(String name);

  /// No description provided for @ruleDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to delete: {error}'**
  String ruleDeleteFailed(String error);

  /// No description provided for @ruleDeleteMessage.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete \"{name}\"? This action cannot be undone.'**
  String ruleDeleteMessage(String name);

  /// No description provided for @ruleDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete Rule'**
  String get ruleDeleteTitle;

  /// No description provided for @ruleDeleted.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" deleted'**
  String ruleDeleted(String name);

  /// No description provided for @ruleEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Rule'**
  String get ruleEditTitle;

  /// No description provided for @ruleFormErrorLoading.
  ///
  /// In en, this message translates to:
  /// **'Error loading data'**
  String get ruleFormErrorLoading;

  /// No description provided for @ruleInternalConverter.
  ///
  /// In en, this message translates to:
  /// **'Internal converter: format conversion is automatic. Remove this step to change the pipeline.'**
  String get ruleInternalConverter;

  /// No description provided for @ruleInvalidPipelineNotice.
  ///
  /// In en, this message translates to:
  /// **'Stored pipeline could not be read. Metadata-only edits preserve it; changing it requires confirmation to replace it.'**
  String get ruleInvalidPipelineNotice;

  /// No description provided for @ruleLegacyStepsNotice.
  ///
  /// In en, this message translates to:
  /// **'Legacy converter steps are excluded below. Saving removes them; other steps keep their order.'**
  String get ruleLegacyStepsNotice;

  /// No description provided for @ruleListEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'A advanced feature to define transformation pipelines for traffics. For power users.'**
  String get ruleListEmptyMessage;

  /// No description provided for @ruleListEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No rules yet'**
  String get ruleListEmptyTitle;

  /// No description provided for @ruleListError.
  ///
  /// In en, this message translates to:
  /// **'Error loading rules'**
  String get ruleListError;

  /// No description provided for @ruleListHelp.
  ///
  /// In en, this message translates to:
  /// **'Optional pipelines that run on matching requests (e.g., break repeat, fix payloads). API format translation is automatic.'**
  String get ruleListHelp;

  /// No description provided for @ruleMatchInputFormat.
  ///
  /// In en, this message translates to:
  /// **'Match Input Format'**
  String get ruleMatchInputFormat;

  /// No description provided for @ruleMatchInputFormatTooltip.
  ///
  /// In en, this message translates to:
  /// **'Only apply when the incoming client request uses this format. Leave empty to match any.'**
  String get ruleMatchInputFormatTooltip;

  /// No description provided for @ruleMatchProviderFormat.
  ///
  /// In en, this message translates to:
  /// **'Match Provider Format'**
  String get ruleMatchProviderFormat;

  /// No description provided for @ruleMatchProviderFormatTooltip.
  ///
  /// In en, this message translates to:
  /// **'Only apply when the target provider speaks this format. Leave empty to match any.'**
  String get ruleMatchProviderFormatTooltip;

  /// No description provided for @ruleMatchProviders.
  ///
  /// In en, this message translates to:
  /// **'Match Providers'**
  String get ruleMatchProviders;

  /// No description provided for @ruleMatchProvidersTooltip.
  ///
  /// In en, this message translates to:
  /// **'Limit this rule to specific providers. Leave empty to match any provider.'**
  String get ruleMatchProvidersTooltip;

  /// No description provided for @ruleNameHint.
  ///
  /// In en, this message translates to:
  /// **'My routing rule'**
  String get ruleNameHint;

  /// No description provided for @ruleNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get ruleNameLabel;

  /// No description provided for @ruleNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Name is required'**
  String get ruleNameRequired;

  /// No description provided for @ruleNameTooShort.
  ///
  /// In en, this message translates to:
  /// **'Name must be at least 2 characters'**
  String get ruleNameTooShort;

  /// No description provided for @ruleNewTitle.
  ///
  /// In en, this message translates to:
  /// **'New Rule'**
  String get ruleNewTitle;

  /// No description provided for @ruleNoKnownModels.
  ///
  /// In en, this message translates to:
  /// **'No known models available.'**
  String get ruleNoKnownModels;

  /// No description provided for @ruleNoOptionsAvailable.
  ///
  /// In en, this message translates to:
  /// **'No options available'**
  String get ruleNoOptionsAvailable;

  /// No description provided for @ruleNoPipelineSteps.
  ///
  /// In en, this message translates to:
  /// **'No pipeline steps configured'**
  String get ruleNoPipelineSteps;

  /// No description provided for @ruleNoSelectablePlugins.
  ///
  /// In en, this message translates to:
  /// **'No selectable plugins available. An empty pipeline is valid.'**
  String get ruleNoSelectablePlugins;

  /// No description provided for @rulePatternModelsTitle.
  ///
  /// In en, this message translates to:
  /// **'Pattern Models'**
  String get rulePatternModelsTitle;

  /// No description provided for @rulePatternModelsTooltip.
  ///
  /// In en, this message translates to:
  /// **'Limit this rule to specific models. Leave empty to match any model.'**
  String get rulePatternModelsTooltip;

  /// No description provided for @rulePatternPathHelp.
  ///
  /// In en, this message translates to:
  /// **'URL path that must match (e.g., /v1/chat/completions). Use * to match all paths.'**
  String get rulePatternPathHelp;

  /// No description provided for @rulePatternPathHelper.
  ///
  /// In en, this message translates to:
  /// **'Use * as wildcard (e.g. /chat/*)'**
  String get rulePatternPathHelper;

  /// No description provided for @rulePatternPathLabel.
  ///
  /// In en, this message translates to:
  /// **'Pattern Path'**
  String get rulePatternPathLabel;

  /// No description provided for @rulePatternPathRequired.
  ///
  /// In en, this message translates to:
  /// **'Pattern path is required'**
  String get rulePatternPathRequired;

  /// No description provided for @rulePipelineConfiguration.
  ///
  /// In en, this message translates to:
  /// **'Pipeline Configuration'**
  String get rulePipelineConfiguration;

  /// No description provided for @rulePipelineConfigurationTooltip.
  ///
  /// In en, this message translates to:
  /// **'Ordered list of plugins that transform the request/response. Order matters.'**
  String get rulePipelineConfigurationTooltip;

  /// No description provided for @ruleRemoveStep.
  ///
  /// In en, this message translates to:
  /// **'Remove step'**
  String get ruleRemoveStep;

  /// No description provided for @ruleReplacePipelineAction.
  ///
  /// In en, this message translates to:
  /// **'Replace pipeline'**
  String get ruleReplacePipelineAction;

  /// No description provided for @ruleReplacePipelineMessage.
  ///
  /// In en, this message translates to:
  /// **'The stored pipeline could not be read. Saving replaces it with the steps shown here. Cancel to keep the stored pipeline.'**
  String get ruleReplacePipelineMessage;

  /// No description provided for @ruleReplacePipelineTitle.
  ///
  /// In en, this message translates to:
  /// **'Replace unreadable pipeline?'**
  String get ruleReplacePipelineTitle;

  /// No description provided for @ruleSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Save failed: {error}'**
  String ruleSaveFailed(String error);

  /// No description provided for @ruleSelectAvailablePlugin.
  ///
  /// In en, this message translates to:
  /// **'Select an available plugin for every new or changed step, or remove it before saving.'**
  String get ruleSelectAvailablePlugin;

  /// No description provided for @ruleSelectPlugin.
  ///
  /// In en, this message translates to:
  /// **'Select a plugin'**
  String get ruleSelectPlugin;

  /// No description provided for @ruleStepLabel.
  ///
  /// In en, this message translates to:
  /// **'Step {number}'**
  String ruleStepLabel(int number);

  /// No description provided for @ruleStepManagedOption.
  ///
  /// In en, this message translates to:
  /// **'{plugin} (managed by a provider)'**
  String ruleStepManagedOption(String plugin);

  /// No description provided for @ruleStepPackageDisabled.
  ///
  /// In en, this message translates to:
  /// **'Installed package is disabled. Remove or replace this step; metadata-only edits preserve its ID.'**
  String get ruleStepPackageDisabled;

  /// No description provided for @ruleStepPackageIncompatible.
  ///
  /// In en, this message translates to:
  /// **'Enabled package is incompatible or cannot execute.'**
  String get ruleStepPackageIncompatible;

  /// No description provided for @ruleStepPackageUnusable.
  ///
  /// In en, this message translates to:
  /// **'{reason} Remove or replace this step; metadata-only edits preserve its ID.'**
  String ruleStepPackageUnusable(String reason);

  /// No description provided for @ruleStepPluginUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Plugin unavailable: it may be disabled, deleted, or incompatible. Remove or replace this step; metadata-only edits preserve its ID.'**
  String get ruleStepPluginUnavailable;

  /// No description provided for @ruleStepProvidedBy.
  ///
  /// In en, this message translates to:
  /// **'Provided by {owners}. Its package is managed by that provider profile, not by Rules. Remove or replace this step.'**
  String ruleStepProvidedBy(String owners);

  /// No description provided for @ruleStepUnavailableOption.
  ///
  /// In en, this message translates to:
  /// **'{plugin} (unavailable)'**
  String ruleStepUnavailableOption(String plugin);

  /// No description provided for @ruleUnavailableDownstream.
  ///
  /// In en, this message translates to:
  /// **'Unavailable downstream'**
  String get ruleUnavailableDownstream;

  /// No description provided for @ruleUpdated.
  ///
  /// In en, this message translates to:
  /// **'{name} updated'**
  String ruleUpdated(String name);

  /// No description provided for @settingsAccentBlue.
  ///
  /// In en, this message translates to:
  /// **'Blue'**
  String get settingsAccentBlue;

  /// No description provided for @settingsAccentGreen.
  ///
  /// In en, this message translates to:
  /// **'Green'**
  String get settingsAccentGreen;

  /// No description provided for @settingsAddApiKey.
  ///
  /// In en, this message translates to:
  /// **'Add API Key'**
  String get settingsAddApiKey;

  /// No description provided for @settingsAdminPasswordTitle.
  ///
  /// In en, this message translates to:
  /// **'Admin Password'**
  String get settingsAdminPasswordTitle;

  /// No description provided for @settingsApiKeyHint.
  ///
  /// In en, this message translates to:
  /// **'API key'**
  String get settingsApiKeyHint;

  /// No description provided for @settingsApiKeysTitle.
  ///
  /// In en, this message translates to:
  /// **'API Keys'**
  String get settingsApiKeysTitle;

  /// No description provided for @settingsApplicationSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Language, haptic feedback, auto & silent launch'**
  String get settingsApplicationSubtitle;

  /// No description provided for @settingsApplicationTitle.
  ///
  /// In en, this message translates to:
  /// **'Application'**
  String get settingsApplicationTitle;

  /// No description provided for @settingsAuthenticationSubtitle.
  ///
  /// In en, this message translates to:
  /// **'API keys and admin password'**
  String get settingsAuthenticationSubtitle;

  /// No description provided for @settingsAuthenticationTitle.
  ///
  /// In en, this message translates to:
  /// **'Authentication'**
  String get settingsAuthenticationTitle;

  /// No description provided for @settingsAutoLaunchSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Start TresorOne automatically when logging in'**
  String get settingsAutoLaunchSubtitle;

  /// No description provided for @settingsAutoLaunchTitle.
  ///
  /// In en, this message translates to:
  /// **'Auto Launch'**
  String get settingsAutoLaunchTitle;

  /// No description provided for @settingsBasicConfigurationSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Proxy, log level, payload capture, retry'**
  String get settingsBasicConfigurationSubtitle;

  /// No description provided for @settingsBasicConfigurationTitle.
  ///
  /// In en, this message translates to:
  /// **'Basic Configuration'**
  String get settingsBasicConfigurationTitle;

  /// No description provided for @settingsBindAddressDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Connect to a daemon to edit its listening address.'**
  String get settingsBindAddressDisconnected;

  /// No description provided for @settingsBindAddressHint.
  ///
  /// In en, this message translates to:
  /// **'127.0.0.1:11510 or [::1]:11510'**
  String get settingsBindAddressHint;

  /// No description provided for @settingsBindAddressLabel.
  ///
  /// In en, this message translates to:
  /// **'Bind address'**
  String get settingsBindAddressLabel;

  /// No description provided for @settingsBindAddressLocalModeNote.
  ///
  /// In en, this message translates to:
  /// **'Managed local mode chooses an available loopback port on every launch. Listening address editing is disabled because local startup would overwrite it.'**
  String get settingsBindAddressLocalModeNote;

  /// No description provided for @settingsBindAddressNotReported.
  ///
  /// In en, this message translates to:
  /// **'This daemon does not report a configured listening address. Editing is unavailable.'**
  String get settingsBindAddressNotReported;

  /// No description provided for @settingsBindAddressSaved.
  ///
  /// In en, this message translates to:
  /// **'Listening address saved. Restart the remote daemon, then reconnect manually.'**
  String get settingsBindAddressSaved;

  /// No description provided for @settingsChangePassword.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get settingsChangePassword;

  /// No description provided for @settingsClearPassword.
  ///
  /// In en, this message translates to:
  /// **'Clear password (allow login without password)'**
  String get settingsClearPassword;

  /// No description provided for @settingsConfirmPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'Confirm password'**
  String get settingsConfirmPasswordHint;

  /// No description provided for @settingsDashboardCacheTokensOff.
  ///
  /// In en, this message translates to:
  /// **'Hidden — totals count fresh prompt tokens only.'**
  String get settingsDashboardCacheTokensOff;

  /// No description provided for @settingsDashboardCacheTokensOn.
  ///
  /// In en, this message translates to:
  /// **'Counted — totals include cache-hit prompt tokens.'**
  String get settingsDashboardCacheTokensOn;

  /// No description provided for @settingsDashboardCacheTokensTitle.
  ///
  /// In en, this message translates to:
  /// **'Include Cached Tokens'**
  String get settingsDashboardCacheTokensTitle;

  /// No description provided for @settingsDefaultTabSet.
  ///
  /// In en, this message translates to:
  /// **'Default tab set to {tab}'**
  String settingsDefaultTabSet(String tab);

  /// No description provided for @settingsDefaultTabTitle.
  ///
  /// In en, this message translates to:
  /// **'Default Tab'**
  String get settingsDefaultTabTitle;

  /// No description provided for @settingsHapticFeedbackTitle.
  ///
  /// In en, this message translates to:
  /// **'Haptic Feedback'**
  String get settingsHapticFeedbackTitle;

  /// No description provided for @settingsLogLevelDebug.
  ///
  /// In en, this message translates to:
  /// **'Debug (traffic + system messages)'**
  String get settingsLogLevelDebug;

  /// No description provided for @settingsLogLevelError.
  ///
  /// In en, this message translates to:
  /// **'Error only'**
  String get settingsLogLevelError;

  /// No description provided for @settingsLogLevelInfo.
  ///
  /// In en, this message translates to:
  /// **'Info (traffic only)'**
  String get settingsLogLevelInfo;

  /// No description provided for @settingsLogLevelTitle.
  ///
  /// In en, this message translates to:
  /// **'Log Level'**
  String get settingsLogLevelTitle;

  /// No description provided for @settingsLogLevelWarn.
  ///
  /// In en, this message translates to:
  /// **'Warn'**
  String get settingsLogLevelWarn;

  /// No description provided for @settingsMoreAboutSubtitle.
  ///
  /// In en, this message translates to:
  /// **'App version, build info, and links'**
  String get settingsMoreAboutSubtitle;

  /// No description provided for @settingsMoreLogsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'View real-time request logs'**
  String get settingsMoreLogsSubtitle;

  /// No description provided for @settingsMoreSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Additional pages not shown in the bottom navigation.'**
  String get settingsMoreSubtitle;

  /// No description provided for @settingsMoreTitle.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get settingsMoreTitle;

  /// No description provided for @settingsNewPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get settingsNewPasswordHint;

  /// No description provided for @settingsOutboundProxyTitle.
  ///
  /// In en, this message translates to:
  /// **'Outbound Proxy'**
  String get settingsOutboundProxyTitle;

  /// No description provided for @settingsPasswordCleared.
  ///
  /// In en, this message translates to:
  /// **'Password cleared'**
  String get settingsPasswordCleared;

  /// No description provided for @settingsPasswordEmpty.
  ///
  /// In en, this message translates to:
  /// **'Password cannot be empty'**
  String get settingsPasswordEmpty;

  /// No description provided for @settingsPasswordMismatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match'**
  String get settingsPasswordMismatch;

  /// No description provided for @settingsPasswordUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to update password: {error}'**
  String settingsPasswordUpdateFailed(String error);

  /// No description provided for @settingsPasswordUpdated.
  ///
  /// In en, this message translates to:
  /// **'Password updated successfully'**
  String get settingsPasswordUpdated;

  /// No description provided for @settingsPayloadCaptureOff.
  ///
  /// In en, this message translates to:
  /// **'Disabled — log rows are not clickable.'**
  String get settingsPayloadCaptureOff;

  /// No description provided for @settingsPayloadCaptureOn.
  ///
  /// In en, this message translates to:
  /// **'Capturing — log rows are clickable for inspection.'**
  String get settingsPayloadCaptureOn;

  /// No description provided for @settingsPayloadCaptureTitle.
  ///
  /// In en, this message translates to:
  /// **'Payload Capture'**
  String get settingsPayloadCaptureTitle;

  /// No description provided for @settingsProxyKeysEmpty.
  ///
  /// In en, this message translates to:
  /// **'No API keys configured — all traffic is allowed.'**
  String get settingsProxyKeysEmpty;

  /// No description provided for @settingsProxyKeysSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to save proxy keys: {error}'**
  String settingsProxyKeysSaveFailed(String error);

  /// No description provided for @settingsProxyKeysSaved.
  ///
  /// In en, this message translates to:
  /// **'Proxy API keys saved'**
  String get settingsProxyKeysSaved;

  /// No description provided for @settingsProxyModeAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto (default)'**
  String get settingsProxyModeAuto;

  /// No description provided for @settingsProxyModeAutoHelp.
  ///
  /// In en, this message translates to:
  /// **'Auto-detect: Windows system proxy → env vars → direct'**
  String get settingsProxyModeAutoHelp;

  /// No description provided for @settingsProxyModeEnv.
  ///
  /// In en, this message translates to:
  /// **'Environment Variables Only'**
  String get settingsProxyModeEnv;

  /// No description provided for @settingsProxyModeEnvHelp.
  ///
  /// In en, this message translates to:
  /// **'Use HTTP_PROXY/HTTPS_PROXY environment variables only'**
  String get settingsProxyModeEnvHelp;

  /// No description provided for @settingsProxyModeNone.
  ///
  /// In en, this message translates to:
  /// **'None (Direct Connection)'**
  String get settingsProxyModeNone;

  /// No description provided for @settingsProxyModeNoneHelp.
  ///
  /// In en, this message translates to:
  /// **'Connect directly — no proxy used'**
  String get settingsProxyModeNoneHelp;

  /// No description provided for @settingsProxyModeWindows.
  ///
  /// In en, this message translates to:
  /// **'Windows System Proxy + Env Fallback'**
  String get settingsProxyModeWindows;

  /// No description provided for @settingsProxyModeWindowsHelp.
  ///
  /// In en, this message translates to:
  /// **'Windows system proxy first, then env vars as fallback'**
  String get settingsProxyModeWindowsHelp;

  /// No description provided for @settingsPureBlackMode.
  ///
  /// In en, this message translates to:
  /// **'Pure Black Mode'**
  String get settingsPureBlackMode;

  /// No description provided for @settingsRemoveKey.
  ///
  /// In en, this message translates to:
  /// **'Remove key'**
  String get settingsRemoveKey;

  /// No description provided for @settingsRetryOnEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Retry on empty response'**
  String get settingsRetryOnEmptyTitle;

  /// No description provided for @settingsRetryTitle.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get settingsRetryTitle;

  /// No description provided for @settingsSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to save setting: {error}'**
  String settingsSaveFailed(String error);

  /// No description provided for @settingsSectionSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Configure TresorOne and the daemon.'**
  String get settingsSectionSubtitle;

  /// No description provided for @settingsSelectLevel.
  ///
  /// In en, this message translates to:
  /// **'Select level'**
  String get settingsSelectLevel;

  /// No description provided for @settingsSelectMode.
  ///
  /// In en, this message translates to:
  /// **'Select mode'**
  String get settingsSelectMode;

  /// No description provided for @settingsServerSection.
  ///
  /// In en, this message translates to:
  /// **'Server'**
  String get settingsServerSection;

  /// No description provided for @settingsSilentLaunchDisabled.
  ///
  /// In en, this message translates to:
  /// **'Silent Launch disabled. The window will show on next start.'**
  String get settingsSilentLaunchDisabled;

  /// No description provided for @settingsSilentLaunchEnabled.
  ///
  /// In en, this message translates to:
  /// **'Silent Launch enabled. The window will hide on next start.'**
  String get settingsSilentLaunchEnabled;

  /// No description provided for @settingsSilentLaunchSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Start hidden in the system tray'**
  String get settingsSilentLaunchSubtitle;

  /// No description provided for @settingsSilentLaunchTitle.
  ///
  /// In en, this message translates to:
  /// **'Silent Launch'**
  String get settingsSilentLaunchTitle;

  /// No description provided for @settingsTextSizeSection.
  ///
  /// In en, this message translates to:
  /// **'Text Size'**
  String get settingsTextSizeSection;

  /// No description provided for @settingsThemeAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get settingsThemeAuto;

  /// No description provided for @settingsThemeColorSection.
  ///
  /// In en, this message translates to:
  /// **'Theme Color'**
  String get settingsThemeColorSection;

  /// No description provided for @settingsThemeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get settingsThemeDark;

  /// No description provided for @settingsThemeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get settingsThemeLight;

  /// No description provided for @settingsThemeModeSection.
  ///
  /// In en, this message translates to:
  /// **'Theme Mode'**
  String get settingsThemeModeSection;

  /// No description provided for @settingsThemeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Light, Dark, or System'**
  String get settingsThemeSubtitle;

  /// No description provided for @settingsThemeTitle.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get settingsThemeTitle;

  /// No description provided for @settingsTresorCoreSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Install, update, and manage the local daemon'**
  String get settingsTresorCoreSubtitle;

  /// No description provided for @settingsTresorCoreTitle.
  ///
  /// In en, this message translates to:
  /// **'Tresor Core'**
  String get settingsTresorCoreTitle;

  /// No description provided for @settingsUtilitiesTitle.
  ///
  /// In en, this message translates to:
  /// **'Utilities'**
  String get settingsUtilitiesTitle;

  /// No description provided for @settingsUtilitiesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Tools that live on this machine.'**
  String get settingsUtilitiesSubtitle;

  /// No description provided for @statsApply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get statsApply;

  /// No description provided for @statsCache.
  ///
  /// In en, this message translates to:
  /// **'Cache'**
  String get statsCache;

  /// No description provided for @statsCacheHit.
  ///
  /// In en, this message translates to:
  /// **'Cache Hit'**
  String get statsCacheHit;

  /// No description provided for @statsCacheHitRate.
  ///
  /// In en, this message translates to:
  /// **'Cache Hit Rate'**
  String get statsCacheHitRate;

  /// No description provided for @statsCardCacheHelping.
  ///
  /// In en, this message translates to:
  /// **'Cache is helping'**
  String get statsCardCacheHelping;

  /// No description provided for @statsCardCacheHitRate.
  ///
  /// In en, this message translates to:
  /// **'CACHE HIT RATE'**
  String get statsCardCacheHitRate;

  /// No description provided for @statsCardCaptureOff.
  ///
  /// In en, this message translates to:
  /// **'Payload capture off'**
  String get statsCardCaptureOff;

  /// No description provided for @statsCardInOut.
  ///
  /// In en, this message translates to:
  /// **'in: {input} · out: {output}'**
  String statsCardInOut(String input, String output);

  /// No description provided for @statsCardNoCacheData.
  ///
  /// In en, this message translates to:
  /// **'No cache data'**
  String get statsCardNoCacheData;

  /// No description provided for @statsCardRequests.
  ///
  /// In en, this message translates to:
  /// **'REQUESTS'**
  String get statsCardRequests;

  /// No description provided for @statsCardTopIp.
  ///
  /// In en, this message translates to:
  /// **'TOP IP'**
  String get statsCardTopIp;

  /// No description provided for @statsCardTopModel.
  ///
  /// In en, this message translates to:
  /// **'TOP MODEL'**
  String get statsCardTopModel;

  /// No description provided for @statsCardTopProvider.
  ///
  /// In en, this message translates to:
  /// **'TOP PROVIDER'**
  String get statsCardTopProvider;

  /// No description provided for @statsCardTopSubtitle.
  ///
  /// In en, this message translates to:
  /// **'{tokens} tokens · {requests} reqs'**
  String statsCardTopSubtitle(String tokens, int requests);

  /// No description provided for @statsCardTotalTokens.
  ///
  /// In en, this message translates to:
  /// **'TOTAL TOKENS'**
  String get statsCardTotalTokens;

  /// No description provided for @statsChartBarBreakdown.
  ///
  /// In en, this message translates to:
  /// **'Total {total} · In {input} · Out {output}'**
  String statsChartBarBreakdown(String total, String input, String output);

  /// No description provided for @statsChartDayTokens.
  ///
  /// In en, this message translates to:
  /// **'{day}\n{count} tokens'**
  String statsChartDayTokens(String day, int count);

  /// No description provided for @statsChartHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get statsChartHigh;

  /// No description provided for @statsChartInputTokens.
  ///
  /// In en, this message translates to:
  /// **'Input tokens'**
  String get statsChartInputTokens;

  /// No description provided for @statsChartLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get statsChartLow;

  /// No description provided for @statsChartNoDays.
  ///
  /// In en, this message translates to:
  /// **'No days in this range.'**
  String get statsChartNoDays;

  /// No description provided for @statsChartNoUsage.
  ///
  /// In en, this message translates to:
  /// **'No token usage in this range.'**
  String get statsChartNoUsage;

  /// No description provided for @statsChartOutputTokens.
  ///
  /// In en, this message translates to:
  /// **'Output tokens'**
  String get statsChartOutputTokens;

  /// No description provided for @statsChartOutsideRange.
  ///
  /// In en, this message translates to:
  /// **'Outside selected range'**
  String get statsChartOutsideRange;

  /// No description provided for @statsChartRangeUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Date range is unavailable.'**
  String get statsChartRangeUnavailable;

  /// No description provided for @statsChartRequestCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 request} other{{count} requests}}'**
  String statsChartRequestCount(int count);

  /// No description provided for @statsDecodeSpeed.
  ///
  /// In en, this message translates to:
  /// **'Decode Speed'**
  String get statsDecodeSpeed;

  /// No description provided for @statsDistribution.
  ///
  /// In en, this message translates to:
  /// **'Distribution'**
  String get statsDistribution;

  /// No description provided for @statsErrorLoading.
  ///
  /// In en, this message translates to:
  /// **'Error loading stats'**
  String get statsErrorLoading;

  /// No description provided for @statsFlowAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get statsFlowAll;

  /// No description provided for @statsFlowClients.
  ///
  /// In en, this message translates to:
  /// **'Clients'**
  String get statsFlowClients;

  /// No description provided for @statsFlowModels.
  ///
  /// In en, this message translates to:
  /// **'Models'**
  String get statsFlowModels;

  /// No description provided for @statsFlowNoTraffic.
  ///
  /// In en, this message translates to:
  /// **'No traffic in this range.'**
  String get statsFlowNoTraffic;

  /// No description provided for @statsFlowOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get statsFlowOther;

  /// No description provided for @statsFlowProviders.
  ///
  /// In en, this message translates to:
  /// **'Providers'**
  String get statsFlowProviders;

  /// No description provided for @statsFlowRightColumn.
  ///
  /// In en, this message translates to:
  /// **'Right-hand column'**
  String get statsFlowRightColumn;

  /// No description provided for @statsFlowTotals.
  ///
  /// In en, this message translates to:
  /// **'{tokens} tokens · {requests} requests'**
  String statsFlowTotals(String tokens, String requests);

  /// No description provided for @statsHeaderIp.
  ///
  /// In en, this message translates to:
  /// **'IP'**
  String get statsHeaderIp;

  /// No description provided for @statsHeaderModel.
  ///
  /// In en, this message translates to:
  /// **'Model'**
  String get statsHeaderModel;

  /// No description provided for @statsHeaderProvider.
  ///
  /// In en, this message translates to:
  /// **'Provider'**
  String get statsHeaderProvider;

  /// No description provided for @statsInputTokens.
  ///
  /// In en, this message translates to:
  /// **'Input Tokens'**
  String get statsInputTokens;

  /// No description provided for @statsLeaderboardHiddenRows.
  ///
  /// In en, this message translates to:
  /// **'+{count} more'**
  String statsLeaderboardHiddenRows(int count);

  /// No description provided for @statsLeaderboardRowTooltip.
  ///
  /// In en, this message translates to:
  /// **'{input} in · {output} out · {total} total\n{count, plural, =1{1 request} other{{count} requests}} · cache hit {rate}'**
  String statsLeaderboardRowTooltip(
    String input,
    String output,
    String total,
    int count,
    String rate,
  );

  /// No description provided for @statsMonthApr.
  ///
  /// In en, this message translates to:
  /// **'Apr'**
  String get statsMonthApr;

  /// No description provided for @statsMonthAug.
  ///
  /// In en, this message translates to:
  /// **'Aug'**
  String get statsMonthAug;

  /// No description provided for @statsMonthDec.
  ///
  /// In en, this message translates to:
  /// **'Dec'**
  String get statsMonthDec;

  /// No description provided for @statsMonthFeb.
  ///
  /// In en, this message translates to:
  /// **'Feb'**
  String get statsMonthFeb;

  /// No description provided for @statsMonthJan.
  ///
  /// In en, this message translates to:
  /// **'Jan'**
  String get statsMonthJan;

  /// No description provided for @statsMonthJul.
  ///
  /// In en, this message translates to:
  /// **'Jul'**
  String get statsMonthJul;

  /// No description provided for @statsMonthJun.
  ///
  /// In en, this message translates to:
  /// **'Jun'**
  String get statsMonthJun;

  /// No description provided for @statsMonthMar.
  ///
  /// In en, this message translates to:
  /// **'Mar'**
  String get statsMonthMar;

  /// No description provided for @statsMonthMay.
  ///
  /// In en, this message translates to:
  /// **'May'**
  String get statsMonthMay;

  /// No description provided for @statsMonthNov.
  ///
  /// In en, this message translates to:
  /// **'Nov'**
  String get statsMonthNov;

  /// No description provided for @statsMonthOct.
  ///
  /// In en, this message translates to:
  /// **'Oct'**
  String get statsMonthOct;

  /// No description provided for @statsMonthSep.
  ///
  /// In en, this message translates to:
  /// **'Sep'**
  String get statsMonthSep;

  /// No description provided for @statsNoData.
  ///
  /// In en, this message translates to:
  /// **'No data in this range.'**
  String get statsNoData;

  /// No description provided for @statsNoIpData.
  ///
  /// In en, this message translates to:
  /// **'No IP data in this range.'**
  String get statsNoIpData;

  /// No description provided for @statsNoModelData.
  ///
  /// In en, this message translates to:
  /// **'No model data in this range.'**
  String get statsNoModelData;

  /// No description provided for @statsNoProviderData.
  ///
  /// In en, this message translates to:
  /// **'No provider data in this range.'**
  String get statsNoProviderData;

  /// No description provided for @statsNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'N/A'**
  String get statsNotAvailable;

  /// No description provided for @statsOutputTokens.
  ///
  /// In en, this message translates to:
  /// **'Output Tokens'**
  String get statsOutputTokens;

  /// No description provided for @statsOverview.
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get statsOverview;

  /// No description provided for @statsRange1y.
  ///
  /// In en, this message translates to:
  /// **'1Y'**
  String get statsRange1y;

  /// No description provided for @statsRange30d.
  ///
  /// In en, this message translates to:
  /// **'30D'**
  String get statsRange30d;

  /// No description provided for @statsRange7d.
  ///
  /// In en, this message translates to:
  /// **'7D'**
  String get statsRange7d;

  /// No description provided for @statsRangeCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get statsRangeCustom;

  /// No description provided for @statsRangeToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get statsRangeToday;

  /// No description provided for @statsRequests.
  ///
  /// In en, this message translates to:
  /// **'Requests'**
  String get statsRequests;

  /// No description provided for @statsSortTooltip.
  ///
  /// In en, this message translates to:
  /// **'Sort'**
  String get statsSortTooltip;

  /// No description provided for @statsTokenUsage.
  ///
  /// In en, this message translates to:
  /// **'Token Usage'**
  String get statsTokenUsage;

  /// No description provided for @statsTopIps.
  ///
  /// In en, this message translates to:
  /// **'Top IPs'**
  String get statsTopIps;

  /// No description provided for @statsTopModels.
  ///
  /// In en, this message translates to:
  /// **'Top Models'**
  String get statsTopModels;

  /// No description provided for @statsTopProviders.
  ///
  /// In en, this message translates to:
  /// **'Top Providers'**
  String get statsTopProviders;

  /// No description provided for @statsTotal.
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get statsTotal;

  /// No description provided for @statsTotalTokens.
  ///
  /// In en, this message translates to:
  /// **'Total Tokens'**
  String get statsTotalTokens;

  /// No description provided for @statsViewBarChart.
  ///
  /// In en, this message translates to:
  /// **'Bar chart'**
  String get statsViewBarChart;

  /// No description provided for @statsViewCards.
  ///
  /// In en, this message translates to:
  /// **'Cards'**
  String get statsViewCards;

  /// No description provided for @statsViewHeatmap.
  ///
  /// In en, this message translates to:
  /// **'Heatmap'**
  String get statsViewHeatmap;

  /// No description provided for @statsViewLeaderboard.
  ///
  /// In en, this message translates to:
  /// **'Leaderboard'**
  String get statsViewLeaderboard;

  /// No description provided for @statsViewTable.
  ///
  /// In en, this message translates to:
  /// **'Table'**
  String get statsViewTable;

  /// No description provided for @statsViewTokenFlow.
  ///
  /// In en, this message translates to:
  /// **'Token flow'**
  String get statsViewTokenFlow;

  /// No description provided for @statsWeekdayFri.
  ///
  /// In en, this message translates to:
  /// **'Fri'**
  String get statsWeekdayFri;

  /// No description provided for @statsWeekdayMon.
  ///
  /// In en, this message translates to:
  /// **'Mon'**
  String get statsWeekdayMon;

  /// No description provided for @statsWeekdaySat.
  ///
  /// In en, this message translates to:
  /// **'Sat'**
  String get statsWeekdaySat;

  /// No description provided for @statsWeekdaySun.
  ///
  /// In en, this message translates to:
  /// **'Sun'**
  String get statsWeekdaySun;

  /// No description provided for @statsWeekdayThu.
  ///
  /// In en, this message translates to:
  /// **'Thu'**
  String get statsWeekdayThu;

  /// No description provided for @statsWeekdayTue.
  ///
  /// In en, this message translates to:
  /// **'Tue'**
  String get statsWeekdayTue;

  /// No description provided for @statsWeekdayWed.
  ///
  /// In en, this message translates to:
  /// **'Wed'**
  String get statsWeekdayWed;

  /// No description provided for @trayExit.
  ///
  /// In en, this message translates to:
  /// **'Exit'**
  String get trayExit;

  /// No description provided for @trayShow.
  ///
  /// In en, this message translates to:
  /// **'Show TresorOne'**
  String get trayShow;

  /// No description provided for @tresorCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'Check failed: {error}'**
  String tresorCheckFailed(String error);

  /// No description provided for @tresorCheckForUpdate.
  ///
  /// In en, this message translates to:
  /// **'Check for Update'**
  String get tresorCheckForUpdate;

  /// No description provided for @tresorChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get tresorChecking;

  /// No description provided for @tresorInstall.
  ///
  /// In en, this message translates to:
  /// **'Install Tresor'**
  String get tresorInstall;

  /// No description provided for @tresorInstallFailed.
  ///
  /// In en, this message translates to:
  /// **'Install failed: {error}'**
  String tresorInstallFailed(String error);

  /// No description provided for @tresorInstalled.
  ///
  /// In en, this message translates to:
  /// **'Installed {version}'**
  String tresorInstalled(String version);

  /// No description provided for @tresorInstalledLabel.
  ///
  /// In en, this message translates to:
  /// **'Installed'**
  String get tresorInstalledLabel;

  /// No description provided for @tresorInstalling.
  ///
  /// In en, this message translates to:
  /// **'Installing…'**
  String get tresorInstalling;

  /// No description provided for @tresorLatestLabel.
  ///
  /// In en, this message translates to:
  /// **'Latest'**
  String get tresorLatestLabel;

  /// No description provided for @tresorLatestVersion.
  ///
  /// In en, this message translates to:
  /// **'Latest version: {version}'**
  String tresorLatestVersion(String version);

  /// No description provided for @tresorLocalDaemonSection.
  ///
  /// In en, this message translates to:
  /// **'Local Daemon'**
  String get tresorLocalDaemonSection;

  /// No description provided for @tresorLocalDaemonTooltip.
  ///
  /// In en, this message translates to:
  /// **'Tresor is the heart that powers TresorOne. If you run TresorOne in \"Local Mode\", then the Tresor core runs on this machine. The buttons below only affect TresorOne\'s \"Local Mode\", not \"Remote Mode\". i.e., When you connect to a remote Tresor using \"Remote Mode\" instead, this page has no effect on that remote Tresor.'**
  String get tresorLocalDaemonTooltip;

  /// No description provided for @tresorLocalModeUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Local mode is only supported on Windows, macOS or Linux.'**
  String get tresorLocalModeUnsupported;

  /// No description provided for @tresorNotInstalled.
  ///
  /// In en, this message translates to:
  /// **'Not installed'**
  String get tresorNotInstalled;

  /// No description provided for @tresorReinstall.
  ///
  /// In en, this message translates to:
  /// **'Re-install Tresor'**
  String get tresorReinstall;

  /// No description provided for @tresorReinstallNote.
  ///
  /// In en, this message translates to:
  /// **'Re-installs the exact same version ({version}). Your tresor_local.yaml config is preserved.'**
  String tresorReinstallNote(String version);

  /// No description provided for @tresorReinstalled.
  ///
  /// In en, this message translates to:
  /// **'Re-installed {version}'**
  String tresorReinstalled(String version);

  /// No description provided for @tresorStopAndUpdate.
  ///
  /// In en, this message translates to:
  /// **'Stop & Update'**
  String get tresorStopAndUpdate;

  /// No description provided for @tresorStopDaemonMessage.
  ///
  /// In en, this message translates to:
  /// **'The local daemon is currently running. Updating requires stopping it first. The config file (tresor_local.yaml) will be preserved.'**
  String get tresorStopDaemonMessage;

  /// No description provided for @tresorStopDaemonTitle.
  ///
  /// In en, this message translates to:
  /// **'Stop local daemon?'**
  String get tresorStopDaemonTitle;

  /// No description provided for @tresorUnknown.
  ///
  /// In en, this message translates to:
  /// **'unknown'**
  String get tresorUnknown;

  /// No description provided for @tresorUpdateAvailable.
  ///
  /// In en, this message translates to:
  /// **'A newer version is available.'**
  String get tresorUpdateAvailable;

  /// No description provided for @widgetAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get widgetAdd;

  /// No description provided for @widgetAddInline.
  ///
  /// In en, this message translates to:
  /// **'+ Add'**
  String get widgetAddInline;

  /// No description provided for @widgetConfigAdditionalFields.
  ///
  /// In en, this message translates to:
  /// **'Additional fields'**
  String get widgetConfigAdditionalFields;

  /// No description provided for @widgetConfigAdditionalFieldsHelp.
  ///
  /// In en, this message translates to:
  /// **'JSON object. Values are passed through as-is.'**
  String get widgetConfigAdditionalFieldsHelp;

  /// No description provided for @widgetConfigJsonArray.
  ///
  /// In en, this message translates to:
  /// **'JSON array.'**
  String get widgetConfigJsonArray;

  /// No description provided for @widgetConfigJsonArrayWith.
  ///
  /// In en, this message translates to:
  /// **'{description} (JSON array)'**
  String widgetConfigJsonArrayWith(String description);

  /// No description provided for @widgetConfigJsonObject.
  ///
  /// In en, this message translates to:
  /// **'JSON object.'**
  String get widgetConfigJsonObject;

  /// No description provided for @widgetConfigJsonObjectWith.
  ///
  /// In en, this message translates to:
  /// **'{description} (JSON object)'**
  String widgetConfigJsonObjectWith(String description);

  /// No description provided for @widgetConfigRequired.
  ///
  /// In en, this message translates to:
  /// **'Required.'**
  String get widgetConfigRequired;

  /// No description provided for @widgetConfigStoredPlainText.
  ///
  /// In en, this message translates to:
  /// **'Stored as plain text.'**
  String get widgetConfigStoredPlainText;

  /// No description provided for @widgetConfigStoredPlainTextWith.
  ///
  /// In en, this message translates to:
  /// **'{description} Stored as plain text.'**
  String widgetConfigStoredPlainTextWith(String description);

  /// No description provided for @widgetConfigUnset.
  ///
  /// In en, this message translates to:
  /// **'(unset)'**
  String get widgetConfigUnset;

  /// No description provided for @widgetConnectToRemote.
  ///
  /// In en, this message translates to:
  /// **'Connect to Remote'**
  String get widgetConnectToRemote;

  /// No description provided for @widgetCreate.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get widgetCreate;

  /// No description provided for @widgetDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get widgetDisconnect;

  /// No description provided for @widgetDisconnected.
  ///
  /// In en, this message translates to:
  /// **'disconnected'**
  String get widgetDisconnected;

  /// No description provided for @widgetDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get widgetDone;

  /// No description provided for @widgetError.
  ///
  /// In en, this message translates to:
  /// **'Error: {error}'**
  String widgetError(String error);

  /// No description provided for @widgetKnownRemotes.
  ///
  /// In en, this message translates to:
  /// **'Known Remotes'**
  String get widgetKnownRemotes;

  /// No description provided for @widgetNewConnection.
  ///
  /// In en, this message translates to:
  /// **'New Connection'**
  String get widgetNewConnection;

  /// No description provided for @widgetNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get widgetNone;

  /// No description provided for @widgetRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get widgetRefresh;

  /// No description provided for @widgetRemoveRemote.
  ///
  /// In en, this message translates to:
  /// **'Remove remote'**
  String get widgetRemoveRemote;

  /// No description provided for @widgetRuleDisabled.
  ///
  /// In en, this message translates to:
  /// **'Rule disabled'**
  String get widgetRuleDisabled;

  /// No description provided for @widgetRuleEnabled.
  ///
  /// In en, this message translates to:
  /// **'Rule enabled'**
  String get widgetRuleEnabled;

  /// No description provided for @widgetSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get widgetSaving;

  /// No description provided for @widgetTryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get widgetTryAgain;

  /// No description provided for @settingsClientProfilesTitle.
  ///
  /// In en, this message translates to:
  /// **'LLM Apps'**
  String get settingsClientProfilesTitle;

  /// No description provided for @settingsClientProfilesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Point installed LLM Apps at this gateway'**
  String get settingsClientProfilesSubtitle;

  /// No description provided for @settingsClientProfilesGatewaySection.
  ///
  /// In en, this message translates to:
  /// **'Gateway'**
  String get settingsClientProfilesGatewaySection;

  /// No description provided for @settingsClientProfilesClientsSection.
  ///
  /// In en, this message translates to:
  /// **'LLM Apps on this machine'**
  String get settingsClientProfilesClientsSection;

  /// No description provided for @settingsClientProfilesNotConnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected. Connect to a daemon to see which clients can be rewired.'**
  String get settingsClientProfilesNotConnected;

  /// No description provided for @settingsClientProfilesNoKeysTitle.
  ///
  /// In en, this message translates to:
  /// **'No API key to use'**
  String get settingsClientProfilesNoKeysTitle;

  /// No description provided for @settingsClientProfilesNoKeysBody.
  ///
  /// In en, this message translates to:
  /// **'Profiles must reference a key this gateway already accepts. Add one under Settings > Authentication, then come back.'**
  String get settingsClientProfilesNoKeysBody;

  /// No description provided for @settingsClientProfilesOpenAuthSettings.
  ///
  /// In en, this message translates to:
  /// **'Open API Keys'**
  String get settingsClientProfilesOpenAuthSettings;

  /// No description provided for @settingsClientProfilesKeyLabel.
  ///
  /// In en, this message translates to:
  /// **'API key'**
  String get settingsClientProfilesKeyLabel;

  /// No description provided for @settingsClientProfilesKeyHelper.
  ///
  /// In en, this message translates to:
  /// **'Gateway\'s key to be written into the LLM App.'**
  String get settingsClientProfilesKeyHelper;

  /// No description provided for @settingsClientProfilesModelLabel.
  ///
  /// In en, this message translates to:
  /// **'Model'**
  String get settingsClientProfilesModelLabel;

  /// No description provided for @settingsClientProfilesModelHelper.
  ///
  /// In en, this message translates to:
  /// **'The model name written into each profile.'**
  String get settingsClientProfilesModelHelper;

  /// No description provided for @settingsClientProfilesEmptyClients.
  ///
  /// In en, this message translates to:
  /// **'No supported clients were found on this machine.'**
  String get settingsClientProfilesEmptyClients;

  /// No description provided for @settingsClientProfilesApply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get settingsClientProfilesApply;

  /// No description provided for @settingsClientProfilesRevert.
  ///
  /// In en, this message translates to:
  /// **'Revert'**
  String get settingsClientProfilesRevert;

  /// No description provided for @settingsClientProfilesApplyAll.
  ///
  /// In en, this message translates to:
  /// **'Apply to all'**
  String get settingsClientProfilesApplyAll;

  /// No description provided for @settingsClientProfilesRevertAll.
  ///
  /// In en, this message translates to:
  /// **'Revert all'**
  String get settingsClientProfilesRevertAll;

  /// No description provided for @settingsClientProfilesRescan.
  ///
  /// In en, this message translates to:
  /// **'Rescan'**
  String get settingsClientProfilesRescan;

  /// No description provided for @settingsClientProfilesConfirmApply.
  ///
  /// In en, this message translates to:
  /// **'Apply to {client}?'**
  String settingsClientProfilesConfirmApply(String client);

  /// No description provided for @settingsClientProfilesConfirmRevert.
  ///
  /// In en, this message translates to:
  /// **'Revert {client}?'**
  String settingsClientProfilesConfirmRevert(String client);

  /// No description provided for @settingsClientProfilesConfirmApplyAll.
  ///
  /// In en, this message translates to:
  /// **'Apply to {count} LLM Apps?'**
  String settingsClientProfilesConfirmApplyAll(int count);

  /// No description provided for @settingsClientProfilesConfirmRevertAll.
  ///
  /// In en, this message translates to:
  /// **'Revert {count} LLM Apps?'**
  String settingsClientProfilesConfirmRevertAll(int count);

  /// No description provided for @settingsClientProfilesConfirmWrite.
  ///
  /// In en, this message translates to:
  /// **'Write changes'**
  String get settingsClientProfilesConfirmWrite;

  /// No description provided for @settingsClientProfilesNoChanges.
  ///
  /// In en, this message translates to:
  /// **'No changes to write.'**
  String get settingsClientProfilesNoChanges;

  /// No description provided for @settingsClientProfilesWillCreate.
  ///
  /// In en, this message translates to:
  /// **'will be created'**
  String get settingsClientProfilesWillCreate;

  /// No description provided for @settingsClientProfilesDiffTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The file is too large to show a diff. The change is still only a few lines.'**
  String get settingsClientProfilesDiffTooLarge;

  /// No description provided for @settingsClientProfilesOperationOk.
  ///
  /// In en, this message translates to:
  /// **'{client} updated.'**
  String settingsClientProfilesOperationOk(String client);

  /// No description provided for @settingsClientProfilesOperationFailed.
  ///
  /// In en, this message translates to:
  /// **'{client} was not updated: {error}'**
  String settingsClientProfilesOperationFailed(String client, String error);

  /// No description provided for @settingsClientProfilesBulkOk.
  ///
  /// In en, this message translates to:
  /// **'{count} LLM Apps updated.'**
  String settingsClientProfilesBulkOk(int count);

  /// No description provided for @settingsClientProfilesBulkPartial.
  ///
  /// In en, this message translates to:
  /// **'{ok} updated, {failed} failed.'**
  String settingsClientProfilesBulkPartial(int ok, int failed);

  /// No description provided for @settingsClientProfilesLoadError.
  ///
  /// In en, this message translates to:
  /// **'Could not read the client profiles: {error}'**
  String settingsClientProfilesLoadError(String error);

  /// No description provided for @settingsClientProfilesModelOnly.
  ///
  /// In en, this message translates to:
  /// **'model only'**
  String get settingsClientProfilesModelOnly;

  /// No description provided for @settingsClientProfilesStatusNotInstalled.
  ///
  /// In en, this message translates to:
  /// **'not installed'**
  String get settingsClientProfilesStatusNotInstalled;

  /// No description provided for @settingsClientProfilesStatusBlocked.
  ///
  /// In en, this message translates to:
  /// **'blocked'**
  String get settingsClientProfilesStatusBlocked;

  /// No description provided for @settingsClientProfilesStatusDrifted.
  ///
  /// In en, this message translates to:
  /// **'changed externally'**
  String get settingsClientProfilesStatusDrifted;

  /// No description provided for @settingsClientProfilesStatusStale.
  ///
  /// In en, this message translates to:
  /// **'stale gateway'**
  String get settingsClientProfilesStatusStale;

  /// No description provided for @settingsClientProfilesStatusPending.
  ///
  /// In en, this message translates to:
  /// **'pending'**
  String get settingsClientProfilesStatusPending;

  /// No description provided for @settingsClientProfilesStatusInSync.
  ///
  /// In en, this message translates to:
  /// **'in sync'**
  String get settingsClientProfilesStatusInSync;

  /// No description provided for @settingsClientProfilesAppliedTo.
  ///
  /// In en, this message translates to:
  /// **'Applied to {endpoint}'**
  String settingsClientProfilesAppliedTo(String endpoint);

  /// No description provided for @settingsClientProfilesIssueForeign.
  ///
  /// In en, this message translates to:
  /// **'This tool already points at another provider ({detail}).'**
  String settingsClientProfilesIssueForeign(String detail);

  /// No description provided for @settingsClientProfilesIssueToml.
  ///
  /// In en, this message translates to:
  /// **'This config uses multi-line TOML the editor cannot rewrite safely.'**
  String get settingsClientProfilesIssueToml;

  /// No description provided for @settingsClientProfilesIssueYaml.
  ///
  /// In en, this message translates to:
  /// **'The target key holds a nested block that cannot be replaced safely.'**
  String get settingsClientProfilesIssueYaml;

  /// No description provided for @settingsClientProfilesIssueUnparseable.
  ///
  /// In en, this message translates to:
  /// **'Could not parse the config file: {detail}'**
  String settingsClientProfilesIssueUnparseable(String detail);

  /// No description provided for @settingsClientProfilesIssueLocked.
  ///
  /// In en, this message translates to:
  /// **'The config file is open in another program.'**
  String get settingsClientProfilesIssueLocked;

  /// No description provided for @settingsClientProfilesIssueNoKey.
  ///
  /// In en, this message translates to:
  /// **'Add an API key under Settings > Authentication first.'**
  String get settingsClientProfilesIssueNoKey;

  /// No description provided for @settingsClientProfilesIssueNotInstalled.
  ///
  /// In en, this message translates to:
  /// **'This tool does not appear to be installed.'**
  String get settingsClientProfilesIssueNotInstalled;

  /// No description provided for @settingsClientProfilesIssueModelOnly.
  ///
  /// In en, this message translates to:
  /// **'Only the model name can be set for this tool.'**
  String get settingsClientProfilesIssueModelOnly;

  /// No description provided for @settingsClientProfilesIssueVerify.
  ///
  /// In en, this message translates to:
  /// **'The gateway rejected the selected key.'**
  String get settingsClientProfilesIssueVerify;

  /// No description provided for @settingsClientProfilesTooltip.
  ///
  /// In en, this message translates to:
  /// **'Rewrite an installed LLM App\'s config so it points at this gateway.'**
  String get settingsClientProfilesTooltip;

  /// No description provided for @settingsClientProfilesNotInstalledSection.
  ///
  /// In en, this message translates to:
  /// **'Not installed'**
  String get settingsClientProfilesNotInstalledSection;

  /// No description provided for @settingsClientProfilesNotInstalledCount.
  ///
  /// In en, this message translates to:
  /// **'{count} supported apps not found on this machine'**
  String settingsClientProfilesNotInstalledCount(int count);

  /// No description provided for @settingsClientProfilesAliasChip.
  ///
  /// In en, this message translates to:
  /// **'alias'**
  String get settingsClientProfilesAliasChip;

  /// No description provided for @settingsClientProfilesModelSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search alias or model id'**
  String get settingsClientProfilesModelSearchHint;

  /// No description provided for @settingsClientProfilesModelSearchEmpty.
  ///
  /// In en, this message translates to:
  /// **'No model matches that search.'**
  String get settingsClientProfilesModelSearchEmpty;

  /// No description provided for @settingsSkillsTitle.
  ///
  /// In en, this message translates to:
  /// **'Skills'**
  String get settingsSkillsTitle;

  /// No description provided for @settingsSkillsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Author skills once, hand them to your agents'**
  String get settingsSkillsSubtitle;

  /// No description provided for @settingsSkillsTooltip.
  ///
  /// In en, this message translates to:
  /// **'Keep one library of skills on this machine and link it into the agents you pick.'**
  String get settingsSkillsTooltip;

  /// No description provided for @settingsSkillsLibrarySection.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get settingsSkillsLibrarySection;

  /// No description provided for @settingsSkillsFoundSection.
  ///
  /// In en, this message translates to:
  /// **'Migration'**
  String get settingsSkillsFoundSection;

  /// No description provided for @settingsSkillsFoundNote.
  ///
  /// In en, this message translates to:
  /// **'Not managed by TresorOne — click the Migrate button to let TresorOne manage it'**
  String get settingsSkillsFoundNote;

  /// No description provided for @settingsSkillsFoundCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 skill in your agents} other{{count} skills in your agents}}'**
  String settingsSkillsFoundCount(int count);

  /// No description provided for @settingsSkillsFoundBringIn.
  ///
  /// In en, this message translates to:
  /// **'Migrate'**
  String get settingsSkillsFoundBringIn;

  /// No description provided for @settingsSkillsFoundBringInAll.
  ///
  /// In en, this message translates to:
  /// **'Migrate all'**
  String get settingsSkillsFoundBringInAll;

  /// No description provided for @settingsSkillsFoundTitles.
  ///
  /// In en, this message translates to:
  /// **'Migrating keeps it in the library: {agents} go on having it, and you can give it to the others'**
  String settingsSkillsFoundTitles(String agents);

  /// No description provided for @settingsSkillsFoundSharedNote.
  ///
  /// In en, this message translates to:
  /// **'It stays where it is in ~/.agents/skills and the library links to it.'**
  String get settingsSkillsFoundSharedNote;

  /// No description provided for @settingsSkillsFoundCopiesNote.
  ///
  /// In en, this message translates to:
  /// **'{agents} hold a copy of it; they get the library\'s in its place.'**
  String settingsSkillsFoundCopiesNote(String agents);

  /// No description provided for @settingsSkillsFoundOthersNote.
  ///
  /// In en, this message translates to:
  /// **'{agents} have a skill of their own by this name; theirs stays as it is.'**
  String settingsSkillsFoundOthersNote(String agents);

  /// No description provided for @settingsSkillsFoundWhere.
  ///
  /// In en, this message translates to:
  /// **'kept in {path}'**
  String settingsSkillsFoundWhere(String path);

  /// No description provided for @settingsSkillsAdopted.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Brought 1 skill into the library.} other{Brought {count} skills into the library.}}'**
  String settingsSkillsAdopted(int count);

  /// No description provided for @settingsSkillsInstallSection.
  ///
  /// In en, this message translates to:
  /// **'Add skills'**
  String get settingsSkillsInstallSection;

  /// No description provided for @settingsSkillsAgentsSection.
  ///
  /// In en, this message translates to:
  /// **'Agents'**
  String get settingsSkillsAgentsSection;

  /// No description provided for @settingsSkillsRescan.
  ///
  /// In en, this message translates to:
  /// **'Rescan'**
  String get settingsSkillsRescan;

  /// No description provided for @settingsSkillsLoadError.
  ///
  /// In en, this message translates to:
  /// **'Could not read the skill library: {error}'**
  String settingsSkillsLoadError(String error);

  /// No description provided for @settingsSkillsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No skills yet'**
  String get settingsSkillsEmptyTitle;

  /// No description provided for @settingsSkillsEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Create a skill, import a folder, or install from GitHub.'**
  String get settingsSkillsEmptyBody;

  /// No description provided for @settingsSkillsSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search skills'**
  String get settingsSkillsSearchHint;

  /// No description provided for @settingsSkillsSearchEmpty.
  ///
  /// In en, this message translates to:
  /// **'No skill matches that search.'**
  String get settingsSkillsSearchEmpty;

  /// No description provided for @settingsSkillsSharedTarget.
  ///
  /// In en, this message translates to:
  /// **'Shared (~/.agents)'**
  String get settingsSkillsSharedTarget;

  /// No description provided for @settingsSkillsUnavailableAgents.
  ///
  /// In en, this message translates to:
  /// **'Unavailable agents'**
  String get settingsSkillsUnavailableAgents;

  /// No description provided for @settingsSkillsUnsupportedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} supported agents were not found on this machine'**
  String settingsSkillsUnsupportedCount(int count);

  /// No description provided for @settingsSkillsTargetMissing.
  ///
  /// In en, this message translates to:
  /// **'{agent} is not set up on this machine.'**
  String settingsSkillsTargetMissing(String agent);

  /// No description provided for @settingsSkillsTagManual.
  ///
  /// In en, this message translates to:
  /// **'manual only'**
  String get settingsSkillsTagManual;

  /// No description provided for @settingsSkillsInLibrary.
  ///
  /// In en, this message translates to:
  /// **'in the library'**
  String get settingsSkillsInLibrary;

  /// No description provided for @settingsSkillsFilesCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file} other{{count} files}}'**
  String settingsSkillsFilesCount(int count);

  /// No description provided for @settingsSkillsTagNoSource.
  ///
  /// In en, this message translates to:
  /// **'local'**
  String get settingsSkillsTagNoSource;

  /// No description provided for @settingsSkillsTagMissing.
  ///
  /// In en, this message translates to:
  /// **'not found on disk'**
  String get settingsSkillsTagMissing;

  /// No description provided for @settingsSkillsTagCopied.
  ///
  /// In en, this message translates to:
  /// **'copied'**
  String get settingsSkillsTagCopied;

  /// No description provided for @settingsSkillsTagForeign.
  ///
  /// In en, this message translates to:
  /// **'yours already'**
  String get settingsSkillsTagForeign;

  /// No description provided for @settingsSkillsRead.
  ///
  /// In en, this message translates to:
  /// **'Read'**
  String get settingsSkillsRead;

  /// No description provided for @settingsSkillsEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get settingsSkillsEdit;

  /// No description provided for @settingsSkillsDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get settingsSkillsDelete;

  /// No description provided for @settingsSkillsFilesOf.
  ///
  /// In en, this message translates to:
  /// **'{shown} of {total} files'**
  String settingsSkillsFilesOf(int shown, int total);

  /// No description provided for @settingsSkillsFileTooLarge.
  ///
  /// In en, this message translates to:
  /// **'This file is larger than 1 MB, so it is not shown.'**
  String get settingsSkillsFileTooLarge;

  /// No description provided for @settingsSkillsFrontmatterWarning.
  ///
  /// In en, this message translates to:
  /// **'front matter could not be read'**
  String get settingsSkillsFrontmatterWarning;

  /// No description provided for @settingsSkillsNoSkillFile.
  ///
  /// In en, this message translates to:
  /// **'{name} has no SKILL.md.'**
  String settingsSkillsNoSkillFile(String name);

  /// No description provided for @settingsSkillsNameMismatch.
  ///
  /// In en, this message translates to:
  /// **'Its SKILL.md calls it {called}, but the folder is {name}. Agents use the file\'s name.'**
  String settingsSkillsNameMismatch(String called, String name);

  /// No description provided for @settingsSkillsDirGone.
  ///
  /// In en, this message translates to:
  /// **'The library folder for {name} is gone. Remove it to clear the record.'**
  String settingsSkillsDirGone(String name);

  /// No description provided for @settingsSkillsForeignInWay.
  ///
  /// In en, this message translates to:
  /// **'{agent} already has its own {path}. TresorOne will not replace it.'**
  String settingsSkillsForeignInWay(String agent, String path);

  /// No description provided for @settingsSkillsCopyFallback.
  ///
  /// In en, this message translates to:
  /// **'{agent} could not be linked, so a copy was made instead.'**
  String settingsSkillsCopyFallback(String agent);

  /// No description provided for @settingsSkillsOpOk.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Updated 1 agent.} other{Updated {count} agents.}}'**
  String settingsSkillsOpOk(int count);

  /// No description provided for @settingsSkillsOpFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not update the skills: {error}'**
  String settingsSkillsOpFailed(String error);

  /// No description provided for @settingsSkillsNewTitle.
  ///
  /// In en, this message translates to:
  /// **'New skill'**
  String get settingsSkillsNewTitle;

  /// No description provided for @settingsSkillsNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get settingsSkillsNameLabel;

  /// No description provided for @settingsSkillsNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. my-skill'**
  String get settingsSkillsNameHint;

  /// No description provided for @settingsSkillsNameHelper.
  ///
  /// In en, this message translates to:
  /// **'Letters, digits, - and _ — what the agents call it'**
  String get settingsSkillsNameHelper;

  /// No description provided for @settingsSkillsNameTaken.
  ///
  /// In en, this message translates to:
  /// **'There is a skill called {name} already.'**
  String settingsSkillsNameTaken(String name);

  /// No description provided for @settingsSkillsNameBad.
  ///
  /// In en, this message translates to:
  /// **'Use letters, digits, - and _ only.'**
  String get settingsSkillsNameBad;

  /// No description provided for @settingsSkillsNameReserved.
  ///
  /// In en, this message translates to:
  /// **'{name} is a reserved folder name in the library.'**
  String settingsSkillsNameReserved(String name);

  /// No description provided for @settingsSkillsDescLabel.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get settingsSkillsDescLabel;

  /// No description provided for @settingsSkillsDescHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Writes release notes. Use when asked for a changelog.'**
  String get settingsSkillsDescHint;

  /// No description provided for @settingsSkillsDescHelper.
  ///
  /// In en, this message translates to:
  /// **'What it does and when to use it: the agent reads this to decide when to load it'**
  String get settingsSkillsDescHelper;

  /// No description provided for @settingsSkillsDescRequired.
  ///
  /// In en, this message translates to:
  /// **'A skill needs a description: it is how an agent knows when to load it.'**
  String get settingsSkillsDescRequired;

  /// No description provided for @settingsSkillsDescTooLong.
  ///
  /// In en, this message translates to:
  /// **'The description is over 1024 characters.'**
  String get settingsSkillsDescTooLong;

  /// No description provided for @settingsSkillsCreate.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get settingsSkillsCreate;

  /// No description provided for @settingsSkillsConfirmSync.
  ///
  /// In en, this message translates to:
  /// **'Update {agent} for {skill}?'**
  String settingsSkillsConfirmSync(String agent, String skill);

  /// No description provided for @settingsSkillsConfirmSyncMany.
  ///
  /// In en, this message translates to:
  /// **'Apply to {count} agents?'**
  String settingsSkillsConfirmSyncMany(int count);

  /// No description provided for @settingsSkillsLinkAction.
  ///
  /// In en, this message translates to:
  /// **'link into {path}'**
  String settingsSkillsLinkAction(String path);

  /// No description provided for @settingsSkillsCopyAction.
  ///
  /// In en, this message translates to:
  /// **'copy into {path}'**
  String settingsSkillsCopyAction(String path);

  /// No description provided for @settingsSkillsRemoveAction.
  ///
  /// In en, this message translates to:
  /// **'remove our entry at {path}'**
  String settingsSkillsRemoveAction(String path);

  /// No description provided for @settingsSkillsKeepAction.
  ///
  /// In en, this message translates to:
  /// **'already in sync'**
  String get settingsSkillsKeepAction;

  /// No description provided for @settingsSkillsConfirmWrite.
  ///
  /// In en, this message translates to:
  /// **'Write changes'**
  String get settingsSkillsConfirmWrite;

  /// No description provided for @settingsSkillsNoChanges.
  ///
  /// In en, this message translates to:
  /// **'Nothing to change.'**
  String get settingsSkillsNoChanges;

  /// No description provided for @settingsSkillsWillCreate.
  ///
  /// In en, this message translates to:
  /// **'will be created'**
  String get settingsSkillsWillCreate;

  /// No description provided for @settingsSkillsDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete {name}?'**
  String settingsSkillsDeleteTitle(String name);

  /// No description provided for @settingsSkillsDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{It is not given to any agent.} =1{It is given to 1 agent, and our entry there is taken away; anything the agent has of its own stays.} other{It is given to {count} agents, and our entries there are taken away; anything the agents have of their own stays.}}'**
  String settingsSkillsDeleteBody(int count);

  /// No description provided for @settingsSkillsKeepBackup.
  ///
  /// In en, this message translates to:
  /// **'Keep a copy in backups'**
  String get settingsSkillsKeepBackup;

  /// No description provided for @settingsSkillsDeleted.
  ///
  /// In en, this message translates to:
  /// **'{name} deleted.'**
  String settingsSkillsDeleted(String name);

  /// No description provided for @settingsSkillsSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved.'**
  String get settingsSkillsSaved;

  /// No description provided for @settingsSkillsInstalled.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Installed 1 skill into the library.} other{Installed {count} skills into the library.}}'**
  String settingsSkillsInstalled(int count);

  /// No description provided for @settingsSkillsInstallHint.
  ///
  /// In en, this message translates to:
  /// **'owner/repo, a GitHub or GitLab link, any git repository\'s address, or a folder on this computer'**
  String get settingsSkillsInstallHint;

  /// No description provided for @settingsSkillsPickFolder.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get settingsSkillsPickFolder;

  /// No description provided for @settingsSkillsFind.
  ///
  /// In en, this message translates to:
  /// **'Find skills'**
  String get settingsSkillsFind;

  /// No description provided for @settingsSkillsFinding.
  ///
  /// In en, this message translates to:
  /// **'Looking…'**
  String get settingsSkillsFinding;

  /// No description provided for @settingsSkillsInstallCount.
  ///
  /// In en, this message translates to:
  /// **'Install {count}'**
  String settingsSkillsInstallCount(int count);

  /// No description provided for @settingsSkillsProbeNone.
  ///
  /// In en, this message translates to:
  /// **'No SKILL.md was found there.'**
  String get settingsSkillsProbeNone;

  /// No description provided for @settingsSkillsProbeBadAddress.
  ///
  /// In en, this message translates to:
  /// **'That is not an address TresorOne can read.'**
  String get settingsSkillsProbeBadAddress;

  /// No description provided for @settingsSkillsNeedsGit.
  ///
  /// In en, this message translates to:
  /// **'Installing from a git repository runs git, and git is not installed here (or is not on PATH). Install git and try again.'**
  String get settingsSkillsNeedsGit;

  /// No description provided for @settingsSkillsNeedsNetwork.
  ///
  /// In en, this message translates to:
  /// **'GitHub sources need an internet connection; other git repositories need git on PATH.'**
  String get settingsSkillsNeedsNetwork;

  /// No description provided for @settingsSkillsTooLarge.
  ///
  /// In en, this message translates to:
  /// **'That source is over 200 MB and cannot be installed.'**
  String get settingsSkillsTooLarge;

  /// No description provided for @settingsSkillsPrivateRepo.
  ///
  /// In en, this message translates to:
  /// **'TresorOne cannot read a private repository.'**
  String get settingsSkillsPrivateRepo;

  /// No description provided for @settingsSkillsImportedFrom.
  ///
  /// In en, this message translates to:
  /// **'imported from {path}'**
  String settingsSkillsImportedFrom(String path);

  /// No description provided for @settingsSkillsInstalledFrom.
  ///
  /// In en, this message translates to:
  /// **'installed from {source}'**
  String settingsSkillsInstalledFrom(String source);

  /// No description provided for @settingsSkillsDiscoverTitle.
  ///
  /// In en, this message translates to:
  /// **'Discover skills'**
  String get settingsSkillsDiscoverTitle;

  /// No description provided for @settingsSkillsDiscoverTooltip.
  ///
  /// In en, this message translates to:
  /// **'Browse skills.sh\'s most-installed skills, or search it, and add one to the library.'**
  String get settingsSkillsDiscoverTooltip;

  /// No description provided for @settingsSkillsDiscoverHint.
  ///
  /// In en, this message translates to:
  /// **'Search skills on skills.sh — react, pdf, testing…'**
  String get settingsSkillsDiscoverHint;

  /// No description provided for @settingsSkillsDiscoverPrompt.
  ///
  /// In en, this message translates to:
  /// **'Press Popular for skills.sh\'s most-installed skills, or type to search.'**
  String get settingsSkillsDiscoverPrompt;

  /// No description provided for @settingsSkillsDiscoverEmpty.
  ///
  /// In en, this message translates to:
  /// **'skills.sh has no skill for that search.'**
  String get settingsSkillsDiscoverEmpty;

  /// No description provided for @settingsSkillsDiscoverOffersCount.
  ///
  /// In en, this message translates to:
  /// **'{installs} installs'**
  String settingsSkillsDiscoverOffersCount(String installs);

  /// No description provided for @settingsSkillsDiscoverInstalls.
  ///
  /// In en, this message translates to:
  /// **'{count} installs'**
  String settingsSkillsDiscoverInstalls(String count);

  /// No description provided for @settingsSkillsDiscoverOfficialTooltip.
  ///
  /// In en, this message translates to:
  /// **'Official — from the team that makes it'**
  String get settingsSkillsDiscoverOfficialTooltip;

  /// No description provided for @settingsSkillsDiscoverAdded.
  ///
  /// In en, this message translates to:
  /// **'Added'**
  String get settingsSkillsDiscoverAdded;

  /// No description provided for @settingsSkillsDiscoverAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get settingsSkillsDiscoverAdd;

  /// No description provided for @settingsSkillsDiscoverAdding.
  ///
  /// In en, this message translates to:
  /// **'Adding…'**
  String get settingsSkillsDiscoverAdding;

  /// No description provided for @settingsSkillsDiscoverRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get settingsSkillsDiscoverRetry;

  /// No description provided for @settingsSkillsDiscoverOffline.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the skills catalog.'**
  String get settingsSkillsDiscoverOffline;

  /// No description provided for @settingsSkillsDiscoverBadResponse.
  ///
  /// In en, this message translates to:
  /// **'The skills catalog sent something TresorOne could not read.'**
  String get settingsSkillsDiscoverBadResponse;

  /// No description provided for @settingsSkillsDiscoverConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Add this skill?'**
  String get settingsSkillsDiscoverConfirmTitle;

  /// No description provided for @settingsSkillsDiscoverWillLink.
  ///
  /// In en, this message translates to:
  /// **'link it into {agent}\'s skills folder'**
  String settingsSkillsDiscoverWillLink(String agent);

  /// No description provided for @settingsSkillsDiscoverWillCopy.
  ///
  /// In en, this message translates to:
  /// **'copy the skill from {source} into the library'**
  String settingsSkillsDiscoverWillCopy(String source);

  /// No description provided for @settingsSkillsDiscoverInstalled.
  ///
  /// In en, this message translates to:
  /// **'{name} added to the library.'**
  String settingsSkillsDiscoverInstalled(Object name);

  /// No description provided for @settingsMcpServersTitle.
  ///
  /// In en, this message translates to:
  /// **'MCP servers'**
  String get settingsMcpServersTitle;

  /// No description provided for @settingsMcpServersSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Add a server once, hand it to your agents'**
  String get settingsMcpServersSubtitle;

  /// No description provided for @settingsMcpServersTooltip.
  ///
  /// In en, this message translates to:
  /// **'Keep one list of MCP servers on this machine and write each into the agents you pick.'**
  String get settingsMcpServersTooltip;

  /// No description provided for @settingsMcpServersLibrarySection.
  ///
  /// In en, this message translates to:
  /// **'Servers'**
  String get settingsMcpServersLibrarySection;

  /// No description provided for @settingsMcpServersFoundSection.
  ///
  /// In en, this message translates to:
  /// **'Migration'**
  String get settingsMcpServersFoundSection;

  /// No description provided for @settingsMcpServersFoundNote.
  ///
  /// In en, this message translates to:
  /// **'Not managed by TresorOne — click the Migrate button to let TresorOne manage it'**
  String get settingsMcpServersFoundNote;

  /// No description provided for @settingsMcpServersFoundCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 server in your agents} other{{count} servers in your agents}}'**
  String settingsMcpServersFoundCount(int count);

  /// No description provided for @settingsMcpServersFoundBringIn.
  ///
  /// In en, this message translates to:
  /// **'Migrate'**
  String get settingsMcpServersFoundBringIn;

  /// No description provided for @settingsMcpServersFoundBringInAll.
  ///
  /// In en, this message translates to:
  /// **'Migrate all'**
  String get settingsMcpServersFoundBringInAll;

  /// No description provided for @settingsMcpServersFoundTitles.
  ///
  /// In en, this message translates to:
  /// **'Migrating keeps it in the library: {agents} go on having it, and you can give it to the others'**
  String settingsMcpServersFoundTitles(String agents);

  /// No description provided for @settingsMcpServersAdopted.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Brought 1 server into the library.} other{Brought {count} servers into the library.}}'**
  String settingsMcpServersAdopted(int count);

  /// No description provided for @settingsMcpServersAgentsSection.
  ///
  /// In en, this message translates to:
  /// **'Agents'**
  String get settingsMcpServersAgentsSection;

  /// No description provided for @settingsMcpServersRescan.
  ///
  /// In en, this message translates to:
  /// **'Rescan'**
  String get settingsMcpServersRescan;

  /// No description provided for @settingsMcpServersCheckAll.
  ///
  /// In en, this message translates to:
  /// **'Check all'**
  String get settingsMcpServersCheckAll;

  /// No description provided for @settingsMcpServersLoadError.
  ///
  /// In en, this message translates to:
  /// **'Could not read the MCP server library: {error}'**
  String settingsMcpServersLoadError(String error);

  /// No description provided for @settingsMcpServersEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No MCP servers yet'**
  String get settingsMcpServersEmptyTitle;

  /// No description provided for @settingsMcpServersEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Add a server once and switch it on for the agents that should have it.'**
  String get settingsMcpServersEmptyBody;

  /// No description provided for @settingsMcpServersSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search servers'**
  String get settingsMcpServersSearchHint;

  /// No description provided for @settingsMcpServersSearchEmpty.
  ///
  /// In en, this message translates to:
  /// **'No server matches that search.'**
  String get settingsMcpServersSearchEmpty;

  /// No description provided for @settingsMcpServersUnavailableAgents.
  ///
  /// In en, this message translates to:
  /// **'Unavailable agents'**
  String get settingsMcpServersUnavailableAgents;

  /// No description provided for @settingsMcpServersUnsupportedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} supported agents were not found on this machine'**
  String settingsMcpServersUnsupportedCount(int count);

  /// No description provided for @settingsMcpServersTargetMissing.
  ///
  /// In en, this message translates to:
  /// **'{agent} is not set up on this machine.'**
  String settingsMcpServersTargetMissing(String agent);

  /// No description provided for @settingsMcpServersTagOff.
  ///
  /// In en, this message translates to:
  /// **'turned off'**
  String get settingsMcpServersTagOff;

  /// No description provided for @settingsMcpServersTagStale.
  ///
  /// In en, this message translates to:
  /// **'out of date'**
  String get settingsMcpServersTagStale;

  /// No description provided for @settingsMcpServersTagUnsupported.
  ///
  /// In en, this message translates to:
  /// **'cannot take a URL server'**
  String get settingsMcpServersTagUnsupported;

  /// No description provided for @settingsMcpServersAdd.
  ///
  /// In en, this message translates to:
  /// **'Add server'**
  String get settingsMcpServersAdd;

  /// No description provided for @settingsMcpServersNewTitle.
  ///
  /// In en, this message translates to:
  /// **'New MCP server'**
  String get settingsMcpServersNewTitle;

  /// No description provided for @settingsMcpServersEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit {name}'**
  String settingsMcpServersEditTitle(String name);

  /// No description provided for @settingsMcpServersNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get settingsMcpServersNameLabel;

  /// No description provided for @settingsMcpServersNameHint.
  ///
  /// In en, this message translates to:
  /// **'github'**
  String get settingsMcpServersNameHint;

  /// No description provided for @settingsMcpServersNameHelper.
  ///
  /// In en, this message translates to:
  /// **'Letters, digits, - and _ — what the agents call it'**
  String get settingsMcpServersNameHelper;

  /// No description provided for @settingsMcpServersNameTaken.
  ///
  /// In en, this message translates to:
  /// **'A server by that name is already in the library.'**
  String get settingsMcpServersNameTaken;

  /// No description provided for @settingsMcpServersNameBad.
  ///
  /// In en, this message translates to:
  /// **'Use letters, digits, - and _ only, up to 64 characters.'**
  String get settingsMcpServersNameBad;

  /// No description provided for @settingsMcpServersNoteLabel.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get settingsMcpServersNoteLabel;

  /// No description provided for @settingsMcpServersNoteHelper.
  ///
  /// In en, this message translates to:
  /// **'For you only; never written to an agent.'**
  String get settingsMcpServersNoteHelper;

  /// No description provided for @settingsMcpServersNoteTooLong.
  ///
  /// In en, this message translates to:
  /// **'A note is at most 200 characters.'**
  String get settingsMcpServersNoteTooLong;

  /// No description provided for @settingsMcpServersRunsAs.
  ///
  /// In en, this message translates to:
  /// **'Runs as'**
  String get settingsMcpServersRunsAs;

  /// No description provided for @settingsMcpServersTransportStdio.
  ///
  /// In en, this message translates to:
  /// **'Command'**
  String get settingsMcpServersTransportStdio;

  /// No description provided for @settingsMcpServersTransportHttp.
  ///
  /// In en, this message translates to:
  /// **'HTTP'**
  String get settingsMcpServersTransportHttp;

  /// No description provided for @settingsMcpServersTransportSse.
  ///
  /// In en, this message translates to:
  /// **'SSE'**
  String get settingsMcpServersTransportSse;

  /// No description provided for @settingsMcpServersCommandLabel.
  ///
  /// In en, this message translates to:
  /// **'Command'**
  String get settingsMcpServersCommandLabel;

  /// No description provided for @settingsMcpServersCommandHint.
  ///
  /// In en, this message translates to:
  /// **'npx -y @modelcontextprotocol/server-filesystem'**
  String get settingsMcpServersCommandHint;

  /// No description provided for @settingsMcpServersCommandEmpty.
  ///
  /// In en, this message translates to:
  /// **'A command is needed.'**
  String get settingsMcpServersCommandEmpty;

  /// No description provided for @settingsMcpServersArgsLabel.
  ///
  /// In en, this message translates to:
  /// **'Arguments'**
  String get settingsMcpServersArgsLabel;

  /// No description provided for @settingsMcpServersArgsHelper.
  ///
  /// In en, this message translates to:
  /// **'One per line'**
  String get settingsMcpServersArgsHelper;

  /// No description provided for @settingsMcpServersEnvLabel.
  ///
  /// In en, this message translates to:
  /// **'Environment'**
  String get settingsMcpServersEnvLabel;

  /// No description provided for @settingsMcpServersUrlLabel.
  ///
  /// In en, this message translates to:
  /// **'URL'**
  String get settingsMcpServersUrlLabel;

  /// No description provided for @settingsMcpServersUrlHint.
  ///
  /// In en, this message translates to:
  /// **'https://example.com/mcp'**
  String get settingsMcpServersUrlHint;

  /// No description provided for @settingsMcpServersUrlBad.
  ///
  /// In en, this message translates to:
  /// **'The URL has to start with http:// or https://.'**
  String get settingsMcpServersUrlBad;

  /// No description provided for @settingsMcpServersHeadersLabel.
  ///
  /// In en, this message translates to:
  /// **'Headers'**
  String get settingsMcpServersHeadersLabel;

  /// No description provided for @settingsMcpServersPairsKey.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get settingsMcpServersPairsKey;

  /// No description provided for @settingsMcpServersPairsValue.
  ///
  /// In en, this message translates to:
  /// **'Value'**
  String get settingsMcpServersPairsValue;

  /// No description provided for @settingsMcpServersPairsAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get settingsMcpServersPairsAdd;

  /// No description provided for @settingsMcpServersSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get settingsMcpServersSave;

  /// No description provided for @settingsMcpServersSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get settingsMcpServersSaving;

  /// No description provided for @settingsMcpServersRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get settingsMcpServersRemove;

  /// No description provided for @settingsMcpServersCopyConfig.
  ///
  /// In en, this message translates to:
  /// **'Copy config'**
  String get settingsMcpServersCopyConfig;

  /// No description provided for @settingsMcpServersCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied.'**
  String get settingsMcpServersCopied;

  /// No description provided for @settingsMcpServersConfirmWrite.
  ///
  /// In en, this message translates to:
  /// **'Write changes'**
  String get settingsMcpServersConfirmWrite;

  /// No description provided for @settingsMcpServersWillCreate.
  ///
  /// In en, this message translates to:
  /// **'will be created'**
  String get settingsMcpServersWillCreate;

  /// No description provided for @settingsMcpServersNoChanges.
  ///
  /// In en, this message translates to:
  /// **'Nothing to change.'**
  String get settingsMcpServersNoChanges;

  /// No description provided for @settingsMcpServersWillWrite.
  ///
  /// In en, this message translates to:
  /// **'Writes {name} into this agent\'s config'**
  String settingsMcpServersWillWrite(String name);

  /// No description provided for @settingsMcpServersWillRemove.
  ///
  /// In en, this message translates to:
  /// **'Takes {name} out of this agent\'s config'**
  String settingsMcpServersWillRemove(String name);

  /// No description provided for @settingsMcpServersDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete {name}?'**
  String settingsMcpServersDeleteTitle(String name);

  /// No description provided for @settingsMcpServersDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{It is not in any agent\'s config.} =1{It is in 1 agent\'s config, and that entry is taken out.} other{It is in {count} agents\' configs, and those entries are taken out.}}'**
  String settingsMcpServersDeleteBody(int count);

  /// No description provided for @settingsMcpServersDeleted.
  ///
  /// In en, this message translates to:
  /// **'Deleted {name}.'**
  String settingsMcpServersDeleted(String name);

  /// No description provided for @settingsMcpServersOpOk.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Updated 1 agent.} other{Updated {count} agents.}}'**
  String settingsMcpServersOpOk(int count);

  /// No description provided for @settingsMcpServersOpFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not update the MCP servers: {error}'**
  String settingsMcpServersOpFailed(String error);

  /// No description provided for @settingsMcpServersCheckOk.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Connected} =1{Connected · 1 tool} other{Connected · {count} tools}}'**
  String settingsMcpServersCheckOk(int count);

  /// No description provided for @settingsMcpServersCheckAuth.
  ///
  /// In en, this message translates to:
  /// **'Needs a sign-in or a key'**
  String get settingsMcpServersCheckAuth;

  /// No description provided for @settingsMcpServersCheckError.
  ///
  /// In en, this message translates to:
  /// **'Could not connect: {why}'**
  String settingsMcpServersCheckError(String why);

  /// No description provided for @settingsMcpServersCheckChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get settingsMcpServersCheckChecking;

  /// No description provided for @settingsMcpServersCheckTools.
  ///
  /// In en, this message translates to:
  /// **'Tools'**
  String get settingsMcpServersCheckTools;

  /// No description provided for @settingsMcpServersWhyNotfound.
  ///
  /// In en, this message translates to:
  /// **'the command was not found'**
  String get settingsMcpServersWhyNotfound;

  /// No description provided for @settingsMcpServersWhyStart.
  ///
  /// In en, this message translates to:
  /// **'it could not be started'**
  String get settingsMcpServersWhyStart;

  /// No description provided for @settingsMcpServersWhyExited.
  ///
  /// In en, this message translates to:
  /// **'it exited before answering'**
  String get settingsMcpServersWhyExited;

  /// No description provided for @settingsMcpServersWhyTimeout.
  ///
  /// In en, this message translates to:
  /// **'it did not answer in time'**
  String get settingsMcpServersWhyTimeout;

  /// No description provided for @settingsMcpServersWhyHttp.
  ///
  /// In en, this message translates to:
  /// **'it answered with an error'**
  String get settingsMcpServersWhyHttp;

  /// No description provided for @settingsMcpServersWhyRefused.
  ///
  /// In en, this message translates to:
  /// **'the connection was refused'**
  String get settingsMcpServersWhyRefused;

  /// No description provided for @settingsMcpServersWhyUnreachable.
  ///
  /// In en, this message translates to:
  /// **'it could not be reached'**
  String get settingsMcpServersWhyUnreachable;

  /// No description provided for @settingsMcpServersWhyProtocol.
  ///
  /// In en, this message translates to:
  /// **'it did not speak MCP'**
  String get settingsMcpServersWhyProtocol;

  /// No description provided for @settingsMcpServersWhyNovar.
  ///
  /// In en, this message translates to:
  /// **'a variable in it is not set on this machine'**
  String get settingsMcpServersWhyNovar;

  /// No description provided for @settingsMcpServersWhyUnknown.
  ///
  /// In en, this message translates to:
  /// **'unknown error'**
  String get settingsMcpServersWhyUnknown;

  /// No description provided for @settingsMcpServersDiscoverTitle.
  ///
  /// In en, this message translates to:
  /// **'Discover MCP servers'**
  String get settingsMcpServersDiscoverTitle;

  /// No description provided for @settingsMcpServersDiscoverTooltip.
  ///
  /// In en, this message translates to:
  /// **'The MCP Registry\'s most popular servers, and a search — add one to the library.'**
  String get settingsMcpServersDiscoverTooltip;

  /// No description provided for @settingsMcpServersDiscoverHint.
  ///
  /// In en, this message translates to:
  /// **'Search the MCP Registry — GitHub, Postgres, Figma…'**
  String get settingsMcpServersDiscoverHint;

  /// No description provided for @settingsMcpServersDiscoverPrompt.
  ///
  /// In en, this message translates to:
  /// **'Showing the most popular MCP servers. Type to search the registry.'**
  String get settingsMcpServersDiscoverPrompt;

  /// No description provided for @settingsMcpServersDiscoverEmpty.
  ///
  /// In en, this message translates to:
  /// **'The MCP Registry has no server for \"{query}\".'**
  String settingsMcpServersDiscoverEmpty(String query);

  /// No description provided for @settingsMcpServersDiscoverOffline.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the MCP Registry.'**
  String get settingsMcpServersDiscoverOffline;

  /// No description provided for @settingsMcpServersDiscoverBadResponse.
  ///
  /// In en, this message translates to:
  /// **'The MCP Registry sent something TresorOne could not read.'**
  String get settingsMcpServersDiscoverBadResponse;

  /// No description provided for @settingsMcpServersDiscoverRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get settingsMcpServersDiscoverRetry;

  /// No description provided for @settingsMcpServersDiscoverAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get settingsMcpServersDiscoverAdd;

  /// No description provided for @settingsMcpServersDiscoverAddWithInputs.
  ///
  /// In en, this message translates to:
  /// **'Add…'**
  String get settingsMcpServersDiscoverAddWithInputs;

  /// No description provided for @settingsMcpServersDiscoverAdded.
  ///
  /// In en, this message translates to:
  /// **'Added'**
  String get settingsMcpServersDiscoverAdded;

  /// No description provided for @settingsMcpServersDiscoverBadgeRemote.
  ///
  /// In en, this message translates to:
  /// **'Remote'**
  String get settingsMcpServersDiscoverBadgeRemote;

  /// No description provided for @settingsMcpServersDiscoverBadgeInputs.
  ///
  /// In en, this message translates to:
  /// **'Needs setup'**
  String get settingsMcpServersDiscoverBadgeInputs;

  /// No description provided for @settingsMcpServersDiscoverOptional.
  ///
  /// In en, this message translates to:
  /// **'{label} (optional)'**
  String settingsMcpServersDiscoverOptional(String label);

  /// No description provided for @settingsMcpServersDiscoverNeeded.
  ///
  /// In en, this message translates to:
  /// **'{what} is needed.'**
  String settingsMcpServersDiscoverNeeded(String what);

  /// No description provided for @settingsMcpServersDiscoverSetAsEnv.
  ///
  /// In en, this message translates to:
  /// **'Set as the {key} environment variable'**
  String settingsMcpServersDiscoverSetAsEnv(String key);

  /// No description provided for @settingsMcpServersDiscoverSentAsHeader.
  ///
  /// In en, this message translates to:
  /// **'Sent as the {key} header'**
  String settingsMcpServersDiscoverSentAsHeader(String key);

  /// No description provided for @settingsMcpServersDiscoverAsArgument.
  ///
  /// In en, this message translates to:
  /// **'Added as the {label} argument'**
  String settingsMcpServersDiscoverAsArgument(String label);

  /// No description provided for @settingsMcpServersDiscoverAddToLibrary.
  ///
  /// In en, this message translates to:
  /// **'Add to the library'**
  String get settingsMcpServersDiscoverAddToLibrary;

  /// No description provided for @settingsMcpServersDiscoverConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Add this server?'**
  String get settingsMcpServersDiscoverConfirmTitle;

  /// No description provided for @settingsMcpServersDiscoverInstalled.
  ///
  /// In en, this message translates to:
  /// **'{name} added to the library.'**
  String settingsMcpServersDiscoverInstalled(Object name);

  /// No description provided for @settingsSkillsUnsupportedTooltip.
  ///
  /// In en, this message translates to:
  /// **'{agent} is not set up on this machine.'**
  String settingsSkillsUnsupportedTooltip(String agent);

  /// No description provided for @settingsMcpServersUnsupportedTooltip.
  ///
  /// In en, this message translates to:
  /// **'{agent} is not set up on this machine.'**
  String settingsMcpServersUnsupportedTooltip(String agent);

  /// No description provided for @settingsSkillsDiscoverOpen.
  ///
  /// In en, this message translates to:
  /// **'Open {name} on skills.sh'**
  String settingsSkillsDiscoverOpen(String name);

  /// No description provided for @settingsMcpServersDiscoverOpen.
  ///
  /// In en, this message translates to:
  /// **'Open {name}\'s page'**
  String settingsMcpServersDiscoverOpen(String name);

  /// No description provided for @settingsSkillsDiscoverSheetAgents.
  ///
  /// In en, this message translates to:
  /// **'Agents'**
  String get settingsSkillsDiscoverSheetAgents;

  /// No description provided for @settingsSkillsDiscoverSheetAgentsHint.
  ///
  /// In en, this message translates to:
  /// **'Untick all to keep it in the library only.'**
  String get settingsSkillsDiscoverSheetAgentsHint;

  /// No description provided for @settingsSkillsDiscoverAddToLibrary.
  ///
  /// In en, this message translates to:
  /// **'Add to the library'**
  String get settingsSkillsDiscoverAddToLibrary;

  /// No description provided for @settingsMcpServersDiscoverHomepage.
  ///
  /// In en, this message translates to:
  /// **'Homepage'**
  String get settingsMcpServersDiscoverHomepage;

  /// No description provided for @settingsCatalogPrevPage.
  ///
  /// In en, this message translates to:
  /// **'Previous page'**
  String get settingsCatalogPrevPage;

  /// No description provided for @settingsCatalogNextPage.
  ///
  /// In en, this message translates to:
  /// **'Next page'**
  String get settingsCatalogNextPage;

  /// No description provided for @settingsCatalogPageOf.
  ///
  /// In en, this message translates to:
  /// **'Page {page} of {pages}'**
  String settingsCatalogPageOf(int page, int pages);

  /// No description provided for @settingsOpenFolder.
  ///
  /// In en, this message translates to:
  /// **'Open folder'**
  String get settingsOpenFolder;

  /// No description provided for @settingsSkillsOpenFolderFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open {path}'**
  String settingsSkillsOpenFolderFailed(String path);

  /// No description provided for @settingsMcpServersOpenFolderFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open {path}'**
  String settingsMcpServersOpenFolderFailed(String path);

  /// No description provided for @settingsMigrationAgents.
  ///
  /// In en, this message translates to:
  /// **'Available in'**
  String get settingsMigrationAgents;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
