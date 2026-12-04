<div align="center">

[English](README.md) · **简体中文**

<img src="assets/images/logo_TresorOne.png" height="140">

# TresorOne

**所有模型，所有应用，一键可达。**

属于你自己的 LLM 网关，每一台设备上都有一个原生应用。

[![Flutter](https://img.shields.io/badge/Flutter-3.45-blue)](https://flutter.dev/)
[![Dart](https://img.shields.io/badge/Dart-3.12-0175C2)](https://dart.dev/)
[![Platforms](https://img.shields.io/badge/platforms-Windows%20%7C%20macOS%20%7C%20Linux%20%7C%20iOS%20%7C%20Android-9abede)](https://github.com/Ladbaby/TresorOne/releases/latest)
[![License](https://img.shields.io/badge/License-MIT-green)](LICENSE)
[![Docs](https://img.shields.io/badge/docs-TresorOne-71bedf)](https://ladbaby.github.io/TresorOne-docs/)

<img src="assets/images/token_flow.svg" alt="令牌流向：应用 → TresorOne → 服务商 → 模型" width="860">

*你的应用继续用原来的模型名，真正应答的是谁由你决定——随时可换。*

</div>

---

## 它能做什么

TresorOne 站在你的应用（Claude Code、Codex、OpenCode……）和 LLM 服务商之间。每款应用只需配置一次，之后就能在桌面或手机上切换模型、查看流量、检查余额。

### 按你的方式运行

<div align="center"><img src="assets/images/connection_modes.svg" alt="本地模式：网关跑在你的电脑上。远程模式：一台服务器上的网关，被所有设备共用。" width="900"></div>

- 🚀 **本地** —— 一次点击，就在你的电脑上搭好网关。
- 🌐 **远程** —— 连接服务器上的网关；电脑和手机共用同一个。

### 一个别名，多个后端

<div align="center"><img src="assets/images/alias_routing.svg" alt="默认：点击选择。负载均衡：每次对话固定一张卡片。故障转移：按顺序依次尝试。" width="900"></div>

- ⚡ **模型热切换** —— 应用始终在请求 `claude-sonnet`，由你挑选谁来应答。三种路由方式：**默认**、**负载均衡**、**故障转移**。

### 实时改写流量

<div align="center"><img src="assets/images/plugins_pipeline.svg" alt="remove_thinking 插件在响应流式传输时删除其中的思考块。" width="900"></div>

- 🧩 **插件** —— 在请求和响应经过时做改写的小挂件。可从文件或链接安装，无需重启。

### 一切尽在掌握

<div align="center"><img src="assets/images/inspect_log.svg" alt="检查日志：请求详情、解析后的对话，以及原始请求与响应。" width="900"></div>

- 🔍 **检查器** —— 打开任意一次请求，查看完整对话、工具调用，以及插件处理之前的原始数据。
- 📊 **仪表盘** —— 令牌流向、用量图表、热门模型，支持任意时间范围。
- 💰 **余额** —— 在列表中直接看到每个服务商的剩余余额。
- 🛒 **服务商** —— 从官方维护的列表中获取服务商，或添加自定义服务商；用你的订阅登录 ChatGPT / Grok。
- 🎨 **主题** —— 浅色、深色、纯黑；强调色与字号可调。

## 获取

从[**最新版本**](https://github.com/Ladbaby/TresorOne/releases/latest)下载对应平台的构建，然后按[安装指南](https://ladbaby.github.io/TresorOne-docs/docs/user/getting-started/installation)操作。

📚 **完整文档：**[ladbaby.github.io/TresorOne-docs](https://ladbaby.github.io/TresorOne-docs/) —— 服务商指南、LLM 应用接入配置，以及每个界面的导览。

> 警告：本程序大量使用 AI 辅助编写（vibe-coded），但作者已尽力遵循软件工程实践以保证质量。请谨慎使用。

## 开发

需要 [Flutter SDK 3.45+](https://docs.flutter.dev/get-started)（Dart 3.12+）。

```bash
git clone https://github.com/Ladbaby/TresorOne.git
cd TresorOne
flutter pub get
flutter run -d windows        # 或 macos / linux
```

| 任务 | 命令 |
|------|------|
| 格式化 | `dart format .` |
| 静态检查 | `dart analyze --fatal-warnings` |
| 测试 | `flutter test test/` |
| 代码生成 | `dart run build_runner build` |
| 本地化 | `flutter gen-l10n` |
| 真实守护进程契约测试 | `TRESOR_TEST_BINARY=/path/to/tresor flutter test test/services/real_daemon_routing_test.dart` |
| 发布构建 | `flutter build windows --release`（或 `macos` / `linux` / `apk`） |

架构与约定：见 [CLAUDE.md](CLAUDE.md)。

## 致谢

- [Tresor](https://github.com/Ladbaby/Tresor) —— TresorOne 内部的网关引擎。
- [Cherry Studio](https://github.com/CherryHQ/cherry-studio) —— 服务商编辑器的界面设计参考。
- [LobeHub](https://github.com/lobehub/lobehub) —— 模型与服务商的图标。
- [PiliPlus](https://github.com/p1lynx/PiliPlus) —— 强调色选择器的取色器参考。
