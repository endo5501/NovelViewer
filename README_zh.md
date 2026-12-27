# ![](macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_32.png) NovelViewer

[日本語](README.md) | [English](README_en.md) | **中文**

从网络小说网站下载小说并在本地阅读的小说阅读器。

## 支持平台

- macOS
- Windows
- Linux（未测试）

## 功能

- **横排/竖排切换**：可在设置中切换显示模式
- **文本搜索**：在书库中跨作品全文搜索
- **书签**：添加和删除书签
- **LLM摘要**：指定关键词并选择是否包含剧透进行查询
（支持 Ollama / OpenAI 兼容 API）
- **语音朗读**：使用指定的参考音色进行朗读 / 编辑朗读文本

![阅读界面](images/view3.png)

![编辑界面](images/view2.png)

### 语音朗读引擎

共有两个引擎，在"设置 > 语音朗读"中选择，并在同一界面下载模型。

| 引擎 | 适用环境 | 特点 |
|---|---|---|
| Irodori-TTS（v5 Small PDD 4step，约 1.8 GB） | 带 GPU 的 PC 和 Mac、iPad / iPhone | 以参考音频的音色朗读，可用每句的备注指定说话方式 |
| Piper | 所有环境，包括没有 GPU 的 PC | 仅用 CPU 也很快，不支持参考音频 |

macOS 和 Windows 默认使用 Irodori-TTS，iPad / iPhone 默认使用 Piper。在没有 GPU 的 PC 上，Irodori-TTS 生成较慢，请选择 Piper。两者都用于朗读日语。

#### 已移除的功能

以下功能已移除：

- Qwen3-TTS，以及它的模型大小和朗读语言设置。原先选择 Qwen3-TTS 的用户会切换到上述默认引擎
- Irodori-TTS 的其他模型（v3 / v4 / v4.1 Small MF / v5 Small），以及模型选择、引导强度和推理步数设置。原先使用其他 Irodori-TTS 模型的用户需要重新下载模型

已生成的音频、参考音频、词典和备注仍可照常使用。

#### 删除旧模型

以前版本下载的模型不会自动删除。它们已不再使用，可以删除 `models` 文件夹中的以下文件夹：

| 文件夹 | 原用途 |
|---|---|
| `0.6b/` | Qwen3-TTS |
| `1.7b/` | Qwen3-TTS |
| `Irodori-TTS-600M-v3-VoiceDesign-GGUF/` | Irodori-TTS v3 |
| `Irodori-TTS-v4-Small-GGUF/` | Irodori-TTS v4 |
| `Irodori-TTS-v4.1-Small-MF-GGUF/` | Irodori-TTS v4.1 Small MF (iOS) |
| `Irodori-TTS-v5-Small-GGUF/` | Irodori-TTS v5 Small |

`models` 文件夹的位置：

- Windows：与 `novel_viewer.exe` 同一文件夹（安装程序版本为 `%LOCALAPPDATA%\Programs\NovelViewer\models\`）
- macOS：`~/Library/Containers/com.endo5501.novelViewer/Data/Documents/models/`
- iPad / iPhone："文件"App 中的"我的 iPad"/"我的 iPhone"> NovelViewer > `models`

### LLM（Ollama）设置

1. 下载 Ollama
2. 下载所需模型：
```bash
ollama pull gemma4:e4b
```
3. 在 NovelViewer 的设置界面中，将 LLM 提供者设为 `Ollama`，端点 URL 设为 `http://localhost:11434`，模型名称设为已下载的模型名（如 `gemma4:e4b`）

## 开发

### 前提条件

