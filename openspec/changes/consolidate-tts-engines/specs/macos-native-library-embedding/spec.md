# Spec Delta

## MODIFIED Requirements

### Requirement: 同梱される dylib 集合が期待どおりである

全ネイティブライブラリをビルド済みの状態で macOS ビルドを実行したとき、`Runner.app/Contents/Frameworks/` には `liblame_enc_ffi.dylib` / `libpiper_plus.dylib` / `libonnxruntime.dylib` / `libspeech_cpp.dylib` の4件が同梱されなければならない (MUST)。これ以外の `.dylib` を同梱してはならない (MUST NOT)。以前のビルドがアプリに入れた `.dylib` のうち、`macos/Frameworks/` に無くなったものは、`Embed Native Libraries` フェーズが取り除かなければならない (MUST)。

#### Scenario: 同梱集合の確認

- **WHEN** 全ネイティブライブラリをビルドした状態で `fvm flutter build macos` を実行し、`Runner.app/Contents/Frameworks/*.dylib` を列挙する
- **THEN** 上記4件と一致し、バージョン付きの `libonnxruntime.*.dylib` や `libpiper_plus.*.dylib`、旧名の `libpiper_tts_ffi.dylib`、廃止した `libqwen3_tts_ffi.dylib` と `libaudiocpp_ffi.dylib` などの余分なファイルが含まれない

#### Scenario: 以前のビルドが入れた dylib が残っている

- **WHEN** `macos/Frameworks/` から `.dylib` を消した後、`build/` を消さずに macOS ビルドを実行する
- **THEN** 消した `.dylib` は `Runner.app/Contents/Frameworks/` に残らない
