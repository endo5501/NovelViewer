# ![](macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_32.png) NovelViewer

**日本語** | [English](README_en.md) | [中文](README_zh.md)

Web小説サイトから小説をダウンロードし、ローカルで閲覧するためのノベルビューア

## 対応プラットフォーム

- macOS
- Windows
- iPad / iPhone（iPhone は縦向きのみ。詳細は [docs/ios.md](docs/ios.md)）
- Linux(未確認)

## 機能

- **横書き/縦書き表示切り替え**: 設定から表示モードを切り替え可能
- **ダウンロード元を開く**: 小説フォルダのメニュー（右クリック、iPad / iPhone は長押し。開いている小説はファイルブラウザ上部の「…」ボタン）で、どのサイトの小説かを確かめ、作品のページをブラウザで開く（Web 記事のコレクションは対象外）
- **読んでいる話をサイトで開く**: カクヨム・なろう・ハーメルンの小説で、読んでいる話のページをブラウザで開き、応援や評価を自分のアカウントで送れる
  - 画面上部のボタン（幅の狭い画面では「…」メニューの「この話をサイトで開く」）から、どの話でも開けます。
  - ダウンロード済みの最後の話の末尾でさらに先へ送ると、ページを開くボタンが出ます。
  - どの話のページか確実にわからないときは、作品のページを開きます。アプリからサイトへ閲覧や応援を送ることはありません。
- **テキスト検索**: ライブラリ内の全テキストを横断検索
- **ブックマーク**: ブックマークの登録・解除 
- **LLM要約**: 指定した単語をネタばれあり/なしを指定して確認可能  
(Ollama / OpenAI互換API / オンデバイス (Apple、macOS・iPad・iPhone) に対応)
- **音声読み上げ**: 指定したリファレンス音声を使った読み上げ/読み上げテキストの編集
  - 文字を選択していればその文から、選択していなければ画面に見えている最初の文から始まります。停止した文がまだ画面に見えているときは、その文から再開します。
  - 先頭から聴き直すには、話の先頭まで戻ってから再生します。
  - 途中から始めた話は、それより前の音声が作られず「一部生成」のまま残ることがあります。前半もそろえるには一括生成を使ってください。
- **読み上げ音声の一括生成**: 小説フォルダのメニュー（右クリック、iPad / iPhone は長押し。開いている小説はファイルブラウザ上部の「…」ボタン）の「読み上げ音声の一括生成」から、複数の話の音声をまとめて生成
  - 話は個別のほか、「今読んでいる話から選ぶ」（話数を指定）と「未生成をすべて選ぶ」で選べます。
  - 途中で中断しても生成済みの文は残り、同じ話をもう一度選ぶと続きから生成します。
  - 本文が変わった話（「本文が違う」）は個別に選んだときだけ作り直します。古い音声と文ごとの編集内容は失われます。
  - 生成中は画面を開いたままにします。PC の自動スリープは抑止しますが、ノート PC は電源につないでください。
  - 容量の目安は、48 kHz のモデル（Irodori-TTS）で音声 10 分あたり約 58 MB です。
- **再生速度**: 読み上げの再生中や一時停止中に出る速度ボタン（`1.0x`）から、1.0 / 1.25 / 1.5 / 1.75 / 2.0 倍を選べます。声の高さは変わりません
  - 生成済みの音声にもそのまま効き、作り直しは要りません。選んだ速度は全小説共通で、次回の起動後も続きます。
  - Piper の設定の「速度 (lengthScale)」は別のもので、音声を作るときの話す速さです。生成済みの音声には効きません。両方を変えると、効果は掛け合わさります。
  - MP3 の書き出し、Google ドライブへの受け渡し、編集画面の試聴は、元の速さのままです。
