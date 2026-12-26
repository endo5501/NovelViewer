# iOS 版（iPad / iPhone）

iOS 版は iPad と iPhone で動き、小説ビューア、LLM 要約、Piper と Irodori-TTS による読み上げを提供します。配布経路は無く、各自でビルドして実機にインストールします。

iPhone では縦向きだけで動きます。端末を横に倒しても画面は回転しません。横向きの iPhone（幅 852pt・高さ約 393pt）では、幅の判定で検索結果を横に並べるレイアウトになりますが、その高さでは本文がほとんど残らないためです。iPad は 4 方向すべてに回転します。

- [提供する機能・しない機能](#提供する機能しない機能)
- [LLM 要約](#llm-要約)
- [読み上げ](#読み上げ)
- [ビルドとインストール](#ビルドとインストール)
- [ライブラリの場所](#ライブラリの場所)
- [共有シートから登録する](#共有シートから登録する)
- [狭い画面でのレイアウト](#狭い画面でのレイアウト)
- [読書進捗の同期での端末名](#読書進捗の同期での端末名)
- [コンテキストメニューをタッチで開く](#コンテキストメニューをタッチで開く)

## 提供する機能・しない機能

デスクトップ版にある次の機能は UI ごと表示されません。

| 機能 | iOS で提供しない理由 |
| --- | --- |
| 読み上げエンジン Qwen3-TTS | iOS 向けのライブラリが無い。エンジンの選択欄には Piper と Irodori-TTS だけが出る |
| Irodori-TTS の v3 / v4 とガイダンスの調整 | デスクトップの audio.cpp 版のモデルは、iOS でアプリが使えるメモリに収まらない。iOS では speech.cpp で動く v4.1 Small MF（F16）だけを使う。このモデルはガイダンスと推論ステップ数を自身で扱うので、調整用のスライダーは出ない |
| 参照音声の録音・ドラッグ＆ドロップ・フォルダを開くボタン | マイクの経路は未確認で、ドロップのプラグインは iOS に無い。参照音声は、ファイルを選ぶボタンか Files アプリで追加する（[下記](#読み上げ)） |
| MP3 書き出し | iOS では未確認。iOS 向けの LAME（[下記](#7-mp3-の参照音声lame)）は、参照音声の MP3 を読むためだけに組み込んでいる |
| アプリ内の更新確認 | 配布経路が無く、更新は下記の手順でビルドし直して入れ替える |

外付けキーボードを接続した場合、ショートカットの既定修飾キーは macOS と同じ ⌘ です。

## LLM 要約

デスクトップ版と同じく、次のプロバイダを設定画面から選べます。

| プロバイダ | 接続先 |
| --- | --- |
| Ollama / OpenAI互換API | 同じネットワーク上の PC などで動かしている LLM サーバ |
| オンデバイス (Apple) | 端末内の Apple のオンデバイス AI モデル。サーバ不要で、本文は端末の外に送られない |

**LLM サーバに接続する場合:** 既定のエンドポイント `http://localhost:11434` は iPad / iPhone 自身を指すため、サーバを動かしている PC のアドレス（例: `http://192.168.1.100:11434`）に書き換えてください。初回接続時に「ローカルネットワーク上のデバイスの検出と接続」の許可を求められるので、許可してください。拒否した場合は端末の設定アプリ > プライバシーとセキュリティ > ローカルネットワークから変更できます。Ollama は既定で PC 自身からの接続しか受け付けないため、PC 側で `OLLAMA_HOST=0.0.0.0` を設定して起動する必要があります。

**オンデバイスを使う場合:** Apple Intelligence に対応した端末（iPhone 16 など）で、設定アプリから Apple Intelligence を有効にしてください。無効な場合やモデルの準備中は、選択肢が選べない状態で理由が表示されます。非対応の端末・OS では選択肢自体が表示されません。

**オンデバイスモデルの計測テスト:** iPhone 16（iOS 27.0.1）のモデルは、スキーマ制約付きで答えるとき、要約を書いたあと文字列を `」}` で閉じたつもりになり、そのまま応答上限まで書き続けることがあります（macOS 27.0.1 と iPadOS 26.6.2 では起きません）。`integration_test/on_device_llm_runaway_test.dart` は、この不具合が出た最終要約のプロンプトを、アプリと同じプラグイン経由で端末のモデルに渡します。そして、制約付き（5回）・スキーマなし（greedy / 既定のサンプリング）・アプリのクライアント経由のそれぞれについて、回答の先頭と末尾、長さ、暴走したかどうか、所要時間を記録します。Apple Intelligence が有効な端末が必要です。実機の前提（Rosetta、ローカルネットワークの許可、profile ビルド）は、Piper の合成テスト（[5. 読み上げ（TTS）のネイティブライブラリ](#5-読み上げttsのネイティブライブラリ)）と同じです。

```bash
# 実機（profile ビルドの drive を scripts/measure_ios.sh が実行する）
scripts/measure_ios.sh integration_test/on_device_llm_runaway_test.dart -d <デバイス ID>

# macOS（比較用）
fvm flutter drive --driver=test_driver/integration_test.dart \
  --target=integration_test/on_device_llm_runaway_test.dart -d macos
```

- 結果はホストの `build/integration_response_data.json` に出力されます。実行ごとに上書きされるので、残す場合はコピーしてください。これまでの結果は `openspec/changes/on-device-retry-runaway/measurements/`（アーカイブ後は `openspec/changes/archive/` の下）にあります。
- 実機の計測は、普段使いのアプリとは別の計測用のアプリ（NV Measure）で動くので、小説や設定には触れません。詳しくは[8. 計測用のアプリ](#8-計測用のアプリ)を参照してください。

解析結果は小説フォルダ内のデータベースに保存され、左カラムの「解析履歴」タブから一覧できます。デスクトップで作成した解析結果も、小説フォルダごと持ち込めば同様に参照できます。本文中の解析済みの語にポインタを合わせてポップアップで内容を読む操作は、トラックパッド（Magic Keyboard など）を接続している場合に限られます。

## 読み上げ

読み上げのエンジンは Piper と Irodori-TTS から選べます。使えるのは、生成・再生・一時停止・停止、編集ダイアログでの区間ごとの再生と再生成、生成した音声の削除、読み上げ辞書です。

1. 設定 > 読み上げ で、エンジンを選んでモデルをダウンロードする（初回のみ）
   - Piper: モデルと OpenJTalk 辞書
   - Irodori-TTS: v4.1 Small MF（F16、約 1.9GB）。ダウンロードの後、サイズと SHA-256 で照合します
2. 本文を開き、右下の読み上げボタンを押す

**Irodori-TTS の参照音声（声のクローン）:** 参照音声の欄の「＋」ボタンでファイルを選ぶか、Files アプリで、ライブラリのフォルダ（`Documents/NovelViewer/`）と同じ階層にある `voices` フォルダに WAV か MP3 を置き、更新ボタンを押します。MP3 は読み上げを始めるたびに一時的な WAV に変換してから使います。それには LAME のライブラリが要ります（[下記](#7-mp3-の参照音声lame)）。入れずにビルドしたアプリでは、MP3 を選ぶと読み上げがエラーになり、WAV はそのまま使えます。参照音声を選ばないと、声はモデルが選びます。区間ごとのメモは、声の説明（キャプション）として使われます。

**Irodori-TTS の待ち時間:** 再生を始めるたびにモデルを読み込むので、最初の音が出るまで 10 秒ほどかかります。長い文は読点で区切って合成し、つなぎ目に短い間を入れます。

**まとめて生成する:** 小説フォルダを長押しして「読み上げ音声の一括生成」を選ぶと、複数の話の音声を続けて生成できます。

- 話は個別のほか、「今読んでいる話から選ぶ」（話数を指定。初めは 10）と「未生成をすべて選ぶ」で選べます。
- 生成はアプリが前面にいるあいだだけ進みます。別のアプリに切り替えたり画面をロックしたりすると止まり、戻ると自動で続きから再開します。
- 生成中は画面が自動でロックされません。時間がかかるので、電源につないでください。
- 中断しても生成済みの文は残ります。同じ話をもう一度選ぶと続きから生成します。
- 容量の目安は、Irodori-TTS（48 kHz）で音声 10 分あたり約 58 MB です。

**画面を消して聴く:** 生成済みの音声は、画面をロックしても、別のアプリに切り替えても、話の終わりまで再生が続きます。消音スイッチの影響は受けません。

- 先に、上の「読み上げ音声の一括生成」で、話の全文の音声を作っておいてください。アプリが前面に無いあいだは音声を生成しません。まだ音声の無い文に来ると、そこで一時停止します。アプリに戻って再生ボタンを押すと、その文の生成から続きます。生成中に画面をロックして生成が途中で止まった場合も、同じように一時停止し、戻ってからやり直します。
- 再生中は、ロック画面とコントロールセンターに作品名と話名が出て、そこから再生と一時停止ができます。イヤホンのボタンでも操作できます。前後の文への移動、早送り、再生位置の表示はありません。再生速度は、アプリの速度ボタンで選んだものがロック中や次の話でも続きます。ロック画面からは変えられません。
- 「次のトラック」で次の話の冒頭へ、「前のトラック」で今の話の冒頭へ移ります。冒頭から3秒以内に「前のトラック」を押すと、前の話の冒頭へ移ります。ロック画面、コントロールセンターのほか、イヤホンや車のボタンでも同じです。移れるのは音声がすべて揃った話だけで、揃っていない話へ移ろうとしても今の再生が続きます。この操作は、下の「次の話を続けて再生」がオフでも使えます。早送りの信号を送るボタンには対応していません。
- 電話がかかってきたときやイヤホンを外したときは一時停止します。電話が終わると、iOS が再開を許した場合は自動で続きを再生します。再開しない場合は、再生ボタンで同じところから続けられます。
- ナビの音声案内が流れるあいだも読み上げは止まらず、案内の音が重なります。
- 設定 > 読み上げ の「次の話を続けて再生」をオンにすると、話の終わりから次の話へ続けて再生します。初期値はオフで、オフのときは話の終わりで止まります。
- 次の話へ進むのは、その話の音声が全文揃っているときだけです。1文でも欠けている話や、音声を作った後に本文が変わった話の手前では止まり、アプリに戻ったときに、止まった理由とその話の名前を表示します。**運転などで続けて聴くときは、出発前に「読み上げ音声の一括生成」の一覧で、聴く話がどれも「完了」になっていることを確かめてください。**
- 一時停止したまま長く置くと、iOS がアプリを終了させることがあります。その場合はロック画面から再開できないので、アプリを開き直して再生してください。

読み上げのライブラリは別にビルドしてアプリに同梱します（[下記](#5-読み上げttsのネイティブライブラリ)）。同梱していないアプリで読み上げボタンを押すと、framework（`piper_plus.framework` または `speech_cpp.framework`）がこのビルドに無いことと、ビルドの手順を示すエラーが出ます。

## ビルドとインストール

```bash
scripts/install_ios.sh
```

つながっている iPad と iPhone のすべてに、1 回のビルドでまとめてインストールします。ケーブルでつないだ端末に加え、同じネットワーク上でペアリング済みの端末も対象です。Simulator は対象外です。

- ビルドは `scripts/build_app.sh ios` で、macOS 版と同じく commit ハッシュと同期の設定を埋め込みます。
- プロビジョニングプロファイルに入っていない端末があれば、先に[その端末を登録](#2-署名設定)してから、もう一度ビルドします。
- release ビルドを上書きするので、アプリのデータは残ります。
- インストールするのは普段使いのアプリ（`com.endo5501.novelViewer`）だけです。`build/ios/iphoneos/Runner.app` が debug / profile のビルド（計測用のアプリ）なら、バックアップもインストールもせずにエラーで止まります。`--no-build` のときは、先に `scripts/build_app.sh ios` で release ビルドを作ってください。
- `--backup` を付けると、インストールの前に、端末ごとに小説・参照音声（`voices`。ある場合）・設定・データベースを `~/Backups/NovelViewer-<端末名>-<日時>/` に取り出します。読み上げのモデルは数 GB あり、アプリで取得し直せるので除きます。バックアップに失敗した端末にはインストールしません。
- `--device <端末名か UDID>` で対象を絞れます（複数回指定できます）。`--no-build` は、ビルド済みのアプリをそのまま入れます。

1 台だけに手で入れる場合は次のとおりです。デバイスの UDID は `xcrun devicectl list devices` の Identifier 列で確認できます。

```bash
scripts/build_app.sh ios --release
xcrun devicectl device install app --device <デバイスUDID> build/ios/iphoneos/Runner.app
```

ビルドには以下の準備が必要です。Xcode は 27 以降を使ってください（オンデバイス LLM プラグインが Xcode 27 の SDK にしかない `GenerationOptions(samplingMode:...)` を使うため、Xcode 26 ではコンパイルエラーになります。実行時は iOS 26 でも動きます）。

### 1. Xcode の iOS platform component

`xcodebuild -showsdks` が iOS SDK を表示していても、platform component が未導入だとビルドは `iOS ... is not installed` で失敗します。Xcode > Settings > Components から導入するか、以下を実行してください（数 GB のダウンロードが発生します）。

```bash
xcodebuild -downloadPlatform iOS
xcrun simctl list runtimes   # iOS のランタイムが列挙されれば導入済み
```

### 2. 署名設定

Team ID をリポジトリに含めないため、`ios/Flutter/Local.xcconfig`（Git 管理外）を各自で作成します。

```
DEVELOPMENT_TEAM = XXXXXXXXXX
```

Team ID は Xcode > Settings > Accounts、または `security find-identity -v -p codesigning` で確認できます。このファイルが無い状態でもビルド構成は壊れず、署名時にのみ失敗します。

無料プロビジョニング（Apple ID のみ、有料の Developer Program に未加入）でインストールしたアプリは **7 日で失効**します。失効後は Xcode から再インストールしてください。

iPhone にも同じビルド（`build/ios/iphoneos/Runner.app`）をそのままインストールできます。初めて入れる端末では、次の準備が要ります。

- 端末を Mac にケーブルでつなぎ、端末側で「このコンピュータを信頼」を選ぶ
- 端末の 設定 > プライバシーとセキュリティ > デベロッパモード をオンにする（再起動を求められます）
- 初回のインストールの後、設定 > 一般 > VPN とデバイス管理 で、自分の Apple ID の開発元を信頼する

新しい端末は、プロビジョニングプロファイルに登録されるまでインストールできません。登録されていない端末に入れると、`devicectl` が `This provisioning profile cannot be installed on this device.`（0xe8008012）で失敗します。`scripts/build_app.sh ios` は特定の端末を宛先にしないので、これだけでは新しい端末が登録されません。端末をつないだ状態で、その端末を宛先にして一度ビルドしてください。

```bash
xcodebuild -workspace ios/Runner.xcworkspace -scheme Runner -configuration Release \
  -destination 'id=<デバイスUDID>' \
  -allowProvisioningUpdates -allowProvisioningDeviceRegistration build
```

これで端末がチームに登録され、プロファイルが作り直されます。そのあと `scripts/build_app.sh ios` でビルドし直してからインストールします。プロファイルに入っている端末は `security cms -D -i build/ios/iphoneos/Runner.app/embedded.mobileprovision` の `ProvisionedDevices` で確かめられます。

### 3. debug ビルドは実機のホーム画面から起動できない

iOS 14 以降、debug ビルドは JIT を必要とするため Flutter ツール経由でしか起動できません。ホーム画面のアイコンから起動すると次のメッセージだけが表示されます。

```
In iOS 14+, debug mode Flutter apps can only be launched from Flutter tooling,
IDEs with Flutter plugins or from Xcode.
```

常用する場合は上記のとおり `--release` でビルドしてインストールしてください。開発中にホットリロードを使いたい場合は `fvm flutter run -d <デバイスUDID>` で、ツールに接続したまま起動します。このとき起動するのは計測用のアプリ（[8. 計測用のアプリ](#8-計測用のアプリ)）で、普段使いのアプリの小説は見えません。

### 4. 依存の管理方式

iOS は Swift Package Manager 単独構成です（CocoaPods は使用しません）。`ios/Podfile` は存在せず、依存は現在すべてローカルのパッケージなので、ピンのファイル（`xcshareddata/swiftpm/Package.resolved`）はありません。リモートの Swift パッケージを使うプラグインが入ると Xcode が 2 か所に作るので、両方をコミットします。macOS も同じく Swift Package Manager 単独構成で、`macos/Podfile` はありません。

### 5. 読み上げ（TTS）のネイティブライブラリ

読み上げを使うには、アプリをビルドする前に Piper エンジンのライブラリをビルドしておきます。Irodori-TTS のライブラリは[次節](#6-speechcpp-による-irodori-tts)でビルドします。読み上げを使わないなら、この手順は不要です。

```bash
scripts/build_piper_ios.sh           # ios/Frameworks/piper_plus.xcframework を生成（約 1 分）
scripts/test/verify_piper_ios.sh     # 成果物の検証
```

- 成果物（実機用と Simulator 用、約 17MB ずつ）は **Git で管理していません**。iOS で読み上げを試す場合は、チェックアウトごとに上のスクリプトを実行してください。成果物が無ければ、アプリは読み上げのライブラリを含まずにビルドされます。
- ONNX Runtime 1.20.0 を Microsoft の配布元から取得し（SHA-256 で検証）、piper-plus と一緒に 1 つの framework にリンクします。iOS 向けの ONNX Runtime は静的ライブラリとして配布されているので、単独の framework は作りません。
- Runner の Run Script フェーズ「Embed Native Frameworks」が、`ios/Frameworks/` にある xcframework をすべて `.app` に同梱して署名します。Xcode の設定を変える必要はありません。
- xcframework を外すと、次のビルドで `.app` からも取り除かれます。ただし、このフェーズが同梱したものの記録を始める前のビルド成果物には、記録がありません。そのため初回だけは、外す前に `fvm flutter clean` でビルド成果物を消してください。

**piper-plus へのパッチ:** upstream の piper-plus v2.0.2 は、iOS では OpenJTalk を無効にしてビルドされます。そのため日本語の文から音素が得られず、音声も出ません。`scripts/build_piper_ios.sh` は、サブモジュールを `git archive` で取り出したコピーに `patches/piper-plus/` のパッチを当ててからビルドします（サブモジュールは変更しません。macOS / Windows のビルドにも当てません）。同じ修正を upstream に提案する予定です（PR の文面は `openspec/changes/archive/2026-10-17-piper-ios-build/upstream-pr-draft.md`、未提出）。取り込まれたリリースにサブモジュールを上げたら、パッチを削除します。パッチが当たらなくなるとスクリプトはエラーで止まるので、そのときは upstream の対応状況を確認してください。

**合成テスト:** `integration_test/piper_ios_synthesis_test.dart` は、アプリと同じ経路で Piper を読み込み、日本語の音素化と合成を確かめて、所要時間とメモリを記録します。モデルと辞書が無ければ、アプリのダウンロード処理で取得します。

```bash
# Simulator（`xcrun simctl list devices` の UDID）
fvm flutter drive --driver=test_driver/integration_test.dart \
  --target=integration_test/piper_ios_synthesis_test.dart -d <Simulator の UDID>

# 実機（profile ビルドの drive を scripts/measure_ios.sh が実行する。`fvm flutter devices` が表示する ID を指定）
scripts/measure_ios.sh integration_test/piper_ios_synthesis_test.dart -d <デバイス ID>
```

- 実機で実行するには、Mac に Rosetta（`sudo softwareupdate --install-rosetta --agree-to-license`）と、ターミナルへのローカルネットワークの許可（システム設定 > プライバシーとセキュリティ > ローカルネットワーク）が必要です。Flutter が USB 接続に使う `iproxy` が Intel 用のバイナリのためです。
- 実機では `flutter test` は使えません。debug ビルド（JIT）は、iPadOS 26 ではデバッガ無しだと起動直後に終了します。
- 計測結果はホストの `build/integration_response_data.json` と、端末の `Documents/benchmarks/piper_ios_<日時>.json` に出力されます。
- テストは計測用のアプリ（NV Measure）として入るので、普段使いのアプリとそのデータには触れません。実機では `scripts/measure_ios.sh` が `--keep-app-running` を付けるので、計測用のアプリとモデルは次の計測のために残ります（[8. 計測用のアプリ](#8-計測用のアプリ)）。

### 6. speech.cpp による Irodori-TTS

iOS の Irodori-TTS は [speech.cpp](https://github.com/nyosegawa/speech.cpp)（`third_party/speech.cpp`）で動きます。Irodori-TTS を使うビルドでは、アプリをビルドする前にこのライブラリをビルドし、`ios/Frameworks/` に置いたままにしてください。ビューアや Piper だけなら、この手順は不要です。

```bash
scripts/build_speech_ios.sh          # ios/Frameworks/speech_cpp.xcframework を生成
scripts/test/verify_speech_ios.sh    # 成果物の検証
```

- 成果物（実機用と Simulator 用、約 8MB ずつ）は **Git で管理していません**。Apple の `Speech.framework` と取り違えないよう、上流の `libspeech` を `speech_cpp` という名前の framework にしています。
- 同梱は Piper と同じく「Embed Native Frameworks」フェーズが行います。Xcode の設定を変える必要はありません。

**計測テスト:** 次の計測テストは、アプリに組み込む前に、メモリと速度が足りるかを確かめるために作ったものです。 `integration_test/speech_cpp_ios_test.dart` は、Irodori-TTS v4.1 Small MF を GPU で読み込み、参照音声つきで中程度の文（51字）・125字の文・中程度の文の10回連続を合成し、別スレッドからの中断も確かめます。各段階のメモリの余裕と所要時間を記録し、事前に決めた基準（完走、メモリの余裕 512 MiB 以上、125字の文の RTF 1.0 未満）で合否を判定します。モデルは固定したリビジョンから取得し、サイズと SHA-256 で照合します。

量子化は `--dart-define=SPEECH_CPP_VARIANT=` で1つずつ選び、`q4_k` → `q8_0` → `f16` の順に実行します。1回の実行で1つだけ計測するのは、ピークメモリがプロセスの中で前の計測に引きずられないようにするためです。小さいものから実行すれば、大きいものがメモリ不足で強制終了されても、それまでの結果は残ります。

```bash
scripts/measure_ios.sh integration_test/speech_cpp_ios_test.dart \
  -d <デバイス ID> --dart-define=SPEECH_CPP_VARIANT=q4_k
```

- 実機の前提（Rosetta、ローカルネットワークの許可、profile ビルド）は Piper の合成テストと同じです。
- 結果はホストの `build/integration_response_data.json` に出力されます。実行ごとに上書きされるので、量子化ごとに別名でコピーしてください。端末の計測用のアプリの `Documents/benchmarks/` にも、レポートと、参照音声と各文の WAV が保存されます。`--keep-app-running` を付けていれば、計測用のアプリと一緒に端末に残ります。
- モデル（Q4_K 約 0.9GB、Q8_0 約 1.2GB、F16 約 1.9GB）は、計測用のアプリの `Documents/models/speech-cpp/` へ取得されます。すでにあってサイズが合えば取得せず、SHA-256 の照合だけを行います。
- v5 Small は `SPEECH_CPP_VARIANT=v5_q8_0` で計測します（Q8_0 約 1.7GB、`Documents/models/speech-cpp/Irodori-TTS-v5-Small/` に取得）。アプリの既定値と同じく、step 数 40 と、参照音声があるときは speaker の scale 5.0 を渡します。判定の基準は v4.1 MF と同じです。
- v5 Small PDD 4step（DeNA の蒸留版）は `SPEECH_CPP_VARIANT=v5_pdd4_q8_0` で計測します（Q8_0 約 1.8GB、`Documents/models/speech-cpp/Irodori-TTS-v5-Small-PDD-4step/` に取得）。アプリと同じく `codec_decoder` に `w768-48k` を渡し、step 数とガイダンスのスケールは渡しません（PDD は受け付けません）。判定の基準は v4.1 MF と同じです。レポートの `codec_decoder` にデコーダの名前が載ります。
- 実機は USB でつないでください。iOS 27 のワイヤレス接続では、`flutter drive` が端末のテストに接続できず（HTTP 403 で再試行を繰り返す）、計測が始まりませんでした。

**計測結果（2026-12-11、iPad mini A17 Pro、iPadOS 27.2、speech.cpp 0.15.0）:**

| モデル | 読み込み | 余裕の最小値 | ピーク常駐 | 中程度の文（51字） | 125字の文 | 10回連続の RTF | 判定 |
|---|---|---|---|---|---|---|---|
| v4.1 Small MF（F16） | 12.8 s | 1,339 MiB | 2,030 MiB | 5.7 s / 11.0 s（RTF 0.52） | 14.7 s / 27.3 s（RTF 0.54） | 0.52〜0.60 | 合格 |
| v5 Small（Q8_0、40 step） | 14.5 s | 1,596 MiB | 1,798 MiB | 27.4 s / 10.4 s（RTF 2.63） | 63.3 s / 25.5 s（RTF 2.48） | 2.56〜2.76 | 速度で不合格 |

**計測結果（2026-12-21、iPad mini A17 Pro、iPadOS 27.2、speech.cpp 0.20.0）:**

| モデル | 読み込み | 余裕の最小値 | ピーク常駐 | 中程度の文（51字） | 125字の文 | 10回連続の RTF | 判定 |
|---|---|---|---|---|---|---|---|
| v5 Small PDD 4step（Q8_0、`w768-48k`） | 12.2 s | 1,495 MiB | 1,880 MiB | 2.2 s / 10.3 s（RTF 0.22） | 5.5 s / 25.2 s（RTF 0.22） | 0.23〜0.26 | 合格 |

- v4.1 MF は、speech.cpp 0.8.11 での計測（余裕の最小値 1,349 MiB、125字の文の RTF 0.44）から、メモリはほぼ同じで、速度は2割ほど遅くなりました。基準には十分に収まります。
- v5 は、メモリは足りますが、生成に音声の長さの2〜3倍の時間がかかります。連続再生は1文を生成してから再生するので、文ごとの待ち時間が長くなります。そのため iOS の設定画面で v5 を選ぶと、そのことと、推論ステップ数を減らすと速くなることを告げる注意書きが出ます。
- v5 PDD 4step は、v5 より約 100 MiB 多く使いますが余裕は十分で、125字の文の RTF は v5 の約 11 分の 1 です。連続再生でも文ごとの待ち時間は音声の長さの4分の1ほどなので、iOS の設定画面で「遅い」の注意書きは出しません。
- Simulator では framework を開いてバージョンを読むだけで、モデルの取得と合成は行いません。Simulator の Metal では、モデルの読み込み中にプロセスが止められるためです。

### 7. MP3 の参照音声（LAME）

speech.cpp は WAV しか読めないので、Irodori-TTS の参照音声の MP3 は、LAME（`third_party/lame` と `third_party/lame_enc_ffi`）でデコードして一時的な WAV にしてから渡します。読み上げ音声の Google ドライブへの受け渡し（[読書進捗の同期](progress-sync.md#読み上げ音声の受け渡し手動)）でも、文ごとの音声を MP3 にエンコード・デコードするのにこのライブラリを使います。MP3 の参照音声か、読み上げ音声の受け渡しを使うビルドでは、アプリをビルドする前にこのライブラリをビルドし、`ios/Frameworks/` に置いたままにしてください。無いビルドでは、管理画面を開くと「音声を MP3 に変換できません」と表示されます。

```bash
scripts/build_lame_ios.sh          # ios/Frameworks/lame_enc_ffi.xcframework を生成
scripts/test/verify_lame_ios.sh    # 成果物の検証
```

- 成果物は **Git で管理していません**。ビルド用のディレクトリは `build/lame-ios/` で、submodule の作業ツリーは変わりません。
- 公開するのはラッパーの `lame_enc_` で始まる関数だけで、LAME と mpglib の内部の関数は外に出しません。
- 同梱は「Embed Native Frameworks」フェーズが行います。Xcode の設定を変える必要はありません。

### 8. 計測用のアプリ

debug と profile のビルドは、普段使いのアプリとは別の **計測用のアプリ** としてインストールされます。普段使いのアプリになるのは release ビルドだけです。

| ビルド | バンドル ID | 表示名 | URL スキーム |
|---|---|---|---|
| release（`scripts/build_app.sh ios`、`scripts/install_ios.sh`） | `com.endo5501.novelViewer` | Novel Viewer | `novelviewer` |
| debug / profile（`flutter drive`、`flutter run`） | `com.endo5501.novelViewer.measure` | NV Measure | `novelviewer-measure` |

- `flutter drive` は、実行が終わると自分が入れたアプリを削除します。debug / profile で実行すれば、削除されるのは計測用のアプリなので、普段使いのアプリの小説・設定・データベースは残ります。計測の前にバックアップを取る必要はありません。
- **実機で `flutter drive --release`（や `flutter run --release`）は使わないでください。** release ビルドは普段使いのアプリと同じ ID なので、普段使いのアプリが置き換わり、drive の終了時にはデータごと削除されます。実機の計測は profile ビルドで行います。
- 実機での計測は `scripts/measure_ios.sh <テスト> -d <デバイス ID> [--dart-define=...]` で実行します。中身は `fvm flutter drive --profile --keep-app-running` で、`--release`・`--debug`・`--use-application-binary`・`--no-keep-app-running`（`=` 付きの形と `--keep-app-running=…` も）は受け付けません。`--keep-app-running` を付けるのは、計測用のアプリと、そのアプリが取得したモデル、`Documents/benchmarks/` のレポートを端末に残して、次の計測でモデルを取得し直さずに済むようにするためです。
- 計測用のアプリは、Files アプリでも「NV Measure」として、普段使いのアプリとは別のフォルダに見えます。レポートや WAV はそこから取り出せます。
- 端末の容量を空けるときは、計測用のアプリを削除します。モデルを残していると、数 GB になることがあります。

  ```bash
  xcrun devicectl device uninstall app --device <デバイス UDID> com.endo5501.novelViewer.measure
  xcrun simctl uninstall <Simulator の UDID> com.endo5501.novelViewer.measure   # Simulator
  ```

- 計測用のアプリでは、読書進捗の同期は使えません。iOS の OAuth クライアントは普段使いのバンドル ID に結びついているためです。
- 新しい端末で初めて計測用のアプリをビルドすると、Xcode の自動署名が `com.endo5501.novelViewer.measure` の App ID とプロファイルを作ります。失敗したら、Xcode で Runner ターゲットの Signing & Capabilities を開いて登録してください。
- `scripts/measure_ios.sh` は、毎回 drive の前に、途中で止まった drive の残りを片付けます。止まった drive は `ios/Flutter/Generated.xcconfig` に `CONFIGURATION_BUILD_DIR=build/ios/iphoneos` を残します。すると次の drive は、ビルドした計測用のアプリではなく、`build/ios/iphoneos/Runner.app` に残っている古いビルドを Xcode に起動させます。それが `install_ios.sh` の release ビルドなら、普段使いのアプリに上書きでインストールされます。起動できないビルドなら、`Installing and launching...` のあと `The Dart VM Service was not discovered` のまま進みません（2026-12-12、Flutter 3.50.1 で確認）。スクリプトはこの行と `build/ios/iphoneos/Runner.app` を消してから drive を実行します。`flutter drive` を直接実行して止まったときは、次の前に `fvm flutter clean` を実行してください。
- 分離が保たれていることは、`scripts/test/verify_ios_measurement_separation.sh` で確かめられます。`--static-only` ではビルド設定だけを、Simulator の UDID を渡すと、普段使いのアプリの代わりを入れた Simulator で `flutter drive` を実行し、代わりのアプリとそのデータが残ることを確かめます。実機には触れません。

## ライブラリの場所

小説は端末内の `Documents/NovelViewer/` に保存され、Files アプリの「このiPad内 > NovelViewer」（iPhone では「このiPhone内 > NovelViewer」）から参照・追加・削除できます。

蔵書全体のメタデータ（`novel_metadata.db`）は Files アプリに露出しない `Library/Application Support/` に置かれます。一方、各小説フォルダの中にある `novel_data.db` / `episode_cache.db` / `tts_audio.db` は、小説フォルダごと持ち運ぶ設計のため Files アプリからも見えます。

> **注意:** `novel_data.db` にはブックマークと LLM 要約が入っており、破損時に自動復旧しません（意図的な設計です）。Files アプリで小説フォルダを整理する際は、`.txt` 以外のファイルを消したり、`-wal` / `-shm` を欠いた状態でコピーし直したりしないでください。フォルダごと丸ごと移動・コピーするのは安全です。

## 共有シートから登録する

URL スキーム `novelviewer://download?url=...`（[README](../README.md#url-スキームでダウンロードを依頼する) 参照）を、Safari の共有シートから呼び出せるようにします。

iOS の共有シートに直接 NovelViewer を出すには App Extension が要るため、現時点ではショートカットアプリを経由します。一度作れば、Safari の共有シートに項目として並びます。

1. ショートカットアプリで新規ショートカットを作る
2. 詳細（ⓘ）を開き、「共有シートに表示」をオンにする。受け取る種類は「URL」だけにする
3. アクションとして「URL を展開」→「テキスト」に `novelviewer://download?url=` と入力し、続けて受け取った URL をエンコードして連結する（「テキストをエンコード」アクションを使う）
4. 最後に「URL を開く」アクションを置く
5. 分かりやすい名前（例: NovelViewer に送る）を付けて保存する

Safari で小説の目次ページを開き、共有 → 作成したショートカットを選ぶと、NovelViewer が前面に来てダイアログがその URL 入りで開きます。

共有シートに NovelViewer を直接出すには App Extension が必要です。Apple Developer Program への加入を前提に保留しており、着手するときの設計は [`plans/2026-09-11-share-extension-phase2.md`](plans/2026-09-11-share-extension-phase2.md) にあります。

## 狭い画面でのレイアウト

表示幅が 800pt 未満のときは、左カラム（ファイル・ブックマーク）と検索結果が画面内に並ばず、それぞれ Drawer として本文に重なる形で開きます。本文は画面幅いっぱいを使います。iPhone（縦向き 393pt）と iPad mini の縦向き（744pt）が該当し、iPad mini の横向き（1133pt）は従来どおりの 3 カラムです。

デスクトップも同じ規則で動きます。既定 1280pt および保存サイズの復元（800pt 以上に補正）では 3 カラムのままですが、ウィンドウを 800pt 未満まで縮めると同じ Drawer 表示になります。この幅では 3 カラムだと本文が 248pt しか残らないため、意図した動作です。

| 操作 | 開くもの |
| --- | --- |
| AppBar 左端の ≡ | ファイル・ブックマーク |
| AppBar の 🔍 | 検索（キーボードがあれば ⌘F も同じ） |

Drawer は **AppBar のボタンからのみ**開きます。画面端からのスワイプで開く動作は無効にしてあります——縦書き表示では画面端の水平スワイプがページ送りだからです。Drawer を閉じるには本文側をタップするか、ファイルを選んでください（選ぶと自動で閉じます）。

## 読書進捗の同期での端末名

読書進捗の同期では、ほかの端末の位置へ移動するかを尋ねるときに、記録元の端末名を表示します（[progress-sync.md](progress-sync.md)）。iOS の端末は、iPhone なら `iPhone`、iPad なら `iPad` と名乗ります。どちらも OS は同じ iOS なので、端末の種類はアプリの起動時に OS へ問い合わせて決めています。問い合わせに失敗したときは `iOS` と名乗ります。

## コンテキストメニューをタッチで開く

右クリックに相当する操作がマウス以外に無いため、コンテキストメニューには指で届く入口を用意しています。項目・並び・動作は右クリックで開いた場合と同一です。

| メニュー | 指での開き方 |
| --- | --- |
| ファイル一覧の小説・フォルダ（更新・タイトル変更・移動・削除） | タイルを**長押し** |
| ブックマーク一覧（削除） | 項目を**長押し** |
| 解析履歴一覧（コピー・削除・詳細を表示） | 項目を**長押し** |
| 縦書き表示の選択メニュー（コピー） | 範囲選択したあと、**選択範囲の内側をタップ** |

これらの入口はいずれも、**副ボタンを持たないポインタ**（指・スタイラス）に限って有効です。マウスは右クリックで同じメニューに到達できますし、マウスに長押しやタップを割り当てると「遅い左クリックでタイルを開く」「クリックで選択を解除する」という既存の操作が失われるためです。トラックパッドを接続した iPad では、従来どおり右クリックが使えます。

縦書きで選択範囲の外側をタップした場合は、これまでどおり選択が解除されます。列と列の間の余白は選択範囲の内側として扱われます（何も描画されておらず、指で文字を狙うとそこに落ちるため）。ドラッグによる範囲選択とスワイプによるページ送りに変更はありません。
