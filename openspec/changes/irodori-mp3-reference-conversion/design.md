# Design

## Context

- speech.cpp の `speech_voice_add()` が受け取るのは、ファイルのパス（WAVE か voice ファイル）だけである。speech.cpp の WAVE リーダ（`src/common/wav.cpp`）は、16/24/32-bit 整数 PCM と 32-bit float を読める。チャンネル数とサンプルレートは問わない（複数チャンネルは平均してモノラルにする）。MP3 は読めない。
- 今は `IrodoriModelVariant.referenceExtensions` が実行系で分岐していて、speech.cpp の variant は `{'.wav'}` を返す。`voices/` の一覧、ファイルピッカー、保存済みの選択の解決（`TtsEngineConfig.referenceExtensionsFor`）は、すべてこの値に従う。
- デスクトップには LAME のラッパー `lame_enc_ffi`（音声エクスポート用のエンコーダ）を同梱している。その CMake はすでに mpglib を `HAVE_MPGLIB` 付きでコンパイルしており、LAME の `hip_decode*` API がライブラリの中に入っている。iOS 向けのビルドは無い。
- 合成は worker isolate で動く。参照音声の登録は `SpeechCppIrodoriEngine._voiceFor()` で行い、登録した voice はモデルを読み込んでいる間、パスをキーに再利用される。
- iOS の Runner は、`ios/Frameworks/` の xcframework をグロブで同梱して署名する（`ios-build-target`）。新しい xcframework を置くだけで同梱され、置かなければ同梱されない。

## Goals / Non-Goals

**Goals:**
- speech.cpp の variant（iOS の v4.1 MF、今後の v5）で、MP3 を参照音声として使えるようにする
- 参照音声として受け付ける拡張子を、すべての実行系で `.wav` と `.mp3` にそろえる
- デスクトップと iOS で、同じデコーダを使う

**Non-Goals:**
- iOS での MP3 エクスポート（`ttsAudioExport`）。LAME の iOS ビルドができても、この change では有効にしない
- `.wav` と `.mp3` 以外の形式（`.m4a`、`.ogg` など）への対応
- 変換結果のキャッシュ。変換は voice の登録時に 1 回だけ行われ、登録した voice はモデルを読み込んでいる間再利用されるので、キャッシュは要らない
- audio.cpp と Qwen3-TTS の MP3 の扱い。どちらも自前で MP3 を読めるので変えない

## Decisions

### D1. デコーダは `lame_enc_ffi` の mpglib を使う

`lame_enc_ffi` に MP3 をデコードする C 関数を足し、デスクトップと iOS の両方でそれを使う。

- **理由:** デスクトップでは、mpglib はすでに同梱しているライブラリの中にある。新しいネイティブライブラリも、新しいビルドスクリプトも要らない。iOS で足すのは、同じ CMake を iOS 向けにビルドするスクリプトだけである。
- **検討した代案:**
  - **minimp3（CC0、ヘッダ 1 つ）:** デコーダとしては一番手軽だが、置き場所が無い。speech.cpp は upstream をそのまま使っていて手を入れられないので、新しいライブラリを macOS、Windows、iOS の 3 つでビルドすることになり、CI も増える。
  - **AVFoundation（`AVAudioFile`）:** iOS と macOS では追加のビルドが要らない。ただし Windows では別の実装（Media Foundation）が要る。プラットフォームによってデコード結果が変わりうる点も避けたい。
  - **純 Dart のデコーダ:** 保守されていて信頼できるものが見当たらない。

### D2. C API は、ファイルの中身を受け取り、PCM を返す関数 2 つにする

```c
// mp3 / mp3_size: ファイルの中身。成功で 0、失敗で負の値を返す。
// 失敗時は error に理由の文字列（NUL 終端）を書く。
LAME_ENC_API int lame_enc_decode_mp3(const uint8_t* mp3, size_t mp3_size,
                                     int16_t** pcm, size_t* num_frames,
                                     int* sample_rate, int* num_channels,
                                     char* error, size_t error_size);
LAME_ENC_API void lame_enc_free_pcm(int16_t* pcm);
```

- **パスではなく中身を渡す:** Windows の `fopen` は、日本語を含むパスを UTF-8 で渡すと開けない。Dart でファイルを読んでバイト列を渡せば、パスの文字コードを気にせずに済む。参照音声は最大 120 秒なので、バイト列はせいぜい数 MB である。
- **1 フレームずつデコードする:** `hip_decode()` は渡したバッファの全フレームを一度に出力バッファへ書くので、ファイル全体を渡すと出力の大きさを抑えられない。そこで `hip_decode1_headers()`（1 回に最大 1 フレーム = 1,152 サンプル）を使う。入力は数 KB ずつ渡し、出力が 0 になるまで呼び直し、結果を伸長するバッファへ足していく。サンプルレートとチャンネル数は、同じ関数が返す `mp3data_struct` から読む。
- **状態を持たない:** 呼び出しごとに `hip_decode_init()` で `hip_t` を作り、最後に `hip_decode_exit()` で捨てる。エンコーダ（`lame_enc_init` / `lame_enc_close`）はグローバルな状態を持つが、デコーダはそれと共有しない。
- **ID3v2 は自分で読み飛ばす:** LAME の frontend は ID3v2 を自分で読み飛ばしてから `hip_decode` に渡している（`frontend/get_audio.c`）。mpglib 自身は ID3v2 を読み飛ばさないので、ラッパーで先頭の `ID3` ヘッダ（synchsafe な 28-bit の長さ）を読み、その分を飛ばす。カバー画像の中に同期ワードに見えるバイト列があると、音声のフレームと誤認するおそれがあるためである。末尾の ID3v1 も、最後の 128 バイトが `TAG` で始まるときはラッパーで除いてから渡す。
- **チャンネル:** mpglib は左右を別のバッファで返す。ラッパーは交互に並べて返す。モノラルのときは左だけを使う。

