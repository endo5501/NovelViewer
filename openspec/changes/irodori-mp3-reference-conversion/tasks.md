# Tasks

## 1. テスト用の MP3 を用意する

- [x] 1.1 `test/fixtures/mp3/` に、デコードのテストで使う短い MP3（各 3 秒程度）を置く
  - 置くもの:
    - 24 kHz モノラル
    - 44.1 kHz ステレオ
    - カバー画像を含む ID3v2 タグ付き（中身はモノラルと同じ音声）
    - 末尾に ID3v1 タグ付き（同上）
    - VBR（Xing ヘッダ付き）
    - 拡張子だけが `.mp3` のテキスト
    - 0 バイト
  - 作り方（使ったコマンド）を同じフォルダの `README.md` に書く
  - 確認: 各ファイルのサイズの合計が 1 MB 未満で、README のコマンドで同じファイルを作り直せる

## 2. `lame_enc_ffi` に MP3 のデコードを足す（デスクトップ）

- [x] 2.1 `lame_enc_decode_mp3` / `lame_enc_free_pcm` の Dart バインディングと、MP3 のバイト列を PCM にデコードする Dart の関数について、失敗するテストを先に書く（design D2）
  - テストの内容: 1 のファイルそれぞれについて、サンプルレート、チャンネル数、サンプル数（ID3 付きはタグ無しと同じ数）を確かめる。読めないファイルと空のファイルでは、ファイル名と理由を含むエラーになることを確かめる
  - ライブラリが無い環境ではテストをスキップし、理由を表示する
  - 確認: `fvm flutter test` でそのテストが失敗し、ほかのテストは通る。ここでコミットする
- [x] 2.2 `third_party/lame_enc_ffi/lame_enc_ffi.{h,c}` に 2 つの関数を実装する。ID3v2 の読み飛ばし、末尾の ID3v1 の除去、左右の交互への並べ替えを含む。`scripts/build_lame_macos.sh` で dylib を作り直す
  - 確認: 2.1 のテストが macOS で通る。`nm -gU macos/Frameworks/liblame_enc_ffi.dylib` に 2 つの関数がある
- [x] 2.3 Windows で `scripts/build_lame_windows.bat` を実行し、2.1 のテストを走らせる
  - 確認: テストが通る（日本語を含むパスの MP3 を 1 つ含めて確かめる）

## 3. MP3 を WAV に変換する

- [x] 3.1 `WavWriter` に、チャンネル数と 16-bit 整数のサンプルを受け取る書き出しを足す。先にテストを書く
  - 確認: ステレオで書いた WAV のヘッダ（フォーマット 1、16 bit、サンプルレート、チャンネル数、データ長）がテストで一致する。既存のモノラルの書き出しのテストも通る
- [x] 3.2 MP3 のパスを受け取り、一時ディレクトリに WAV を書いてそのパスを返す変換関数を、テストを先に書いてから実装する（spec `mp3-reference-decoding`）
  - 確認: 1 のステレオの MP3 から 44.1 kHz・2 チャンネルの WAV ができる。読めない MP3 ではエラーになり、WAV は残らない

## 4. speech.cpp のエンジンで MP3 を使う

- [x] 4.1 `SpeechCppIrodoriEngine` の、MP3 の参照音声の扱いについて、失敗するテストを先に書く（spec `irodori-speech-cpp-engine`、design D3）
  - テストの内容:
    - MP3 は変換した WAV で登録され、一時 WAV は残らない
    - 同じ MP3 を 2 回使っても、変換と登録は 1 回だけ
    - 登録が拒否されても一時 WAV は残らない
    - 変換に失敗すると、詳細を含むエラーになり、voice `none` で合成しない
  - 変換関数と `loadModelAt` は偽物を注入する
  - 確認: テストが失敗する。ここでコミットする
- [x] 4.2 エンジンに変換関数を注入できるようにし、`_voiceFor()` で `.mp3` のときに通す
  - 確認: 4.1 のテストと、既存の `speech_cpp_irodori_engine_test.dart` が通る
