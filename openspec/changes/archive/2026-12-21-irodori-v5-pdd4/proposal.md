# Proposal

## Why

Irodori-TTS v5 Small は読みが正確で安定しているが、40 step のサンプリングのため遅い（M5 で RTFx 2.5、iPad mini では RTF 2.48 で、iOS では注意書きを出している）。speech.cpp（v0.19.0 以降）が DeNA の PDD 蒸留版 Irodori-TTS-v5-Small-PDD-4step と、蒸留した軽いコーデックデコーダに対応した。これを使えば、v5 と同等以上の読みの正確さ（CER 1.2%、v5 は 3.0%）のまま、M5 で約 6 倍速い（`w768-48k` デコーダで RTFx 16）読み上げを提供できる。

## What Changes

- `third_party/speech.cpp` を v0.15.0 から v0.20.0 以降に更新する。C API は追加だけ（4.6 → 4.8）で、互換性を壊す変更は無い。macOS / Windows / iOS のライブラリをビルドし直し、既存の `v5` と `v4.1-mf` の合成が変わらないことを確かめる。
- Irodori のモデル variant に `v5-pdd4`（v5 Small PDD 4step、Q8_0、speech.cpp）を追加する。デスクトップと iOS の両方で選べるようにし、選択肢の最後に置く（既定の variant は変えない）。
- `v5-pdd4` はガイダンスの設定（2 つのスケールと step 数）を受け付けない。step 数とガイダンスはモデルに学習済みで、speech.cpp は渡すと拒否するため。設定画面ではガイダンスの UI を出さない（v4.1 MF と同じ扱い）。
- `v5-pdd4` は本文のタグを読む。原文の括弧を辞書の前に外す処理を v5 と同じく適用する。
- `v5-pdd4` の合成では、speech.cpp の `codec_decoder` オプションに `w768-48k` を固定で渡す。測定では音質が元のデコーダと同等（UTMOS 2.610 対 2.607、CER は同値）で、約 1.8 倍速いため。設定画面には出さない。他の variant には `codec_decoder` を渡さない。
- GGUF は `sakasegawa/Irodori-TTS-v5-Small-PDD-4step-GGUF` のリビジョンを固定して取得し、サイズと SHA-256 で確かめる。
- iOS の計測テストで `v5-pdd4` を選べるようにし、iPad 実機でメモリ（v5 より約 90 MB 多い見込み）と RTF を測る。その結果で iOS の「遅い」注意書きの対象にするかを決める。
- 対象外：PDD 2step（長い続きの読み上げで発話が不明瞭になると報告されている）、v5 Small MF、デコーダの選択 UI。

## Capabilities

### New Capabilities

なし

### Modified Capabilities

- `irodori-model-variant`: variant に `v5-pdd4` を加える（顔ぶれ・順序・caption 対応・ガイダンスを受け付けない・尺補正不要・iOS の注意書き）。
- `irodori-speech-cpp-engine`: `v5-pdd4` にはガイダンスと step 数を渡さず、`codec_decoder` に `w768-48k` を渡す。デコーダは variant の性質としてモデルロード時に与える。
- `irodori-tts-model-download`: `v5-pdd4` の GGUF を、リビジョン・サイズ・SHA-256 を固定して取得する。
- `tts-dictionary`: 原文のタグの括弧を外す対象を「`v5` だけ」から「本文のタグを読む variant（`v5` と `v5-pdd4`）」にする。
- `speech-cpp-ios-build`: 計測テストで選べるモデルに `v5-pdd4` の Q8_0 を加える。
- `speech-cpp-desktop-build`: デスクトップで variant を切り替えても合成が成り立つことの確認に `v5-pdd4` を加える。

## Impact

- 依存：`third_party/speech.cpp` の submodule の参照先（入れ子の ggml を含む）。macOS の `libspeech_cpp.dylib`、Windows の `speech_cpp.dll`、iOS の `speech_cpp.xcframework` を作り直す必要がある。
- コード：`lib/features/tts/data/irodori_model_variant.dart`（variant の表）、`speech_cpp_irodori_engine.dart`（`codec_decoder` の受け渡し）、`tts_isolate.dart` / `tts_session.dart`（ロード時に渡す variant の性質）、設定画面の Irodori セクション、l10n（ja / en / zh）。
- テスト：variant・ダウンロード・エンジン・辞書・設定 UI の単体テスト。`integration_test/speech_cpp/` の iOS 計測テスト。
- ユーザーデータ：保存済みの variant の値と読み上げ音声はそのまま使える。新しい variant は約 1.76 GB のダウンロードが必要。