### D3. 変換はエンジンが voice を登録する直前に行う

`SpeechCppIrodoriEngine` に「MP3 を WAV のパスに変換する」関数を注入し、`_voiceFor()` で拡張子が `.mp3` のときだけ通す。

```
synthesize(refWavPath = ".../voices/narrator.mp3")
  -> _voiceFor(path)
       known? -> 再利用（キーは元の MP3 のパス）
       .mp3   -> convert(path) -> <tmp>/irodori-ref-<n>.wav
                 model.addVoice(name, tmpWav)
                 finally: tmpWav を削除
       .wav   -> model.addVoice(name, path)
```

- **一時 WAV は登録の直後に消してよい:** speech.cpp は登録のときに参照音声をエンコードして voice としてメモリに持つので、ファイルは要らなくなる。
- **注入にする理由:** ネイティブライブラリ無しでエンジンの規則（1 回だけ変換する、失敗したら voice `none` にしない、一時ファイルを残さない）をテストするため。既存の `loadModelAt` と同じ形にそろえる。
- **変換の実体:** Dart の関数が、ファイルを読む、`lame_enc_decode_mp3` を呼ぶ、`WavWriter` で書く、という順に処理する。`WavWriter` は今はモノラルの float しか受け取らないので、チャンネル数と 16-bit 整数のサンプルを受け取る書き出しを足す。D2 のとおりリサンプリングとダウンミックスはしない。

### D4. 一時ディレクトリはメイン isolate で決めて worker に渡す

worker isolate からは `path_provider` を呼べない（プラグインのチャネルがメイン isolate にある）。そこで、`TtsSession` がモデルを読み込むときに、共通のヘルパ `ensureTemporaryDirectory()`（`temp-directory-provisioning`）で一時ディレクトリを確保し、そのパスを読み込みのメッセージで worker に渡す。ファイル名は `irodori-ref-<id>-<連番>.wav` とする。`<id>` は変換器（worker ごとに 1 つ）を作るときに乱数で決める。連番だけだと、読み上げと編集のように複数の worker が同じ一時ディレクトリを使うとき、互いの WAV を上書きしたり消したりするからである。書き込みが途中で失敗したときは、そのファイルを消してからエラーにする。

### D5. 受け付ける拡張子の分岐をなくす

`IrodoriModelVariant.referenceExtensions` の実行系による分岐をやめ、すべての variant で `VoiceReferenceService.supportedExtensions`（`.wav` と `.mp3`）を返す。一覧、ピッカー、保存済みの選択の解決は、この値に従っているので、ほかの変更は要らない。

### D6. iOS ビルドは `build_speech_ios.sh` と同じ形にする

`scripts/build_lame_ios.sh` は、`third_party/lame_enc_ffi/CMakeLists.txt` を `CMAKE_SYSTEM_NAME=iOS` で `iphoneos` と `iphonesimulator` 向けにビルドする。それぞれを framework にまとめ、`xcodebuild -create-xcframework` で `ios/Frameworks/lame_enc_ffi.xcframework` にする。ビルド用のディレクトリは `build/lame-ios/` とし、submodule の作業ツリーは汚さない。

- シンボルは、ビルドスクリプトから `-DCMAKE_C_VISIBILITY_PRESET=hidden` を渡して隠し、`LAME_ENC_API` の付いた関数だけを公開する。`CMakeLists.txt` には可視性の設定が無いので、デスクトップのビルドは変えない（デスクトップの dylib は、これまでどおり LAME の内部の関数も公開する）。
- `configMac.h` を使う既存の設定は、arm64 の iOS の SDK でもそのまま通る。

### D7. Dart のバインディングを iOS に対応させる

デコーダのバインディング `LameDecoderBindings`（エクスポート用の `LameEncBindings` とは別のクラス）に、iOS（`lame_enc_ffi.framework/lame_enc_ffi`）を含むライブラリ名を持たせる。エクスポートは iOS で提供しないので、`LameEncBindings` は変えない。ライブラリを開けないときのエラーには、ライブラリ名と、iOS では `scripts/build_lame_ios.sh` を含める（`speech-cpp-native-bindings` と同じ案内の形）。

## Risks / Trade-offs

- **[iOS で LAME をビルドできない]** → `configMac.h` の前提が iOS の SDK に合わない可能性がある。合わない場合は、iOS 用の設定ヘッダを `third_party/lame_enc_ffi/` に足す。LAME の submodule には手を入れない。
- **[mpglib のデコード品質]** → 参照音声は話者の特徴を取るためのもので、ビット単位の正確さは要らない。ただし、ID3v2 とカバー画像付きのファイル、ステレオ、VBR（Xing ヘッダ付き）のファイルで、サンプル数とサンプルレートが正しいことをテストで確かめる。
- **[変換による初回の遅れ]** → 120 秒の MP3 のデコードは 1 秒未満の見込みで、モデルを読み込んでいる間に 1 回だけ行われる。読み上げの最初の 1 文の遅れとしては許容できる。
- **[iOS ビルドで framework が無い]** → MP3 の参照音声を使う合成だけが、ビルドスクリプトを案内するエラーになる。WAV と参照音声なしの合成は影響を受けない。
- **[LAME のライセンス（LGPL）]** → デスクトップと同じく動的な framework として同梱するので、扱いは変わらない。
