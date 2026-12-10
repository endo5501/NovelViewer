# Proposal

## Why

Irodori-TTS v5 Small が公開され、speech.cpp も v0.15.0 で対応した。speech.cpp の計測では、v5 の読み間違い（CER）は 3.0% で、今使っている v4.1 Small MF の 6.0% の半分である。v5 は guidance と step 数も受け付けるので、設定画面の調整がそのまま効く。

このアプリでは、v5 をデスクトップ（macOS と Windows）と iOS の両方に足したい。デスクトップの v3 と v4 は audio.cpp のまま残し、既存のユーザにモデルを再ダウンロードしてもらわずに済むようにする。

## What Changes

- **variant の追加:** Irodori-TTS の variant に `v5`（v5 Small、Q8_0）を加える。実行系は speech.cpp とする。
- **選択肢:** variant の選択肢を、プラットフォームごとの顔ぶれで決める。

  | | デスクトップ | iOS |
  |---|---|---|
  | 選択肢 | `v3`、`v4`、`v5` | `v4.1-mf`、`v5` |
  | 既定値 | `v3`（変えない） | `v4.1-mf`（変えない） |

  - デスクトップに `v4.1-mf` は出さない。
  - 今の「プラットフォームの実行系と同じ variant を出す」という規則は、デスクトップが 2 つの実行系を持つと成り立たないので置き換える。
- **デスクトップの speech.cpp:** speech.cpp をデスクトップ向けにビルドし、同梱する。
  - macOS は Metal の dylib（`scripts/build_speech_macos.sh`）
  - Windows は Vulkan の DLL（`scripts/build_speech_windows.bat`）
  - Windows のリリースの CI でもビルドし、存在を確かめる
- **サブモジュールの更新:** speech.cpp を v0.15.0 のタグに上げ、iOS の xcframework も作り直す。v4.1 MF のモデルは、版もハッシュも変わらないので、再ダウンロードは要らない。
- **Dart のバインディング:**
  - macOS と Windows のライブラリ名を足す
  - 小数のオプションを設定する関数（`speech_request_set_float`）を足す
- **v5 の合成:**
  - キャプションは `instructions`（話し方）として渡す
  - speaker と caption の guidance scale、step 数を speech.cpp に渡す。ただし speech.cpp は、効果の無いオプションを含むリクエストを拒否する。そのため、speaker の scale は参照音声があるときだけ、caption の scale はキャプションがあるときだけ渡す。
- **本文の括弧:** v5 は本文の `[...]` と `<...>` をタグとして読む。v5 のときは、小説の原文から読み上げのテキストを作るところ（辞書の置き換えと同じところ）で、これらの括弧を外す。原文の `[pause]` は `pause` と読まれる。編集画面で書いたテキストは外さないので、そこに書いたタグは v5 に効く。タグを入れる UI などは、後の change で扱う。
- **ダウンロード:** v5 の GGUF を、版を固定したリポジトリから取得し、サイズと SHA-256 で確かめる。
- **iOS での計測:** iPad の実機で、v5 のメモリと速度を計測できるようにする。既存の計測テストを v5 にも使えるようにする。

この change は `irodori-mp3-reference-conversion` を適用した後に適用する。`voice-reference-library` と、`irodori-speech-cpp-engine` の参照音声の要件は、そちらで変更済みとする。

## Capabilities

### New Capabilities

- `speech-cpp-desktop-build`: speech.cpp を macOS（Metal）と Windows（Vulkan）向けの共有ライブラリとしてビルドし、成果物を確かめ、アプリに同梱する。

### Modified Capabilities

- `irodori-model-variant`:
  - variant の表に `v5` を加える
  - 選択肢をプラットフォームの顔ぶれで決める
  - v5 の caption 対応、ガイダンスの設定の受け付け、尺補正の要否を定める
  - iOS でも選択肢が 2 つになるので、ドロップダウンを出す
- `irodori-speech-cpp-engine`:
  - ガイダンスの値を variant ごとに使い分ける
  - v5 に渡す本文の括弧を置き換える
- `speech-cpp-native-bindings`:
  - macOS と Windows のライブラリ名と、ビルドの案内を足す
  - 小数のオプションを設定できるようにする
- `platform-capabilities`:
  - プラットフォームが名指しするものを「Irodori の実行系」から「Irodori の顔ぶれ」に改める
  - MP3 のエクスポートを iOS で出さない理由の記述を、`lame-ios-build` の後の事実に合わせる
- `irodori-tts-model-download`:
  - v5 の取得元、サイズ、SHA-256 を表に加える
  - 精度の規則を v5 の Q8_0 に合わせる
- `ci-tts-dll-build`: Windows のリリースの CI で speech.cpp の DLL をビルドし、存在を確かめる。
- `tts-dictionary`: v5 のとき、辞書の置き換えの前に、原文のタグの括弧を外す。
- `macos-native-library-embedding`: 同梱される dylib に `libspeech_cpp.dylib` を加える。
- `speech-cpp-ios-build`: 計測テストで v5 Small の Q8_0 も使えるようにする。

## Impact

- **コード:**
  - `lib/features/tts/data/irodori_model_variant.dart`
  - `lib/shared/platform/platform_capabilities.dart`
  - `lib/features/tts/providers/tts_settings_providers.dart`、`tts_availability_provider.dart`
  - `lib/features/tts/data/speech_cpp_native_bindings.dart`
  - `lib/features/tts/data/speech_cpp_irodori_engine.dart`
  - `lib/features/settings/presentation/sections/irodori_settings_section.dart`
  - `integration_test/speech_cpp_ios_test.dart`
- **ネイティブ、ビルド:**
  - `third_party/speech.cpp`（v0.15.0 へ）
  - `scripts/build_speech_macos.sh`、`scripts/build_speech_windows.bat`
  - `scripts/test/verify_speech_macos.sh`
  - `.github/workflows/release.yml`
- **ドキュメント:** `.claude/CLAUDE.md`、`README.md`、`docs/ios.md`
- **同じプロセスに入るもの:** デスクトップでは、ggml を含むライブラリが 3 つ（qwen3-tts.cpp、audio.cpp、speech.cpp）同じプロセスに入る。
- **ユーザへの影響:**
  - 既存の設定とダウンロード済みのモデルはそのまま使える
  - v5 を選んだときだけ、v5 の GGUF（1.66 GB）のダウンロードが要る