- [FVM](https://fvm.app/)（Flutter 版本管理）
- Flutter stable 频道（通过 FVM 管理）
- Visual Studio 2022（Windows）
- Vulkan SDK（Windows）

### 环境搭建

```bash
# 克隆仓库
git clone --recursive git@github.com:endo5501/NovelViewer.git
cd NovelViewer

# 设置 Flutter SDK（通过 FVM）
fvm install

# 获取依赖包
fvm flutter pub get
```

### 环境搭建：AI

请准备 Claude Code / Codex 等编程代理。

```bash
# OpenSpec
npm install -g @fission-ai/openspec@latest

# Codex CLI
npm i -g @openai/codex

# superpowers（在 Claude Code 中）
/plugin marketplace add obra/superpowers-marketplace
/plugin install superpowers@superpowers-marketplace
```

### 构建与运行

```bash
# 在 macOS 上运行
fvm flutter run -d macos

# macOS Release 构建
scripts/build_lame_macos.sh
scripts/build_piper_macos.sh
# Irodori-TTS 使用的 speech.cpp
scripts/build_speech_macos.sh
# 嵌入 commit 哈希，使故障报告能够指明构建来源
#（直接运行 fvm flutter build macos 也可以，但报告会显示 "commit unknown"）
scripts/build_app.sh macos

# Windows Release 构建
scripts/build_lame_windows.bat
scripts/build_piper_windows.bat
# Irodori-TTS 使用的 speech.cpp（需要 Vulkan SDK）
scripts/build_speech_windows.bat
# 与 macOS 相同，嵌入 commit 哈希
scripts\build_app.bat windows
```

### 测试

```bash
# 运行所有测试
fvm flutter test

# 运行特定测试文件
fvm flutter test test/features/text_download/narou_site_test.dart
```

### 代码检查

项目使用 `flutter_lints` 包进行静态分析。修改代码后请运行代码检查以确认没有问题。

```bash
# 运行静态分析
fvm flutter analyze
```

检查规则在 `analysis_options.yaml` 中配置。

### 发布

发布请使用附带的脚本。它会一次性完成更新 `pubspec.yaml` 版本、提交、打标签并推送，从而避免忘记更新版本号。

```powershell
# Windows (PowerShell)
scripts\release.ps1 1.2.0
```

```bash
# macOS / Linux / Git Bash
scripts/release.sh 1.2.0
```

脚本在执行前会校验：参数为 `X.Y.Z` 格式、工作区干净、当前在 `main` 分支、标签 `v1.2.0` 尚未使用、版本号未回退。全部满足后，才会将 `pubspec.yaml` 更新为 `1.2.0+(构建号+1)`，提交、打标签 `v1.2.0` 并推送。推送标签后，GitHub Actions 会自动构建并发布 Windows 版本。

> **版本不一致的双重防护：** 发布版本由 git 标签和 `pubspec.yaml` 双方共同决定。若只打标签而忘记更新 `pubspec.yaml`，应用会报告旧版本，更新通知将出错。为此：(1) 上述脚本在推送前使两者保持一致；(2) GitHub Actions 也会在构建前运行 `scripts/verify_release_version.sh` 校验标签与 `pubspec.yaml` 是否一致，不一致则发布失败。请避免手动 `git tag`。

每个发布会附带以下 4 个文件：

- `novel_viewer-setup-v*.exe` — Windows 安装程序（推荐，适合长期使用）
- `novel_viewer-setup-v*.exe.sha256` — 安装程序的 SHA256 哈希
- `novel_viewer-windows-x64-v*.zip` — 便携版（解压即用）
- `novel_viewer-windows-x64-v*.zip.sha256` — ZIP 的 SHA256 哈希

## Windows 安装

### 安装程序（推荐）

如果希望"稳定地长期使用"，请选择安装程序版本。

1. 从 GitHub Releases 下载 `novel_viewer-setup-v*.exe`
2. 运行（安装到 `%LOCALAPPDATA%\Programs\NovelViewer\`，无需 UAC）
3. 从开始菜单启动

**关于 SmartScreen 警告：** 当前安装程序未签名，首次启动时 Windows 会显示"Windows 已保护你的电脑"。请点击"详细信息"→"仍要运行"以继续（代码签名计划在未来支持）。

**用户数据位置：** 用户创建的数据保存在以下路径（均位于安装根目录 `%LOCALAPPDATA%\Programs\NovelViewer\` 之下）：

- `NovelViewer\` — 小说文本、书签、阅读进度
- `novel_metadata.db` — 小说元数据数据库
- `models\` — TTS 模型（用于语音合成，体积较大）
- `voices\` — 参考音频

安装程序只放置 Flutter 构建产物（`novel_viewer.exe`、各类 DLL、`data\` 子目录、许可证文件），不会触及上述用户数据。

- 覆盖安装（升级）：用户数据保留
- 卸载：用户数据保留（如需删除，请手动删除上述各路径）

### 便携版（ZIP）

用于动作确认、特定用途或多环境并行运行时，请使用 ZIP 版本。

1. 从 GitHub Releases 下载 `novel_viewer-windows-x64-v*.zip`
2. 解压到任意文件夹
3. 运行 `novel_viewer.exe`

数据保存在解压后的可执行文件旁，与安装程序版本结构相同（`NovelViewer\`、`novel_metadata.db`、`models\`、`voices\`）。整个文件夹复制到其他位置即可连同数据一起克隆环境。

## 故障排除

### Piper TTS 无法播放语音（合成失败）

Piper 模型按已在内置推理引擎上验证过的修订版固定分发。如果磁盘上的模型与该修订版不一致，应用会在开始朗读时以及在设置界面中提示重新下载，请在设置界面重新下载 Piper 模型。

如果仍然合成失败，请按以下步骤替换模型：

1. 手动删除 `models/piper/` 下的模型文件（`*.onnx` / `*.onnx.json` / `.piper_models_complete`）。**无需**删除 `open_jtalk_dic/`。
2. 在应用的设置界面重新下载 Piper 模型。

## 技术栈

- **框架**：Flutter (Dart)
- **状态管理**：Riverpod
- **数据库**：SQLite (sqflite / sqflite_common_ffi)
- **设置持久化**：SharedPreferences
- **HTTP 通信**：http 包
- **HTML 解析**：html 包
- **语音合成**：speech.cpp (Irodori-TTS) / piper-plus
- **MP3 输出**：lame
