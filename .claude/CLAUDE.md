# NovelViewer 開発ガイド

NovelViewerはWeb小説サイト（なろう、カクヨム）から小説をダウンロードし、ローカルで閲覧するためのFlutterデスクトップアプリケーション。

## 開発コマンド

 - `scripts/build_tts_macos.sh` - TTSエンジンビルド(mac)
 - `scripts/build_irodori_macos.sh` - Irodori-TTSエンジンビルド(mac、要 `brew install libomp`)
 - `scripts/test/verify_irodori_macos.sh` - Irodori-TTSビルド成果物の検証(mac)
 - `scripts/build_speech_macos.sh` - speech.cpp（デスクトップの Irodori-TTS v5 と v5 PDD 4step の実行系）のビルド(mac)。成果物 `macos/Frameworks/libspeech_cpp.dylib`
 - `scripts/test/verify_speech_macos.sh` - speech.cpp macOSビルド成果物の検証(mac)
 - `scripts/build_lame_macos.sh` - LAMEビルド(mac)
 - `scripts/build_piper_ios.sh` - Piper(piper-plus + ONNX Runtime)のiOS向けxcframeworkビルド(mac)。`patches/piper-plus/` のパッチを当ててビルドする。成果物 `ios/Frameworks/piper_plus.xcframework` はGit管理外
 - `scripts/test/verify_piper_ios.sh` - Piper iOSビルド成果物の検証(mac)
 - `scripts/build_speech_ios.sh` - speech.cpp(iOS の Irodori-TTS の実行系)のiOS向けxcframeworkビルド(mac)。成果物 `ios/Frameworks/speech_cpp.xcframework` はGit管理外。Irodori-TTS を含む iOS ビルドでは置いたままにする。実機計測の手順は`docs/ios.md`参照
 - `scripts/test/verify_speech_ios.sh` - speech.cpp iOSビルド成果物の検証(mac)
 - `scripts/test/verify_ios_measurement_separation.sh [--static-only | <Simulator UDID> [phone|pad]]` - iOS の debug / profile ビルドが計測用の別アプリ（`com.endo5501.novelViewer.measure`、表示名 NV Measure）として入ることの検証(mac)。`flutter drive` は終了時に自分が入れたアプリを削除するが、消えるのは計測用のアプリだけで、普段使いのアプリ（release のみ）とデータは残る。実機の計測は直接 `flutter drive` を叩かず `scripts/measure_ios.sh` で行う（下記）。Simulator の UDID を渡すと実際に drive を実行する（実機には触れない）。詳細は`docs/ios.md`参照
 - `scripts/measure_ios.sh <integration_test/...dart> -d <デバイス> [--dart-define=...]` - iOS 実機の計測の入口(mac)。中断した drive が `ios/Flutter/Generated.xcconfig` に残す `CONFIGURATION_BUILD_DIR` と `build/ios/iphoneos/Runner.app` を消してから `fvm flutter drive --profile --keep-app-running` を実行する（残っていると古いビルド、時に普段使いの release を Xcode が起動する）。`--release`/`--debug`/`--use-application-binary`/`--[no-]keep-app-running=…` 系は拒否。テストは `bash scripts/test/measure_ios_test.sh`
 - `scripts/build_lame_ios.sh` - LAME（`lame_enc_ffi`）のiOS向けxcframeworkビルド(mac)。iOS の Irodori-TTS で参照音声の MP3 を WAV に変換するのと、読み上げ音声の Google ドライブへの受け渡し（文ごとの MP3 への変換）に使う。成果物 `ios/Frameworks/lame_enc_ffi.xcframework` はGit管理外
 - `scripts/test/verify_lame_ios.sh` - LAME iOSビルド成果物の検証(mac)
 - `scripts/build_app.sh macos` - 本番ビルド(mac)。commit ハッシュを `--dart-define=BUILD_COMMIT` で注入し、障害レポートの app version に載せる。素の `fvm flutter build macos` でも動くが、レポートは `commit unknown` になる。`config/google_oauth.json`（Git 管理外）があれば `--dart-define-from-file` で渡し、読書進捗の同期を有効にする（無ければ同期なしのビルド。詳細は`docs/progress-sync.md`参照）。iOS / macOS のビルドには Xcode 27 以降が必要（オンデバイスLLMプラグインが Xcode 27 の SDK にしかない API を使うため）。macOS版はキーチェーンの権限のため開発者証明書での署名が必要で、`macos/Runner/Configs/Local.xcconfig`（Git 管理外）に `DEVELOPMENT_TEAM` と `CODE_SIGN_IDENTITY = Apple Development` を書く（初回の Mac 登録手順は同ドキュメント参照）
 - `scripts/build_tts_windows.bat` - TTSエンジンビルド(windows)
 - `scripts/build_piper_windows.bat` - Piperビルド(windows)。ONNX Runtime は GitHub Releases（microsoft/onnxruntime は非公開化）ではなく、先に `scripts/fetch_onnxruntime_windows.ps1` が NuGet の `Microsoft.ML.OnnxRuntime` から取得する。版は piper-plus の `cmake/find_onnxruntime_windows.cmake` に従い、nupkg の SHA256 をスクリプト内の表と照合する。結果は `third_party/piper-plus/build/onnxruntime/onnxruntime.zip` として旧 GitHub 版と同じレイアウトで置かれ、CMake はダウンロードせずにそれを展開する。サブモジュールの更新で ORT の版が変わったら、表に新しい版のハッシュを足す
 - `scripts/build_lame_windows.bat` - LAMEビルド(windows)
 - `scripts/build_speech_windows.bat` - speech.cpp（Irodori-TTS v5 と v5 PDD 4step の実行系）のビルド(windows、要 Vulkan SDK)。`build/windows/x64/runner/Release/speech_cpp.dll` に置く。MSVC ランタイムや OpenMP の DLL に依存していないことを dumpbin で確かめる
 - `scripts\build_app.bat windows` - 本番ビルド(windows)。commit ハッシュと OAuth 設定の注入は mac と同じ
 - `scripts/build_app.sh ios` - ビルド(iPad / iPhone。iPhone は縦向きのみ。commit ハッシュの注入は mac と同じ。TTSはPiperとIrodori-TTS。読み上げを使う場合は先に `scripts/build_piper_ios.sh` と `scripts/build_speech_ios.sh`（MP3 の参照音声を使うなら `scripts/build_lame_ios.sh` も）でライブラリをビルドする。Xcodeのplatform componentと`ios/Flutter/Local.xcconfig`のDEVELOPMENT_TEAMが必要。詳細は`docs/ios.md`参照)
 - `scripts/install_ios.sh` - つながっている iPad・iPhone すべてに release ビルドを1回のビルドでインストール(mac)。未登録の端末はプロファイルに登録してからビルドし直す。`--backup` でインストール前に端末ごとのデータ(小説・参照音声・設定・DB)を `~/Backups/` に取り出す(TTS モデルは除く)。`--device <名前|UDID>` で対象を絞る。インストールするのは普段使いの ID（`com.endo5501.novelViewer`）の Runner.app だけで、debug / profile ビルド（計測用の `.measure`）なら止まる。詳細は`docs/ios.md`参照
 - Flutter はバージョンを固定せず stable に追随する（`.fvmrc` も CI の `subosito/flutter-action` も `stable`）。新しい stable での非推奨・破壊的変更に早く気づくため。CI の analyze / test だけが落ちたら、ローカルの fvm stable が古い可能性が高いので `fvm flutter upgrade`（stable のキャッシュを最新にする）で更新して再現する。`fvm flutter upgrade` の後は `fvm flutter clean --include-xcode-workspace` してからビルドする（しないと Xcode が旧エンジンのヘッダで作ったモジュールキャッシュ（`*.pcm`）を使い回し、`... has been modified since the module file ... was built` で失敗する。macOS のキャッシュは `build/` の中だが、iOS のキャッシュは `~/Library/Developer/Xcode/DerivedData/Runner-*` にあり、素の `fvm flutter clean` では消えない）
 - `fvm flutter test` - テスト実行
 - `bash scripts/test/build_app_test.sh` - `build_app.sh` のテスト(スタブの fvm / git で実行し、実ビルドはしない)
 - `bash scripts/test/list_test_shard_test.sh` - `list_test_shard.sh` のテスト。このスクリプトは、CI の 4 つの並列ジョブにテストファイルを割り当てる（新しい `*_test.dart` は自動で対象になる）
 - `bash scripts/test/run_test_shard_test.sh` - `run_test_shard.sh` のテスト（スタブの flutter で実行）。このスクリプトは、割り当てられたファイルを `flutter test` で実行する。cmd.exe の長さの上限を超えないように呼び出しを分ける
 - `bash scripts/test/wait_for_test_run_test.sh` - `wait_for_test_run.sh` のテスト（スタブの gh で実行）。このスクリプトは、リリースの公開前に同じコミットの main のテストの成功を待つ。公開されなかったときの再実行の手順と DLL のキャッシュの作り直し方は `docs/specs/maintenance/08-operations.md` 参照
 - `bash scripts/test/install_ios_test.sh` - `install_ios.sh` のテスト(スタブの xcrun / security / xcodebuild / fvm で実行し、実機には触れない)
 - `powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts/test/build_app_test.ps1` - `build_app.bat` のテスト(windows。同上)
 - `powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts/test/fetch_onnxruntime_windows_test.ps1` - `fetch_onnxruntime_windows.ps1` と `build_piper_windows.bat` の失敗時停止のテスト(windows。偽 nupkg で実行し、ダウンロードはしない)
 - `swift test --package-path packages/foundation_models_llm/darwin/wire_code_tests` - オンデバイスLLMプラグインのテスト(mac。エラー写像・回答の打ち切り・生成オプション。プラグイン本体はFlutterビルド外で走らないため、Flutterに依存しない部分だけを独立パッケージで実行。警告をエラーとして扱うのは生成オプションのターゲット`GenerationOptionsFactory`だけで、そのファイルで非推奨APIを使うとビルドが失敗する。プラグイン本体`FoundationModelsLlmPlugin.swift`はここではビルドされないため対象外)
 - `fvm dart format lib test` - フォーマット実行(`.` を指定すると third_party/piper-plus 同梱の Dart サンプルまで書き換えるため、lib/ と test/ に限定する)
 - `fvm flutter analyze` - リント実行
 - `fvm flutter pub get` - 依存パッケージ取得
 - `scripts/benchmark_tts.sh --model-dir <dir> --max-tokens 200` - TTSベンチマーク実行（結果はbenchmarks/に保存）
 - `scripts/release.ps1 <X.Y.Z>` / `scripts/release.sh <X.Y.Z>` - リリース実行(windows/unix)。pubspec.yamlのversionを`X.Y.Z+(N+1)`に更新→commit→`vX.Y.Z`タグ付け→pushを一括実行（事前検証込み）。手動の`git tag`は使わずこのスクリプト経由でリリースする

## 必須ルール(MUST)

1. TDD厳守: テストファースト開発を必ず実施→ `/test-driven-development` スキルを使用
2. デバッグ: デバッグ時、 `/systematic-debugging` スキルを使用
3. OpenSpecで`/opsx:archive`の際は、必ず同期してからアーカイブをしてください

## tasks.md作成時の注意

OpenSpecのスキルでtasks.mdを作成する際、最終確認のため以下の項目を追加してください

```md
## X. 最終確認

- [ ] X.1 code-reviewスキルを使用してコードレビューを実施
- [ ] X.2 codexスキルを使用して現在開発中のコードレビューを実施
- [ ] X.3 `fvm dart format lib test`でフォーマットを実行
- [ ] X.4 `fvm flutter analyze`でリントを実行
- [ ] X.5 `fvm flutter test`でテストを実行
```
