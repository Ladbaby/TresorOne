// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get aboutBuildInformation => 'Build Information';

  @override
  String get aboutConnectedDaemon => 'Connected Daemon';

  @override
  String get aboutDaemonBuildTimeLabel => 'Daemon build time';

  @override
  String get aboutDaemonVersionLabel => 'Daemon version';

  @override
  String get aboutEndpointLabel => 'Endpoint';

  @override
  String get aboutLicenseNotice =>
      'Built with Flutter. TresorOne is licensed under MIT.';

  @override
  String get aboutLinks => 'Links';

  @override
  String get aboutNoDaemonConnected => 'No daemon connected';

  @override
  String get aboutProviderDialectsLabel => 'Provider dialects';

  @override
  String get aboutRoutingLabel => 'Routing';

  @override
  String get aboutSdkLabel => 'SDK';

  @override
  String get aboutStateManagementLabel => 'State Management';

  @override
  String get aboutTagline => 'Cross-platform client for Tresor LLM gateway';

  @override
  String get aboutTresorGithub => 'Tresor on GitHub';

  @override
  String get aboutTresorOneGithub => 'TresorOne on GitHub';

  @override
  String get aboutUnknownUnavailable => 'Unknown / unavailable';

  @override
  String aboutVersion(String version) {
    return 'Version $version';
  }

  @override
  String get actionCancel => 'Cancel';

  @override
  String get actionClose => 'Close';

  @override
  String get actionConfirm => 'Confirm';

  @override
  String get actionCreate => 'Create';

  @override
  String get actionDelete => 'Delete';

  @override
  String get actionDismiss => 'Dismiss';

  @override
  String get actionEdit => 'Edit';

  @override
  String get actionRefresh => 'Refresh';

  @override
  String get actionRetry => 'Retry';

  @override
  String get actionSave => 'Save';

  @override
  String get aliasAddGroupTooltip => 'Add alias group';

  @override
  String get aliasAddToGroup => 'Add to Group';

  @override
  String aliasAddedToGroup(int count, String inputModelId) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Added $count aliases to group \"$inputModelId\"',
      one: 'Added 1 alias to group \"$inputModelId\"',
    );
    return '$_temp0';
  }

  @override
  String aliasAlreadyInGroup(String names) {
    return 'Already in group (hidden): $names';
  }

  @override
  String get aliasAnnouncedAddName => 'Add Name';

  @override
  String aliasAnnouncedDuplicateError(String raw) {
    return '\"$raw\" is already in the list';
  }

  @override
  String get aliasAnnouncedEmptyError => 'Name must not be empty';

  @override
  String get aliasAnnouncedHint => 'Type an announced name';

  @override
  String get aliasAnnouncedLabel => '(Optional) Announced names';

  @override
  String get aliasAnnouncedTooltip =>
      'The regex pattern will not appear in LLM Apps\' \"Fetch Available Models\" results (i.e., /v1/models results). Instead, you can specify concrete model IDs here that will appear in available models. (e.g., regex pattern \"claude-sonnet.*\" is not discoverable, but its announced names \"claude-sonnet-4-6\" and \"claude-sonnet-5\" are discoverable.)  Each name must match the regex pattern above, and must not collide with existing provider model IDs or other aliases.';

  @override
  String aliasAnnouncedUpdateFailed(String error) {
    return 'Failed to update announced names: $error';
  }

  @override
  String get aliasCardActiveUnavailable =>
      'Configured active • target unavailable';

  @override
  String get aliasCardSelected => 'Selected';

  @override
  String get aliasCardTapToSelect => 'Tap to select';

  @override
  String get aliasCardTargetUnavailable => 'Target unavailable';

  @override
  String aliasCreatedFor(int count, String inputModelId) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Created $count aliases for \"$inputModelId\"',
      one: 'Created 1 alias for \"$inputModelId\"',
    );
    return '$_temp0';
  }

  @override
  String aliasDeleteAliasMessage(String outputModelId, String inputModelId) {
    return 'Delete alias \"$outputModelId\" for \"$inputModelId\"?';
  }

  @override
  String get aliasDeleteAliasTitle => 'Delete Alias';

  @override
  String get aliasDeleteGroupConfirm => 'Delete Group';

  @override
  String aliasDeleteGroupMessage(String inputModelId) {
    return 'Delete all aliases for input model \"$inputModelId\"? This cannot be undone.';
  }

  @override
  String get aliasDeleteGroupTitle => 'Delete Group';

  @override
  String get aliasDeleteGroupTooltip => 'Delete group';

  @override
  String get aliasDisabledSuffix => ' (disabled)';

  @override
  String get aliasEmptyMessage =>
      'Create your first alias group to map input models to providers.';

  @override
  String get aliasEmptyTitle => 'No aliases yet';

  @override
  String get aliasErrorLoading => 'Error loading aliases';

  @override
  String get aliasGraphFailedToNext => 'failed → try next';

  @override
  String get aliasGraphNoOptions => 'This group has no options yet';

  @override
  String get aliasGraphPillLabel => 'ALIAS';

  @override
  String get aliasGraphStageDefault =>
      'Tap an option to choose it. Every request goes there.';

  @override
  String get aliasGraphStageFallback =>
      'Try each option in order until one answers.';

  @override
  String get aliasGraphStageLoadBalance =>
      'Requests spread across all model options.';

  @override
  String get aliasInputHintPlain => 'e.g. gpt-4, claude-sonnet-4-20250514';

  @override
  String get aliasInputHintRegex => 'e.g. claude-opus.*, gpt-.*';

  @override
  String get aliasInputModelField => 'Input Model ID';

  @override
  String get aliasInputModelHelp =>
      'Model name requested by client apps. Resolution checks an active non-regex exact alias first, then a directly registered provider model, then a regex alias or its announced name. A broad catch-all regex does not override an exact provider model, even when its group is ordered earlier. Disabled providers are unavailable; the daemon owns routing resolution.';

  @override
  String get aliasInputModelPrefilled => 'Pre-filled from the group';

  @override
  String get aliasInputModelSubtitle => 'The model name clients request';

  @override
  String get aliasInputModelTitle => 'Input Model';

  @override
  String get aliasInputRequired => 'Input model ID is required';

  @override
  String get aliasInvalidRegex => 'Invalid regular expression';

  @override
  String get aliasListHelp =>
      'Change the actual model in use for client apps. e.g., In order to let Claude Code (the client app) use Deepseek V4 Flash (the provider\'s model), create a new alias group named \'claude.*\', enable regex pattern such that it matches \'claude-opus\', \'claude-sonnet\', and \'claude-haiku\', then add \'deepseek-v4-flash\' in output model IDs.';

  @override
  String aliasMoveDown(String modelId) {
    return 'Move down $modelId';
  }

  @override
  String aliasMoveUp(String modelId) {
    return 'Move up $modelId';
  }

  @override
  String get aliasNewAlias => 'New Alias';

  @override
  String get aliasNoProvidersMessage =>
      'Create a provider first before adding aliases.';

  @override
  String get aliasNoProvidersTitle => 'No providers configured';

  @override
  String get aliasOptionButton => 'Option';

  @override
  String aliasOptionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count options',
      one: '1 option',
    );
    return '$_temp0';
  }

  @override
  String get aliasOutputHint => 'e.g. gpt-4o, claude-sonnet-4-20250514';

  @override
  String get aliasOutputModelSubtitle =>
      'The model ID used when calling this provider';

  @override
  String get aliasOutputModelTitle => 'Output Model ID';

  @override
  String get aliasOutputModelTooltip =>
      'Model(s) you actually want to use, from the provider. Tresor will route requests to the selected provider model instead.';

  @override
  String get aliasOutputRequired => 'Output model ID is required';

  @override
  String aliasPriority(int index) {
    return 'Priority $index';
  }

  @override
  String get aliasProviderSection => 'Provider';

  @override
  String get aliasProviderUnavailable =>
      'Selected provider is unavailable or disabled';

  @override
  String get aliasRegexPattern => 'Regex Pattern';

  @override
  String get aliasRegexPatternSubtitle =>
      'Treat the input model ID as a regular expression that matches whole model families (RE2 syntax).';

  @override
  String get aliasRegexPill => 'regex';

  @override
  String get aliasRouteModeDefault => 'Default';

  @override
  String get aliasRouteModeFallback => 'Fallback';

  @override
  String get aliasRouteModeLoadBalance => 'Load Balance';

  @override
  String get aliasRoutingLabel => 'Routing';

  @override
  String aliasRoutingModeFor(String inputModelId) {
    return 'Routing mode for $inputModelId';
  }

  @override
  String aliasSaveFailed(String error) {
    return 'Save failed: $error';
  }

  @override
  String aliasSaveRoutingFailed(String error) {
    return 'Could not save routing: $error';
  }

  @override
  String get aliasSelectModelsAbove => 'Select one or more models above';

  @override
  String get aliasSelectProvider => 'Select a provider';

  @override
  String get aliasSelectProviderRequired => 'Please select a provider';

  @override
  String aliasSelectedCount(int count, String names) {
    return '$count selected: $names';
  }

  @override
  String aliasTemplateAdded(String name) {
    return 'Added alias group \"$name\"';
  }

  @override
  String get aliasTemplateEditFirst => 'Edit first';

  @override
  String get aliasTemplateEvenDescription =>
      'The strongest model, taken in turn over every provider that serves it';

  @override
  String get aliasTemplateEvenName => 'Spread evenly';

  @override
  String aliasTemplateFailed(String error) {
    return 'Could not add alias template: $error';
  }

  @override
  String get aliasTemplateIntro =>
      'Start from an alias template: made of your own models, added in a click';

  @override
  String aliasTemplateRemoveOption(String modelId) {
    return 'Remove $modelId from this template';
  }

  @override
  String aliasTemplateNeedCheap(String name) {
    return 'Needs a model cheap beside $name';
  }

  @override
  String get aliasTemplateNeedProvider => 'Add a provider first';

  @override
  String aliasTemplateNeedProviders(String name) {
    return 'Needs models from two providers: $name is the only one';
  }

  @override
  String aliasTemplateNeedShared(String name) {
    return 'Needs one model from two providers: $name is the only one that serves it';
  }

  @override
  String get aliasTemplateSteadyDescription =>
      'The strongest model of each provider, each behind the other: one down doesn\'t stop the agent';

  @override
  String get aliasTemplateSteadyName => 'Never stuck';

  @override
  String get aliasTemplateThriftyDescription =>
      'A cheap model first, the strongest behind it';

  @override
  String get aliasTemplateThriftyName => 'Cheap first';

  @override
  String get aliasViewCards => 'Cards';

  @override
  String get aliasViewGraph => 'Routing graph';

  @override
  String get appNotFoundBody => 'Page not found';

  @override
  String get appNotFoundTitle => 'Not Found';

  @override
  String get appTitle => 'TresorOne';

  @override
  String get catalogCategoryOfficial => 'Official';

  @override
  String get catalogCategoryOthers => 'Others';

  @override
  String get catalogCategorySelfHosted => 'Self-hosted';

  @override
  String get catalogClearSearch => 'Clear search';

  @override
  String catalogEndpointFor(String name) {
    return 'Endpoint for $name';
  }

  @override
  String get catalogIndexEmpty =>
      'The provider index is empty. Pull down to read it again.';

  @override
  String get catalogInstall => 'Install';

  @override
  String catalogInstallFailed(String error) {
    return 'Install failed: $error';
  }

  @override
  String catalogInstallPluginsMessage(String name) {
    return '$name includes plugins — executable code that runs inside your daemon to shape requests. Install them?\n\nIf you decline, the provider is still created but its plugin bindings are skipped and reported afterwards.';
  }

  @override
  String get catalogInstallPluginsTitle => 'Install plugin code?';

  @override
  String get catalogInstallWithPlugins => 'Install with plugins';

  @override
  String get catalogInstallWithoutPlugins => 'Install without plugins';

  @override
  String catalogInstalledWithSkips(String name, String conflicts) {
    return '$name was added, but some parts were skipped: $conflicts';
  }

  @override
  String catalogNoMatch(String query) {
    return 'No provider matches “$query”.';
  }

  @override
  String get catalogNoProvidersToShow => 'No providers to show';

  @override
  String get catalogNotConnected => 'Not connected';

  @override
  String get catalogNotConnectedMessage =>
      'Connect to a daemon to browse provider profiles.';

  @override
  String get catalogSearchHint => 'Search providers';

  @override
  String get catalogTitle => 'Provider catalog';

  @override
  String get catalogUnavailable => 'Provider catalog not available';

  @override
  String get catalogUnavailableMessage =>
      'This daemon build does not serve provider profiles. Add a provider from the Providers tab instead.';

  @override
  String get connectActionRemove => 'Remove';

  @override
  String get connectConnect => 'Connect';

  @override
  String get connectConnecting => 'Connecting…';

  @override
  String get connectConnectionFailed =>
      'Connection failed. Please check your credentials.';

  @override
  String get connectEndpointHint => 'http://127.0.0.1:11510';

  @override
  String get connectEndpointInvalidUrl => 'Enter a valid URL';

  @override
  String get connectEndpointLabel => 'Endpoint';

  @override
  String get connectEndpointMustIncludeHost => 'Endpoint must include a host';

  @override
  String get connectEndpointMustStartHttp =>
      'Endpoint must start with http:// or https://';

  @override
  String get connectEndpointRequired => 'Endpoint is required';

  @override
  String get connectHidePassword => 'Hide password';

  @override
  String get connectInvalidEndpoint =>
      'Enter a valid endpoint (e.g. http://host:port)';

  @override
  String get connectLlmGatewayAdmin => 'LLM Gateway Admin';

  @override
  String get connectLocalMode => 'Local Mode';

  @override
  String get connectLocalModeDescription =>
      'Download and run Tresor locally with automatic setup. No configuration required.';

  @override
  String get connectModeAdvanced => 'Advanced';

  @override
  String get connectModeDefault => 'Default';

  @override
  String get connectPasswordHint => 'Optional unless required by server';

  @override
  String get connectPasswordLabel => 'Password';

  @override
  String get connectRemoteConnection => 'Remote Connection';

  @override
  String get connectRemoteConnectionDescription =>
      'Connect to a Tresor daemon running on another machine.';

  @override
  String connectRemoveRemoteMessage(String name) {
    return 'Remove \"$name\" from known remotes?';
  }

  @override
  String get connectRemoveRemoteTitle => 'Remove Remote';

  @override
  String get connectResumingLastConnection => 'Resuming last connection…';

  @override
  String get connectSavedPasswordUnavailable =>
      'Saved password unavailable. Please re-enter and click Connect.';

  @override
  String get connectSettingUp => 'Setting up…';

  @override
  String get connectShowPassword => 'Show password';

  @override
  String get connectStartLocalMode => 'Start Local Mode';

  @override
  String get dashActionSwitch => 'Switch';

  @override
  String get dashConnectionLost => 'Connection lost. Tap to reconnect.';

  @override
  String get dashLocalModeTooltip => 'Local mode';

  @override
  String get dashModeLabel => 'Mode';

  @override
  String get dashModeLocal => 'Local';

  @override
  String get dashModeRemote => 'Remote';

  @override
  String get dashReconnect => 'Reconnect';

  @override
  String get dashReconnecting => 'Reconnecting…';

  @override
  String get dashRemoteModeTooltip => 'Remote mode';

  @override
  String get dashSwitchRemoteConnectionMessage =>
      'This will disconnect from the current remote. Are you sure?';

  @override
  String get dashSwitchRemoteConnectionTitle => 'Switch Remote Connection';

  @override
  String get dashSwitchToLocalModeMessage =>
      'This will disconnect from the current remote and start a local Tresor daemon. Are you sure?';

  @override
  String get dashSwitchToLocalModeTitle => 'Switch to Local Mode';

  @override
  String get dashSwitchToRemoteModeMessage =>
      'This will stop the local Tresor daemon. Are you sure?';

  @override
  String get dashSwitchToRemoteModeTitle => 'Switch to Remote Mode';

  @override
  String get downstreamAddCustomHeaders => 'Add custom headers';

  @override
  String downstreamAddFailed(String error) {
    return 'Add failed: $error';
  }

  @override
  String get downstreamAddModel => 'Add Model';

  @override
  String get downstreamAddModelHint =>
      'Add model ID (e.g. gpt-4, claude-3-opus)';

  @override
  String get downstreamAddProvider => 'Add Provider';

  @override
  String get downstreamApiFormatsTooltip =>
      'Which protocols this provider accepts (Claude models use \'Anthropic\', OpenAI uses \'OpenAI Responses\', llama.cpp accepts both \'OpenAI\' and \'Anthropic\').';

  @override
  String get downstreamApiHostTooltip =>
      'Endpoint of the provider\'s API. Don\'t need to include \'/v1\' or \'/v1beta\' at tail.';

  @override
  String get downstreamApiKeyCleared => 'API key cleared';

  @override
  String get downstreamApiKeyMissingHint => 'No API key set — type one to add';

  @override
  String get downstreamApiKeySaved => 'API key saved';

  @override
  String get downstreamApiKeySavedHint =>
      '••••••••••••••••••••••••  (saved — type to replace)';

  @override
  String get downstreamApiKeyTooltip =>
      'Authentication credential for this provider. Click the eye to reveal the saved value; type a new value to replace it.';

  @override
  String get downstreamAuthModeApiKey => 'API key';

  @override
  String get downstreamAuthModeOauth => 'OAuth';

  @override
  String downstreamAuthNotSaved(String error) {
    return 'Authentication not saved: $error';
  }

  @override
  String get downstreamAuthenticationTooltip =>
      'Whether the provider is authenticated using API key or OAuth. e.g., Deepseek is API key, while ChatGPT subscription is OAuth. ';

  @override
  String get downstreamBaseUrlEmpty => 'Base URL cannot be empty';

  @override
  String get downstreamBaseUrlUpdated => 'Base URL updated';

  @override
  String get downstreamChipOff => 'OFF';

  @override
  String get downstreamChipOn => 'ON';

  @override
  String get downstreamClearCancelled =>
      'Connection or provider changed; clear cancelled.';

  @override
  String downstreamClearFailed(String error) {
    return 'Clear failed: $error';
  }

  @override
  String get downstreamClearKeyConfirm => 'Clear key';

  @override
  String downstreamClearKeyMessage(String name) {
    return 'Remove the credential for $name? Requests requiring this key will fail until you save a replacement.';
  }

  @override
  String get downstreamClearKeyTitle => 'Clear saved API key?';

  @override
  String get downstreamClearSavedKey => 'Clear saved key';

  @override
  String get downstreamConnectToEditKey => 'Connect to edit this key.';

  @override
  String get downstreamConnectionChangedReopen =>
      'Provider or connection changed; reopen authentication settings.';

  @override
  String downstreamCopied(String value) {
    return 'Copied \"$value\"';
  }

  @override
  String downstreamCopyFailed(String error) {
    return 'Copy failed: $error';
  }

  @override
  String get downstreamCopyRequestPath => 'Copy request path';

  @override
  String get downstreamCopyUrl => 'Copy URL';

  @override
  String get downstreamCustomHeadersTooltip =>
      'Extra HTTP headers sent with every request to this provider. Values can be fixed text, a claim copied from the OAuth token, or a template over this machine’s platform.';

  @override
  String get downstreamCustomHeadersTooltipShort =>
      'Extra HTTP headers sent with every request to this provider.';

  @override
  String downstreamDeleteFailed(String error) {
    return 'Failed to delete: $error';
  }

  @override
  String downstreamDeleteMessage(String name) {
    return 'Are you sure you want to delete \"$name\"? This action cannot be undone.';
  }

  @override
  String get downstreamDeleteTitle => 'Delete Provider';

  @override
  String downstreamDeleted(String name) {
    return '\"$name\" deleted';
  }

  @override
  String get downstreamDetailTitle => 'Provider';

  @override
  String get downstreamDisableProvider => 'Disable provider';

  @override
  String get downstreamDisabledBanner =>
      'This provider is disabled and unavailable for gateway routing. ';

  @override
  String downstreamDisabledName(String name) {
    return '$name (disabled)';
  }

  @override
  String downstreamEditCustomHeaders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Edit $count custom headers',
      one: 'Edit 1 custom header',
    );
    return '$_temp0';
  }

  @override
  String get downstreamEditorClosed => 'Authentication editor closed.';

  @override
  String downstreamEmptyNoMatch(String query) {
    return 'No providers match \"$query\".';
  }

  @override
  String get downstreamEmptyNone =>
      'No providers yet. Click Fetch Providers below.';

  @override
  String get downstreamEnableProvider => 'Enable provider';

  @override
  String get downstreamErrorLoading => 'Error loading providers';

  @override
  String downstreamFetchFailed(String error) {
    return 'Fetch failed: $error';
  }

  @override
  String get downstreamFetchModels => 'Fetch Models';

  @override
  String get downstreamFetchProviders => 'Fetch Providers';

  @override
  String get downstreamFetching => 'Fetching…';

  @override
  String downstreamFormatChangeFailed(String error) {
    return 'Format change failed: $error';
  }

  @override
  String downstreamHeadersNotSaved(String error) {
    return 'Headers not saved: $error';
  }

  @override
  String get downstreamHideKey => 'Hide key';

  @override
  String get downstreamHostHint => 'https://api.example.com';

  @override
  String get downstreamInvalidUrl =>
      'Must be a valid URL (include http:// or https://)';

  @override
  String get downstreamListHelp =>
      'Manage the LLM providers and your API keys here (e.g., OpenAI, Claude, Deepseek).';

  @override
  String downstreamLoadFailed(String error) {
    return 'Failed to load provider: $error';
  }

  @override
  String downstreamModelAdded(String id) {
    return 'Added $id';
  }

  @override
  String downstreamModelRemoved(String modelId) {
    return 'Removed $modelId';
  }

  @override
  String downstreamModelsCount(int count) {
    return 'MODELS ($count)';
  }

  @override
  String get downstreamModelsHelp =>
      'Model IDs client apps can access through this provider. Click \"Add Model\" or \"Fetch Models\", or × on a chip to remove it.';

  @override
  String get downstreamNameHint => 'Provider name';

  @override
  String get downstreamNewApiKeyLabel => 'New API key';

  @override
  String get downstreamNewProviderName => 'New Provider';

  @override
  String get downstreamNoKeyYet => 'No API key set yet — type one to add';

  @override
  String get downstreamNoModelsConfigured =>
      'No models configured. Click \"Add Model\" or \"Fetch Models\".';

  @override
  String get downstreamNotFound => 'Provider not found';

  @override
  String get downstreamOverrideCleared => 'Override cleared';

  @override
  String get downstreamOverrideSaved => 'Override saved';

  @override
  String downstreamPathSaveFailed(String error) {
    return 'Path save failed: $error';
  }

  @override
  String get downstreamPerFormatPathsTooltip =>
      'Per-format URL + Path will determine the request\'s destination. Leave blank to use each API format\'s default path.';

  @override
  String get downstreamPerFormatUrlsTooltip =>
      'Override the base URL for specific API formats. Some providers (e.g. DeepSeek) serve Anthropic requests at a sub-path of their base URL. Leave blank to fall back to the base URL above.';

  @override
  String get downstreamPickFormatsFirst =>
      'Pick API formats above to configure per-format URLs.';

  @override
  String downstreamRemoveFailed(String error) {
    return 'Remove failed: $error';
  }

  @override
  String get downstreamRemoveModelConfirm => 'Remove';

  @override
  String downstreamRemoveModelMessage(String modelId) {
    return 'Remove \"$modelId\" from this provider on the server?';
  }

  @override
  String get downstreamRemoveModelTitle => 'Remove model';

  @override
  String downstreamRenameFailed(String error) {
    return 'Rename failed: $error';
  }

  @override
  String downstreamRenamed(String name) {
    return 'Renamed to \"$name\"';
  }

  @override
  String downstreamRevealFailed(String error) {
    return 'Reveal failed: $error';
  }

  @override
  String get downstreamRevealKey => 'Reveal saved key';

  @override
  String get downstreamRowDisabled => 'Provider disabled — select to manage';

  @override
  String get downstreamRowEnabled => 'Provider enabled';

  @override
  String get downstreamSaveApiKeyMode => 'Save API-key mode';

  @override
  String downstreamSaveFailed(String error) {
    return 'Save failed: $error';
  }

  @override
  String get downstreamSaveHeaders => 'Save headers';

  @override
  String get downstreamSearchHint => 'Search providers…';

  @override
  String get downstreamSectionAdvancedRequest => 'ADVANCED REQUEST';

  @override
  String get downstreamSectionApiFormats => 'API FORMATS';

  @override
  String get downstreamSectionApiHost => 'API HOST';

  @override
  String get downstreamSectionApiKey => 'API KEY';

  @override
  String get downstreamSectionAuthentication => 'AUTHENTICATION';

  @override
  String get downstreamSectionCustomHeaders => 'CUSTOM HEADERS';

  @override
  String get downstreamSectionPerFormatPaths => 'PER-FORMAT REQUEST PATHS';

  @override
  String get downstreamSectionPerFormatUrls => 'PER-FORMAT URLS';

  @override
  String get downstreamSelectToView => 'Select a provider to view details';

  @override
  String get downstreamServerReturnedNoKey => 'Server returned no key';

  @override
  String get downstreamSwitchToApiKeyMessage =>
      'Saving replaces the OAuth recipe. Leave the key empty only for a public provider. This does not preserve OAuth authentication.';

  @override
  String get downstreamSwitchToApiKeyTitle =>
      'Switch to API-key authentication?';

  @override
  String downstreamToggleFailed(String error) {
    return 'Toggle failed: $error';
  }

  @override
  String fetchAddFailedRetry(String error) {
    return 'Add failed: $error\nTap + to retry.';
  }

  @override
  String get fetchAddToProvider => 'Add to this provider';

  @override
  String fetchAddedBadge(int count) {
    return '$count added';
  }

  @override
  String get fetchAddedPill => 'Added';

  @override
  String get fetchConnectionChanged =>
      'Connection changed or unavailable. Close this picker and fetch models again. Already-sent additions may still complete on the original daemon.';

  @override
  String get fetchEmptyState => 'No models returned by the provider.';

  @override
  String get fetchNoModelsToShow => 'No models to show';

  @override
  String fetchSubtitleAdded(int total, int newlyAdded) {
    return '$total found · $newlyAdded added this session';
  }

  @override
  String fetchSubtitleAlready(int total, int alreadyPresent) {
    return '$total found · $alreadyPresent already on this downstream';
  }

  @override
  String fetchSubtitleFound(int total) {
    return '$total found from upstream';
  }

  @override
  String get fetchTitle => 'Fetch Models from Provider';

  @override
  String get getStartedTitle => 'Get started';

  @override
  String getStartedProgress(int done, int total) {
    return '$done of $total done';
  }

  @override
  String get getStartedHide => 'Hide Get started';

  @override
  String get getStartedDoneLabel => 'Done';

  @override
  String get getStartedStepSourceTitle => 'Add a model source';

  @override
  String get getStartedStepSourceBody =>
      'A provider, a subscription you already pay for, or an API key';

  @override
  String getStartedStepSourceDone(int n) {
    return '$n models ready to use';
  }

  @override
  String get getStartedAddProvider => 'Add provider';

  @override
  String get getStartedStepAppsTitle => 'Configure LLM Apps';

  @override
  String get getStartedStepAppsBody =>
      'Point the LLM apps installed on this machine at this gateway';

  @override
  String get getStartedStepAppsAction => 'Open LLM Apps';

  @override
  String get getStartedStepAliasTitle => 'Set up alias (optional)';

  @override
  String get getStartedStepAliasBody =>
      'Route requests across providers, or fall back when a model fails';

  @override
  String get getStartedStepAliasAction => 'Open Aliases';

  @override
  String headerAvailableVars(String vars) {
    return 'Available variables: $vars';
  }

  @override
  String get headerClaimPathHelp =>
      'Read from the access token: a dotted claim route, or a single name found at any depth.';

  @override
  String headerDuplicate(String name) {
    return 'Duplicate header: $name';
  }

  @override
  String get headerEnterNameOrRemove =>
      'Enter a header name or remove the row.';

  @override
  String get headerFormFromClaim => 'Token claim';

  @override
  String get headerFormInvalid => 'Invalid — edit or remove';

  @override
  String get headerFormLiteral => 'Literal';

  @override
  String get headerFormTemplate => 'Template';

  @override
  String get headerHintClaimPath => 'Claim path, e.g. auth.tenant_id';

  @override
  String headerHintTemplate(String os, String os_release, String arch) {
    return 'e.g. pi ($os $os_release; $arch)';
  }

  @override
  String get headerHintUnsupported => 'Unsupported value';

  @override
  String get headerInvalidHelp =>
      'This value does not match a supported form. Replace it or remove the header before saving.';

  @override
  String get headerName => 'Name';

  @override
  String get headerRemoveTooltip => 'Remove header';

  @override
  String get headerValue => 'Value';

  @override
  String get inspectImageDecodeError => 'image data could not be decoded';

  @override
  String inspectImageDecodeFailed(String reason) {
    return '(image — $reason)';
  }

  @override
  String inspectImageKilobytes(int size) {
    return '$size KB';
  }

  @override
  String get inspectImageNoData => '(image — no image data in this part)';

  @override
  String get inspectImageNoDataShort => 'no data';

  @override
  String inspectImagePixelSize(int width, int height, String size) {
    return '$width × $height px · $size';
  }

  @override
  String get inspectImageSemanticLabel => 'Inline image from captured payload';

  @override
  String get inspectImageUndecodable => 'cannot decode';

  @override
  String get inspectImageViewFullSize => 'View full size';

  @override
  String get inspectMarkdownCopyAll => 'Copy complete source';

  @override
  String get inspectMarkdownNextPage => 'Next page';

  @override
  String get inspectMarkdownPreviousPage => 'Previous page';

  @override
  String get languageChinese => '简体中文';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageSystem => 'Follow system';

  @override
  String get languageTitle => 'Language';

  @override
  String get localModeContinue => 'Continue';

  @override
  String get localModeDownloading => 'Downloading Tresor binary...';

  @override
  String get localModeErrorBinaryNotFound => 'Binary not found';

  @override
  String get localModeErrorDaemonFailedToStart => 'Daemon failed to start';

  @override
  String get localModeErrorDownloadFailed => 'Download failed';

  @override
  String get localModeErrorFailedToStart => 'Failed to start local mode';

  @override
  String get localModeErrorNoAvailablePort => 'No available port found';

  @override
  String localModeProcessOutput(String output) {
    return 'Process output:\n$output';
  }

  @override
  String get localModeStartedSuccessfully =>
      'Tresor daemon started successfully';

  @override
  String get localModeStarting => 'Starting Tresor...';

  @override
  String get localModeWaitingForDaemon => 'Waiting for daemon to become ready';

  @override
  String get logClear => 'Clear';

  @override
  String get logClearTooltip => 'Clear log buffer';

  @override
  String logEntryCacheHit(int percent) {
    return 'cache $percent%';
  }

  @override
  String get logEntryCacheTooltip =>
      'Cache hit rate from the downstream\'s usage block. Anthropic uses cache_read_input_tokens over the total prompt; OpenAI/Gemini uses cached_tokens over input_tokens.';

  @override
  String get logEntryCacheUnavailable => 'cache N/A';

  @override
  String logEntryErrorChip(String reason) {
    return 'ERR: $reason';
  }

  @override
  String get logFilterHint =>
      'Filter logs (model, path, provider, status, error)...';

  @override
  String logInspectAvailableTools(int count) {
    return 'Available Tools ($count)';
  }

  @override
  String get logInspectBackToLogs => 'Back to Logs';

  @override
  String get logInspectCopied => 'Copied';

  @override
  String get logInspectCopy => 'Copy';

  @override
  String get logInspectCopyFullText => 'Copy full text';

  @override
  String get logInspectDecodeSuffix => ' token/s decode';

  @override
  String get logInspectEmptyBlock => '(empty)';

  @override
  String get logInspectEmptyResult => '(empty result)';

  @override
  String logInspectEventCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count events',
      one: '1 event',
    );
    return '$_temp0';
  }

  @override
  String get logInspectFlowTruncated =>
      'Flow capture limit reached. Some payloads or later events were omitted; execution was not interrupted.';

  @override
  String get logInspectHint => 'Click to inspect raw request and response';

  @override
  String get logInspectIncompleteNotice =>
      'SSE stream ended before completion. Reconstructed output is partial.';

  @override
  String get logInspectInputSchema => 'Input schema';

  @override
  String get logInspectIntegrationDetails => 'Integration details';

  @override
  String get logInspectLabelRequest => 'Request';

  @override
  String get logInspectLabelResponse => 'Response';

  @override
  String logInspectLoadFailed(String message) {
    return 'Failed to load: $message';
  }

  @override
  String get logInspectMetaCapturedAt => 'Captured at';

  @override
  String get logInspectMetaClientIp => 'Client IP';

  @override
  String get logInspectMetaMethod => 'Method';

  @override
  String get logInspectMetaModel => 'Model';

  @override
  String get logInspectMetaPath => 'Path';

  @override
  String get logInspectMetaProvider => 'Provider';

  @override
  String get logInspectMetaResolved => 'Resolved';

  @override
  String get logInspectMetaStatus => 'Status';

  @override
  String get logInspectMetaTask => 'Task';

  @override
  String get logInspectNextPage => 'Next text page';

  @override
  String get logInspectNoBody => '(no body captured)';

  @override
  String get logInspectNoErrorDetail => '(no error detail captured)';

  @override
  String get logInspectNoEvents =>
      'No generation events were captured for this execution.';

  @override
  String get logInspectNoParsedContent =>
      'No parsed content reconstructed. Showing raw.';

  @override
  String get logInspectNoPayload => 'No captured payload for this log entry.';

  @override
  String get logInspectNoPayloadHint =>
      'Either capture is disabled (Settings → Payload Capture), or this entry has aged out of the in-memory cache.';

  @override
  String get logInspectNotAvailable => 'N/A';

  @override
  String logInspectPageOf(int page, int total) {
    return 'Page $page of $total';
  }

  @override
  String get logInspectParserUnavailable =>
      'Parser unavailable for this body. Showing raw.';

  @override
  String get logInspectPreviousPage => 'Previous text page';

  @override
  String get logInspectRawClientRequest =>
      'Raw client request (before plugins)';

  @override
  String get logInspectRawClientResponse => 'Raw client response';

  @override
  String get logInspectRawProviderResponse =>
      'Raw provider response (before plugins)';

  @override
  String get logInspectReload => 'Reload';

  @override
  String get logInspectRenderMarkdown => 'Render text blocks as Markdown';

  @override
  String get logInspectRequestFailed => 'Request failed';

  @override
  String get logInspectRequestMetadata => 'Request Metadata';

  @override
  String get logInspectRequestParsed => 'Request (parsed)';

  @override
  String get logInspectResponseParsed => 'Response (parsed)';

  @override
  String logInspectRound(int number) {
    return 'Round $number';
  }

  @override
  String get logInspectTabParsed => 'Parsed';

  @override
  String get logInspectTabRaw => 'Raw';

  @override
  String get logInspectThinking => 'Thinking';

  @override
  String logInspectTitle(int id) {
    return 'Inspect Log #$id';
  }

  @override
  String logInspectToolCall(String name) {
    return 'Tool call: $name';
  }

  @override
  String get logInspectToolResult => 'Tool result';

  @override
  String get logInspectToolResultError => 'Tool result (error)';

  @override
  String logInspectToolResults(int count) {
    return 'Tool results ($count)';
  }

  @override
  String get logInspectTruncated => 'truncated';

  @override
  String get logInspectTruncatedNotice =>
      'Captured body was truncated by the daemon. Raw payload is complete up to the buffer limit.';

  @override
  String get logInspectUnnamedTool => '(unnamed)';

  @override
  String get logInspectUsageCached => 'cached';

  @override
  String get logInspectUsageIn => 'in';

  @override
  String get logInspectUsageOut => 'out';

  @override
  String get logInspectUsageTaskTotal => 'Usage is a task total';

  @override
  String get logLive => 'Live';

  @override
  String get logNoEntries => 'No log entries';

  @override
  String get logNoEntriesFiltered => 'No entries match the current filters';

  @override
  String get logNoEntriesMessage =>
      'Logs will appear here when requests are processed';

  @override
  String get logNotConnected => 'Not connected';

  @override
  String get logNotConnectedMessage =>
      'Connect to a Tresor daemon to view logs';

  @override
  String get logOffline => 'Offline';

  @override
  String get logPause => 'Pause';

  @override
  String get logPaused => 'Paused';

  @override
  String get logResume => 'Resume';

  @override
  String get navAbout => 'About';

  @override
  String get navAliases => 'Aliases';

  @override
  String get navDashboard => 'Dashboard';

  @override
  String get navLogs => 'Logs';

  @override
  String get navProviders => 'Providers';

  @override
  String get navRules => 'Rules';

  @override
  String get navSettings => 'Settings';

  @override
  String nudgeAdded(String modelId) {
    return 'Added to alias group $modelId';
  }

  @override
  String nudgeCreateMessage(String labels, String modelId) {
    return 'Duplicated model name detected: \"$modelId\" is also provided by $labels.\n\nCreate an alias group \"$modelId\" in Aliases tab?\n';
  }

  @override
  String get nudgeCreateTitle => 'Create alias group?';

  @override
  String nudgeCreated(String modelId) {
    return 'Created alias group $modelId';
  }

  @override
  String nudgeExtendMessage(String labels, String modelId) {
    return 'Duplicated model name detected: $labels also provides \"$modelId\", but the alias group \"$modelId\" does not include it yet\n\nAdd it as a new option to the alias group?';
  }

  @override
  String get nudgeExtendTitle => 'Add to alias group?';

  @override
  String nudgeUpdateFailed(String error) {
    return 'Alias group not updated: $error';
  }

  @override
  String get oauthAllowedHostsHelp =>
      'Leave empty to allow any host. An OAuth endpoint outside this list is rejected when the recipe is saved.';

  @override
  String get oauthAllowedHostsHint =>
      'one host per line, *.example.com allowed';

  @override
  String get oauthAllowedHostsLabel => 'Allowed endpoint hosts';

  @override
  String get oauthAuthCodeRequires =>
      'Auth-code flow requires authorization_url and token_url, or discovery_url.';

  @override
  String get oauthBrowserNotOpened =>
      'Could not open the system browser. Use the displayed login URL.';

  @override
  String get oauthChooseFlow => 'Choose auth_code or device flow.';

  @override
  String get oauthClientSecretLabel => 'Client Secret';

  @override
  String get oauthConnect => 'Connect';

  @override
  String get oauthConnectToManage =>
      'Connect to a daemon to manage provider OAuth.';

  @override
  String get oauthConnected => 'Connected';

  @override
  String get oauthConnectedDevice => 'Connected via device code';

  @override
  String get oauthCopyDeviceCode => 'Copy device code';

  @override
  String oauthDeviceCode(String code) {
    return 'Device code: $code';
  }

  @override
  String get oauthDeviceRequires =>
      'Device flow requires device_auth_url and device_token_url. Supply token_url too when the provider exchanges a code.';

  @override
  String get oauthDialogIntro =>
      'Draft only. Save the complete recipe before login. Scopes use a JSON array; extra_authorize_params uses a JSON object of strings. A custom header value is a bare string, or one of the from_claim / template / literal object forms. Unknown recipe fields are retained.';

  @override
  String get oauthDialogTitle => 'Edit OAuth recipe';

  @override
  String get oauthDisconnectConfirm => 'Disconnect';

  @override
  String oauthDisconnectFailed(String error) {
    return 'Could not disconnect provider OAuth: $error';
  }

  @override
  String get oauthDisconnectMessage =>
      'This removes the daemon’s provider token and reverts this provider to API-key authentication.';

  @override
  String get oauthDisconnectTitle => 'Disconnect provider OAuth?';

  @override
  String oauthDuplicateName(String key) {
    return 'Duplicate name: $key';
  }

  @override
  String get oauthEnterNameOrRemove => 'Enter a name or remove the empty row.';

  @override
  String get oauthEnterNewSecret => 'Enter a new client secret.';

  @override
  String get oauthExtraAuthorizeParams => 'Extra Authorize Params';

  @override
  String get oauthExtraParamsInvalid =>
      'extra_authorize_params must contain nonempty keys and string values.';

  @override
  String oauthFieldAbsoluteUrl(String field) {
    return '$field must be an absolute HTTP(S) URL without credentials or a fragment.';
  }

  @override
  String get oauthFieldAuthorizationUrl => 'Authorization URL';

  @override
  String get oauthFieldClientId => 'Client ID';

  @override
  String get oauthFieldDefaultLifetime => 'Default token lifetime (seconds)';

  @override
  String get oauthFieldDeviceAuthUrl => 'Device Auth URL';

  @override
  String get oauthFieldDeviceRedirectUri => 'Device Redirect URI';

  @override
  String get oauthFieldDeviceTokenUrl => 'Device Token URL';

  @override
  String get oauthFieldDiscoveryUrl => 'Discovery URL';

  @override
  String oauthFieldJsonObject(String field) {
    return '$field must be a JSON object.';
  }

  @override
  String oauthFieldJsonStringObject(String field) {
    return '$field must be a JSON object of string values';
  }

  @override
  String oauthFieldNonnegativeInteger(String field) {
    return '$field must be a nonnegative integer';
  }

  @override
  String get oauthFieldRedirectPath => 'Redirect path';

  @override
  String get oauthFieldRedirectPort => 'Redirect port';

  @override
  String get oauthFieldRefreshSkew => 'Refresh skew (seconds)';

  @override
  String get oauthFieldScopes => 'Scopes';

  @override
  String get oauthFieldTokenUrl => 'Token URL';

  @override
  String get oauthFieldVerifyUrl => 'Verify URL';

  @override
  String get oauthFlowAuthCode => 'Auth Code + PKCE';

  @override
  String get oauthFlowDevice => 'Device Code (RFC 8628)';

  @override
  String get oauthFlowLabel => 'Flow';

  @override
  String get oauthHostEmpty => 'the host is empty.';

  @override
  String oauthHostInvalid(String raw, String problem) {
    return 'Invalid allowed endpoint host \"$raw\": $problem';
  }

  @override
  String get oauthHostLabelChars =>
      'labels may only contain a-z, 0-9 and hyphens.';

  @override
  String get oauthHostLabelEmpty => 'labels cannot be empty.';

  @override
  String get oauthHostLabelHyphen =>
      'labels cannot start or end with a hyphen.';

  @override
  String get oauthHostLabelTooLong => 'labels cannot exceed 63 characters.';

  @override
  String get oauthHostNoPortsPaths =>
      'hosts cannot contain ports, paths, backslashes, underscores or spaces.';

  @override
  String get oauthHostWildcardOnce =>
      'a wildcard may only appear once, as a leading *.';

  @override
  String get oauthHostsMustBeList =>
      'Allowed endpoint hosts must be a list of hosts.';

  @override
  String get oauthHostsNonemptyStrings =>
      'Endpoint host entries must be nonempty strings.';

  @override
  String get oauthLastStateNote =>
      'Showing last confirmed provider state. A status-check failure does not remove the daemon credential.';

  @override
  String oauthLoginError(String error) {
    return 'Provider login: $error';
  }

  @override
  String get oauthLoginRequired => 'Provider login required';

  @override
  String get oauthNewSecret => 'New secret';

  @override
  String get oauthNoBrowserUrl => 'Daemon returned no valid browser login URL.';

  @override
  String get oauthPolicyNonce => 'Send a request nonce';

  @override
  String get oauthPolicyPersistEndpoints => 'Remember discovered endpoints';

  @override
  String get oauthPolicyRefreshUnknown => 'Refresh when expiry is unknown';

  @override
  String get oauthPolicyRequireRefresh => 'Require a refresh token';

  @override
  String get oauthPresetHintCodex =>
      'Auth draft only. Also configure base URL https://chatgpt.com/backend-api/codex, format openai_responses and request path /responses in the provider editor.';

  @override
  String get oauthPresetHintGrok =>
      'Auth draft only. Provider base URL: https://api.x.ai/v1; format: openai.';

  @override
  String get oauthPresetLabel => 'Apply editable recipe preset';

  @override
  String get oauthProviderDialect => 'Provider dialect';

  @override
  String oauthProviderDialectHelp(String name) {
    return 'This provider is served by the \"$name\" dialect from its plugin package. It is set by the provider profile and cannot be edited here.';
  }

  @override
  String oauthRecipeNotSaved(String error) {
    return 'Recipe not saved: $error';
  }

  @override
  String get oauthRedirectPathInvalid =>
      'redirect_path must be a relative path starting with /, not //.';

  @override
  String get oauthRedirectPortInvalid =>
      'redirect_port must be 0 (default) or a port between 1 and 65535.';

  @override
  String get oauthRefreshTooltip => 'Refresh OAuth status';

  @override
  String oauthRemoveEntry(String label) {
    return 'Remove $label entry';
  }

  @override
  String get oauthSaveRecipe => 'Save recipe';

  @override
  String get oauthScopesHint => 'space-separated, optional';

  @override
  String get oauthScopesJsonArray => 'scopes must be a JSON array of strings';

  @override
  String get oauthScopesLabel => 'Scopes';

  @override
  String get oauthSecretChange => 'Change secret';

  @override
  String get oauthSecretClear => 'Public client / clear';

  @override
  String get oauthSecretIntentLabel => 'client_secret intent';

  @override
  String get oauthSecretPreserve => 'Preserve stored secret';

  @override
  String get oauthSecretPublicClear => 'Clear / public client';

  @override
  String get oauthSectionAdvanced => 'ADVANCED OAUTH';

  @override
  String oauthStatusLine(String status) {
    return 'Provider OAuth status: $status';
  }

  @override
  String oauthStatusLoadFailed(String error) {
    return 'Could not load provider OAuth status: $error';
  }

  @override
  String get oauthTokenUrlCodeExchange => 'Token URL (code exchange)';

  @override
  String get oauthWaitingLogin => 'Waiting for you to complete login…';

  @override
  String get pluginBundleHint =>
      'Choose a JSON bundle produced by tresor plugin pack. Maximum 8 MiB; not a ZIP or server directory.';

  @override
  String get pluginBundleUrlLabel => 'HTTPS bundle URL';

  @override
  String get pluginCachedUnusable =>
      'Unavailable: this cached version cannot execute.';

  @override
  String get pluginChooseFile => 'Choose file';

  @override
  String get pluginColumnDescription => 'Description';

  @override
  String get pluginColumnEnabled => 'Enabled';

  @override
  String get pluginColumnPlugin => 'Plugin';

  @override
  String pluginDeleteConfirmTitle(String package) {
    return 'Delete $package?';
  }

  @override
  String pluginDeleteTooltip(String package) {
    return 'Delete $package';
  }

  @override
  String get pluginDisable => 'Disable';

  @override
  String get pluginDisableConfirmMessage =>
      'Rule references are not deleted. Pipelines using this plugin may fail on future requests. In-flight requests keep their pinned package snapshot.';

  @override
  String pluginDisableConfirmTitle(String package) {
    return 'Disable $package?';
  }

  @override
  String get pluginDiscoverAdd => 'Add';

  @override
  String get pluginDiscoverAdded => 'Installed';

  @override
  String get pluginDiscoverAdding => 'Adding…';

  @override
  String get pluginDiscoverBadResponse =>
      'Tresor-plugins sent something TresorOne could not read.';

  @override
  String pluginDiscoverEmpty(String query) {
    return 'No official plugin matches \"$query\".';
  }

  @override
  String get pluginDiscoverHint =>
      'Search the official plugins — streaming, thinking, masking…';

  @override
  String pluginDiscoverInstalled(String id, String version) {
    return '$id $version installed and enabled.';
  }

  @override
  String get pluginDiscoverOffline =>
      'Couldn\'t reach the Tresor-plugins repository.';

  @override
  String get pluginDiscoverOfficialTooltip =>
      'Official — published in the Tresor-plugins repository';

  @override
  String pluginDiscoverOpen(String id) {
    return 'Open $id on GitHub';
  }

  @override
  String get pluginDiscoverPrompt =>
      'Showing the official plugins. Type to filter the list.';

  @override
  String get pluginDiscoverRetry => 'Retry';

  @override
  String get pluginDiscoverTitle => 'Discover plugins';

  @override
  String get pluginDiscoverTooltip =>
      'The official plugins published in the Tresor-plugins repository. Adding one installs its pinned release bundle and enables it.';

  @override
  String pluginDiscoverVersion(String version) {
    return 'v$version';
  }

  @override
  String pluginEnableSemantics(String package) {
    return 'Enable $package';
  }

  @override
  String get pluginFromFile => 'From file';

  @override
  String get pluginFromUrl => 'From URL';

  @override
  String get pluginInstall => 'Install plugin';

  @override
  String get pluginInstallAndEnable => 'Install and enable';

  @override
  String get pluginInstallConfirmMessage =>
      'Install code only from a source you trust. Installation immediately enables this version, including reinstalling an identical disabled version. Other versions of the same ID are disabled. A digest alone does not prove publisher trust.';

  @override
  String get pluginInstallConfirmTitle => 'Install trusted plugin?';

  @override
  String get pluginInstallFailed =>
      'Could not read or install the bundle. Check input and refresh package state before retrying.';

  @override
  String get pluginInstallSectionTitle => 'Install a plugin';

  @override
  String get pluginInstallWarning => 'Install only from sources you trust.';

  @override
  String pluginManagedSectionTitle(int count) {
    return 'Tresor managed plugins ($count)';
  }

  @override
  String get pluginManagedSectionWarning =>
      'DANGER ZONE: Plugins installed and enabled by a provider.';

  @override
  String get pluginManagedSwitchTooltip =>
      'Enabled by the provider that installed it. Remove the provider to remove the plugin.';

  @override
  String get pluginManagedTooltip =>
      'Installed by a provider. Removing the provider removes the plugin.';

  @override
  String pluginManagedVia(String owners) {
    return 'via $owners';
  }

  @override
  String get pluginNoDescription => 'No description';

  @override
  String get pluginNoneInstalled => 'No plugin installed';

  @override
  String get pluginOnlyManagedInstalled =>
      'No user-installed plugins. The provider-managed ones are listed below.';

  @override
  String get pluginRetryLoading => 'Retry loading plugins';

  @override
  String get pluginSectionTitle => 'Plugins';

  @override
  String get quotaBalanceEndpoint => 'BALANCE ENDPOINT';

  @override
  String get quotaClearFailed =>
      'Could not clear the endpoint. Check the connection.';

  @override
  String get quotaConsoleLink => 'Console';

  @override
  String get quotaEndpointHelp =>
      'The URL that reports this provider\'s remaining balance, e.g. /user/balance.';

  @override
  String get quotaNoBalanceEndpoint => 'No balance found at that endpoint.';

  @override
  String get quotaNoBalanceThere =>
      'No balance found there. Check the endpoint, or leave it empty.';

  @override
  String get quotaSaveChoiceFailed =>
      'Could not save the choice. Check the connection.';

  @override
  String get quotaSectionAccount => 'ACCOUNT';

  @override
  String get quotaSectionAllowance => 'ALLOWANCE';

  @override
  String get quotaWhichIsBalance => 'Which of these is the balance?';

  @override
  String get ruleAdd => 'Add rule';

  @override
  String get ruleAddStep => 'Add Step';

  @override
  String get ruleAllProviders => 'All providers';

  @override
  String get ruleAllProvidersShort => 'All';

  @override
  String get ruleBasicConfiguration => 'Basic Configuration';

  @override
  String get ruleColumnActions => 'Actions';

  @override
  String get ruleColumnEnabled => 'Enabled';

  @override
  String get ruleColumnModel => 'Model';

  @override
  String get ruleColumnName => 'Name';

  @override
  String get ruleColumnPath => 'Path';

  @override
  String get ruleColumnProviders => 'Providers';

  @override
  String get ruleConfiguration => 'Configuration';

  @override
  String get ruleConfigurationHelp =>
      'Values are validated by the daemon against the plugin\'s declared schema. Secrets are stored as plain text in the daemon database and config file.';

  @override
  String ruleCreated(String name) {
    return '$name created';
  }

  @override
  String ruleDeleteFailed(String error) {
    return 'Failed to delete: $error';
  }

  @override
  String ruleDeleteMessage(String name) {
    return 'Are you sure you want to delete \"$name\"? This action cannot be undone.';
  }

  @override
  String get ruleDeleteTitle => 'Delete Rule';

  @override
  String ruleDeleted(String name) {
    return '\"$name\" deleted';
  }

  @override
  String get ruleEditTitle => 'Edit Rule';

  @override
  String get ruleFormErrorLoading => 'Error loading data';

  @override
  String get ruleInternalConverter =>
      'Internal converter: format conversion is automatic. Remove this step to change the pipeline.';

  @override
  String get ruleInvalidPipelineNotice =>
      'Stored pipeline could not be read. Metadata-only edits preserve it; changing it requires confirmation to replace it.';

  @override
  String get ruleLegacyStepsNotice =>
      'Legacy converter steps are excluded below. Saving removes them; other steps keep their order.';

  @override
  String get ruleListEmptyMessage =>
      'A advanced feature to define transformation pipelines for traffics. For power users.';

  @override
  String get ruleListEmptyTitle => 'No rules yet';

  @override
  String get ruleListError => 'Error loading rules';

  @override
  String get ruleListHelp =>
      'Optional pipelines that run on matching requests (e.g., break repeat, fix payloads). API format translation is automatic.';

  @override
  String get ruleMatchInputFormat => 'Match Input Format';

  @override
  String get ruleMatchInputFormatTooltip =>
      'Only apply when the incoming client request uses this format. Leave empty to match any.';

  @override
  String get ruleMatchProviderFormat => 'Match Provider Format';

  @override
  String get ruleMatchProviderFormatTooltip =>
      'Only apply when the target provider speaks this format. Leave empty to match any.';

  @override
  String get ruleMatchProviders => 'Match Providers';

  @override
  String get ruleMatchProvidersTooltip =>
      'Limit this rule to specific providers. Leave empty to match any provider.';

  @override
  String get ruleNameHint => 'My routing rule';

  @override
  String get ruleNameLabel => 'Name';

  @override
  String get ruleNameRequired => 'Name is required';

  @override
  String get ruleNameTooShort => 'Name must be at least 2 characters';

  @override
  String get ruleNewTitle => 'New Rule';

  @override
  String get ruleNoKnownModels => 'No known models available.';

  @override
  String get ruleNoOptionsAvailable => 'No options available';

  @override
  String get ruleNoPipelineSteps => 'No pipeline steps configured';

  @override
  String get ruleNoSelectablePlugins =>
      'No selectable plugins available. An empty pipeline is valid.';

  @override
  String get rulePatternModelsTitle => 'Pattern Models';

  @override
  String get rulePatternModelsTooltip =>
      'Limit this rule to specific models. Leave empty to match any model.';

  @override
  String get rulePatternPathHelp =>
      'URL path that must match (e.g., /v1/chat/completions). Use * to match all paths.';

  @override
  String get rulePatternPathHelper => 'Use * as wildcard (e.g. /chat/*)';

  @override
  String get rulePatternPathLabel => 'Pattern Path';

  @override
  String get rulePatternPathRequired => 'Pattern path is required';

  @override
  String get rulePipelineConfiguration => 'Pipeline Configuration';

  @override
  String get rulePipelineConfigurationTooltip =>
      'Ordered list of plugins that transform the request/response. Order matters.';

  @override
  String get ruleRemoveStep => 'Remove step';

  @override
  String get ruleReplacePipelineAction => 'Replace pipeline';

  @override
  String get ruleReplacePipelineMessage =>
      'The stored pipeline could not be read. Saving replaces it with the steps shown here. Cancel to keep the stored pipeline.';

  @override
  String get ruleReplacePipelineTitle => 'Replace unreadable pipeline?';

  @override
  String ruleSaveFailed(String error) {
    return 'Save failed: $error';
  }

  @override
  String get ruleSelectAvailablePlugin =>
      'Select an available plugin for every new or changed step, or remove it before saving.';

  @override
  String get ruleSelectPlugin => 'Select a plugin';

  @override
  String ruleStepLabel(int number) {
    return 'Step $number';
  }

  @override
  String ruleStepManagedOption(String plugin) {
    return '$plugin (managed by a provider)';
  }

  @override
  String get ruleStepPackageDisabled =>
      'Installed package is disabled. Remove or replace this step; metadata-only edits preserve its ID.';

  @override
  String get ruleStepPackageIncompatible =>
      'Enabled package is incompatible or cannot execute.';

  @override
  String ruleStepPackageUnusable(String reason) {
    return '$reason Remove or replace this step; metadata-only edits preserve its ID.';
  }

  @override
  String get ruleStepPluginUnavailable =>
      'Plugin unavailable: it may be disabled, deleted, or incompatible. Remove or replace this step; metadata-only edits preserve its ID.';

  @override
  String ruleStepProvidedBy(String owners) {
    return 'Provided by $owners. Its package is managed by that provider profile, not by Rules. Remove or replace this step.';
  }

  @override
  String ruleStepUnavailableOption(String plugin) {
    return '$plugin (unavailable)';
  }

  @override
  String get ruleUnavailableDownstream => 'Unavailable downstream';

  @override
  String ruleUpdated(String name) {
    return '$name updated';
  }

  @override
  String get settingsAccentBlue => 'Blue';

  @override
  String get settingsAccentGreen => 'Green';

  @override
  String get settingsAddApiKey => 'Add API Key';

  @override
  String get settingsAdminPasswordTitle => 'Admin Password';

  @override
  String get settingsApiKeyHint => 'API key';

  @override
  String get settingsApiKeysTitle => 'API Keys';

  @override
  String get settingsApplicationSubtitle =>
      'Language, haptic feedback, auto & silent launch';

  @override
  String get settingsApplicationTitle => 'Application';

  @override
  String get settingsAuthenticationSubtitle => 'API keys and admin password';

  @override
  String get settingsAuthenticationTitle => 'Authentication';

  @override
  String get settingsAutoLaunchSubtitle =>
      'Start TresorOne automatically when logging in';

  @override
  String get settingsAutoLaunchTitle => 'Auto Launch';

  @override
  String get settingsBasicConfigurationSubtitle =>
      'Proxy, log level, payload capture, retry';

  @override
  String get settingsBasicConfigurationTitle => 'Basic Configuration';

  @override
  String get settingsBindAddressDisconnected =>
      'Connect to a daemon to edit its listening address.';

  @override
  String get settingsBindAddressHint => '127.0.0.1:11510 or [::1]:11510';

  @override
  String get settingsBindAddressLabel => 'Bind address';

  @override
  String get settingsBindAddressLocalModeNote =>
      'Managed local mode chooses an available loopback port on every launch. Listening address editing is disabled because local startup would overwrite it.';

  @override
  String get settingsBindAddressNotReported =>
      'This daemon does not report a configured listening address. Editing is unavailable.';

  @override
  String get settingsBindAddressSaved =>
      'Listening address saved. Restart the remote daemon, then reconnect manually.';

  @override
  String get settingsChangePassword => 'Change';

  @override
  String get settingsClearPassword =>
      'Clear password (allow login without password)';

  @override
  String get settingsConfirmPasswordHint => 'Confirm password';

  @override
  String get settingsDashboardCacheTokensOff =>
      'Hidden — totals count fresh prompt tokens only.';

  @override
  String get settingsDashboardCacheTokensOn =>
      'Counted — totals include cache-hit prompt tokens.';

  @override
  String get settingsDashboardCacheTokensTitle => 'Include Cached Tokens';

  @override
  String settingsDefaultTabSet(String tab) {
    return 'Default tab set to $tab';
  }

  @override
  String get settingsDefaultTabTitle => 'Default Tab';

  @override
  String get settingsHapticFeedbackTitle => 'Haptic Feedback';

  @override
  String get settingsLogLevelDebug => 'Debug (traffic + system messages)';

  @override
  String get settingsLogLevelError => 'Error only';

  @override
  String get settingsLogLevelInfo => 'Info (traffic only)';

  @override
  String get settingsLogLevelTitle => 'Log Level';

  @override
  String get settingsLogLevelWarn => 'Warn';

  @override
  String get settingsMoreAboutSubtitle => 'App version, build info, and links';

  @override
  String get settingsMoreLogsSubtitle => 'View real-time request logs';

  @override
  String get settingsMoreSubtitle =>
      'Additional pages not shown in the bottom navigation.';

  @override
  String get settingsMoreTitle => 'More';

  @override
  String get settingsNewPasswordHint => 'New password';

  @override
  String get settingsOutboundProxyTitle => 'Outbound Proxy';

  @override
  String get settingsPasswordCleared => 'Password cleared';

  @override
  String get settingsPasswordEmpty => 'Password cannot be empty';

  @override
  String get settingsPasswordMismatch => 'Passwords do not match';

  @override
  String settingsPasswordUpdateFailed(String error) {
    return 'Failed to update password: $error';
  }

  @override
  String get settingsPasswordUpdated => 'Password updated successfully';

  @override
  String get settingsPayloadCaptureOff =>
      'Disabled — log rows are not clickable.';

  @override
  String get settingsPayloadCaptureOn =>
      'Capturing — log rows are clickable for inspection.';

  @override
  String get settingsPayloadCaptureTitle => 'Payload Capture';

  @override
  String get settingsProxyKeysEmpty =>
      'No API keys configured — all traffic is allowed.';

  @override
  String settingsProxyKeysSaveFailed(String error) {
    return 'Failed to save proxy keys: $error';
  }

  @override
  String get settingsProxyKeysSaved => 'Proxy API keys saved';

  @override
  String get settingsProxyModeAuto => 'Auto (default)';

  @override
  String get settingsProxyModeAutoHelp =>
      'Auto-detect: Windows system proxy → env vars → direct';

  @override
  String get settingsProxyModeEnv => 'Environment Variables Only';

  @override
  String get settingsProxyModeEnvHelp =>
      'Use HTTP_PROXY/HTTPS_PROXY environment variables only';

  @override
  String get settingsProxyModeNone => 'None (Direct Connection)';

  @override
  String get settingsProxyModeNoneHelp => 'Connect directly — no proxy used';

  @override
  String get settingsProxyModeWindows => 'Windows System Proxy + Env Fallback';

  @override
  String get settingsProxyModeWindowsHelp =>
      'Windows system proxy first, then env vars as fallback';

  @override
  String get settingsPureBlackMode => 'Pure Black Mode';

  @override
  String get settingsRemoveKey => 'Remove key';

  @override
  String get settingsRetryOnEmptyTitle => 'Retry on empty response';

  @override
  String get settingsRetryTitle => 'Retry';

  @override
  String settingsSaveFailed(String error) {
    return 'Failed to save setting: $error';
  }

  @override
  String get settingsSectionSubtitle => 'Configure TresorOne and the daemon.';

  @override
  String get settingsSelectLevel => 'Select level';

  @override
  String get settingsSelectMode => 'Select mode';

  @override
  String get settingsServerSection => 'Server';

  @override
  String get settingsSilentLaunchDisabled =>
      'Silent Launch disabled. The window will show on next start.';

  @override
  String get settingsSilentLaunchEnabled =>
      'Silent Launch enabled. The window will hide on next start.';

  @override
  String get settingsSilentLaunchSubtitle => 'Start hidden in the system tray';

  @override
  String get settingsSilentLaunchTitle => 'Silent Launch';

  @override
  String get settingsTextSizeSection => 'Text Size';

  @override
  String get settingsThemeAuto => 'Auto';

  @override
  String get settingsThemeColorSection => 'Theme Color';

  @override
  String get settingsThemeDark => 'Dark';

  @override
  String get settingsThemeLight => 'Light';

  @override
  String get settingsThemeModeSection => 'Theme Mode';

  @override
  String get settingsThemeSubtitle => 'Light, Dark, or System';

  @override
  String get settingsThemeTitle => 'Theme';

  @override
  String get settingsTresorCoreSubtitle =>
      'Install, update, and manage the local daemon';

  @override
  String get settingsTresorCoreTitle => 'Tresor Core';

  @override
  String get settingsUtilitiesTitle => 'Utilities';

  @override
  String get settingsUtilitiesSubtitle => 'Tools that live on this machine.';

  @override
  String get statsApply => 'Apply';

  @override
  String get statsCache => 'Cache';

  @override
  String get statsCacheHit => 'Cache Hit';

  @override
  String get statsCacheHitRate => 'Cache Hit Rate';

  @override
  String get statsCardCacheHelping => 'Cache is helping';

  @override
  String get statsCardCacheHitRate => 'CACHE HIT RATE';

  @override
  String get statsCardCaptureOff => 'Payload capture off';

  @override
  String statsCardInOut(String input, String output) {
    return 'in: $input · out: $output';
  }

  @override
  String get statsCardNoCacheData => 'No cache data';

  @override
  String get statsCardRequests => 'REQUESTS';

  @override
  String get statsCardTopIp => 'TOP IP';

  @override
  String get statsCardTopModel => 'TOP MODEL';

  @override
  String get statsCardTopProvider => 'TOP PROVIDER';

  @override
  String statsCardTopSubtitle(String tokens, int requests) {
    return '$tokens tokens · $requests reqs';
  }

  @override
  String get statsCardTotalTokens => 'TOTAL TOKENS';

  @override
  String statsChartBarBreakdown(String total, String input, String output) {
    return 'Total $total · In $input · Out $output';
  }

  @override
  String statsChartDayTokens(String day, int count) {
    return '$day\n$count tokens';
  }

  @override
  String get statsChartHigh => 'High';

  @override
  String get statsChartInputTokens => 'Input tokens';

  @override
  String get statsChartLow => 'Low';

  @override
  String get statsChartNoDays => 'No days in this range.';

  @override
  String get statsChartNoUsage => 'No token usage in this range.';

  @override
  String get statsChartOutputTokens => 'Output tokens';

  @override
  String get statsChartOutsideRange => 'Outside selected range';

  @override
  String get statsChartRangeUnavailable => 'Date range is unavailable.';

  @override
  String statsChartRequestCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count requests',
      one: '1 request',
    );
    return '$_temp0';
  }

  @override
  String get statsDecodeSpeed => 'Decode Speed';

  @override
  String get statsDistribution => 'Distribution';

  @override
  String get statsErrorLoading => 'Error loading stats';

  @override
  String get statsFlowAll => 'All';

  @override
  String get statsFlowClients => 'Clients';

  @override
  String get statsFlowModels => 'Models';

  @override
  String get statsFlowNoTraffic => 'No traffic in this range.';

  @override
  String get statsFlowOther => 'Other';

  @override
  String get statsFlowProviders => 'Providers';

  @override
  String get statsFlowRightColumn => 'Right-hand column';

  @override
  String statsFlowTotals(String tokens, String requests) {
    return '$tokens tokens · $requests requests';
  }

  @override
  String get statsHeaderIp => 'IP';

  @override
  String get statsHeaderModel => 'Model';

  @override
  String get statsHeaderProvider => 'Provider';

  @override
  String get statsInputTokens => 'Input Tokens';

  @override
  String statsLeaderboardHiddenRows(int count) {
    return '+$count more';
  }

  @override
  String statsLeaderboardRowTooltip(
    String input,
    String output,
    String total,
    int count,
    String rate,
  ) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count requests',
      one: '1 request',
    );
    return '$input in · $output out · $total total\n$_temp0 · cache hit $rate';
  }

  @override
  String get statsMonthApr => 'Apr';

  @override
  String get statsMonthAug => 'Aug';

  @override
  String get statsMonthDec => 'Dec';

  @override
  String get statsMonthFeb => 'Feb';

  @override
  String get statsMonthJan => 'Jan';

  @override
  String get statsMonthJul => 'Jul';

  @override
  String get statsMonthJun => 'Jun';

  @override
  String get statsMonthMar => 'Mar';

  @override
  String get statsMonthMay => 'May';

  @override
  String get statsMonthNov => 'Nov';

  @override
  String get statsMonthOct => 'Oct';

  @override
  String get statsMonthSep => 'Sep';

  @override
  String get statsNoData => 'No data in this range.';

  @override
  String get statsNoIpData => 'No IP data in this range.';

  @override
  String get statsNoModelData => 'No model data in this range.';

  @override
  String get statsNoProviderData => 'No provider data in this range.';

  @override
  String get statsNotAvailable => 'N/A';

  @override
  String get statsOutputTokens => 'Output Tokens';

  @override
  String get statsOverview => 'Overview';

  @override
  String get statsRange1y => '1Y';

  @override
  String get statsRange30d => '30D';

  @override
  String get statsRange7d => '7D';

  @override
  String get statsRangeCustom => 'Custom';

  @override
  String get statsRangeToday => 'Today';

  @override
  String get statsRequests => 'Requests';

  @override
  String get statsSortTooltip => 'Sort';

  @override
  String get statsTokenUsage => 'Token Usage';

  @override
  String get statsTopIps => 'Top IPs';

  @override
  String get statsTopModels => 'Top Models';

  @override
  String get statsTopProviders => 'Top Providers';

  @override
  String get statsTotal => 'Total';

  @override
  String get statsTotalTokens => 'Total Tokens';

  @override
  String get statsViewBarChart => 'Bar chart';

  @override
  String get statsViewCards => 'Cards';

  @override
  String get statsViewHeatmap => 'Heatmap';

  @override
  String get statsViewLeaderboard => 'Leaderboard';

  @override
  String get statsViewTable => 'Table';

  @override
  String get statsViewTokenFlow => 'Token flow';

  @override
  String get statsWeekdayFri => 'Fri';

  @override
  String get statsWeekdayMon => 'Mon';

  @override
  String get statsWeekdaySat => 'Sat';

  @override
  String get statsWeekdaySun => 'Sun';

  @override
  String get statsWeekdayThu => 'Thu';

  @override
  String get statsWeekdayTue => 'Tue';

  @override
  String get statsWeekdayWed => 'Wed';

  @override
  String get trayExit => 'Exit';

  @override
  String get trayShow => 'Show TresorOne';

  @override
  String tresorCheckFailed(String error) {
    return 'Check failed: $error';
  }

  @override
  String get tresorCheckForUpdate => 'Check for Update';

  @override
  String get tresorChecking => 'Checking…';

  @override
  String get tresorInstall => 'Install Tresor';

  @override
  String tresorInstallFailed(String error) {
    return 'Install failed: $error';
  }

  @override
  String tresorInstalled(String version) {
    return 'Installed $version';
  }

  @override
  String get tresorInstalledLabel => 'Installed';

  @override
  String get tresorInstalling => 'Installing…';

  @override
  String get tresorLatestLabel => 'Latest';

  @override
  String tresorLatestVersion(String version) {
    return 'Latest version: $version';
  }

  @override
  String get tresorLocalDaemonSection => 'Local Daemon';

  @override
  String get tresorLocalDaemonTooltip =>
      'Tresor is the heart that powers TresorOne. If you run TresorOne in \"Local Mode\", then the Tresor core runs on this machine. The buttons below only affect TresorOne\'s \"Local Mode\", not \"Remote Mode\". i.e., When you connect to a remote Tresor using \"Remote Mode\" instead, this page has no effect on that remote Tresor.';

  @override
  String get tresorLocalModeUnsupported =>
      'Local mode is only supported on Windows, macOS or Linux.';

  @override
  String get tresorNotInstalled => 'Not installed';

  @override
  String get tresorReinstall => 'Re-install Tresor';

  @override
  String tresorReinstallNote(String version) {
    return 'Re-installs the exact same version ($version). Your tresor_local.yaml config is preserved.';
  }

  @override
  String tresorReinstalled(String version) {
    return 'Re-installed $version';
  }

  @override
  String get tresorStopAndUpdate => 'Stop & Update';

  @override
  String get tresorStopDaemonMessage =>
      'The local daemon is currently running. Updating requires stopping it first. The config file (tresor_local.yaml) will be preserved.';

  @override
  String get tresorStopDaemonTitle => 'Stop local daemon?';

  @override
  String get tresorUnknown => 'unknown';

  @override
  String get tresorUpdateAvailable => 'A newer version is available.';

  @override
  String get widgetAdd => 'Add';

  @override
  String get widgetAddInline => '+ Add';

  @override
  String get widgetConfigAdditionalFields => 'Additional fields';

  @override
  String get widgetConfigAdditionalFieldsHelp =>
      'JSON object. Values are passed through as-is.';

  @override
  String get widgetConfigJsonArray => 'JSON array.';

  @override
  String widgetConfigJsonArrayWith(String description) {
    return '$description (JSON array)';
  }

  @override
  String get widgetConfigJsonObject => 'JSON object.';

  @override
  String widgetConfigJsonObjectWith(String description) {
    return '$description (JSON object)';
  }

  @override
  String get widgetConfigRequired => 'Required.';

  @override
  String get widgetConfigStoredPlainText => 'Stored as plain text.';

  @override
  String widgetConfigStoredPlainTextWith(String description) {
    return '$description Stored as plain text.';
  }

  @override
  String get widgetConfigUnset => '(unset)';

  @override
  String get widgetConnectToRemote => 'Connect to Remote';

  @override
  String get widgetCreate => 'Create';

  @override
  String get widgetDisconnect => 'Disconnect';

  @override
  String get widgetDisconnected => 'disconnected';

  @override
  String get widgetDone => 'Done';

  @override
  String widgetError(String error) {
    return 'Error: $error';
  }

  @override
  String get widgetKnownRemotes => 'Known Remotes';

  @override
  String get widgetNewConnection => 'New Connection';

  @override
  String get widgetNone => 'None';

  @override
  String get widgetRefresh => 'Refresh';

  @override
  String get widgetRemoveRemote => 'Remove remote';

  @override
  String get widgetRuleDisabled => 'Rule disabled';

  @override
  String get widgetRuleEnabled => 'Rule enabled';

  @override
  String get widgetSaving => 'Saving…';

  @override
  String get widgetTryAgain => 'Try again';

  @override
  String get settingsClientProfilesTitle => 'LLM Apps';

  @override
  String get settingsClientProfilesSubtitle =>
      'Point installed LLM Apps at this gateway';

  @override
  String get settingsClientProfilesGatewaySection => 'Gateway';

  @override
  String get settingsClientProfilesClientsSection => 'LLM Apps on this machine';

  @override
  String get settingsClientProfilesNotConnected =>
      'Not connected. Connect to a daemon to see which clients can be rewired.';

  @override
  String get settingsClientProfilesNoKeysTitle => 'No API key to use';

  @override
  String get settingsClientProfilesNoKeysBody =>
      'Profiles must reference a key this gateway already accepts. Add one under Settings > Authentication, then come back.';

  @override
  String get settingsClientProfilesOpenAuthSettings => 'Open API Keys';

  @override
  String get settingsClientProfilesKeyLabel => 'API key';

  @override
  String get settingsClientProfilesKeyHelper =>
      'Gateway\'s key to be written into the LLM App.';

  @override
  String get settingsClientProfilesModelLabel => 'Model';

  @override
  String get settingsClientProfilesModelHelper =>
      'The model name written into each profile.';

  @override
  String get settingsClientProfilesEmptyClients =>
      'No supported clients were found on this machine.';

  @override
  String get settingsClientProfilesApply => 'Apply';

  @override
  String get settingsClientProfilesRevert => 'Revert';

  @override
  String get settingsClientProfilesApplyAll => 'Apply to all';

  @override
  String get settingsClientProfilesRevertAll => 'Revert all';

  @override
  String get settingsClientProfilesRescan => 'Rescan';

  @override
  String settingsClientProfilesConfirmApply(String client) {
    return 'Apply to $client?';
  }

  @override
  String settingsClientProfilesConfirmRevert(String client) {
    return 'Revert $client?';
  }

  @override
  String settingsClientProfilesConfirmApplyAll(int count) {
    return 'Apply to $count LLM Apps?';
  }

  @override
  String settingsClientProfilesConfirmRevertAll(int count) {
    return 'Revert $count LLM Apps?';
  }

  @override
  String get settingsClientProfilesConfirmWrite => 'Write changes';

  @override
  String get settingsClientProfilesNoChanges => 'No changes to write.';

  @override
  String get settingsClientProfilesWillCreate => 'will be created';

  @override
  String get settingsClientProfilesDiffTooLarge =>
      'The file is too large to show a diff. The change is still only a few lines.';

  @override
  String settingsClientProfilesOperationOk(String client) {
    return '$client updated.';
  }

  @override
  String settingsClientProfilesOperationFailed(String client, String error) {
    return '$client was not updated: $error';
  }

  @override
  String settingsClientProfilesBulkOk(int count) {
    return '$count LLM Apps updated.';
  }

  @override
  String settingsClientProfilesBulkPartial(int ok, int failed) {
    return '$ok updated, $failed failed.';
  }

  @override
  String settingsClientProfilesLoadError(String error) {
    return 'Could not read the client profiles: $error';
  }

  @override
  String get settingsClientProfilesModelOnly => 'model only';

  @override
  String get settingsClientProfilesStatusNotInstalled => 'not installed';

  @override
  String get settingsClientProfilesStatusBlocked => 'blocked';

  @override
  String get settingsClientProfilesStatusDrifted => 'changed externally';

  @override
  String get settingsClientProfilesStatusStale => 'stale gateway';

  @override
  String get settingsClientProfilesStatusPending => 'pending';

  @override
  String get settingsClientProfilesStatusInSync => 'in sync';

  @override
  String settingsClientProfilesAppliedTo(String endpoint) {
    return 'Applied to $endpoint';
  }

  @override
  String settingsClientProfilesIssueForeign(String detail) {
    return 'This tool already points at another provider ($detail).';
  }

  @override
  String get settingsClientProfilesIssueToml =>
      'This config uses multi-line TOML the editor cannot rewrite safely.';

  @override
  String get settingsClientProfilesIssueYaml =>
      'The target key holds a nested block that cannot be replaced safely.';

  @override
  String settingsClientProfilesIssueUnparseable(String detail) {
    return 'Could not parse the config file: $detail';
  }

  @override
  String get settingsClientProfilesIssueLocked =>
      'The config file is open in another program.';

  @override
  String get settingsClientProfilesIssueNoKey =>
      'Add an API key under Settings > Authentication first.';

  @override
  String get settingsClientProfilesIssueNotInstalled =>
      'This tool does not appear to be installed.';

  @override
  String get settingsClientProfilesIssueModelOnly =>
      'Only the model name can be set for this tool.';

  @override
  String get settingsClientProfilesIssueVerify =>
      'The gateway rejected the selected key.';

  @override
  String get settingsClientProfilesTooltip =>
      'Rewrite an installed LLM App\'s config so it points at this gateway.';

  @override
  String get settingsClientProfilesNotInstalledSection => 'Not installed';

  @override
  String settingsClientProfilesNotInstalledCount(int count) {
    return '$count supported apps not found on this machine';
  }

  @override
  String get settingsClientProfilesAliasChip => 'alias';

  @override
  String get settingsClientProfilesModelSearchHint =>
      'Search alias or model id';

  @override
  String get settingsClientProfilesModelSearchEmpty =>
      'No model matches that search.';

  @override
  String get settingsSkillsTitle => 'Skills';

  @override
  String get settingsSkillsSubtitle =>
      'Author skills once, hand them to your agents';

  @override
  String get settingsSkillsTooltip =>
      'Keep one library of skills on this machine and link it into the agents you pick.';

  @override
  String get settingsSkillsLibrarySection => 'Library';

  @override
  String get settingsSkillsFoundSection => 'Migration';

  @override
  String get settingsSkillsFoundNote =>
      'Not managed by TresorOne — click the Migrate button to let TresorOne manage it';

  @override
  String settingsSkillsFoundCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count skills in your agents',
      one: '1 skill in your agents',
    );
    return '$_temp0';
  }

  @override
  String get settingsSkillsFoundBringIn => 'Migrate';

  @override
  String get settingsSkillsFoundBringInAll => 'Migrate all';

  @override
  String settingsSkillsFoundTitles(String agents) {
    return 'Migrating keeps it in the library: $agents go on having it, and you can give it to the others';
  }

  @override
  String get settingsSkillsFoundSharedNote =>
      'It stays where it is in ~/.agents/skills and the library links to it.';

  @override
  String settingsSkillsFoundCopiesNote(String agents) {
    return '$agents hold a copy of it; they get the library\'s in its place.';
  }

  @override
  String settingsSkillsFoundOthersNote(String agents) {
    return '$agents have a skill of their own by this name; theirs stays as it is.';
  }

  @override
  String settingsSkillsFoundWhere(String path) {
    return 'kept in $path';
  }

  @override
  String settingsSkillsAdopted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Brought $count skills into the library.',
      one: 'Brought 1 skill into the library.',
    );
    return '$_temp0';
  }

  @override
  String get settingsSkillsInstallSection => 'Add skills';

  @override
  String get settingsSkillsAgentsSection => 'Agents';

  @override
  String get settingsSkillsRescan => 'Rescan';

  @override
  String settingsSkillsLoadError(String error) {
    return 'Could not read the skill library: $error';
  }

  @override
  String get settingsSkillsEmptyTitle => 'No skills yet';

  @override
  String get settingsSkillsEmptyBody =>
      'Create a skill, import a folder, or install from GitHub.';

  @override
  String get settingsSkillsSearchHint => 'Search skills';

  @override
  String get settingsSkillsSearchEmpty => 'No skill matches that search.';

  @override
  String get settingsSkillsSharedTarget => 'Shared (~/.agents)';

  @override
  String get settingsSkillsUnavailableAgents => 'Unavailable agents';

  @override
  String settingsSkillsUnsupportedCount(int count) {
    return '$count supported agents were not found on this machine';
  }

  @override
  String settingsSkillsTargetMissing(String agent) {
    return '$agent is not set up on this machine.';
  }

  @override
  String get settingsSkillsTagManual => 'manual only';

  @override
  String get settingsSkillsInLibrary => 'in the library';

  @override
  String settingsSkillsFilesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files',
      one: '1 file',
    );
    return '$_temp0';
  }

  @override
  String get settingsSkillsTagNoSource => 'local';

  @override
  String get settingsSkillsTagMissing => 'not found on disk';

  @override
  String get settingsSkillsTagCopied => 'copied';

  @override
  String get settingsSkillsTagForeign => 'yours already';

  @override
  String get settingsSkillsRead => 'Read';

  @override
  String get settingsSkillsEdit => 'Edit';

  @override
  String get settingsSkillsDelete => 'Delete';

  @override
  String settingsSkillsFilesOf(int shown, int total) {
    return '$shown of $total files';
  }

  @override
  String get settingsSkillsFileTooLarge =>
      'This file is larger than 1 MB, so it is not shown.';

  @override
  String get settingsSkillsFrontmatterWarning =>
      'front matter could not be read';

  @override
  String settingsSkillsNoSkillFile(String name) {
    return '$name has no SKILL.md.';
  }

  @override
  String settingsSkillsNameMismatch(String called, String name) {
    return 'Its SKILL.md calls it $called, but the folder is $name. Agents use the file\'s name.';
  }

  @override
  String settingsSkillsDirGone(String name) {
    return 'The library folder for $name is gone. Remove it to clear the record.';
  }

  @override
  String settingsSkillsForeignInWay(String agent, String path) {
    return '$agent already has its own $path. TresorOne will not replace it.';
  }

  @override
  String settingsSkillsCopyFallback(String agent) {
    return '$agent could not be linked, so a copy was made instead.';
  }

  @override
  String settingsSkillsOpOk(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Updated $count agents.',
      one: 'Updated 1 agent.',
    );
    return '$_temp0';
  }

  @override
  String settingsSkillsOpFailed(String error) {
    return 'Could not update the skills: $error';
  }

  @override
  String get settingsSkillsNewTitle => 'New skill';

  @override
  String get settingsSkillsNameLabel => 'Name';

  @override
  String get settingsSkillsNameHint => 'e.g. my-skill';

  @override
  String get settingsSkillsNameHelper =>
      'Letters, digits, - and _ — what the agents call it';

  @override
  String settingsSkillsNameTaken(String name) {
    return 'There is a skill called $name already.';
  }

  @override
  String get settingsSkillsNameBad => 'Use letters, digits, - and _ only.';

  @override
  String settingsSkillsNameReserved(String name) {
    return '$name is a reserved folder name in the library.';
  }

  @override
  String get settingsSkillsDescLabel => 'Description';

  @override
  String get settingsSkillsDescHint =>
      'e.g. Writes release notes. Use when asked for a changelog.';

  @override
  String get settingsSkillsDescHelper =>
      'What it does and when to use it: the agent reads this to decide when to load it';

  @override
  String get settingsSkillsDescRequired =>
      'A skill needs a description: it is how an agent knows when to load it.';

  @override
  String get settingsSkillsDescTooLong =>
      'The description is over 1024 characters.';

  @override
  String get settingsSkillsCreate => 'Create';

  @override
  String settingsSkillsConfirmSync(String agent, String skill) {
    return 'Update $agent for $skill?';
  }

  @override
  String settingsSkillsConfirmSyncMany(int count) {
    return 'Apply to $count agents?';
  }

  @override
  String settingsSkillsLinkAction(String path) {
    return 'link into $path';
  }

  @override
  String settingsSkillsCopyAction(String path) {
    return 'copy into $path';
  }

  @override
  String settingsSkillsRemoveAction(String path) {
    return 'remove our entry at $path';
  }

  @override
  String get settingsSkillsKeepAction => 'already in sync';

  @override
  String get settingsSkillsConfirmWrite => 'Write changes';

  @override
  String get settingsSkillsNoChanges => 'Nothing to change.';

  @override
  String get settingsSkillsWillCreate => 'will be created';

  @override
  String settingsSkillsDeleteTitle(String name) {
    return 'Delete $name?';
  }

  @override
  String settingsSkillsDeleteBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'It is given to $count agents, and our entries there are taken away; anything the agents have of their own stays.',
      one:
          'It is given to 1 agent, and our entry there is taken away; anything the agent has of its own stays.',
      zero: 'It is not given to any agent.',
    );
    return '$_temp0';
  }

  @override
  String get settingsSkillsKeepBackup => 'Keep a copy in backups';

  @override
  String settingsSkillsDeleted(String name) {
    return '$name deleted.';
  }

  @override
  String get settingsSkillsSaved => 'Saved.';

  @override
  String settingsSkillsInstalled(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Installed $count skills into the library.',
      one: 'Installed 1 skill into the library.',
    );
    return '$_temp0';
  }

  @override
  String get settingsSkillsInstallHint =>
      'owner/repo, a GitHub or GitLab link, any git repository\'s address, or a folder on this computer';

  @override
  String get settingsSkillsPickFolder => 'Folder';

  @override
  String get settingsSkillsFind => 'Find skills';

  @override
  String get settingsSkillsFinding => 'Looking…';

  @override
  String settingsSkillsInstallCount(int count) {
    return 'Install $count';
  }

  @override
  String get settingsSkillsProbeNone => 'No SKILL.md was found there.';

  @override
  String get settingsSkillsProbeBadAddress =>
      'That is not an address TresorOne can read.';

  @override
  String get settingsSkillsNeedsGit =>
      'Installing from a git repository runs git, and git is not installed here (or is not on PATH). Install git and try again.';

  @override
  String get settingsSkillsNeedsNetwork =>
      'GitHub sources need an internet connection; other git repositories need git on PATH.';

  @override
  String get settingsSkillsTooLarge =>
      'That source is over 200 MB and cannot be installed.';

  @override
  String get settingsSkillsPrivateRepo =>
      'TresorOne cannot read a private repository.';

  @override
  String settingsSkillsImportedFrom(String path) {
    return 'imported from $path';
  }

  @override
  String settingsSkillsInstalledFrom(String source) {
    return 'installed from $source';
  }

  @override
  String get settingsSkillsDiscoverTitle => 'Discover skills';

  @override
  String get settingsSkillsDiscoverTooltip =>
      'Browse skills.sh\'s most-installed skills, or search it, and add one to the library.';

  @override
  String get settingsSkillsDiscoverHint =>
      'Search skills on skills.sh — react, pdf, testing…';

  @override
  String get settingsSkillsDiscoverPrompt =>
      'Press Popular for skills.sh\'s most-installed skills, or type to search.';

  @override
  String get settingsSkillsDiscoverEmpty =>
      'skills.sh has no skill for that search.';

  @override
  String settingsSkillsDiscoverOffersCount(String installs) {
    return '$installs installs';
  }

  @override
  String settingsSkillsDiscoverInstalls(String count) {
    return '$count installs';
  }

  @override
  String get settingsSkillsDiscoverOfficialTooltip =>
      'Official — from the team that makes it';

  @override
  String get settingsSkillsDiscoverAdded => 'Added';

  @override
  String get settingsSkillsDiscoverAdd => 'Add';

  @override
  String get settingsSkillsDiscoverAdding => 'Adding…';

  @override
  String get settingsSkillsDiscoverRetry => 'Retry';

  @override
  String get settingsSkillsDiscoverOffline =>
      'Couldn\'t reach the skills catalog.';

  @override
  String get settingsSkillsDiscoverBadResponse =>
      'The skills catalog sent something TresorOne could not read.';

  @override
  String get settingsSkillsDiscoverConfirmTitle => 'Add this skill?';

  @override
  String settingsSkillsDiscoverWillLink(String agent) {
    return 'link it into $agent\'s skills folder';
  }

  @override
  String settingsSkillsDiscoverWillCopy(String source) {
    return 'copy the skill from $source into the library';
  }

  @override
  String settingsSkillsDiscoverInstalled(Object name) {
    return '$name added to the library.';
  }

  @override
  String get settingsMcpServersTitle => 'MCP servers';

  @override
  String get settingsMcpServersSubtitle =>
      'Add a server once, hand it to your agents';

  @override
  String get settingsMcpServersTooltip =>
      'Keep one list of MCP servers on this machine and write each into the agents you pick.';

  @override
  String get settingsMcpServersLibrarySection => 'Servers';

  @override
  String get settingsMcpServersFoundSection => 'Migration';

  @override
  String get settingsMcpServersFoundNote =>
      'Not managed by TresorOne — click the Migrate button to let TresorOne manage it';

  @override
  String settingsMcpServersFoundCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count servers in your agents',
      one: '1 server in your agents',
    );
    return '$_temp0';
  }

  @override
  String get settingsMcpServersFoundBringIn => 'Migrate';

  @override
  String get settingsMcpServersFoundBringInAll => 'Migrate all';

  @override
  String settingsMcpServersFoundTitles(String agents) {
    return 'Migrating keeps it in the library: $agents go on having it, and you can give it to the others';
  }

  @override
  String settingsMcpServersAdopted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Brought $count servers into the library.',
      one: 'Brought 1 server into the library.',
    );
    return '$_temp0';
  }

  @override
  String get settingsMcpServersAgentsSection => 'Agents';

  @override
  String get settingsMcpServersRescan => 'Rescan';

  @override
  String get settingsMcpServersCheckAll => 'Check all';

  @override
  String settingsMcpServersLoadError(String error) {
    return 'Could not read the MCP server library: $error';
  }

  @override
  String get settingsMcpServersEmptyTitle => 'No MCP servers yet';

  @override
  String get settingsMcpServersEmptyBody =>
      'Add a server once and switch it on for the agents that should have it.';

  @override
  String get settingsMcpServersSearchHint => 'Search servers';

  @override
  String get settingsMcpServersSearchEmpty => 'No server matches that search.';

  @override
  String get settingsMcpServersUnavailableAgents => 'Unavailable agents';

  @override
  String settingsMcpServersUnsupportedCount(int count) {
    return '$count supported agents were not found on this machine';
  }

  @override
  String settingsMcpServersTargetMissing(String agent) {
    return '$agent is not set up on this machine.';
  }

  @override
  String get settingsMcpServersTagOff => 'turned off';

  @override
  String get settingsMcpServersTagStale => 'out of date';

  @override
  String get settingsMcpServersTagUnsupported => 'cannot take a URL server';

  @override
  String get settingsMcpServersAdd => 'Add server';

  @override
  String get settingsMcpServersNewTitle => 'New MCP server';

  @override
  String settingsMcpServersEditTitle(String name) {
    return 'Edit $name';
  }

  @override
  String get settingsMcpServersNameLabel => 'Name';

  @override
  String get settingsMcpServersNameHint => 'github';

  @override
  String get settingsMcpServersNameHelper =>
      'Letters, digits, - and _ — what the agents call it';

  @override
  String get settingsMcpServersNameTaken =>
      'A server by that name is already in the library.';

  @override
  String get settingsMcpServersNameBad =>
      'Use letters, digits, - and _ only, up to 64 characters.';

  @override
  String get settingsMcpServersNoteLabel => 'Note';

  @override
  String get settingsMcpServersNoteHelper =>
      'For you only; never written to an agent.';

  @override
  String get settingsMcpServersNoteTooLong =>
      'A note is at most 200 characters.';

  @override
  String get settingsMcpServersRunsAs => 'Runs as';

  @override
  String get settingsMcpServersTransportStdio => 'Command';

  @override
  String get settingsMcpServersTransportHttp => 'HTTP';

  @override
  String get settingsMcpServersTransportSse => 'SSE';

  @override
  String get settingsMcpServersCommandLabel => 'Command';

  @override
  String get settingsMcpServersCommandHint =>
      'npx -y @modelcontextprotocol/server-filesystem';

  @override
  String get settingsMcpServersCommandEmpty => 'A command is needed.';

  @override
  String get settingsMcpServersArgsLabel => 'Arguments';

  @override
  String get settingsMcpServersArgsHelper => 'One per line';

  @override
  String get settingsMcpServersEnvLabel => 'Environment';

  @override
  String get settingsMcpServersUrlLabel => 'URL';

  @override
  String get settingsMcpServersUrlHint => 'https://example.com/mcp';

  @override
  String get settingsMcpServersUrlBad =>
      'The URL has to start with http:// or https://.';

  @override
  String get settingsMcpServersHeadersLabel => 'Headers';

  @override
  String get settingsMcpServersPairsKey => 'Name';

  @override
  String get settingsMcpServersPairsValue => 'Value';

  @override
  String get settingsMcpServersPairsAdd => 'Add';

  @override
  String get settingsMcpServersSave => 'Save';

  @override
  String get settingsMcpServersSaving => 'Saving…';

  @override
  String get settingsMcpServersRemove => 'Remove';

  @override
  String get settingsMcpServersCopyConfig => 'Copy config';

  @override
  String get settingsMcpServersCopied => 'Copied.';

  @override
  String get settingsMcpServersConfirmWrite => 'Write changes';

  @override
  String get settingsMcpServersWillCreate => 'will be created';

  @override
  String get settingsMcpServersNoChanges => 'Nothing to change.';

  @override
  String settingsMcpServersWillWrite(String name) {
    return 'Writes $name into this agent\'s config';
  }

  @override
  String settingsMcpServersWillRemove(String name) {
    return 'Takes $name out of this agent\'s config';
  }

  @override
  String settingsMcpServersDeleteTitle(String name) {
    return 'Delete $name?';
  }

  @override
  String settingsMcpServersDeleteBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'It is in $count agents\' configs, and those entries are taken out.',
      one: 'It is in 1 agent\'s config, and that entry is taken out.',
      zero: 'It is not in any agent\'s config.',
    );
    return '$_temp0';
  }

  @override
  String settingsMcpServersDeleted(String name) {
    return 'Deleted $name.';
  }

  @override
  String settingsMcpServersOpOk(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Updated $count agents.',
      one: 'Updated 1 agent.',
    );
    return '$_temp0';
  }

  @override
  String settingsMcpServersOpFailed(String error) {
    return 'Could not update the MCP servers: $error';
  }

  @override
  String settingsMcpServersCheckOk(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Connected · $count tools',
      one: 'Connected · 1 tool',
      zero: 'Connected',
    );
    return '$_temp0';
  }

  @override
  String get settingsMcpServersCheckAuth => 'Needs a sign-in or a key';

  @override
  String settingsMcpServersCheckError(String why) {
    return 'Could not connect: $why';
  }

  @override
  String get settingsMcpServersCheckChecking => 'Checking…';

  @override
  String get settingsMcpServersCheckTools => 'Tools';

  @override
  String get settingsMcpServersWhyNotfound => 'the command was not found';

  @override
  String get settingsMcpServersWhyStart => 'it could not be started';

  @override
  String get settingsMcpServersWhyExited => 'it exited before answering';

  @override
  String get settingsMcpServersWhyTimeout => 'it did not answer in time';

  @override
  String get settingsMcpServersWhyHttp => 'it answered with an error';

  @override
  String get settingsMcpServersWhyRefused => 'the connection was refused';

  @override
  String get settingsMcpServersWhyUnreachable => 'it could not be reached';

  @override
  String get settingsMcpServersWhyProtocol => 'it did not speak MCP';

  @override
  String get settingsMcpServersWhyNovar =>
      'a variable in it is not set on this machine';

  @override
  String get settingsMcpServersWhyUnknown => 'unknown error';

  @override
  String get settingsMcpServersDiscoverTitle => 'Discover MCP servers';

  @override
  String get settingsMcpServersDiscoverTooltip =>
      'The MCP Registry\'s most popular servers, and a search — add one to the library.';

  @override
  String get settingsMcpServersDiscoverHint =>
      'Search the MCP Registry — GitHub, Postgres, Figma…';

  @override
  String get settingsMcpServersDiscoverPrompt =>
      'Showing the most popular MCP servers. Type to search the registry.';

  @override
  String settingsMcpServersDiscoverEmpty(String query) {
    return 'The MCP Registry has no server for \"$query\".';
  }

  @override
  String get settingsMcpServersDiscoverOffline =>
      'Couldn\'t reach the MCP Registry.';

  @override
  String get settingsMcpServersDiscoverBadResponse =>
      'The MCP Registry sent something TresorOne could not read.';

  @override
  String get settingsMcpServersDiscoverRetry => 'Retry';

  @override
  String get settingsMcpServersDiscoverAdd => 'Add';

  @override
  String get settingsMcpServersDiscoverAddWithInputs => 'Add…';

  @override
  String get settingsMcpServersDiscoverAdded => 'Added';

  @override
  String get settingsMcpServersDiscoverBadgeRemote => 'Remote';

  @override
  String get settingsMcpServersDiscoverBadgeInputs => 'Needs setup';

  @override
  String settingsMcpServersDiscoverOptional(String label) {
    return '$label (optional)';
  }

  @override
  String settingsMcpServersDiscoverNeeded(String what) {
    return '$what is needed.';
  }

  @override
  String settingsMcpServersDiscoverSetAsEnv(String key) {
    return 'Set as the $key environment variable';
  }

  @override
  String settingsMcpServersDiscoverSentAsHeader(String key) {
    return 'Sent as the $key header';
  }

  @override
  String settingsMcpServersDiscoverAsArgument(String label) {
    return 'Added as the $label argument';
  }

  @override
  String get settingsMcpServersDiscoverAddToLibrary => 'Add to the library';

  @override
  String get settingsMcpServersDiscoverConfirmTitle => 'Add this server?';

  @override
  String settingsMcpServersDiscoverInstalled(Object name) {
    return '$name added to the library.';
  }

  @override
  String settingsSkillsUnsupportedTooltip(String agent) {
    return '$agent is not set up on this machine.';
  }

  @override
  String settingsMcpServersUnsupportedTooltip(String agent) {
    return '$agent is not set up on this machine.';
  }

  @override
  String settingsSkillsDiscoverOpen(String name) {
    return 'Open $name on skills.sh';
  }

  @override
  String settingsMcpServersDiscoverOpen(String name) {
    return 'Open $name\'s page';
  }

  @override
  String get settingsSkillsDiscoverSheetAgents => 'Agents';

  @override
  String get settingsSkillsDiscoverSheetAgentsHint =>
      'Untick all to keep it in the library only.';

  @override
  String get settingsSkillsDiscoverAddToLibrary => 'Add to the library';

  @override
  String get settingsMcpServersDiscoverHomepage => 'Homepage';

  @override
  String get settingsCatalogPrevPage => 'Previous page';

  @override
  String get settingsCatalogNextPage => 'Next page';

  @override
  String settingsCatalogPageOf(int page, int pages) {
    return 'Page $page of $pages';
  }

  @override
  String get settingsOpenFolder => 'Open folder';

  @override
  String settingsSkillsOpenFolderFailed(String path) {
    return 'Couldn\'t open $path';
  }

  @override
  String settingsMcpServersOpenFolderFailed(String path) {
    return 'Couldn\'t open $path';
  }

  @override
  String get settingsMigrationAgents => 'Available in';
}
