# Proposal

## Why

speech.cpp が参照音声として読めるのは WAVE ファイルだけである。そのため、speech.cpp で動く Irodori-TTS の variant（今の iOS の v4.1 Small MF。今後はデスクトップと iOS の v5 Small も）では、`voices/` に置いた MP3 が選択肢に出ず、保存済みの MP3 の選択も「参照音声なし」として扱われている。audio.cpp と Qwen3-TTS では MP3 が使えるので、同じ参照音声が実行系によって使えたり使えなかったりする。

v5 Small を speech.cpp で追加する change（`irodori-v5-speech-cpp`）の前に、この差をなくしておく。そうすれば v5 は最初から MP3 を参照音声に使え、iOS では今の v4.1 MF でもすぐ MP3 が使えるようになる。

## What Changes

- speech.cpp の variant で参照音声に MP3 が指定されたら、エンジンが MP3 をデコードして一時 WAV に書き出し、それを speech.cpp の voice として登録する。一時 WAV は登録が終わったら消す。
- MP3 のデコードには、デスクトップで同梱済みの LAME ラッパー（`lame_enc_ffi`）に入っているデコーダ（mpglib）を使う。ラッパーに、MP3 を PCM にデコードする C 関数を加える。
- iOS 向けに `lame_enc_ffi` を xcframework としてビルドするスクリプトを加える（`scripts/build_lame_ios.sh`）。成果物は Git 管理外とし、Piper や speech.cpp と同じ扱いにする。
- speech.cpp の variant が受け付ける参照音声の拡張子を `.wav` だけから `.wav` と `.mp3` に広げる。これで、`voices/` の一覧、ファイルピッカー、保存済みの選択の扱いが、すべての実行系でそろう。
- MP3 を書き出す機能（音声のエクスポート）は、iOS では引き続き提供しない。LAME の iOS ビルドができても、この change ではエクスポートを iOS に広げない。

## Capabilities

### New Capabilities

- `mp3-reference-decoding`: 参照音声の MP3 を、speech.cpp が読める WAV に変換する。デコーダの C API、出力の形式、失敗の伝え方を定める。
- `lame-ios-build`: `lame_enc_ffi` を iOS 向けの xcframework としてビルドし、検証し、アプリに同梱する。

### Modified Capabilities

- `irodori-speech-cpp-engine`: 参照音声の登録の要件を変える。MP3 は変換してから登録する。読めない参照音声がエラーになるシナリオの例を、MP3 から別の例に差し替える。
- `voice-reference-library`: 一覧の要件（Voice file enumeration）を、実行系による例外の無い要件に置き換える（REMOVED と ADDED）。speech.cpp の variant も `.wav` と `.mp3` を受け付ける。保存済みの選択の要件では、iOS で MP3 を「参照音声なし」として扱うシナリオを、MP3 がそのまま使われるシナリオに改め、受け付けない拡張子のシナリオを足す。
- `ios-build-target`: iOS のビルド手順のドキュメントに、LAME の framework のビルドを加える（ADDED）。

## Impact

- **コード:**
  - `lib/features/tts/data/speech_cpp_irodori_engine.dart`（voice 登録の前に変換を通す）
  - `lib/features/tts/data/irodori_model_variant.dart`（`referenceExtensions`）
  - `lib/features/tts/data/lame_enc_bindings.dart`（デコード関数の束縛と iOS のライブラリ名）
  - worker isolate へ一時ディレクトリを渡す経路（`tts_session.dart`、`tts_isolate.dart`）
- **ネイティブ:** `third_party/lame_enc_ffi/`（デコード関数の追加）、`scripts/build_lame_ios.sh`、`scripts/test/verify_lame_ios.sh`。iOS の Runner は `ios/Frameworks/` の xcframework をグロブで同梱する（`ios-build-target`）ので、Xcode プロジェクトの変更は要らない
- **ドキュメント:** `.claude/CLAUDE.md` の開発コマンド、`docs/ios.md`
- **依存:** 新しい外部依存はない。LAME はすでにサブモジュールとして入っている
- **ユーザへの影響:** iOS で `voices/` の MP3 が選択肢に現れ、保存済みの MP3 の選択がそのまま効くようになる
