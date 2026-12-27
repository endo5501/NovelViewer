# Proposal

## Why

読み上げのネイティブ実装が 4 系統（qwen3-tts.cpp、audio.cpp、speech.cpp、piper-plus）あり、Release のビルドの多くと、設定・テスト・保守の手間を占めている。speech.cpp で動く Irodori-TTS v5 Small PDD 4step が、速度と品質の両方で足りるようになったので、GPU 向けはこれ 1 つにまとめる。利用者が少ない今なら、互換性を大きく変えても影響は小さい。

## What Changes

- **BREAKING**: Qwen3-TTS を廃止する。モデルの大きさの選択と、読み上げ言語の設定（日本語以外の 9 言語）も無くなる。
- **BREAKING**: Irodori-TTS のモデルを v5 Small PDD 4step だけにする。v3、v4、v4.1 Small MF、v5 Small と、モデルの選択、ガイダンスのスケール、step 数の設定を廃止する。
- Piper は CPU 向けのエンジンとして、すべてのプラットフォームに残す。
- 既定のエンジンを、デスクトップでは Irodori-TTS にする。iOS では今と同じ Piper のままにする。Qwen3-TTS を選んでいた設定は、既定のエンジンとして扱う。
- 廃止したエンジンで作った音声、参照音声、辞書、メモは、そのまま使えるようにする。
- 取得済みの古いモデルは自動では消さず、場所と消し方を README とリリースノートで案内する。
- Windows のインストーラは、以前の版が置いた不要な DLL を更新時に取り除く。
- qwen3-tts.cpp と audio.cpp のサブモジュール、ビルド・検証のスクリプト、これらを計測するベンチマークを取り除く。

Release のビルドは、約 17 分（Qwen3-TTS 5.3 分、audio.cpp 11.6 分）短くなる見込みである。PR のテスト時間への効果は小さく、`speed-up-ci` で扱う。

## Capabilities

### New Capabilities

なし。

### Modified Capabilities

すべての要件を取り除くもの:

- `tts-native-engine`、`tts-vulkan-build`、`tts-mtp-projection`、`tts-model-selection`、`tts-language-selection`: Qwen3-TTS の廃止
- `irodori-tts-native-engine`、`irodori-macos-build`、`irodori-duration-correction`: audio.cpp の廃止
- `irodori-model-variant`: モデルの選択の廃止
- `tts-benchmark`: 計測の対象が無くなる

一部を変えるもの:

- `irodori-speech-cpp-engine`: 使うモデル、ガイダンスを渡さないこと、デコーダを 1 つに定める
- `irodori-tts-model-download`: 取得するモデルを 1 つにする
- `irodori-caption-synthesis`: ガイダンスの設定と尺補正を取り除く
- `tts-engine-selection`: 2 つのエンジンと新しい既定値、以前の設定の扱い、以前の音声の再生
- `tts-engine-config`、`tts-streaming-pipeline`、`tts-abort`、`tts-edit-screen`、`tts-dictionary`: 廃止したエンジンに基づく要件を書き直す
- `tts-model-download`: 共通のモデルの置き場所だけを残す
- `tts-settings`、`settings-dialog-composition`: 設定画面の構成
- `platform-capabilities`: Qwen3-TTS と Irodori-TTS の顔ぶれを取り除く
- `tts-audio-export`: サンプルレートの違う音声が混ざった話を、元の速さで書き出す
- `voice-reference-library`、`piper-tts-model-download`: 廃止したエンジンへの言及
- `speech-cpp-desktop-build`、`speech-cpp-ios-build`、`speech-cpp-native-bindings`: 同居の確認、計測するモデル、小数のオプション
- `macos-native-library-embedding`、`ci-tts-dll-build`、`github-actions-release`、`windows-installer`: ビルドと配布物

## Impact

- `lib/features/tts`、`lib/features/settings`、`lib/shared/platform`、`lib/l10n` と、対応するテスト
- `third_party/qwen3-tts.cpp`、`third_party/audio.cpp`、`scripts/`、`macos/`、`installer/`、`.github/workflows/`
- README（3 言語）、`docs/ios.md`、`docs/specs/maintenance/`、`.claude/CLAUDE.md`
- データベースの変更は無い
- Irodori-TTS を別のモデルで使っていた利用者は、約 1.76 GB のモデルを取得し直す必要がある
- `speed-up-ci` とは独立に実装できる。両方が変える `ci-tts-dll-build` でも、同じ要件は変えない