- **次の話への連続再生**: 設定 > 読み上げ の「次の話を続けて再生」をオンにすると、話の終わりから次の話へ続けて再生（初期値はオフ）。進むのは音声が全文揃っている話だけで、揃っていない話の手前で止まります。続けて聴く前に、一括生成の一覧で「完了」になっていることを確かめてください。iPad / iPhone では、画面をロックしたままの再生と、ロック画面・イヤホン・車のボタンでの前後の話への移動もできます（[詳細](docs/ios.md#読み上げ)）
- **URL スキームからの登録**: `novelviewer://download?url=...` を開くと、その URL 入りでダウンロードダイアログが開く(macOS / iPad / iPhone)

![閲覧画面](images/view3.png)

![編集画面](images/view2.png)

表示幅が狭い画面（iPhone、iPad の縦向き、800pt 未満に縮めたウィンドウ）でのレイアウトと、タッチでコンテキストメニューを開く方法は [docs/ios.md](docs/ios.md#狭い画面でのレイアウト) を参照してください。

## インストール（Windows）

### インストーラ版（推奨）

「腰を据えて長期運用する」用途にはインストーラ版を推奨します。

1. GitHub Releasesから `novel_viewer-setup-v*.exe` をダウンロード
2. 実行（インストール先は `%LOCALAPPDATA%\Programs\NovelViewer\`、UAC不要）
3. スタートメニューから起動

**SmartScreen警告について:** 現状はインストーラに署名していないため、初回起動時に「WindowsによってPCが保護されました」と表示されます。「詳細情報」→「実行」を押して進めてください（コード署名は将来対応予定）。

**ユーザデータの保存場所:** ユーザが作成するデータは以下のパス（いずれもインストール先 = `%LOCALAPPDATA%\Programs\NovelViewer\` の直下）に保存されます。

- `NovelViewer\` — 小説テキスト・ブックマーク・読書進捗
- `novel_metadata.db` — 小説メタデータDB
- `models\` — TTSモデル（音声合成用、大容量）
- `voices\` — リファレンス音声

インストーラは Flutter のビルド成果物（`novel_viewer.exe`、各種DLL、`data\` サブツリー、ライセンス類）のみを配置し、上記ユーザデータには一切触りません。

- 上書きインストール（バージョンアップ）: ユーザデータは保持されます
- アンインストール: ユーザデータは残ります（明示的に消したい場合は上記の各パスを手動削除してください）

### ポータブル版（ZIP）

動作確認・特定用途・複数環境の並行運用には ZIP 版を使用してください。

1. GitHub Releasesから `novel_viewer-windows-x64-v*.zip` をダウンロード
2. 任意のフォルダに解凍
3. `novel_viewer.exe` を実行

データはZIPを展開したフォルダの直下（上記4箇所と同じ構造で `NovelViewer\`、`novel_metadata.db`、`models\`、`voices\`）に保存されます。フォルダごと別の場所にコピーすれば、データ込みで複製可能です。

## 使い方

### 読み上げエンジン

エンジンは 2 つあり、設定 > 読み上げ で選びます。モデルは同じ画面からダウンロードします。

| エンジン | 向いている環境 | 特徴 |
|---|---|---|
| Irodori-TTS（v5 Small PDD 4step、約 1.8 GB） | GPU のある PC・Mac、iPad / iPhone | 参照音声の声で読む。文ごとのメモで話し方を指示できる |
| Piper | GPU の無い PC を含むすべての環境 | CPU だけで速く動く。参照音声は使えない |

既定は、macOS と Windows では Irodori-TTS、iPad / iPhone では Piper です。GPU の無い PC では Irodori-TTS の生成に時間がかかるので、Piper を選んでください。どちらも日本語の読み上げ用です。

#### 廃止した機能

次の機能は無くなりました。

- Qwen3-TTS と、そのモデルの大きさ・読み上げ言語の設定。Qwen3-TTS を選んでいた場合は、上の既定のエンジンに切り替わります
- Irodori-TTS のほかのモデル（v3 / v4 / v4.1 Small MF / v5 Small）と、モデルの選択・ガイダンス・推論ステップ数の設定。Irodori-TTS を別のモデルで使っていた場合は、モデルをダウンロードし直してください

作成済みの音声、参照音声、辞書、メモはそのまま使えます。

#### 古いモデルを消す

以前の版でダウンロードしたモデルは自動では消えません。もう使われないので、`models` フォルダの中の次のフォルダは消して構いません。

| フォルダ | 以前の用途 |
|---|---|
| `0.6b/` | Qwen3-TTS |
| `1.7b/` | Qwen3-TTS |
| `Irodori-TTS-600M-v3-VoiceDesign-GGUF/` | Irodori-TTS v3 |
| `Irodori-TTS-v4-Small-GGUF/` | Irodori-TTS v4 |
| `Irodori-TTS-v4.1-Small-MF-GGUF/` | Irodori-TTS v4.1 Small MF (iOS) |
| `Irodori-TTS-v5-Small-GGUF/` | Irodori-TTS v5 Small |

`models` フォルダの場所は次のとおりです。

- Windows: `novel_viewer.exe` と同じフォルダ（インストーラ版は `%LOCALAPPDATA%\Programs\NovelViewer\models\`）
- macOS: `~/Library/Containers/com.endo5501.novelViewer/Data/Documents/models/`
- iPad / iPhone: Files アプリの「この iPad 内」/「この iPhone 内」> NovelViewer > `models`

### LLM(Ollama)設定

1. Ollamaをダウンロード
2. 以下のように、使用したいモデルをダウンロード
```bash
ollama pull gemma4:e4b
```
3. NovelVeiwerの設定画面にてLLMプロバイダを`Ollama`、エンドポイントURLに`http://localhost:11434`、モデル名にダウンロードしたモデル名(上記の場合、`gemma4:e4b`)を設定

iPad / iPhone から PC 上の Ollama に接続する場合は [docs/ios.md](docs/ios.md#llm-要約) を参照してください。

### LLM(オンデバイス)設定

macOS / iPad / iPhone では、Apple のオンデバイス AI モデルでも要約できます。サーバは不要で、本文は端末の外に送られません。

1. Apple Intelligence に対応した端末で、システム設定から Apple Intelligence を有効にする
2. NovelViewerの設定画面にてLLMプロバイダを`オンデバイス (Apple)`に設定

Apple Intelligence が無効な場合やモデルの準備中は、選択肢が選べない状態で理由が表示されます。非対応の端末・OS では選択肢自体が表示されません。

### URL スキームでダウンロードを依頼する

`novelviewer://download?url=<URL をパーセントエンコードしたもの>` を開くと、その URL が入力された状態でダウンロードダイアログが開きます。開始ボタンを押すまでダウンロードは始まりません。任意のページがこのスキームを叩けるため、確認を経ずにダウンロードすることはありません。

```bash
# macOS での例
open "novelviewer://download?url=https%3A%2F%2Fncode.syosetu.com%2Fn9669bk%2F"
```

対応は **macOS と iOS（iPad / iPhone）のみ**です。Windows と Linux にはスキームを登録していません。Windows はスキーム起動が既存プロセスとは別のプロセスを立ち上げるため、同じ SQLite ファイルを 2 つのプロセスが掴みます。単一インスタンス化を先に片付ける必要があり、別の変更として扱います。

登録が効いているかの手動確認手順は [docs/verify-url-scheme.md](docs/verify-url-scheme.md) にあります。

iPad / iPhone では Safari の共有シートからこのスキームを呼び出せます。手順は [docs/ios.md](docs/ios.md#共有シートから登録する) を参照してください。

## トラブルシューティング

### Piper TTS で音声が再生されない（合成に失敗する）

Piper モデルは、同梱の推論エンジンで動作確認したリビジョンに固定して配布しています。端末に残っているモデルが固定リビジョンと違う場合、アプリは読み上げ開始時と設定画面で再ダウンロードを促すので、設定画面から Piper モデルを再ダウンロードしてください。

それでも合成に失敗する場合は、次の手順でモデルを入れ替えてください:

1. `models/piper/` 内のモデルファイルを手動削除する（`*.onnx` / `*.onnx.json` / `.piper_models_complete`）。`open_jtalk_dic/` は削除不要です。
2. アプリの設定画面から Piper モデルを再ダウンロードする。

## 開発

### 前提条件

- [FVM](https://fvm.app/) (Flutter Version Management)
- Flutter stable channel（FVM経由で管理）
- Visual Studio 2022 (Windows)
- Vulkan SDK (Windows)

### セットアップ

```bash
# リポジトリをクローン
git clone --recursive git@github.com:endo5501/NovelViewer.git
cd NovelViewer

# Flutter SDKのセットアップ（FVM経由）
fvm install

# 依存パッケージの取得
fvm flutter pub get
```

### セットアップ:AI

Claude Code/Codex等コーディングエージェントを準備してください

```bash
# OpenSpec
npm install -g @fission-ai/openspec@latest
openspec init
openspec config profile
# Codex CLI
npm i -g @openai/codex

# superpowers (in Claude Code)
/plugin marketplace add obra/superpowers-marketplace
/plugin install superpowers@superpowers-marketplace

# Codex plugin for Claude Code
/plugin marketplace add openai/codex-plugin-cc
/plugin install codex@openai-codex
/reload-plugins
/codex:setup
```

### ビルド・実行

```bash
# macOSで実行
fvm flutter run -d macos
```

#### macOS向けReleaseビルド

```bash
scripts/build_lame_macos.sh
scripts/build_piper_macos.sh
# Irodori-TTS の実行系（speech.cpp）。検証は scripts/test/verify_speech_macos.sh
scripts/build_speech_macos.sh
# commit ハッシュを埋め込み、障害レポートの app version に載せる
# （素の fvm flutter build macos でも動くが、レポートは commit unknown になる）
scripts/build_app.sh macos
```

#### Windows向けReleaseビルド

```bat
scripts/build_lame_windows.bat
scripts/build_piper_windows.bat
rem Irodori-TTS の実行系（speech.cpp）。Vulkan SDK が要る
scripts/build_speech_windows.bat
rem commit ハッシュの埋め込みは macOS と同じ
scripts\build_app.bat windows
```

#### piper-plus サブモジュールの参照先を切り替えた後（既存の clone）

`third_party/piper-plus` はフォーク（`endo5501/piper-plus`）から本家（`ayutaz/piper-plus` v2.0.2）に切り替えました。切り替え前に clone した作業ツリーでは、古い URL と古いビルドの成果物が残っているため、一度だけ次を実行してからビルドしてください。

```bash
git submodule sync --recursive
git submodule update --init third_party/piper-plus
rm -rf third_party/piper-plus/build          # 旧版の CMake キャッシュを捨てる
rm -rf build/macos/Build/Products/*/novel_viewer.app   # macOS: 旧 libpiper_tts_ffi.dylib を同梱した .app を捨てる
```

ネイティブライブラリ名は `libpiper_plus.dylib` / `piper_plus.dll` に変わりました（旧 `libpiper_tts_ffi.dylib` / `piper_tts_ffi.dll` はビルドスクリプトが削除します）。

#### iPad / iPhone向けビルド

前提条件（Xcode の iOS platform component、署名設定など）とインストール手順は [docs/ios.md](docs/ios.md#ビルドとインストール) を参照してください。

```bash
scripts/build_app.sh ios --release
```

### テスト

```bash
# 全テストを実行
fvm flutter test

# 特定のテストファイルを実行
fvm flutter test test/features/text_download/narou_site_test.dart

# ビルド成果物とリポジトリ root の flutter_*.log を一括削除
scripts/clean.sh   # macOS/Linux
scripts\clean.bat  # Windows
```

### フォーマッタ

Dart 標準の `dart format` に統一しています。コード修正後はフォーマットを実行してください。

```bash
# リポジトリ全体を整形（対象は lib/ と test/ の .dart のみ）
fvm dart format .

# 整形せずに差分の有無だけ確認（未整形なら終了コード 1）
fvm dart format --output=none --set-exit-if-changed .
```

設定ファイルはありません。行長などは `dart format` の既定に従います。

リポジトリ全体を整形したコミットは `.git-blame-ignore-revs` に登録してあります。
`git blame` から除外するには一度だけ次を設定してください（GitHub 上では自動で適用されます）。

```bash
git config blame.ignoreRevsFile .git-blame-ignore-revs
```

`dart format` は 1 行に収まっていた `if` 文を折り返すことがあり、その結果
`curly_braces_in_flow_control_structures` に該当する場合があります。整形後は
リンターも実行してください。

### リンター

`flutter_lints` パッケージによる静的解析を導入しています。コード修正後はリンターを実行して問題がないことを確認してください。

```bash
# 静的解析を実行
fvm flutter analyze
```

リントルールは `analysis_options.yaml` で設定されています。

### リリース

リリースは付属のスクリプトで行います。`pubspec.yaml` の version 更新・commit・タグ付け・push を一括で実行し、更新忘れを防ぎます。

```powershell
# Windows (PowerShell)
scripts\release.ps1 1.2.0
```

```bash
# macOS / Linux / Git Bash
scripts/release.sh 1.2.0
```

スクリプトは実行前に「引数が `X.Y.Z` 形式 / 作業ツリーがclean / `main` ブランチ / タグ `v1.2.0` が未使用 / バージョンが後退していない」ことを検証し、すべて満たす場合のみ `pubspec.yaml` を `1.2.0+(ビルド番号+1)` に更新してから commit・`v1.2.0` タグ付け・push します。タグが push されると GitHub ActionsがWindows版を自動ビルドし、Releaseを作成します。

> **バージョン不一致の二段防御:** リリースのバージョンは「git タグ」と「`pubspec.yaml` の version」の双方から決まります。`pubspec.yaml` の更新を忘れてタグだけ付けると、アプリが旧バージョンを名乗り更新通知が壊れます。これを防ぐため、(1) 上記スクリプトが push 前に両者を揃え、(2) GitHub Actions 側でもビルド前に `scripts/verify_release_version.sh` でタグと `pubspec.yaml` の一致を検証し、不一致なら Release を作成せず失敗します。手動で `git tag` する運用は避けてください。

各リリースには以下4ファイルが添付されます。

- `novel_viewer-setup-v*.exe` — Windowsインストーラ（推奨、長期運用向け）
- `novel_viewer-setup-v*.exe.sha256` — インストーラのSHA256ハッシュ
- `novel_viewer-windows-x64-v*.zip` — ポータブル版（解凍してそのまま実行）
- `novel_viewer-windows-x64-v*.zip.sha256` — ZIPのSHA256ハッシュ

#### リリースノートと更新通知

- タグは必ず `v<major>.<minor>.<patch>`（例: `v1.2.3`）形式にしてください。pre-release サフィックス（`v1.2.3-rc1` 等）が付いたタグはアプリの更新通知に表示されません（stable のみ対象）。
- GitHub Release の本文（body）は、アプリ内の更新ダイアログにそのまま表示されます。ユーザ向けの変更点を簡潔に記載してください。
- アプリは起動時に GitHub Releases の最新版を確認し、新しい stable バージョンがあればAppBarに更新バッジを表示します（自動チェックは24時間に1回、設定画面でOFFにできます）。
  - **インストーラ版**: 更新ダイアログから「更新する」を押すと、アプリ内でインストーラをダウンロード→SHA256検証→サイレント実行→新バージョンで再起動します。
  - **ポータブル版（ZIP）**: 「リリースページを開く」のみ提示されます（自動ダウンロードは行いません）。

> **注意（v1.0.0 からの初回更新）:** アプリ内自動更新は v1.0.0 では未搭載です。v1.0.0 を使っている場合、最初の1回は手動でインストーラ版をダウンロードしてアップデートしてください。それ以降のバージョンからは自動更新が有効になります。

## 技術スタック

- **フレームワーク**: Flutter (Dart)
- **状態管理**: Riverpod
- **データベース**: SQLite (sqflite / sqflite_common_ffi)
- **設定永続化**: SharedPreferences
- **HTTP通信**: http パッケージ
- **HTMLパース**: html パッケージ
- **音声読み上げ**: speech.cpp (Irodori-TTS) / piper-plus
- **MP3出力**: lame
