# Spec Delta

## ADDED Requirements

### Requirement: デスクトップで Irodori-TTS と Piper を切り替えても合成が成り立つ

デスクトップのアプリは、Irodori-TTS と Piper を、アプリを再起動せずに切り替えて合成できなければならない (MUST)。macOS（Metal）と Windows（Vulkan）の両方で確かめなければならない (MUST)。

#### Scenario: エンジンを行き来する
- **WHEN** 1 回の起動の中で、Irodori-TTS で 1 文、Piper で 1 文、もう一度 Irodori-TTS で 1 文を読み上げる
- **THEN** 3 回とも、無音でも雑音でもない音声が返り、アプリは強制終了しない

## MODIFIED Requirements

### Requirement: 成果物は 1 つのライブラリで、C API だけを公開する

macOS の dylib と Windows の DLL は、ggml を静的にリンクした 1 つのファイルでなければならない (MUST)。実行時に依存してよいのは、OS のシステムライブラリと、Windows では GPU ドライバが提供する Vulkan ローダ（`vulkan-1.dll`）だけである (MUST)。外部に公開するシンボルは `speech_` で始まる C API だけでなければならない (MUST)。同じプロセスに入るほかのライブラリと、シンボルがぶつからないようにするためである。

#### Scenario: macOS の依存
- **WHEN** `macos/Frameworks/libspeech_cpp.dylib` を `otool -L` で確認する
- **THEN** 自身以外の依存はすべて `/System/Library/` 配下か `/usr/lib/` 配下である

#### Scenario: macOS の公開シンボル
- **WHEN** dylib の外部定義シンボルを `nm -gU` で列挙する
- **THEN** `speech_` で始まらないシンボルは含まれず、Dart のバインディングが参照する関数がすべて含まれる

#### Scenario: Windows の依存
- **WHEN** `speech_cpp.dll` の依存 DLL を `dumpbin /dependents` で確認する
- **THEN** 依存は Windows に同梱されるシステム DLL と `vulkan-1.dll` だけで、MSVC ランタイムの DLL は含まれない

## REMOVED Requirements

### Requirement: デスクトップで 3 つの ggml が同居しても合成が成り立つ
**Reason**: ggml を使うライブラリが speech.cpp だけになるため。
**Migration**: 「デスクトップで Irodori-TTS と Piper を切り替えても合成が成り立つ」が引き継ぐ。
