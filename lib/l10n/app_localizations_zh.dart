// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get aboutBuildInformation => '构建信息';

  @override
  String get aboutConnectedDaemon => '已连接的守护进程';

  @override
  String get aboutDaemonBuildTimeLabel => '守护进程构建时间';

  @override
  String get aboutDaemonVersionLabel => '守护进程版本';

  @override
  String get aboutEndpointLabel => '服务地址';

  @override
  String get aboutLicenseNotice => '基于 Flutter 构建。TresorOne 采用 MIT 许可证。';

  @override
  String get aboutLinks => '链接';

  @override
  String get aboutNoDaemonConnected => '未连接守护进程';

  @override
  String get aboutProviderDialectsLabel => '供应商方言';

  @override
  String get aboutRoutingLabel => '路由';

  @override
  String get aboutSdkLabel => 'SDK';

  @override
  String get aboutStateManagementLabel => '状态管理';

  @override
  String get aboutTagline => 'Tresor LLM 网关的跨平台客户端';

  @override
  String get aboutTresorGithub => 'Tresor GitHub 主页';

  @override
  String get aboutTresorOneGithub => 'TresorOne GitHub 主页';

  @override
  String get aboutUnknownUnavailable => '未知 / 不可用';

  @override
  String aboutVersion(String version) {
    return '版本 $version';
  }

  @override
  String get actionCancel => '取消';

  @override
  String get actionClose => '关闭';

  @override
  String get actionConfirm => '确认';

  @override
  String get actionCreate => '创建';

  @override
  String get actionDelete => '删除';

  @override
  String get actionDismiss => '关闭';

  @override
  String get actionEdit => '编辑';

  @override
  String get actionRefresh => '刷新';

  @override
  String get actionRetry => '重试';

  @override
  String get actionSave => '保存';

  @override
  String get aliasAddGroupTooltip => '添加别名分组';

  @override
  String get aliasAddToGroup => '添加到分组';

  @override
  String aliasAddedToGroup(int count, String inputModelId) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已将 $count 个别名添加到分组“$inputModelId”',
    );
    return '$_temp0';
  }

  @override
  String aliasAlreadyInGroup(String names) {
    return '已在分组中（隐藏）：$names';
  }

  @override
  String get aliasAnnouncedAddName => '添加名称';

  @override
  String aliasAnnouncedDuplicateError(String raw) {
    return '“$raw”已在列表中';
  }

  @override
  String get aliasAnnouncedEmptyError => '名称不能为空';

  @override
  String get aliasAnnouncedHint => '输入公告名称';

  @override
  String get aliasAnnouncedLabel => '（可选）公告名称';

  @override
  String get aliasAnnouncedTooltip =>
      '正则模式不会出现在 LLM 应用的“获取可用模型”结果（即 /v1/models 结果）中。你可以在此指定具体的模型 ID，它们会出现在可用模型里。（例如正则模式“claude-sonnet.*”无法被发现，但它的公告名称“claude-sonnet-4-6”和“claude-sonnet-5”可以被发现。）每个名称都必须匹配上面的正则模式，且不能与已有的供应商模型 ID 或其他别名冲突。';

  @override
  String aliasAnnouncedUpdateFailed(String error) {
    return '更新公告名称失败：$error';
  }

  @override
  String get aliasCardActiveUnavailable => '已配置为活动 • 目标不可用';

  @override
  String get aliasCardSelected => '已选中';

  @override
  String get aliasCardTapToSelect => '点击选择';

  @override
  String get aliasCardTargetUnavailable => '目标不可用';

  @override
  String aliasCreatedFor(int count, String inputModelId) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已为“$inputModelId”创建 $count 个别名',
    );
    return '$_temp0';
  }

  @override
  String aliasDeleteAliasMessage(String outputModelId, String inputModelId) {
    return '删除“$inputModelId”下的别名“$outputModelId”？';
  }

  @override
  String get aliasDeleteAliasTitle => '删除别名';

  @override
  String get aliasDeleteGroupConfirm => '删除分组';

  @override
  String aliasDeleteGroupMessage(String inputModelId) {
    return '删除输入模型“$inputModelId”的全部别名？此操作无法撤销。';
  }

  @override
  String get aliasDeleteGroupTitle => '删除分组';

  @override
  String get aliasDeleteGroupTooltip => '删除分组';

  @override
  String get aliasDisabledSuffix => '（已禁用）';

  @override
  String get aliasEmptyMessage => '创建第一个别名分组，把输入模型映射到供应商。';

  @override
  String get aliasEmptyTitle => '还没有别名';

  @override
  String get aliasErrorLoading => '加载别名出错';

  @override
  String get aliasGraphFailedToNext => '失败 → 尝试下一个';

  @override
  String get aliasGraphNoOptions => '该分组还没有选项';

  @override
  String get aliasGraphPillLabel => '别名';

  @override
  String get aliasGraphStageDefault => '点击某个选项即可选中，所有请求都会发往那里。';

  @override
  String get aliasGraphStageFallback => '按顺序尝试各个选项，直到有一个成功应答。';

  @override
  String get aliasGraphStageLoadBalance => '每个会话固定使用一个选项，不同会话分布在整个分组上。';

  @override
  String get aliasInputHintPlain => '例如 gpt-4、claude-sonnet-4-20250514';

  @override
  String get aliasInputHintRegex => '例如 claude-opus.*、gpt-.*';

  @override
  String get aliasInputModelField => '输入模型 ID';

  @override
  String get aliasInputModelHelp =>
      '客户端应用请求的模型名称。解析顺序为：先匹配活动的非正则精确别名，再匹配直接注册的供应商模型，最后匹配正则别名或其公告名称。宽泛的兜底正则不会覆盖精确的供应商模型，即使其分组排序更靠前。已禁用的供应商不可用；路由解析由守护进程负责。';

  @override
  String get aliasInputModelPrefilled => '已从分组预填';

  @override
  String get aliasInputModelSubtitle => '客户端请求的模型名称';

  @override
  String get aliasInputModelTitle => '输入模型';

  @override
  String get aliasInputRequired => '输入模型 ID 为必填项';

  @override
  String get aliasInvalidRegex => '正则表达式无效';

  @override
  String get aliasListHelp =>
      '更改客户端应用实际使用的模型。例如，要让 Claude Code（客户端应用）使用 Deepseek V4 Flash（供应商的模型），可以新建一个名为“claude.*”的别名分组，启用正则模式使其匹配“claude-opus”、“claude-sonnet”和“claude-haiku”，然后在输出模型 ID 中添加“deepseek-v4-flash”。';

  @override
  String aliasMoveDown(String modelId) {
    return '下移 $modelId';
  }

  @override
  String aliasMoveUp(String modelId) {
    return '上移 $modelId';
  }

  @override
  String get aliasNewAlias => '新建别名';

  @override
  String get aliasNoProvidersMessage => '请先创建供应商，再添加别名。';

  @override
  String get aliasNoProvidersTitle => '尚未配置供应商';

  @override
  String get aliasOptionButton => '选项';

  @override
  String aliasOptionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个选项',
    );
    return '$_temp0';
  }

  @override
  String get aliasOutputHint => '例如 gpt-4o、claude-sonnet-4-20250514';

  @override
  String get aliasOutputModelSubtitle => '调用该供应商时使用的模型 ID';

  @override
  String get aliasOutputModelTitle => '输出模型 ID';

  @override
  String get aliasOutputModelTooltip =>
      '你真正想使用的供应商模型。Tresor 会把请求改为路由到所选中的供应商模型。';

  @override
  String get aliasOutputRequired => '输出模型 ID 为必填项';

  @override
  String aliasPriority(int index) {
    return '优先级 $index';
  }

  @override
  String get aliasProviderSection => '供应商';

  @override
  String get aliasProviderUnavailable => '所选供应商不可用或已禁用';

  @override
  String get aliasRegexPattern => '正则模式';

  @override
  String get aliasRegexPatternSubtitle => '把输入模型 ID 当作正则表达式，以匹配整类模型（RE2 语法）。';

  @override
  String get aliasRegexPill => '正则';

  @override
  String get aliasRouteModeDefault => '默认';

  @override
  String get aliasRouteModeFallback => '故障转移';

  @override
  String get aliasRouteModeLoadBalance => '负载均衡';

  @override
  String get aliasRoutingLabel => '路由';

  @override
  String aliasRoutingModeFor(String inputModelId) {
    return '$inputModelId 的路由模式';
  }

  @override
  String aliasSaveFailed(String error) {
    return '保存失败：$error';
  }

  @override
  String aliasSaveRoutingFailed(String error) {
    return '无法保存路由：$error';
  }

  @override
  String get aliasSelectModelsAbove => '请在上方选择一个或多个模型';

  @override
  String get aliasSelectProvider => '选择供应商';

  @override
  String get aliasSelectProviderRequired => '请选择供应商';

  @override
  String aliasSelectedCount(int count, String names) {
    return '已选择 $count 个：$names';
  }

  @override
  String aliasTemplateAdded(String name) {
    return '已添加别名分组“$name”';
  }

  @override
  String get aliasTemplateEditFirst => '先编辑';

  @override
  String get aliasTemplateEvenDescription => '最强模型，在所有提供它的供应商之间轮流使用';

  @override
  String get aliasTemplateEvenName => '均匀分担';

  @override
  String aliasTemplateFailed(String error) {
    return '无法添加别名模板：$error';
  }

  @override
  String get aliasTemplateIntro => '从别名模板开始：用你自己的模型组成，一键添加';

  @override
  String aliasTemplateRemoveOption(String modelId) {
    return '从该模板中移除 $modelId';
  }

  @override
  String aliasTemplateNeedCheap(String name) {
    return '需要一个比 $name 便宜的模型';
  }

  @override
  String get aliasTemplateNeedProvider => '请先添加供应商';

  @override
  String aliasTemplateNeedProviders(String name) {
    return '需要两家供应商的模型：目前只有 $name';
  }

  @override
  String aliasTemplateNeedShared(String name) {
    return '需要两家供应商提供同一个模型：目前只有 $name 提供';
  }

  @override
  String get aliasTemplateSteadyDescription => '每家供应商最强的模型依次互为后备：一家挂了，智能体照样能用';

  @override
  String get aliasTemplateSteadyName => '永不卡住';

  @override
  String get aliasTemplateThriftyDescription => '先用便宜模型，最强的模型排在后面';

  @override
  String get aliasTemplateThriftyName => '便宜优先';

  @override
  String get aliasViewCards => '卡片';

  @override
  String get aliasViewGraph => '路由图';

  @override
  String get appNotFoundBody => '页面不存在';

  @override
  String get appNotFoundTitle => '未找到';

  @override
  String get appTitle => 'TresorOne';

  @override
  String get catalogCategoryOfficial => '官方';

  @override
  String get catalogCategoryOthers => '其他';

  @override
  String get catalogCategorySelfHosted => '自建';

  @override
  String get catalogClearSearch => '清除搜索';

  @override
  String catalogEndpointFor(String name) {
    return '$name 的端点';
  }

  @override
  String get catalogIndexEmpty => '供应商索引为空。下拉可重新读取。';

  @override
  String get catalogInstall => '安装';

  @override
  String catalogInstallFailed(String error) {
    return '安装失败：$error';
  }

  @override
  String catalogInstallPluginsMessage(String name) {
    return '$name 包含插件——插件是运行在守护进程内、用于改写请求的可执行代码。要安装它们吗？\n\n如果拒绝，供应商仍会被创建，但它的插件绑定会被跳过，并在之后报告。';
  }

  @override
  String get catalogInstallPluginsTitle => '安装插件代码？';

  @override
  String get catalogInstallWithPlugins => '连同插件安装';

  @override
  String get catalogInstallWithoutPlugins => '不安装插件';

  @override
  String catalogInstalledWithSkips(String name, String conflicts) {
    return '已添加 $name，但部分内容被跳过：$conflicts';
  }

  @override
  String catalogNoMatch(String query) {
    return '没有匹配“$query”的供应商。';
  }

  @override
  String get catalogNoProvidersToShow => '没有可显示的供应商';

  @override
  String get catalogNotConnected => '未连接';

  @override
  String get catalogNotConnectedMessage => '连接到守护进程以浏览供应商档案。';

  @override
  String get catalogSearchHint => '搜索供应商';

  @override
  String get catalogTitle => '供应商目录';

  @override
  String get catalogUnavailable => '供应商目录不可用';

  @override
  String get catalogUnavailableMessage => '此守护进程版本不提供供应商档案。请改从“供应商”标签添加供应商。';

  @override
  String get connectActionRemove => '移除';

  @override
  String get connectConnect => '连接';

  @override
  String get connectConnecting => '连接中…';

  @override
  String get connectConnectionFailed => '连接失败，请检查凭据。';

  @override
  String get connectEndpointHint => 'http://127.0.0.1:11510';

  @override
  String get connectEndpointInvalidUrl => '请输入有效的 URL';

  @override
  String get connectEndpointLabel => '服务地址';

  @override
  String get connectEndpointMustIncludeHost => '服务地址必须包含主机名';

  @override
  String get connectEndpointMustStartHttp => '服务地址必须以 http:// 或 https:// 开头';

  @override
  String get connectEndpointRequired => '请输入服务地址';

  @override
  String get connectHidePassword => '隐藏密码';

  @override
  String get connectInvalidEndpoint => '请输入有效的服务地址（例如 http://host:port）';

  @override
  String get connectLlmGatewayAdmin => 'LLM 网关管理';

  @override
  String get connectLocalMode => '本地模式';

  @override
  String get connectLocalModeDescription => '下载并在本地运行 Tresor，自动完成配置，无需手动设置。';

  @override
  String get connectModeAdvanced => '高级';

  @override
  String get connectModeDefault => '默认';

  @override
  String get connectPasswordHint => '除非服务器要求，否则可留空';

  @override
  String get connectPasswordLabel => '密码';

  @override
  String get connectRemoteConnection => '远程连接';

  @override
  String get connectRemoteConnectionDescription => '连接到运行在其他机器上的 Tresor 守护进程。';

  @override
  String connectRemoveRemoteMessage(String name) {
    return '从已知远程中移除“$name”？';
  }

  @override
  String get connectRemoveRemoteTitle => '移除远程';

  @override
  String get connectResumingLastConnection => '正在恢复上次连接…';

  @override
  String get connectSavedPasswordUnavailable => '无法使用已保存的密码，请重新输入并点击连接。';

  @override
  String get connectSettingUp => '正在设置…';

  @override
  String get connectShowPassword => '显示密码';

  @override
  String get connectStartLocalMode => '启动本地模式';

  @override
  String get dashActionSwitch => '切换';

  @override
  String get dashConnectionLost => '连接已断开，点击重连。';

  @override
  String get dashLocalModeTooltip => '本地模式';

  @override
  String get dashModeLabel => '模式';

  @override
  String get dashModeLocal => '本地';

  @override
  String get dashModeRemote => '远程';

  @override
  String get dashReconnect => '重新连接';

  @override
  String get dashReconnecting => '重连中…';

  @override
  String get dashRemoteModeTooltip => '远程模式';

  @override
  String get dashSwitchRemoteConnectionMessage => '这将断开当前远程连接，确定吗？';

  @override
  String get dashSwitchRemoteConnectionTitle => '切换远程连接';

  @override
  String get dashSwitchToLocalModeMessage => '这将断开当前远程连接并启动本地 Tresor 守护进程，确定吗？';

  @override
  String get dashSwitchToLocalModeTitle => '切换到本地模式';

  @override
  String get dashSwitchToRemoteModeMessage => '这将停止本地 Tresor 守护进程，确定吗？';

  @override
  String get dashSwitchToRemoteModeTitle => '切换到远程模式';

  @override
  String get downstreamAddCustomHeaders => '添加自定义请求头';

  @override
  String downstreamAddFailed(String error) {
    return '添加失败：$error';
  }

  @override
  String get downstreamAddModel => '添加模型';

  @override
  String get downstreamAddModelHint => '添加模型 ID（例如 gpt-4、claude-3-opus）';

  @override
  String get downstreamAddProvider => '添加供应商';

  @override
  String get downstreamApiFormatsTooltip =>
      '该供应商接受的协议（Claude 模型使用“Anthropic”，OpenAI 使用“OpenAI Responses”，llama.cpp 同时接受“OpenAI”和“Anthropic”）。';

  @override
  String get downstreamApiHostTooltip =>
      '供应商 API 的端点。末尾无需包含 “/v1” 或 “/v1beta”。';

  @override
  String get downstreamApiKeyCleared => 'API 密钥已清除';

  @override
  String get downstreamApiKeyMissingHint => '尚未设置 API 密钥 — 输入一个以添加';

  @override
  String get downstreamApiKeySaved => 'API 密钥已保存';

  @override
  String get downstreamApiKeySavedHint =>
      '••••••••••••••••••••••••  （已保存 — 输入以替换）';

  @override
  String get downstreamApiKeyTooltip => '该供应商的认证凭据。点击眼睛图标可显示已保存的值；输入新值可替换它。';

  @override
  String get downstreamAuthModeApiKey => 'API 密钥';

  @override
  String get downstreamAuthModeOauth => 'OAuth';

  @override
  String downstreamAuthNotSaved(String error) {
    return '认证未保存：$error';
  }

  @override
  String get downstreamAuthenticationTooltip =>
      '该供应商是使用 API 密钥还是 OAuth 认证。例如 Deepseek 使用 API 密钥，而 ChatGPT 订阅使用 OAuth。';

  @override
  String get downstreamBaseUrlEmpty => '基础 URL 不能为空';

  @override
  String get downstreamBaseUrlUpdated => '基础 URL 已更新';

  @override
  String get downstreamChipOff => '关';

  @override
  String get downstreamChipOn => '开';

  @override
  String get downstreamClearCancelled => '连接或供应商已变更；已取消清除。';

  @override
  String downstreamClearFailed(String error) {
    return '清除失败：$error';
  }

  @override
  String get downstreamClearKeyConfirm => '清除密钥';

  @override
  String downstreamClearKeyMessage(String name) {
    return '移除 $name 的凭据？在保存替代凭据前，需要该密钥的请求都会失败。';
  }

  @override
  String get downstreamClearKeyTitle => '清除已保存的 API 密钥？';

  @override
  String get downstreamClearSavedKey => '清除已保存的密钥';

  @override
  String get downstreamConnectToEditKey => '连接后才能编辑此密钥。';

  @override
  String get downstreamConnectionChangedReopen => '供应商或连接已变更；请重新打开认证设置。';

  @override
  String downstreamCopied(String value) {
    return '已复制“$value”';
  }

  @override
  String downstreamCopyFailed(String error) {
    return '复制失败：$error';
  }

  @override
  String get downstreamCopyRequestPath => '复制请求路径';

  @override
  String get downstreamCopyUrl => '复制 URL';

  @override
  String get downstreamCustomHeadersTooltip =>
      '发送到该供应商的每个请求都会附带的额外 HTTP 请求头。值可以是固定文本、从 OAuth 令牌复制的声明，或基于本机平台的模板。';

  @override
  String get downstreamCustomHeadersTooltipShort =>
      '发送到该供应商的每个请求都会附带的额外 HTTP 请求头。';

  @override
  String downstreamDeleteFailed(String error) {
    return '删除失败：$error';
  }

  @override
  String downstreamDeleteMessage(String name) {
    return '确定要删除“$name”吗？此操作无法撤销。';
  }

  @override
  String get downstreamDeleteTitle => '删除供应商';

  @override
  String downstreamDeleted(String name) {
    return '已删除“$name”';
  }

  @override
  String get downstreamDetailTitle => '供应商';

  @override
  String get downstreamDisableProvider => '禁用供应商';

  @override
  String get downstreamDisabledBanner => '该供应商已禁用，不参与网关路由。';

  @override
  String downstreamDisabledName(String name) {
    return '$name（已停用）';
  }

  @override
  String downstreamEditCustomHeaders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '编辑 $count 个自定义请求头',
    );
    return '$_temp0';
  }

  @override
  String get downstreamEditorClosed => '认证编辑器已关闭。';

  @override
  String downstreamEmptyNoMatch(String query) {
    return '没有匹配“$query”的供应商。';
  }

  @override
  String get downstreamEmptyNone => '还没有供应商。点击下方的“获取供应商”。';

  @override
  String get downstreamEnableProvider => '启用供应商';

  @override
  String get downstreamErrorLoading => '加载供应商出错';

  @override
  String downstreamFetchFailed(String error) {
    return '获取失败：$error';
  }

  @override
  String get downstreamFetchModels => '获取模型';

  @override
  String get downstreamFetchProviders => '获取供应商';

  @override
  String get downstreamFetching => '获取中…';

  @override
  String downstreamFormatChangeFailed(String error) {
    return '格式变更失败：$error';
  }

  @override
  String downstreamHeadersNotSaved(String error) {
    return '请求头未保存：$error';
  }

  @override
  String get downstreamHideKey => '隐藏密钥';

  @override
  String get downstreamHostHint => 'https://api.example.com';

  @override
  String get downstreamInvalidUrl => '必须是有效的 URL（包含 http:// 或 https://）';

  @override
  String get downstreamListHelp =>
      '在此管理 LLM 供应商和你的 API 密钥（例如 OpenAI、Claude、Deepseek）。';

  @override
  String downstreamLoadFailed(String error) {
    return '加载供应商失败：$error';
  }

  @override
  String downstreamModelAdded(String id) {
    return '已添加 $id';
  }

  @override
  String downstreamModelRemoved(String modelId) {
    return '已移除 $modelId';
  }

  @override
  String downstreamModelsCount(int count) {
    return '模型（$count）';
  }

  @override
  String get downstreamModelsHelp =>
      '客户端应用可通过该供应商访问的模型 ID。点击“添加模型”或“获取模型”，或点击标签上的 × 将其移除。';

  @override
  String get downstreamNameHint => '供应商名称';

  @override
  String get downstreamNewApiKeyLabel => '新的 API 密钥';

  @override
  String get downstreamNewProviderName => '新供应商';

  @override
  String get downstreamNoKeyYet => '尚未设置 API 密钥 — 输入一个以添加';

  @override
  String get downstreamNoModelsConfigured => '尚未配置模型。点击“添加模型”或“获取模型”。';

  @override
  String get downstreamNotFound => '未找到供应商';

  @override
  String get downstreamOverrideCleared => '覆盖已清除';

  @override
  String get downstreamOverrideSaved => '覆盖已保存';

  @override
  String downstreamPathSaveFailed(String error) {
    return '路径保存失败：$error';
  }

  @override
  String get downstreamPerFormatPathsTooltip =>
      '按格式设置的 URL 和路径决定请求的目的地。留空则使用各 API 格式的默认路径。';

  @override
  String get downstreamPerFormatUrlsTooltip =>
      '为特定 API 格式覆盖基础 URL。有些供应商（例如 DeepSeek）在基础 URL 的子路径下提供 Anthropic 请求。留空则回退到上面的基础 URL。';

  @override
  String get downstreamPickFormatsFirst => '请先在上方选择 API 格式，再配置按格式的 URL。';

  @override
  String downstreamRemoveFailed(String error) {
    return '移除失败：$error';
  }

  @override
  String get downstreamRemoveModelConfirm => '移除';

  @override
  String downstreamRemoveModelMessage(String modelId) {
    return '在服务器上从该供应商移除“$modelId”？';
  }

  @override
  String get downstreamRemoveModelTitle => '移除模型';

  @override
  String downstreamRenameFailed(String error) {
    return '重命名失败：$error';
  }

  @override
  String downstreamRenamed(String name) {
    return '已重命名为“$name”';
  }

  @override
  String downstreamRevealFailed(String error) {
    return '显示失败：$error';
  }

  @override
  String get downstreamRevealKey => '显示已保存的密钥';

  @override
  String get downstreamRowDisabled => '供应商已禁用 — 选择以管理';

  @override
  String get downstreamRowEnabled => '供应商已启用';

  @override
  String get downstreamSaveApiKeyMode => '保存 API 密钥模式';

  @override
  String downstreamSaveFailed(String error) {
    return '保存失败：$error';
  }

  @override
  String get downstreamSaveHeaders => '保存请求头';

  @override
  String get downstreamSearchHint => '搜索供应商…';

  @override
  String get downstreamSectionAdvancedRequest => '高级请求';

  @override
  String get downstreamSectionApiFormats => 'API 格式';

  @override
  String get downstreamSectionApiHost => 'API 主机';

  @override
  String get downstreamSectionApiKey => 'API 密钥';

  @override
  String get downstreamSectionAuthentication => '认证';

  @override
  String get downstreamSectionCustomHeaders => '自定义请求头';

  @override
  String get downstreamSectionPerFormatPaths => '按格式的请求路径';

  @override
  String get downstreamSectionPerFormatUrls => '按格式的 URL';

  @override
  String get downstreamSelectToView => '选择一个供应商以查看详情';

  @override
  String get downstreamServerReturnedNoKey => '服务器未返回密钥';

  @override
  String get downstreamSwitchToApiKeyMessage =>
      '保存会替换 OAuth 配方。仅在公开供应商时留空密钥。此操作不会保留 OAuth 认证。';

  @override
  String get downstreamSwitchToApiKeyTitle => '切换到 API 密钥认证？';

  @override
  String downstreamToggleFailed(String error) {
    return '切换失败：$error';
  }

  @override
  String fetchAddFailedRetry(String error) {
    return '添加失败：$error\n点击 + 重试。';
  }

  @override
  String get fetchAddToProvider => '添加到该供应商';

  @override
  String fetchAddedBadge(int count) {
    return '新增 $count';
  }

  @override
  String get fetchAddedPill => '已添加';

  @override
  String get fetchConnectionChanged =>
      '连接已变更或不可用。请关闭此选择器并重新获取模型。已发出的添加请求可能仍在原守护进程上完成。';

  @override
  String get fetchEmptyState => '供应商没有返回任何模型。';

  @override
  String get fetchNoModelsToShow => '没有可显示的模型';

  @override
  String fetchSubtitleAdded(int total, int newlyAdded) {
    return '找到 $total 个 · 本次新增 $newlyAdded 个';
  }

  @override
  String fetchSubtitleAlready(int total, int alreadyPresent) {
    return '找到 $total 个 · $alreadyPresent 个已在该供应商上';
  }

  @override
  String fetchSubtitleFound(int total) {
    return '从上游找到 $total 个';
  }

  @override
  String get fetchTitle => '从供应商获取模型';

  @override
  String get getStartedTitle => '入门指南';

  @override
  String getStartedProgress(int done, int total) {
    return '已完成 $done / $total';
  }

  @override
  String get getStartedHide => '隐藏入门指南';

  @override
  String get getStartedDoneLabel => '已完成';

  @override
  String get getStartedStepSourceTitle => '添加模型来源';

  @override
  String get getStartedStepSourceBody => '供应商、已付费的订阅，或 API 密钥';

  @override
  String getStartedStepSourceDone(int n) {
    return '$n 个模型已就绪';
  }

  @override
  String get getStartedAddProvider => '添加供应商';

  @override
  String get getStartedStepAppsTitle => '配置 LLM 应用';

  @override
  String get getStartedStepAppsBody => '把本机已安装的 LLM 应用指向当前网关';

  @override
  String get getStartedStepAppsAction => '打开 LLM 应用';

  @override
  String get getStartedStepAliasTitle => '设置别名（可选）';

  @override
  String get getStartedStepAliasBody => '在多个供应商之间路由请求，或在模型失败时自动切换';

  @override
  String get getStartedStepAliasAction => '打开别名';

  @override
  String headerAvailableVars(String vars) {
    return '可用变量：$vars';
  }

  @override
  String get headerClaimPathHelp => '从访问令牌中读取：可以是点分路径，也可以是任意深度上的单个名称。';

  @override
  String headerDuplicate(String name) {
    return '重复的请求头：$name';
  }

  @override
  String get headerEnterNameOrRemove => '请输入请求头名称或删除该行。';

  @override
  String get headerFormFromClaim => '令牌声明';

  @override
  String get headerFormInvalid => '无效 — 请编辑或删除';

  @override
  String get headerFormLiteral => '固定值';

  @override
  String get headerFormTemplate => '模板';

  @override
  String get headerHintClaimPath => '声明路径，例如 auth.tenant_id';

  @override
  String headerHintTemplate(String os, String os_release, String arch) {
    return '例如 pi（$os $os_release; $arch）';
  }

  @override
  String get headerHintUnsupported => '不支持的值';

  @override
  String get headerInvalidHelp => '该值与任何受支持的形式都不匹配。请替换它或删除该请求头后再保存。';

  @override
  String get headerName => '名称';

  @override
  String get headerRemoveTooltip => '删除请求头';

  @override
  String get headerValue => '值';

  @override
  String get inspectImageDecodeError => '无法解码图片数据';

  @override
  String inspectImageDecodeFailed(String reason) {
    return '（图片 — $reason）';
  }

  @override
  String inspectImageKilobytes(int size) {
    return '$size KB';
  }

  @override
  String get inspectImageNoData => '（图片 — 该部分不含图片数据）';

  @override
  String get inspectImageNoDataShort => '无数据';

  @override
  String inspectImagePixelSize(int width, int height, String size) {
    return '$width × $height px · $size';
  }

  @override
  String get inspectImageSemanticLabel => '来自捕获负载的内嵌图片';

  @override
  String get inspectImageUndecodable => '无法解码';

  @override
  String get inspectImageViewFullSize => '查看原图';

  @override
  String get inspectMarkdownCopyAll => '复制完整源码';

  @override
  String get inspectMarkdownNextPage => '下一页';

  @override
  String get inspectMarkdownPreviousPage => '上一页';

  @override
  String get languageChinese => '简体中文';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageSystem => '跟随系统';

  @override
  String get languageTitle => '语言';

  @override
  String get localModeContinue => '继续';

  @override
  String get localModeDownloading => '正在下载 Tresor 二进制…';

  @override
  String get localModeErrorBinaryNotFound => '未找到二进制文件';

  @override
  String get localModeErrorDaemonFailedToStart => '守护进程启动失败';

  @override
  String get localModeErrorDownloadFailed => '下载失败';

  @override
  String get localModeErrorFailedToStart => '本地模式启动失败';

  @override
  String get localModeErrorNoAvailablePort => '未找到可用端口';

  @override
  String localModeProcessOutput(String output) {
    return '进程输出：\n$output';
  }

  @override
  String get localModeStartedSuccessfully => 'Tresor 守护进程启动成功';

  @override
  String get localModeStarting => '正在启动 Tresor…';

  @override
  String get localModeWaitingForDaemon => '等待守护进程就绪';

  @override
  String get logClear => '清除';

  @override
  String get logClearTooltip => '清空日志缓冲区';

  @override
  String logEntryCacheHit(int percent) {
    return '缓存 $percent%';
  }

  @override
  String get logEntryCacheTooltip =>
      '来自供应商 usage 字段的缓存命中率。Anthropic 使用 cache_read_input_tokens 占完整提示的比例；OpenAI/Gemini 使用 cached_tokens 占 input_tokens 的比例。';

  @override
  String get logEntryCacheUnavailable => '缓存 N/A';

  @override
  String logEntryErrorChip(String reason) {
    return '错误：$reason';
  }

  @override
  String get logFilterHint => '筛选日志（模型、路径、供应商、状态、错误）...';

  @override
  String logInspectAvailableTools(int count) {
    return '可用工具（$count）';
  }

  @override
  String get logInspectBackToLogs => '返回日志';

  @override
  String get logInspectCopied => '已复制';

  @override
  String get logInspectCopy => '复制';

  @override
  String get logInspectCopyFullText => '复制全部文本';

  @override
  String get logInspectDecodeSuffix => ' token/s 解码';

  @override
  String get logInspectEmptyBlock => '（空）';

  @override
  String get logInspectEmptyResult => '（空结果）';

  @override
  String logInspectEventCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个事件',
    );
    return '$_temp0';
  }

  @override
  String get logInspectFlowTruncated => '已达到流程捕获上限，部分负载或后续事件被省略；执行未被中断。';

  @override
  String get logInspectHint => '点击查看原始请求和响应';

  @override
  String get logInspectIncompleteNotice => 'SSE 流在完成前结束，重建的输出并不完整。';

  @override
  String get logInspectInputSchema => '输入 schema';

  @override
  String get logInspectIntegrationDetails => '集成详情';

  @override
  String get logInspectLabelRequest => '请求';

  @override
  String get logInspectLabelResponse => '响应';

  @override
  String logInspectLoadFailed(String message) {
    return '加载失败：$message';
  }

  @override
  String get logInspectMetaCapturedAt => '捕获时间';

  @override
  String get logInspectMetaClientIp => '客户端 IP';

  @override
  String get logInspectMetaMethod => '方法';

  @override
  String get logInspectMetaModel => '模型';

  @override
  String get logInspectMetaPath => '路径';

  @override
  String get logInspectMetaProvider => '供应商';

  @override
  String get logInspectMetaResolved => '解析后模型';

  @override
  String get logInspectMetaStatus => '状态码';

  @override
  String get logInspectMetaTask => '任务';

  @override
  String get logInspectNextPage => '下一页文本';

  @override
  String get logInspectNoBody => '（未捕获请求体）';

  @override
  String get logInspectNoErrorDetail => '（未捕获错误详情）';

  @override
  String get logInspectNoEvents => '本次执行未捕获到任何生成事件。';

  @override
  String get logInspectNoParsedContent => '未能重建解析内容，显示原始内容。';

  @override
  String get logInspectNoPayload => '该日志没有已捕获的请求负载。';

  @override
  String get logInspectNoPayloadHint => '可能是负载捕获已关闭（设置 → 负载捕获），或该记录已从内存缓存中过期。';

  @override
  String get logInspectNotAvailable => 'N/A';

  @override
  String logInspectPageOf(int page, int total) {
    return '第 $page 页，共 $total 页';
  }

  @override
  String get logInspectParserUnavailable => '无法解析该请求体，显示原始内容。';

  @override
  String get logInspectPreviousPage => '上一页文本';

  @override
  String get logInspectRawClientRequest => '原始客户端请求（插件处理前）';

  @override
  String get logInspectRawClientResponse => '原始客户端响应';

  @override
  String get logInspectRawProviderResponse => '原始供应商响应（插件处理前）';

  @override
  String get logInspectReload => '重新加载';

  @override
  String get logInspectRenderMarkdown => '以 Markdown 渲染文本块';

  @override
  String get logInspectRequestFailed => '请求失败';

  @override
  String get logInspectRequestMetadata => '请求元数据';

  @override
  String get logInspectRequestParsed => '请求（解析）';

  @override
  String get logInspectResponseParsed => '响应（解析）';

  @override
  String logInspectRound(int number) {
    return '第 $number 轮';
  }

  @override
  String get logInspectTabParsed => '解析';

  @override
  String get logInspectTabRaw => '原始';

  @override
  String get logInspectThinking => '思考过程';

  @override
  String logInspectTitle(int id) {
    return '查看日志 #$id';
  }

  @override
  String logInspectToolCall(String name) {
    return '工具调用：$name';
  }

  @override
  String get logInspectToolResult => '工具结果';

  @override
  String get logInspectToolResultError => '工具结果（错误）';

  @override
  String logInspectToolResults(int count) {
    return '工具结果（$count）';
  }

  @override
  String get logInspectTruncated => '已截断';

  @override
  String get logInspectTruncatedNotice => '捕获的请求体已被守护进程截断。原始数据在缓冲区上限内是完整的。';

  @override
  String get logInspectUnnamedTool => '（未命名）';

  @override
  String get logInspectUsageCached => '缓存';

  @override
  String get logInspectUsageIn => '输入';

  @override
  String get logInspectUsageOut => '输出';

  @override
  String get logInspectUsageTaskTotal => '用量为任务总计';

  @override
  String get logLive => '实时';

  @override
  String get logNoEntries => '暂无日志条目';

  @override
  String get logNoEntriesFiltered => '没有条目匹配当前筛选条件';

  @override
  String get logNoEntriesMessage => '处理请求时，日志将显示在此处';

  @override
  String get logNotConnected => '未连接';

  @override
  String get logNotConnectedMessage => '连接到 Tresor 守护进程以查看日志';

  @override
  String get logOffline => '离线';

  @override
  String get logPause => '暂停';

  @override
  String get logPaused => '已暂停';

  @override
  String get logResume => '继续';

  @override
  String get navAbout => '关于';

  @override
  String get navAliases => '别名';

  @override
  String get navDashboard => '仪表盘';

  @override
  String get navLogs => '日志';

  @override
  String get navProviders => '供应商';

  @override
  String get navRules => '规则';

  @override
  String get navSettings => '设置';

  @override
  String nudgeAdded(String modelId) {
    return '已添加到别名分组 $modelId';
  }

  @override
  String nudgeCreateMessage(String labels, String modelId) {
    return '检测到重复的模型名称：“$modelId”同时也由 $labels 提供。\n\n要在“别名”中为“$modelId”创建别名分组吗？';
  }

  @override
  String get nudgeCreateTitle => '创建别名分组？';

  @override
  String nudgeCreated(String modelId) {
    return '已创建别名分组 $modelId';
  }

  @override
  String nudgeExtendMessage(String labels, String modelId) {
    return '检测到重复的模型名称：$labels 也提供“$modelId”，但别名分组“$modelId”尚未包含它。\n\n要将其作为新选项加入该别名分组吗？';
  }

  @override
  String get nudgeExtendTitle => '添加到别名分组？';

  @override
  String nudgeUpdateFailed(String error) {
    return '别名分组未更新：$error';
  }

  @override
  String get oauthAllowedHostsHelp => '留空则允许任何主机。若 OAuth 端点不在该列表中，保存配方时会被拒绝。';

  @override
  String get oauthAllowedHostsHint => '每行一个主机，允许 *.example.com';

  @override
  String get oauthAllowedHostsLabel => '允许的端点主机';

  @override
  String get oauthAuthCodeRequires =>
      '授权码流程需要 authorization_url 和 token_url，或 discovery_url。';

  @override
  String get oauthBrowserNotOpened => '无法打开系统浏览器。请使用显示的登录 URL。';

  @override
  String get oauthChooseFlow => '请选择 auth_code 或 device 流程。';

  @override
  String get oauthClientSecretLabel => '客户端密钥';

  @override
  String get oauthConnect => '连接';

  @override
  String get oauthConnectToManage => '连接到守护进程以管理供应商 OAuth。';

  @override
  String get oauthConnected => '已连接';

  @override
  String get oauthConnectedDevice => '已通过设备码连接';

  @override
  String get oauthCopyDeviceCode => '复制设备码';

  @override
  String oauthDeviceCode(String code) {
    return '设备码：$code';
  }

  @override
  String get oauthDeviceRequires =>
      '设备流程需要 device_auth_url 和 device_token_url。若供应商需要换取代码，还需提供 token_url。';

  @override
  String get oauthDialogIntro =>
      '仅草稿。登录前请先保存完整配方。scopes 使用 JSON 数组；extra_authorize_params 使用由字符串组成的 JSON 对象。自定义请求头的值可以是纯字符串，也可以是 from_claim / template / literal 之一的对象形式。未知的配方字段会被保留。';

  @override
  String get oauthDialogTitle => '编辑 OAuth 配方';

  @override
  String get oauthDisconnectConfirm => '断开连接';

  @override
  String oauthDisconnectFailed(String error) {
    return '无法断开供应商 OAuth：$error';
  }

  @override
  String get oauthDisconnectMessage => '这会移除守护进程中的供应商令牌，并把该供应商恢复为 API 密钥认证。';

  @override
  String get oauthDisconnectTitle => '断开供应商 OAuth？';

  @override
  String oauthDuplicateName(String key) {
    return '重复的名称：$key';
  }

  @override
  String get oauthEnterNameOrRemove => '请输入名称或删除空行。';

  @override
  String get oauthEnterNewSecret => '请输入新的客户端密钥。';

  @override
  String get oauthExtraAuthorizeParams => '额外授权参数';

  @override
  String get oauthExtraParamsInvalid => 'extra_authorize_params 必须包含非空键和字符串值。';

  @override
  String oauthFieldAbsoluteUrl(String field) {
    return '$field 必须是无凭据、无片段的绝对 HTTP(S) URL。';
  }

  @override
  String get oauthFieldAuthorizationUrl => '授权 URL';

  @override
  String get oauthFieldClientId => '客户端 ID';

  @override
  String get oauthFieldDefaultLifetime => '默认令牌有效期（秒）';

  @override
  String get oauthFieldDeviceAuthUrl => '设备授权 URL';

  @override
  String get oauthFieldDeviceRedirectUri => '设备重定向 URI';

  @override
  String get oauthFieldDeviceTokenUrl => '设备令牌 URL';

  @override
  String get oauthFieldDiscoveryUrl => '发现 URL';

  @override
  String oauthFieldJsonObject(String field) {
    return '$field 必须是 JSON 对象。';
  }

  @override
  String oauthFieldJsonStringObject(String field) {
    return '$field 必须是字符串值的 JSON 对象';
  }

  @override
  String oauthFieldNonnegativeInteger(String field) {
    return '$field 必须是非负整数';
  }

  @override
  String get oauthFieldRedirectPath => '重定向路径';

  @override
  String get oauthFieldRedirectPort => '重定向端口';

  @override
  String get oauthFieldRefreshSkew => '刷新偏差（秒）';

  @override
  String get oauthFieldScopes => '作用域';

  @override
  String get oauthFieldTokenUrl => '令牌 URL';

  @override
  String get oauthFieldVerifyUrl => '验证 URL';

  @override
  String get oauthFlowAuthCode => '授权码 + PKCE';

  @override
  String get oauthFlowDevice => '设备码（RFC 8628）';

  @override
  String get oauthFlowLabel => '流程';

  @override
  String get oauthHostEmpty => '主机为空。';

  @override
  String oauthHostInvalid(String raw, String problem) {
    return '允许的端点主机“$raw”无效：$problem';
  }

  @override
  String get oauthHostLabelChars => '标签只能包含 a-z、0-9 和连字符。';

  @override
  String get oauthHostLabelEmpty => '标签不能为空。';

  @override
  String get oauthHostLabelHyphen => '标签不能以连字符开头或结尾。';

  @override
  String get oauthHostLabelTooLong => '标签不能超过 63 个字符。';

  @override
  String get oauthHostNoPortsPaths => '主机不能包含端口、路径、反斜杠、下划线或空格。';

  @override
  String get oauthHostWildcardOnce => '通配符只能出现一次，且必须位于开头（*.）。';

  @override
  String get oauthHostsMustBeList => '允许的端点主机必须是主机列表。';

  @override
  String get oauthHostsNonemptyStrings => '端点主机条目必须是非空字符串。';

  @override
  String get oauthLastStateNote => '显示最后确认的供应商状态。状态检查失败不会移除守护进程中的凭据。';

  @override
  String oauthLoginError(String error) {
    return '供应商登录：$error';
  }

  @override
  String get oauthLoginRequired => '需要供应商登录';

  @override
  String get oauthNewSecret => '新密钥';

  @override
  String get oauthNoBrowserUrl => '守护进程未返回有效的浏览器登录 URL。';

  @override
  String get oauthPolicyNonce => '请求 nonce';

  @override
  String get oauthPolicyPersistEndpoints => '持久化已发现的端点';

  @override
  String get oauthPolicyRefreshUnknown => '有效期未知时刷新';

  @override
  String get oauthPolicyRequireRefresh => '要求刷新令牌';

  @override
  String get oauthPresetHintCodex =>
      '仅认证草稿。还需在供应商编辑器中配置基础 URL https://chatgpt.com/backend-api/codex、格式 openai_responses 和请求路径 /responses。';

  @override
  String get oauthPresetHintGrok =>
      '仅认证草稿。供应商基础 URL：https://api.x.ai/v1；格式：openai。';

  @override
  String get oauthPresetLabel => '套用可编辑的配方预设';

  @override
  String get oauthProviderDialect => '供应商方言';

  @override
  String oauthProviderDialectHelp(String name) {
    return '该供应商由其插件包中的“$name”方言提供服务。它由供应商档案设置，无法在此编辑。';
  }

  @override
  String oauthRecipeNotSaved(String error) {
    return '配方未保存：$error';
  }

  @override
  String get oauthRedirectPathInvalid => 'redirect_path 必须是以 / 开头、不是 // 的相对路径。';

  @override
  String get oauthRedirectPortInvalid =>
      'redirect_port 必须为 0（默认）或 1 到 65535 之间的端口。';

  @override
  String get oauthRefreshTooltip => '刷新 OAuth 状态';

  @override
  String oauthRemoveEntry(String label) {
    return '删除 $label 条目';
  }

  @override
  String get oauthSaveRecipe => '保存配方';

  @override
  String get oauthScopesHint => '空格分隔，可选';

  @override
  String get oauthScopesJsonArray => 'scopes 必须是字符串组成的 JSON 数组';

  @override
  String get oauthScopesLabel => '作用域';

  @override
  String get oauthSecretChange => '更改密钥';

  @override
  String get oauthSecretClear => '公开客户端 / 清除';

  @override
  String get oauthSecretIntentLabel => 'client_secret 意图';

  @override
  String get oauthSecretPreserve => '保留已存储的密钥';

  @override
  String get oauthSecretPublicClear => '清除 / 公开客户端';

  @override
  String get oauthSectionAdvanced => '高级 OAuth';

  @override
  String oauthStatusLine(String status) {
    return '供应商 OAuth 状态：$status';
  }

  @override
  String oauthStatusLoadFailed(String error) {
    return '无法加载供应商 OAuth 状态：$error';
  }

  @override
  String get oauthTokenUrlCodeExchange => '令牌 URL（代码交换）';

  @override
  String get oauthWaitingLogin => '正在等待你完成登录…';

  @override
  String get pluginBundleHint =>
      '选择由 tresor plugin pack 生成的 JSON 包。最大 8 MiB；不是 ZIP 或服务器目录。';

  @override
  String get pluginBundleUrlLabel => 'HTTPS 插件包地址';

  @override
  String get pluginCachedUnusable => '不可用：该缓存版本无法执行。';

  @override
  String get pluginChooseFile => '选择文件';

  @override
  String get pluginColumnDescription => '描述';

  @override
  String get pluginColumnEnabled => '启用';

  @override
  String get pluginColumnPlugin => '插件';

  @override
  String pluginDeleteConfirmTitle(String package) {
    return '删除 $package？';
  }

  @override
  String pluginDeleteTooltip(String package) {
    return '删除 $package';
  }

  @override
  String get pluginDisable => '停用';

  @override
  String get pluginDisableConfirmMessage =>
      '规则引用不会被删除。使用该插件的管道在后续请求中可能失败。正在处理中的请求仍使用其固定的插件包快照。';

  @override
  String pluginDisableConfirmTitle(String package) {
    return '停用 $package？';
  }

  @override
  String get pluginDiscoverAdd => '添加';

  @override
  String get pluginDiscoverAdded => '已安装';

  @override
  String get pluginDiscoverAdding => '添加中…';

  @override
  String get pluginDiscoverBadResponse =>
      'Tresor-plugins 返回了 TresorOne 无法读取的内容。';

  @override
  String pluginDiscoverEmpty(String query) {
    return '没有与“$query”匹配的官方插件。';
  }

  @override
  String get pluginDiscoverHint => '搜索官方插件——流式、思考、脱敏…';

  @override
  String pluginDiscoverInstalled(String id, String version) {
    return '$id $version 已安装并启用。';
  }

  @override
  String get pluginDiscoverOffline => '无法连接 Tresor-plugins 仓库。';

  @override
  String get pluginDiscoverOfficialTooltip => '官方——由 Tresor-plugins 仓库发布';

  @override
  String pluginDiscoverOpen(String id) {
    return '在 GitHub 上打开 $id';
  }

  @override
  String get pluginDiscoverPrompt => '当前显示官方插件，输入即可筛选。';

  @override
  String get pluginDiscoverRetry => '重试';

  @override
  String get pluginDiscoverTitle => '发现插件';

  @override
  String get pluginDiscoverTooltip =>
      'Tresor-plugins 仓库发布的官方插件。添加后会安装其固定版本的发布包并启用。';

  @override
  String pluginDiscoverVersion(String version) {
    return 'v$version';
  }

  @override
  String pluginEnableSemantics(String package) {
    return '启用 $package';
  }

  @override
  String get pluginFromFile => '从文件';

  @override
  String get pluginFromUrl => '从 URL';

  @override
  String get pluginInstall => '安装插件';

  @override
  String get pluginInstallAndEnable => '安装并启用';

  @override
  String get pluginInstallConfirmMessage =>
      '请仅安装来自可信来源的代码。安装后会立即启用该版本，包括重新安装相同的已停用版本；同一 ID 的其他版本会被停用。仅凭摘要无法证明发布者可信。';

  @override
  String get pluginInstallConfirmTitle => '安装可信插件？';

  @override
  String get pluginInstallFailed => '无法读取或安装该插件包。请检查输入并刷新插件包状态后重试。';

  @override
  String get pluginInstallSectionTitle => '安装插件';

  @override
  String get pluginInstallWarning => '请仅从可信来源安装。';

  @override
  String pluginManagedSectionTitle(int count) {
    return 'Tresor 管理的插件（$count）';
  }

  @override
  String get pluginManagedSectionWarning => '危险区域：由供应商安装并启用的插件。';

  @override
  String get pluginManagedSwitchTooltip => '由安装它的供应商启用。移除该供应商即可移除该插件。';

  @override
  String get pluginManagedTooltip => '由供应商安装。移除该供应商会同时移除该插件。';

  @override
  String pluginManagedVia(String owners) {
    return '来自 $owners';
  }

  @override
  String get pluginNoDescription => '无描述';

  @override
  String get pluginNoneInstalled => '未安装插件';

  @override
  String get pluginOnlyManagedInstalled => '没有用户安装的插件。供应商管理的插件列在下方。';

  @override
  String get pluginRetryLoading => '重新加载插件';

  @override
  String get pluginSectionTitle => '插件';

  @override
  String get quotaBalanceEndpoint => '余额端点';

  @override
  String get quotaClearFailed => '无法清除端点。请检查连接。';

  @override
  String get quotaConsoleLink => '控制台';

  @override
  String get quotaEndpointHelp => '用于报告该供应商剩余余额的 URL，例如 /user/balance。';

  @override
  String get quotaNoBalanceEndpoint => '该端点未找到余额。';

  @override
  String get quotaNoBalanceThere => '那里没有找到余额。请检查端点，或留空。';

  @override
  String get quotaSaveChoiceFailed => '无法保存选择。请检查连接。';

  @override
  String get quotaSectionAccount => '账户';

  @override
  String get quotaSectionAllowance => '额度';

  @override
  String get quotaWhichIsBalance => '其中哪一个是余额？';

  @override
  String get ruleAdd => '添加规则';

  @override
  String get ruleAddStep => '添加步骤';

  @override
  String get ruleAllProviders => '全部供应商';

  @override
  String get ruleAllProvidersShort => '全部';

  @override
  String get ruleBasicConfiguration => '基本配置';

  @override
  String get ruleColumnActions => '操作';

  @override
  String get ruleColumnEnabled => '启用';

  @override
  String get ruleColumnModel => '模型';

  @override
  String get ruleColumnName => '名称';

  @override
  String get ruleColumnPath => '路径';

  @override
  String get ruleColumnProviders => '供应商';

  @override
  String get ruleConfiguration => '配置';

  @override
  String get ruleConfigurationHelp =>
      '这些值由守护进程按照插件声明的 schema 校验。敏感值以明文形式保存在守护进程的数据库和配置文件中。';

  @override
  String ruleCreated(String name) {
    return '已创建 $name';
  }

  @override
  String ruleDeleteFailed(String error) {
    return '删除失败：$error';
  }

  @override
  String ruleDeleteMessage(String name) {
    return '确定要删除“$name”吗？此操作无法撤销。';
  }

  @override
  String get ruleDeleteTitle => '删除规则';

  @override
  String ruleDeleted(String name) {
    return '已删除“$name”';
  }

  @override
  String get ruleEditTitle => '编辑规则';

  @override
  String get ruleFormErrorLoading => '加载数据失败';

  @override
  String get ruleInternalConverter => '内置转换器：格式转换是自动完成的。移除此步骤即可修改管道。';

  @override
  String get ruleInvalidPipelineNotice =>
      '无法读取已存储的管道。仅修改元数据会保留原样；若要修改它需要确认后替换。';

  @override
  String get ruleLegacyStepsNotice => '下方已排除旧版转换器步骤。保存时会移除它们；其他步骤保持原有顺序。';

  @override
  String get ruleListEmptyMessage => '用于定义流量转换管道的高级功能，适合进阶用户。';

  @override
  String get ruleListEmptyTitle => '暂无规则';

  @override
  String get ruleListError => '加载规则失败';

  @override
  String get ruleListHelp => '可选的处理管道，仅对匹配的请求执行（例如打破重复、修正请求体）。API 格式转换是自动完成的。';

  @override
  String get ruleMatchInputFormat => '匹配输入格式';

  @override
  String get ruleMatchInputFormatTooltip => '仅当客户端请求使用该格式时生效。留空表示匹配任意格式。';

  @override
  String get ruleMatchProviderFormat => '匹配供应商格式';

  @override
  String get ruleMatchProviderFormatTooltip => '仅当目标供应商使用该格式时生效。留空表示匹配任意格式。';

  @override
  String get ruleMatchProviders => '匹配供应商';

  @override
  String get ruleMatchProvidersTooltip => '将规则限定在特定供应商上。留空表示匹配任意供应商。';

  @override
  String get ruleNameHint => '我的路由规则';

  @override
  String get ruleNameLabel => '名称';

  @override
  String get ruleNameRequired => '名称不能为空';

  @override
  String get ruleNameTooShort => '名称至少需要 2 个字符';

  @override
  String get ruleNewTitle => '新建规则';

  @override
  String get ruleNoKnownModels => '暂无已知模型。';

  @override
  String get ruleNoOptionsAvailable => '暂无可用选项';

  @override
  String get ruleNoPipelineSteps => '尚未配置管道步骤';

  @override
  String get ruleNoSelectablePlugins => '暂无可选插件。空管道同样有效。';

  @override
  String get rulePatternModelsTitle => '匹配模型';

  @override
  String get rulePatternModelsTooltip => '将规则限定在特定模型上。留空表示匹配任意模型。';

  @override
  String get rulePatternPathHelp =>
      '需要匹配的 URL 路径（例如 /v1/chat/completions）。使用 * 匹配全部路径。';

  @override
  String get rulePatternPathHelper => '使用 * 作为通配符（例如 /chat/*）';

  @override
  String get rulePatternPathLabel => '匹配路径';

  @override
  String get rulePatternPathRequired => '匹配路径不能为空';

  @override
  String get rulePipelineConfiguration => '管道配置';

  @override
  String get rulePipelineConfigurationTooltip =>
      '按顺序执行、用于转换请求/响应的插件列表。顺序会影响结果。';

  @override
  String get ruleRemoveStep => '移除步骤';

  @override
  String get ruleReplacePipelineAction => '替换管道';

  @override
  String get ruleReplacePipelineMessage =>
      '无法读取已存储的管道。保存将用此处显示的步骤替换它。取消则保留原有管道。';

  @override
  String get ruleReplacePipelineTitle => '替换无法读取的管道？';

  @override
  String ruleSaveFailed(String error) {
    return '保存失败：$error';
  }

  @override
  String get ruleSelectAvailablePlugin => '请为每个新增或变更的步骤选择一个可用插件，或在保存前将其移除。';

  @override
  String get ruleSelectPlugin => '选择插件';

  @override
  String ruleStepLabel(int number) {
    return '步骤 $number';
  }

  @override
  String ruleStepManagedOption(String plugin) {
    return '$plugin（由供应商管理）';
  }

  @override
  String get ruleStepPackageDisabled =>
      '已安装的插件包处于停用状态。请移除或替换此步骤；仅修改元数据会保留其 ID。';

  @override
  String get ruleStepPackageIncompatible => '已启用的插件包不兼容或无法执行。';

  @override
  String ruleStepPackageUnusable(String reason) {
    return '$reason 请移除或替换此步骤；仅修改元数据会保留其 ID。';
  }

  @override
  String get ruleStepPluginUnavailable =>
      '插件不可用：可能已停用、被删除或不兼容。请移除或替换此步骤；仅修改元数据会保留其 ID。';

  @override
  String ruleStepProvidedBy(String owners) {
    return '由 $owners 提供。该包由此供应商配置管理，不属于规则。请移除或替换此步骤。';
  }

  @override
  String ruleStepUnavailableOption(String plugin) {
    return '$plugin（不可用）';
  }

  @override
  String get ruleUnavailableDownstream => '供应商不可用';

  @override
  String ruleUpdated(String name) {
    return '已更新 $name';
  }

  @override
  String get settingsAccentBlue => '蓝色';

  @override
  String get settingsAccentGreen => '绿色';

  @override
  String get settingsAddApiKey => '添加 API 密钥';

  @override
  String get settingsAdminPasswordTitle => '管理员密码';

  @override
  String get settingsApiKeyHint => 'API 密钥';

  @override
  String get settingsApiKeysTitle => 'API 密钥';

  @override
  String get settingsApplicationSubtitle => '语言、触感反馈、自动与静默启动';

  @override
  String get settingsApplicationTitle => '应用';

  @override
  String get settingsAuthenticationSubtitle => 'API 密钥和管理员密码';

  @override
  String get settingsAuthenticationTitle => '身份验证';

  @override
  String get settingsAutoLaunchSubtitle => '登录系统时自动启动 TresorOne';

  @override
  String get settingsAutoLaunchTitle => '自动启动';

  @override
  String get settingsBasicConfigurationSubtitle => '代理、日志级别、请求体捕获、重试';

  @override
  String get settingsBasicConfigurationTitle => '基本配置';

  @override
  String get settingsBindAddressDisconnected => '连接到守护进程后才能编辑其监听地址。';

  @override
  String get settingsBindAddressHint => '127.0.0.1:11510 或 [::1]:11510';

  @override
  String get settingsBindAddressLabel => '监听地址';

  @override
  String get settingsBindAddressLocalModeNote =>
      '托管的本地模式会在每次启动时选择可用的回环端口。由于本地启动会覆盖该设置，监听地址编辑已禁用。';

  @override
  String get settingsBindAddressNotReported => '该守护进程未报告已配置的监听地址，无法编辑。';

  @override
  String get settingsBindAddressSaved => '监听地址已保存。请重启远程守护进程，然后手动重新连接。';

  @override
  String get settingsChangePassword => '更改';

  @override
  String get settingsClearPassword => '清除密码（允许无密码登录）';

  @override
  String get settingsConfirmPasswordHint => '确认密码';

  @override
  String get settingsDashboardCacheTokensOff => '已隐藏——总计仅统计未命中缓存的提示词 token。';

  @override
  String get settingsDashboardCacheTokensOn => '已计入——总计包含缓存命中的提示词 token。';

  @override
  String get settingsDashboardCacheTokensTitle => '计入缓存 token';

  @override
  String settingsDefaultTabSet(String tab) {
    return '默认标签页已设为$tab';
  }

  @override
  String get settingsDefaultTabTitle => '默认标签页';

  @override
  String get settingsHapticFeedbackTitle => '触感反馈';

  @override
  String get settingsLogLevelDebug => '调试（流量 + 系统消息）';

  @override
  String get settingsLogLevelError => '仅错误';

  @override
  String get settingsLogLevelInfo => '信息（仅流量）';

  @override
  String get settingsLogLevelTitle => '日志级别';

  @override
  String get settingsLogLevelWarn => '警告';

  @override
  String get settingsMoreAboutSubtitle => '应用版本、构建信息及链接';

  @override
  String get settingsMoreLogsSubtitle => '查看实时请求日志';

  @override
  String get settingsMoreSubtitle => '底部导航中未显示的其他页面。';

  @override
  String get settingsMoreTitle => '更多';

  @override
  String get settingsNewPasswordHint => '新密码';

  @override
  String get settingsOutboundProxyTitle => '出站代理';

  @override
  String get settingsPasswordCleared => '密码已清除';

  @override
  String get settingsPasswordEmpty => '密码不能为空';

  @override
  String get settingsPasswordMismatch => '两次输入的密码不一致';

  @override
  String settingsPasswordUpdateFailed(String error) {
    return '更新密码失败：$error';
  }

  @override
  String get settingsPasswordUpdated => '密码更新成功';

  @override
  String get settingsPayloadCaptureOff => '已禁用——日志行不可点击。';

  @override
  String get settingsPayloadCaptureOn => '捕获中——日志行可点击查看详情。';

  @override
  String get settingsPayloadCaptureTitle => '请求体捕获';

  @override
  String get settingsProxyKeysEmpty => '未配置任何 API 密钥——所有流量均被允许。';

  @override
  String settingsProxyKeysSaveFailed(String error) {
    return '保存代理密钥失败：$error';
  }

  @override
  String get settingsProxyKeysSaved => '代理 API 密钥已保存';

  @override
  String get settingsProxyModeAuto => '自动（默认）';

  @override
  String get settingsProxyModeAutoHelp => '自动检测：Windows 系统代理 → 环境变量 → 直连';

  @override
  String get settingsProxyModeEnv => '仅环境变量';

  @override
  String get settingsProxyModeEnvHelp => '仅使用 HTTP_PROXY/HTTPS_PROXY 环境变量';

  @override
  String get settingsProxyModeNone => '不使用（直连）';

  @override
  String get settingsProxyModeNoneHelp => '直接连接——不使用代理';

  @override
  String get settingsProxyModeWindows => 'Windows 系统代理 + 环境变量回退';

  @override
  String get settingsProxyModeWindowsHelp => '优先使用 Windows 系统代理，失败时回退到环境变量';

  @override
  String get settingsPureBlackMode => '纯黑模式';

  @override
  String get settingsRemoveKey => '移除密钥';

  @override
  String get settingsRetryOnEmptyTitle => '空响应时重试';

  @override
  String get settingsRetryTitle => '重试';

  @override
  String settingsSaveFailed(String error) {
    return '保存设置失败：$error';
  }

  @override
  String get settingsSectionSubtitle => '配置 TresorOne 与守护进程。';

  @override
  String get settingsSelectLevel => '选择级别';

  @override
  String get settingsSelectMode => '选择模式';

  @override
  String get settingsServerSection => '服务器';

  @override
  String get settingsSilentLaunchDisabled => '已禁用静默启动。下次启动时将显示窗口。';

  @override
  String get settingsSilentLaunchEnabled => '已启用静默启动。下次启动时窗口将保持隐藏。';

  @override
  String get settingsSilentLaunchSubtitle => '在系统托盘中隐藏启动';

  @override
  String get settingsSilentLaunchTitle => '静默启动';

  @override
  String get settingsTextSizeSection => '文字大小';

  @override
  String get settingsThemeAuto => '自动';

  @override
  String get settingsThemeColorSection => '主题颜色';

  @override
  String get settingsThemeDark => '深色';

  @override
  String get settingsThemeLight => '浅色';

  @override
  String get settingsThemeModeSection => '主题模式';

  @override
  String get settingsThemeSubtitle => '浅色、深色或跟随系统';

  @override
  String get settingsThemeTitle => '主题';

  @override
  String get settingsTresorCoreSubtitle => '安装、更新和管理本地守护进程';

  @override
  String get settingsTresorCoreTitle => 'Tresor 核心';

  @override
  String get settingsUtilitiesTitle => '实用工具';

  @override
  String get settingsUtilitiesSubtitle => '运行在本机的工具。';

  @override
  String get statsApply => '应用';

  @override
  String get statsCache => '缓存';

  @override
  String get statsCacheHit => '缓存命中';

  @override
  String get statsCacheHitRate => '缓存命中率';

  @override
  String get statsCardCacheHelping => '缓存正在生效';

  @override
  String get statsCardCacheHitRate => '缓存命中率';

  @override
  String get statsCardCaptureOff => '负载捕获已关闭';

  @override
  String statsCardInOut(String input, String output) {
    return '输入：$input · 输出：$output';
  }

  @override
  String get statsCardNoCacheData => '无缓存数据';

  @override
  String get statsCardRequests => '请求数';

  @override
  String get statsCardTopIp => '热门 IP';

  @override
  String get statsCardTopModel => '热门模型';

  @override
  String get statsCardTopProvider => '热门供应商';

  @override
  String statsCardTopSubtitle(String tokens, int requests) {
    return '$tokens tokens · $requests 次请求';
  }

  @override
  String get statsCardTotalTokens => '总 TOKENS';

  @override
  String statsChartBarBreakdown(String total, String input, String output) {
    return '总计 $total · 输入 $input · 输出 $output';
  }

  @override
  String statsChartDayTokens(String day, int count) {
    return '$day\n$count tokens';
  }

  @override
  String get statsChartHigh => '高';

  @override
  String get statsChartInputTokens => '输入 tokens';

  @override
  String get statsChartLow => '低';

  @override
  String get statsChartNoDays => '该时间范围内没有日期。';

  @override
  String get statsChartNoUsage => '该时间范围内没有 Token 用量。';

  @override
  String get statsChartOutputTokens => '输出 tokens';

  @override
  String get statsChartOutsideRange => '超出所选范围';

  @override
  String get statsChartRangeUnavailable => '日期范围不可用。';

  @override
  String statsChartRequestCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 次请求',
    );
    return '$_temp0';
  }

  @override
  String get statsDecodeSpeed => '解码速度';

  @override
  String get statsDistribution => '占比';

  @override
  String get statsErrorLoading => '加载统计失败';

  @override
  String get statsFlowAll => '全部';

  @override
  String get statsFlowClients => '客户端';

  @override
  String get statsFlowModels => '模型';

  @override
  String get statsFlowNoTraffic => '该时间范围内没有流量。';

  @override
  String get statsFlowOther => '其他';

  @override
  String get statsFlowProviders => '供应商';

  @override
  String get statsFlowRightColumn => '右侧列';

  @override
  String statsFlowTotals(String tokens, String requests) {
    return '$tokens tokens · $requests 次请求';
  }

  @override
  String get statsHeaderIp => 'IP';

  @override
  String get statsHeaderModel => '模型';

  @override
  String get statsHeaderProvider => '供应商';

  @override
  String get statsInputTokens => '输入 Tokens';

  @override
  String statsLeaderboardHiddenRows(int count) {
    return '另有 $count 项';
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
      other: '$count 次请求',
    );
    return '$input 输入 · $output 输出 · $total 总计\n$_temp0 · 缓存命中 $rate';
  }

  @override
  String get statsMonthApr => '4月';

  @override
  String get statsMonthAug => '8月';

  @override
  String get statsMonthDec => '12月';

  @override
  String get statsMonthFeb => '2月';

  @override
  String get statsMonthJan => '1月';

  @override
  String get statsMonthJul => '7月';

  @override
  String get statsMonthJun => '6月';

  @override
  String get statsMonthMar => '3月';

  @override
  String get statsMonthMay => '5月';

  @override
  String get statsMonthNov => '11月';

  @override
  String get statsMonthOct => '10月';

  @override
  String get statsMonthSep => '9月';

  @override
  String get statsNoData => '该时间范围内没有数据。';

  @override
  String get statsNoIpData => '该时间范围内没有 IP 数据。';

  @override
  String get statsNoModelData => '该时间范围内没有模型数据。';

  @override
  String get statsNoProviderData => '该时间范围内没有供应商数据。';

  @override
  String get statsNotAvailable => 'N/A';

  @override
  String get statsOutputTokens => '输出 Tokens';

  @override
  String get statsOverview => '概览';

  @override
  String get statsRange1y => '1 年';

  @override
  String get statsRange30d => '30 天';

  @override
  String get statsRange7d => '7 天';

  @override
  String get statsRangeCustom => '自定义';

  @override
  String get statsRangeToday => '今天';

  @override
  String get statsRequests => '请求数';

  @override
  String get statsSortTooltip => '排序';

  @override
  String get statsTokenUsage => 'Token 用量';

  @override
  String get statsTopIps => '热门 IP';

  @override
  String get statsTopModels => '热门模型';

  @override
  String get statsTopProviders => '热门供应商';

  @override
  String get statsTotal => '总计';

  @override
  String get statsTotalTokens => '总 Tokens';

  @override
  String get statsViewBarChart => '柱状图';

  @override
  String get statsViewCards => '卡片';

  @override
  String get statsViewHeatmap => '热力图';

  @override
  String get statsViewLeaderboard => '排行';

  @override
  String get statsViewTable => '表格';

  @override
  String get statsViewTokenFlow => 'Token 流向';

  @override
  String get statsWeekdayFri => '周五';

  @override
  String get statsWeekdayMon => '周一';

  @override
  String get statsWeekdaySat => '周六';

  @override
  String get statsWeekdaySun => '周日';

  @override
  String get statsWeekdayThu => '周四';

  @override
  String get statsWeekdayTue => '周二';

  @override
  String get statsWeekdayWed => '周三';

  @override
  String get trayExit => '退出';

  @override
  String get trayShow => '显示 TresorOne';

  @override
  String tresorCheckFailed(String error) {
    return '检查失败：$error';
  }

  @override
  String get tresorCheckForUpdate => '检查更新';

  @override
  String get tresorChecking => '检查中…';

  @override
  String get tresorInstall => '安装 Tresor';

  @override
  String tresorInstallFailed(String error) {
    return '安装失败：$error';
  }

  @override
  String tresorInstalled(String version) {
    return '已安装 $version';
  }

  @override
  String get tresorInstalledLabel => '已安装';

  @override
  String get tresorInstalling => '安装中…';

  @override
  String get tresorLatestLabel => '最新版本';

  @override
  String tresorLatestVersion(String version) {
    return '最新版本：$version';
  }

  @override
  String get tresorLocalDaemonSection => '本地守护进程';

  @override
  String get tresorLocalDaemonTooltip =>
      'Tresor 是驱动 TresorOne 的核心。如果你在“本地模式”下运行 TresorOne，则 Tresor 核心运行在本机上。下面的按钮只影响 TresorOne 的“本地模式”，不影响“远程模式”。即：当你改用“远程模式”连接远程 Tresor 时，此页面对该远程 Tresor 没有任何影响。';

  @override
  String get tresorLocalModeUnsupported => '本地模式仅支持 Windows、macOS 或 Linux。';

  @override
  String get tresorNotInstalled => '未安装';

  @override
  String get tresorReinstall => '重新安装 Tresor';

  @override
  String tresorReinstallNote(String version) {
    return '将重新安装完全相同的版本（$version）。你的 tresor_local.yaml 配置会被保留。';
  }

  @override
  String tresorReinstalled(String version) {
    return '已重新安装 $version';
  }

  @override
  String get tresorStopAndUpdate => '停止并更新';

  @override
  String get tresorStopDaemonMessage =>
      '本地守护进程正在运行。更新前需要先停止它。配置文件（tresor_local.yaml）会被保留。';

  @override
  String get tresorStopDaemonTitle => '停止本地守护进程？';

  @override
  String get tresorUnknown => '未知';

  @override
  String get tresorUpdateAvailable => '有可用更新。';

  @override
  String get widgetAdd => '添加';

  @override
  String get widgetAddInline => '+ 添加';

  @override
  String get widgetConfigAdditionalFields => '附加字段';

  @override
  String get widgetConfigAdditionalFieldsHelp => 'JSON 对象。其中的值会原样传递。';

  @override
  String get widgetConfigJsonArray => 'JSON 数组。';

  @override
  String widgetConfigJsonArrayWith(String description) {
    return '$description（JSON 数组）';
  }

  @override
  String get widgetConfigJsonObject => 'JSON 对象。';

  @override
  String widgetConfigJsonObjectWith(String description) {
    return '$description（JSON 对象）';
  }

  @override
  String get widgetConfigRequired => '必填。';

  @override
  String get widgetConfigStoredPlainText => '以明文保存。';

  @override
  String widgetConfigStoredPlainTextWith(String description) {
    return '$description 以明文保存。';
  }

  @override
  String get widgetConfigUnset => '（未设置）';

  @override
  String get widgetConnectToRemote => '连接到远程';

  @override
  String get widgetCreate => '创建';

  @override
  String get widgetDisconnect => '断开连接';

  @override
  String get widgetDisconnected => 'disconnected';

  @override
  String get widgetDone => '完成';

  @override
  String widgetError(String error) {
    return '错误：$error';
  }

  @override
  String get widgetKnownRemotes => '已知远程';

  @override
  String get widgetNewConnection => '新建连接';

  @override
  String get widgetNone => '无';

  @override
  String get widgetRefresh => '刷新';

  @override
  String get widgetRemoveRemote => '移除远程';

  @override
  String get widgetRuleDisabled => '规则已停用';

  @override
  String get widgetRuleEnabled => '规则已启用';

  @override
  String get widgetSaving => '保存中…';

  @override
  String get widgetTryAgain => '重试';

  @override
  String get settingsClientProfilesTitle => 'LLM 应用';

  @override
  String get settingsClientProfilesSubtitle => '将已安装的 LLM 应用指向当前网关';

  @override
  String get settingsClientProfilesGatewaySection => '网关';

  @override
  String get settingsClientProfilesClientsSection => '本机 LLM 应用';

  @override
  String get settingsClientProfilesNotConnected =>
      '尚未连接。连接守护进程后可查看哪些 LLM 应用可以改写。';

  @override
  String get settingsClientProfilesNoKeysTitle => '没有可用的 API 密钥';

  @override
  String get settingsClientProfilesNoKeysBody =>
      '配置必须引用当前网关已接受的密钥。请先在「设置 → 身份验证」中添加，然后返回此页。';

  @override
  String get settingsClientProfilesOpenAuthSettings => '打开 API 密钥';

  @override
  String get settingsClientProfilesKeyLabel => 'API 密钥';

  @override
  String get settingsClientProfilesKeyHelper => '将写入 LLM 应用的网关密钥。';

  @override
  String get settingsClientProfilesModelLabel => '模型';

  @override
  String get settingsClientProfilesModelHelper => '写入各客户端配置的模型名称。';

  @override
  String get settingsClientProfilesEmptyClients => '本机未找到受支持的 LLM 应用。';

  @override
  String get settingsClientProfilesApply => '应用';

  @override
  String get settingsClientProfilesRevert => '还原';

  @override
  String get settingsClientProfilesApplyAll => '全部应用';

  @override
  String get settingsClientProfilesRevertAll => '全部还原';

  @override
  String get settingsClientProfilesRescan => '重新扫描';

  @override
  String settingsClientProfilesConfirmApply(String client) {
    return '应用到 $client？';
  }

  @override
  String settingsClientProfilesConfirmRevert(String client) {
    return '还原 $client？';
  }

  @override
  String settingsClientProfilesConfirmApplyAll(int count) {
    return '应用到 $count 个 LLM 应用？';
  }

  @override
  String settingsClientProfilesConfirmRevertAll(int count) {
    return '还原 $count 个 LLM 应用？';
  }

  @override
  String get settingsClientProfilesConfirmWrite => '写入更改';

  @override
  String get settingsClientProfilesNoChanges => '没有需要写入的更改。';

  @override
  String get settingsClientProfilesWillCreate => '将被创建';

  @override
  String get settingsClientProfilesDiffTooLarge => '文件过大，无法显示差异。实际改动只有几行。';

  @override
  String settingsClientProfilesOperationOk(String client) {
    return '已更新 $client。';
  }

  @override
  String settingsClientProfilesOperationFailed(String client, String error) {
    return '$client 未更新：$error';
  }

  @override
  String settingsClientProfilesBulkOk(int count) {
    return '已更新 $count 个 LLM 应用。';
  }

  @override
  String settingsClientProfilesBulkPartial(int ok, int failed) {
    return '已更新 $ok 个，失败 $failed 个。';
  }

  @override
  String settingsClientProfilesLoadError(String error) {
    return '无法读取客户端配置：$error';
  }

  @override
  String get settingsClientProfilesModelOnly => '仅模型';

  @override
  String get settingsClientProfilesStatusNotInstalled => '未安装';

  @override
  String get settingsClientProfilesStatusBlocked => '已阻止';

  @override
  String get settingsClientProfilesStatusDrifted => '被外部修改';

  @override
  String get settingsClientProfilesStatusStale => '网关已变更';

  @override
  String get settingsClientProfilesStatusPending => '待应用';

  @override
  String get settingsClientProfilesStatusInSync => '已同步';

  @override
  String settingsClientProfilesAppliedTo(String endpoint) {
    return '已应用到 $endpoint';
  }

  @override
  String settingsClientProfilesIssueForeign(String detail) {
    return '该工具已指向其他服务商（$detail）。';
  }

  @override
  String get settingsClientProfilesIssueToml => '该配置使用了多行 TOML，编辑器无法安全改写。';

  @override
  String get settingsClientProfilesIssueYaml => '目标键包含嵌套块，无法安全替换。';

  @override
  String settingsClientProfilesIssueUnparseable(String detail) {
    return '无法解析配置文件：$detail';
  }

  @override
  String get settingsClientProfilesIssueLocked => '配置文件正被其他程序占用。';

  @override
  String get settingsClientProfilesIssueNoKey => '请先在「设置 → 身份验证」中添加 API 密钥。';

  @override
  String get settingsClientProfilesIssueNotInstalled => '该应用似乎未安装。';

  @override
  String get settingsClientProfilesIssueModelOnly => '该工具只能设置模型名称。';

  @override
  String get settingsClientProfilesIssueVerify => '网关拒绝了所选密钥。';

  @override
  String get settingsClientProfilesTooltip => '在此将已安装的 LLM 应用配置改写为指向当前网关。';

  @override
  String get settingsClientProfilesNotInstalledSection => '未安装';

  @override
  String settingsClientProfilesNotInstalledCount(int count) {
    return '本机未找到 $count 个受支持的应用';
  }

  @override
  String get settingsClientProfilesAliasChip => '别名';

  @override
  String get settingsClientProfilesModelSearchHint => '搜索别名或模型 ID';

  @override
  String get settingsClientProfilesModelSearchEmpty => '没有匹配的模型。';

  @override
  String get settingsSkillsTitle => '技能';

  @override
  String get settingsSkillsSubtitle => '一次编写技能，分发给各个 LLM 应用';

  @override
  String get settingsSkillsTooltip => '在本机维护一份技能库，并按选择链接到相应 Agent。';

  @override
  String get settingsSkillsLibrarySection => '技能库';

  @override
  String get settingsSkillsFoundSection => '迁移';

  @override
  String get settingsSkillsFoundNote =>
      '未被 TresorOne 管理 —— 点击「迁移」按钮，交给 TresorOne 来管理';

  @override
  String settingsSkillsFoundCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Agent 中已有 $count 个技能',
    );
    return '$_temp0';
  }

  @override
  String get settingsSkillsFoundBringIn => '迁移';

  @override
  String get settingsSkillsFoundBringInAll => '全部迁移';

  @override
  String settingsSkillsFoundTitles(String agents) {
    return '迁移后纳入技能库：$agents 仍可继续使用，也可以再分配给其他 Agent';
  }

  @override
  String get settingsSkillsFoundSharedNote =>
      '它会留在 ~/.agents/skills 原处，技能库只做链接。';

  @override
  String settingsSkillsFoundCopiesNote(String agents) {
    return '$agents 各存有一份副本，将替换为技能库的版本。';
  }

  @override
  String settingsSkillsFoundOthersNote(String agents) {
    return '$agents 有同名的自有技能，其原样保留。';
  }

  @override
  String settingsSkillsFoundWhere(String path) {
    return '位于 $path';
  }

  @override
  String settingsSkillsAdopted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已将 $count 个技能收入技能库。',
    );
    return '$_temp0';
  }

  @override
  String get settingsSkillsInstallSection => '添加技能';

  @override
  String get settingsSkillsAgentsSection => 'Agent';

  @override
  String get settingsSkillsRescan => '重新扫描';

  @override
  String settingsSkillsLoadError(String error) {
    return '无法读取技能库：$error';
  }

  @override
  String get settingsSkillsEmptyTitle => '还没有技能';

  @override
  String get settingsSkillsEmptyBody => '新建技能、导入文件夹，或从 GitHub 安装。';

  @override
  String get settingsSkillsSearchHint => '搜索技能';

  @override
  String get settingsSkillsSearchEmpty => '没有匹配的技能。';

  @override
  String get settingsSkillsSharedTarget => '共享（~/.agents）';

  @override
  String get settingsSkillsUnavailableAgents => '不可用的 Agent';

  @override
  String settingsSkillsUnsupportedCount(int count) {
    return '本机未找到 $count 个受支持的 Agent';
  }

  @override
  String settingsSkillsTargetMissing(String agent) {
    return '本机尚未配置 $agent。';
  }

  @override
  String get settingsSkillsTagManual => '仅手动调用';

  @override
  String get settingsSkillsInLibrary => '已在库中';

  @override
  String settingsSkillsFilesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个文件',
    );
    return '$_temp0';
  }

  @override
  String get settingsSkillsTagNoSource => '本地';

  @override
  String get settingsSkillsTagMissing => '磁盘上未找到';

  @override
  String get settingsSkillsTagCopied => '已复制';

  @override
  String get settingsSkillsTagForeign => '已有同名内容';

  @override
  String get settingsSkillsRead => '查看';

  @override
  String get settingsSkillsEdit => '编辑';

  @override
  String get settingsSkillsDelete => '删除';

  @override
  String settingsSkillsFilesOf(int shown, int total) {
    return '$shown / $total 个文件';
  }

  @override
  String get settingsSkillsFileTooLarge => '该文件超过 1 MB，无法显示。';

  @override
  String get settingsSkillsFrontmatterWarning => '无法读取 front matter';

  @override
  String settingsSkillsNoSkillFile(String name) {
    return '$name 缺少 SKILL.md。';
  }

  @override
  String settingsSkillsNameMismatch(String called, String name) {
    return '它的 SKILL.md 里写的是 $called，但文件夹名是 $name。Agent 会采用文件里的名字。';
  }

  @override
  String settingsSkillsDirGone(String name) {
    return '$name 的技能库文件夹已不存在，请删除以清除记录。';
  }

  @override
  String settingsSkillsForeignInWay(String agent, String path) {
    return '$agent 已有 $path。TresorOne 不会替换它。';
  }

  @override
  String settingsSkillsCopyFallback(String agent) {
    return '无法为 $agent 创建链接，已改为复制。';
  }

  @override
  String settingsSkillsOpOk(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已更新 $count 个 Agent。',
    );
    return '$_temp0';
  }

  @override
  String settingsSkillsOpFailed(String error) {
    return '无法更新技能：$error';
  }

  @override
  String get settingsSkillsNewTitle => '新建技能';

  @override
  String get settingsSkillsNameLabel => '名称';

  @override
  String get settingsSkillsNameHint => '例如：my-skill';

  @override
  String get settingsSkillsNameHelper => '仅限字母、数字、- 和 _；Agent 用它调用';

  @override
  String settingsSkillsNameTaken(String name) {
    return '已存在名为 $name 的技能。';
  }

  @override
  String get settingsSkillsNameBad => '只能使用字母、数字、- 和 _。';

  @override
  String settingsSkillsNameReserved(String name) {
    return '$name 是技能库中的保留名称。';
  }

  @override
  String get settingsSkillsDescLabel => '描述';

  @override
  String get settingsSkillsDescHint => '例如：撰写发布说明。在需要变更日志时使用。';

  @override
  String get settingsSkillsDescHelper => '说明它做什么、何时用：Agent 依此决定是否加载';

  @override
  String get settingsSkillsDescRequired => '技能必须有描述：这是 Agent 判断何时加载的依据。';

  @override
  String get settingsSkillsDescTooLong => '描述超过 1024 个字符。';

  @override
  String get settingsSkillsCreate => '创建';

  @override
  String settingsSkillsConfirmSync(String agent, String skill) {
    return '为 $agent 更新 $skill？';
  }

  @override
  String settingsSkillsConfirmSyncMany(int count) {
    return '应用到 $count 个 Agent？';
  }

  @override
  String settingsSkillsLinkAction(String path) {
    return '链接到 $path';
  }

  @override
  String settingsSkillsCopyAction(String path) {
    return '复制到 $path';
  }

  @override
  String settingsSkillsRemoveAction(String path) {
    return '移除我们写入的 $path';
  }

  @override
  String get settingsSkillsKeepAction => '已同步';

  @override
  String get settingsSkillsConfirmWrite => '写入更改';

  @override
  String get settingsSkillsNoChanges => '没有需要更改的内容。';

  @override
  String get settingsSkillsWillCreate => '将被创建';

  @override
  String settingsSkillsDeleteTitle(String name) {
    return '删除 $name？';
  }

  @override
  String settingsSkillsDeleteBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '它已分发给 $count 个 Agent。分发内容会被移除，Agent 自己的内容保持不变。',
      zero: '它尚未分发给任何 Agent。',
    );
    return '$_temp0';
  }

  @override
  String get settingsSkillsKeepBackup => '在备份中保留副本';

  @override
  String settingsSkillsDeleted(String name) {
    return '已删除 $name。';
  }

  @override
  String get settingsSkillsSaved => '已保存。';

  @override
  String settingsSkillsInstalled(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已将 $count 个技能安装到技能库。',
    );
    return '$_temp0';
  }

  @override
  String get settingsSkillsInstallHint =>
      'owner/repo、GitHub 或 GitLab 链接、任意 git 仓库地址，或本机文件夹';

  @override
  String get settingsSkillsPickFolder => '文件夹';

  @override
  String get settingsSkillsFind => '查找技能';

  @override
  String get settingsSkillsFinding => '查找中…';

  @override
  String settingsSkillsInstallCount(int count) {
    return '安装 $count';
  }

  @override
  String get settingsSkillsProbeNone => '未在那里找到 SKILL.md。';

  @override
  String get settingsSkillsProbeBadAddress => 'TresorOne 无法识别该地址。';

  @override
  String get settingsSkillsNeedsGit =>
      '从 git 仓库安装需要调用 git，但本机没有 git（或不在 PATH 中）。请安装 git 后重试。';

  @override
  String get settingsSkillsNeedsNetwork =>
      'GitHub 来源需要联网；其他 git 仓库需要 PATH 中有 git。';

  @override
  String get settingsSkillsTooLarge => '来源超过 200 MB，无法安装。';

  @override
  String get settingsSkillsPrivateRepo => 'TresorOne 无法读取私有仓库。';

  @override
  String settingsSkillsImportedFrom(String path) {
    return '从 $path 导入';
  }

  @override
  String settingsSkillsInstalledFrom(String source) {
    return '从 $source 安装';
  }

  @override
  String get settingsSkillsDiscoverTitle => '发现技能';

  @override
  String get settingsSkillsDiscoverTooltip =>
      '浏览 skills.sh 上安装最多的技能，或搜索它，并把技能加入库中。';

  @override
  String get settingsSkillsDiscoverHint =>
      '在 skills.sh 上搜索技能——react、pdf、testing…';

  @override
  String get settingsSkillsDiscoverPrompt =>
      '点击“热门”查看 skills.sh 安装最多的技能，或输入内容搜索。';

  @override
  String get settingsSkillsDiscoverEmpty => 'skills.sh 没有与该搜索匹配的技能。';

  @override
  String settingsSkillsDiscoverOffersCount(String installs) {
    return '$installs 次安装';
  }

  @override
  String settingsSkillsDiscoverInstalls(String count) {
    return '$count 次安装';
  }

  @override
  String get settingsSkillsDiscoverOfficialTooltip => '官方——由制作它的团队发布';

  @override
  String get settingsSkillsDiscoverAdded => '已添加';

  @override
  String get settingsSkillsDiscoverAdd => '添加';

  @override
  String get settingsSkillsDiscoverAdding => '正在添加…';

  @override
  String get settingsSkillsDiscoverRetry => '重试';

  @override
  String get settingsSkillsDiscoverOffline => '无法连接技能目录。';

  @override
  String get settingsSkillsDiscoverBadResponse => '技能目录返回了 TresorOne 无法读取的内容。';

  @override
  String get settingsSkillsDiscoverConfirmTitle => '添加这个技能？';

  @override
  String settingsSkillsDiscoverWillLink(String agent) {
    return '链接到 $agent 的技能目录';
  }

  @override
  String settingsSkillsDiscoverWillCopy(String source) {
    return '把 $source 中的技能复制到库中';
  }

  @override
  String settingsSkillsDiscoverInstalled(Object name) {
    return '$name 已加入库中。';
  }

  @override
  String get settingsMcpServersTitle => 'MCP 服务器';

  @override
  String get settingsMcpServersSubtitle => '添加一次，分发给你的 Agent';

  @override
  String get settingsMcpServersTooltip => '在本机维护一份 MCP 服务器列表，并写入你选中的 Agent 配置。';

  @override
  String get settingsMcpServersLibrarySection => '服务器';

  @override
  String get settingsMcpServersFoundSection => '迁移';

  @override
  String get settingsMcpServersFoundNote =>
      '未被 TresorOne 管理 —— 点击「迁移」按钮，交给 TresorOne 来管理';

  @override
  String settingsMcpServersFoundCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '你的 Agent 中有 $count 个服务器',
    );
    return '$_temp0';
  }

  @override
  String get settingsMcpServersFoundBringIn => '迁移';

  @override
  String get settingsMcpServersFoundBringInAll => '全部迁移';

  @override
  String settingsMcpServersFoundTitles(String agents) {
    return '迁移后 $agents 继续拥有它，你也可以分发给其他 Agent';
  }

  @override
  String settingsMcpServersAdopted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已将 $count 个服务器加入列表。',
    );
    return '$_temp0';
  }

  @override
  String get settingsMcpServersAgentsSection => 'Agent';

  @override
  String get settingsMcpServersRescan => '重新扫描';

  @override
  String get settingsMcpServersCheckAll => '全部检查';

  @override
  String settingsMcpServersLoadError(String error) {
    return '无法读取 MCP 服务器列表：$error';
  }

  @override
  String get settingsMcpServersEmptyTitle => '还没有 MCP 服务器';

  @override
  String get settingsMcpServersEmptyBody => '添加一个服务器，并为需要它的 Agent 打开。';

  @override
  String get settingsMcpServersSearchHint => '搜索服务器';

  @override
  String get settingsMcpServersSearchEmpty => '没有匹配的服务器。';

  @override
  String get settingsMcpServersUnavailableAgents => '不可用的 Agent';

  @override
  String settingsMcpServersUnsupportedCount(int count) {
    return '$count 个支持的 Agent 在本机未找到';
  }

  @override
  String settingsMcpServersTargetMissing(String agent) {
    return '本机尚未配置 $agent。';
  }

  @override
  String get settingsMcpServersTagOff => '已关闭';

  @override
  String get settingsMcpServersTagStale => '与列表不一致';

  @override
  String get settingsMcpServersTagUnsupported => '不支持 URL 服务器';

  @override
  String get settingsMcpServersAdd => '添加服务器';

  @override
  String get settingsMcpServersNewTitle => '新建 MCP 服务器';

  @override
  String settingsMcpServersEditTitle(String name) {
    return '编辑 $name';
  }

  @override
  String get settingsMcpServersNameLabel => '名称';

  @override
  String get settingsMcpServersNameHint => 'github';

  @override
  String get settingsMcpServersNameHelper => '字母、数字、- 和 _ —— Agent 用这个名字调用它';

  @override
  String get settingsMcpServersNameTaken => '列表中已有同名服务器。';

  @override
  String get settingsMcpServersNameBad => '仅限字母、数字、- 和 _，最多 64 个字符。';

  @override
  String get settingsMcpServersNoteLabel => '备注';

  @override
  String get settingsMcpServersNoteHelper => '仅供自己查看，不会写入任何 Agent。';

  @override
  String get settingsMcpServersNoteTooLong => '备注最多 200 个字符。';

  @override
  String get settingsMcpServersRunsAs => '运行方式';

  @override
  String get settingsMcpServersTransportStdio => '命令';

  @override
  String get settingsMcpServersTransportHttp => 'HTTP';

  @override
  String get settingsMcpServersTransportSse => 'SSE';

  @override
  String get settingsMcpServersCommandLabel => '命令';

  @override
  String get settingsMcpServersCommandHint =>
      'npx -y @modelcontextprotocol/server-filesystem';

  @override
  String get settingsMcpServersCommandEmpty => '需要填写命令。';

  @override
  String get settingsMcpServersArgsLabel => '参数';

  @override
  String get settingsMcpServersArgsHelper => '每行一个';

  @override
  String get settingsMcpServersEnvLabel => '环境变量';

  @override
  String get settingsMcpServersUrlLabel => 'URL';

  @override
  String get settingsMcpServersUrlHint => 'https://example.com/mcp';

  @override
  String get settingsMcpServersUrlBad => 'URL 需要以 http:// 或 https:// 开头。';

  @override
  String get settingsMcpServersHeadersLabel => '请求头';

  @override
  String get settingsMcpServersPairsKey => '名称';

  @override
  String get settingsMcpServersPairsValue => '值';

  @override
  String get settingsMcpServersPairsAdd => '添加';

  @override
  String get settingsMcpServersSave => '保存';

  @override
  String get settingsMcpServersSaving => '保存中…';

  @override
  String get settingsMcpServersRemove => '移除';

  @override
  String get settingsMcpServersCopyConfig => '复制配置';

  @override
  String get settingsMcpServersCopied => '已复制。';

  @override
  String get settingsMcpServersConfirmWrite => '写入更改';

  @override
  String get settingsMcpServersWillCreate => '将被创建';

  @override
  String get settingsMcpServersNoChanges => '没有需要更改的内容。';

  @override
  String settingsMcpServersWillWrite(String name) {
    return '将此服务器写入该 Agent 的配置';
  }

  @override
  String settingsMcpServersWillRemove(String name) {
    return '从该 Agent 的配置中移除此服务器';
  }

  @override
  String settingsMcpServersDeleteTitle(String name) {
    return '删除 $name？';
  }

  @override
  String settingsMcpServersDeleteBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '它在 $count 个 Agent 的配置中，相应条目会被移除。',
      zero: '它不在任何 Agent 的配置中。',
    );
    return '$_temp0';
  }

  @override
  String settingsMcpServersDeleted(String name) {
    return '已删除 $name。';
  }

  @override
  String settingsMcpServersOpOk(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已更新 $count 个 Agent。',
    );
    return '$_temp0';
  }

  @override
  String settingsMcpServersOpFailed(String error) {
    return '无法更新 MCP 服务器：$error';
  }

  @override
  String settingsMcpServersCheckOk(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已连接 · $count 个工具',
      zero: '已连接',
    );
    return '$_temp0';
  }

  @override
  String get settingsMcpServersCheckAuth => '需要登录或密钥';

  @override
  String settingsMcpServersCheckError(String why) {
    return '无法连接：$why';
  }

  @override
  String get settingsMcpServersCheckChecking => '检查中…';

  @override
  String get settingsMcpServersCheckTools => '工具';

  @override
  String get settingsMcpServersWhyNotfound => '未找到该命令';

  @override
  String get settingsMcpServersWhyStart => '无法启动';

  @override
  String get settingsMcpServersWhyExited => '尚未响应即已退出';

  @override
  String get settingsMcpServersWhyTimeout => '未在限定时间内响应';

  @override
  String get settingsMcpServersWhyHttp => '返回了错误响应';

  @override
  String get settingsMcpServersWhyRefused => '连接被拒绝';

  @override
  String get settingsMcpServersWhyUnreachable => '无法访问';

  @override
  String get settingsMcpServersWhyProtocol => '未使用 MCP 协议';

  @override
  String get settingsMcpServersWhyNovar => '其中引用的环境变量在本机未设置';

  @override
  String get settingsMcpServersWhyUnknown => '未知错误';

  @override
  String get settingsMcpServersDiscoverTitle => '发现 MCP 服务器';

  @override
  String get settingsMcpServersDiscoverTooltip =>
      'MCP Registry 中最受欢迎的服务器与搜索——可加入库中。';

  @override
  String get settingsMcpServersDiscoverHint =>
      '搜索 MCP Registry——GitHub、Postgres、Figma…';

  @override
  String get settingsMcpServersDiscoverPrompt =>
      '当前显示最受欢迎的 MCP 服务器，输入即可搜索 Registry。';

  @override
  String settingsMcpServersDiscoverEmpty(String query) {
    return 'MCP Registry 中没有“$query”的服务器。';
  }

  @override
  String get settingsMcpServersDiscoverOffline => '无法连接 MCP Registry。';

  @override
  String get settingsMcpServersDiscoverBadResponse =>
      'MCP Registry 返回了 TresorOne 无法读取的内容。';

  @override
  String get settingsMcpServersDiscoverRetry => '重试';

  @override
  String get settingsMcpServersDiscoverAdd => '添加';

  @override
  String get settingsMcpServersDiscoverAddWithInputs => '添加…';

  @override
  String get settingsMcpServersDiscoverAdded => '已添加';

  @override
  String get settingsMcpServersDiscoverBadgeRemote => '远程';

  @override
  String get settingsMcpServersDiscoverBadgeInputs => '需要配置';

  @override
  String settingsMcpServersDiscoverOptional(String label) {
    return '$label（可选）';
  }

  @override
  String settingsMcpServersDiscoverNeeded(String what) {
    return '需要填写 $what。';
  }

  @override
  String settingsMcpServersDiscoverSetAsEnv(String key) {
    return '设为 $key 环境变量';
  }

  @override
  String settingsMcpServersDiscoverSentAsHeader(String key) {
    return '作为 $key 请求头发送';
  }

  @override
  String settingsMcpServersDiscoverAsArgument(String label) {
    return '作为 $label 参数添加';
  }

  @override
  String get settingsMcpServersDiscoverAddToLibrary => '加入库中';

  @override
  String get settingsMcpServersDiscoverConfirmTitle => '添加这个服务器？';

  @override
  String settingsMcpServersDiscoverInstalled(Object name) {
    return '$name 已加入库中。';
  }

  @override
  String settingsSkillsUnsupportedTooltip(String agent) {
    return '本机尚未配置 $agent。';
  }

  @override
  String settingsMcpServersUnsupportedTooltip(String agent) {
    return '本机尚未配置 $agent。';
  }

  @override
  String settingsSkillsDiscoverOpen(String name) {
    return '在 skills.sh 上打开 $name';
  }

  @override
  String settingsMcpServersDiscoverOpen(String name) {
    return '打开 $name 的页面';
  }

  @override
  String get settingsSkillsDiscoverSheetAgents => 'Agent';

  @override
  String get settingsSkillsDiscoverSheetAgentsHint => '全部取消勾选即仅保存到库中。';

  @override
  String get settingsSkillsDiscoverAddToLibrary => '加入库中';

  @override
  String get settingsMcpServersDiscoverHomepage => '主页';

  @override
  String get settingsCatalogPrevPage => '上一页';

  @override
  String get settingsCatalogNextPage => '下一页';

  @override
  String settingsCatalogPageOf(int page, int pages) {
    return '第 $page / $pages 页';
  }

  @override
  String get settingsOpenFolder => '打开文件夹';

  @override
  String settingsSkillsOpenFolderFailed(String path) {
    return '无法打开 $path';
  }

  @override
  String settingsMcpServersOpenFolderFailed(String path) {
    return '无法打开 $path';
  }

  @override
  String get settingsMigrationAgents => '以下 Agent 已有';
}