- [x] 4.3 `TtsSession` がモデルを読み込むときに、`ensureTemporaryDirectory()` で一時ディレクトリを確保し、読み込みのメッセージで worker に渡す（design D4）。先にテストを書く
  - 確認: `tts_session_test.dart` と `tts_isolate_test.dart` で、speech.cpp の variant の読み込みに一時ディレクトリのパスが渡ることを確かめるテストが通る

## 5. 受け付ける拡張子をそろえる

- [x] 5.1 `irodori_model_variant_test.dart` と、一覧・ピッカー・保存済みの選択の解決のテストを、spec `voice-reference-library` に合わせて先に書き換える
  - 書き換える内容: speech.cpp の variant でも `.mp3` を受け付ける。iOS で保存済みの MP3 がそのまま使われる
  - 確認: 書き換えたテストが失敗する。ここでコミットする
- [x] 5.2 `IrodoriModelVariant.referenceExtensions` の実行系による分岐をなくす（design D5）
  - 確認: 5.1 のテストと、既存の TTS のテストが通る

## 6. iOS 向けに LAME をビルドする

- [x] 6.1 `scripts/test/verify_lame_ios.sh` を、spec `lame-ios-build` の検査項目で先に書く
  - 確認: 成果物が無い状態で実行すると、ビルドスクリプトを案内して非ゼロで終了する
- [x] 6.2 `scripts/build_lame_ios.sh` を書く（design D6）
  - 確認:
    - 実行後に `scripts/test/verify_lame_ios.sh` の全項目が合格する
    - `git -C third_party/lame status --porcelain` が空である
    - `git status --porcelain` に xcframework が現れない
- [x] 6.3 デコーダのバインディング（`LameDecoderBindings`）に、iOS を含むプラットフォームごとのライブラリ名を足す。エクスポート用の `LameEncBindings` は iOS では使わないので変えない。開けないときのエラーに、ライブラリ名と `scripts/build_lame_ios.sh` を含める（design D7）。先にテストを書く
  - 確認: ライブラリ名とエラーメッセージのテストが通る
- [x] 6.4 `.claude/CLAUDE.md` の開発コマンドと `docs/ios.md` に、`scripts/build_lame_ios.sh` と `scripts/test/verify_lame_ios.sh` を足す
  - 確認: 書いたとおりのコマンドで、ビルドと検証が通る

## 7. 結合確認

- [x] 7.1 iPad 実機で、`voices/` に置いた MP3（ID3v2 とカバー画像付きを含む）を v4.1 MF の参照音声に選んで読み上げる
  - 確認:
    - 選択肢に MP3 が出る
    - 参照音声の声で読み上げられる
    - アプリの一時ディレクトリに `irodori-ref-*.wav` が残らない
- [x] 7.2 `lame_enc_ffi.xcframework` を置かずに iOS をビルドし、MP3 と WAV の参照音声で読み上げる
  - 確認: MP3 は `scripts/build_lame_ios.sh` を案内するエラーになり、WAV は読み上げられる
  - 実機では行わず、ユーザの判断で完了とした（2026-12-10）。xcframework が無いときの案内は `mp3_decoder_test.dart` の `openLibrary` のテストで確かめている
- [x] 7.3 macOS と Windows で、MP3 のエクスポートと、audio.cpp の variant での MP3 の参照音声が、これまでどおり動く
  - 確認: エクスポートした MP3 が再生でき、v3 で MP3 の参照音声の読み上げができる

## 8. 最終確認

- [x] 8.1 code-reviewスキルを使用してコードレビューを実施
- [x] 8.2 codexスキルを使用して現在開発中のコードレビューを実施
- [x] 8.3 `fvm dart format lib test`でフォーマットを実行
- [x] 8.4 `fvm flutter analyze`でリントを実行
- [x] 8.5 `fvm flutter test`でテストを実行
