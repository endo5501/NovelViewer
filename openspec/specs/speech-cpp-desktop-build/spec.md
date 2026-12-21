# speech-cpp-desktop-build Specification

## Purpose

speech.cpp を macOS（Metal）と Windows（Vulkan）向けの共有ライブラリとしてビルドし、成果物を確かめ、デスクトップのアプリに同梱する方法を定める。デスクトップの Irodori-TTS v5 はこのライブラリで動く。

## Requirements

### Requirement: macOS ビルドスクリプトが Metal の dylib を生成する

`scripts/build_speech_macos.sh` は、`third_party/speech.cpp` を Metal バックエンドでビルドし、`macos/Frameworks/libspeech_cpp.dylib` を生成しなければならない (MUST)。Metal のシェーダーはバイナリに埋め込まなければならない (MUST)。install name は `@rpath/libspeech_cpp.dylib` でなければならない (MUST)。ビルドは submodule の作業ツリーを変更してはならない (MUST NOT)。

#### Scenario: dylib が生成される
- **WHEN** macOS 上で `scripts/build_speech_macos.sh` を実行する
- **THEN** `macos/Frameworks/libspeech_cpp.dylib` が生成され、arm64 の動的ライブラリである

#### Scenario: install name の確認
- **WHEN** 生成した dylib を `otool -D` で確認する
- **THEN** install name が `@rpath/libspeech_cpp.dylib` である

#### Scenario: ビルドしても submodule が汚れない
- **WHEN** `scripts/build_speech_macos.sh` を実行し終える
- **THEN** `git -C third_party/speech.cpp status --porcelain` の出力が空である

### Requirement: Windows ビルドスクリプトが Vulkan の DLL を生成する

`scripts/build_speech_windows.bat` は、`third_party/speech.cpp` を Vulkan バックエンドでビルドし、`speech_cpp.dll` を Flutter の Windows ランナーの出力先（`build/windows/x64/runner/Release/`）に置かなければならない (MUST)。途中のどの段階で失敗しても、非ゼロで終了しなければならない (MUST)。ビルドは submodule の作業ツリーを変更してはならない (MUST NOT)。

#### Scenario: DLL が生成される
- **WHEN** Vulkan SDK と Visual Studio の C++ ツールがある Windows で `scripts\build_speech_windows.bat` を実行する
- **THEN** `build/windows/x64/runner/Release/speech_cpp.dll` が存在する

#### Scenario: 構成に失敗したら止まる
- **WHEN** Vulkan SDK が無い環境でスクリプトを実行する
- **THEN** スクリプトは非ゼロで終了し、DLL は置かれない

### Requirement: 成果物は 1 つのライブラリで、C API だけを公開する

macOS の dylib と Windows の DLL は、ggml を静的にリンクした 1 つのファイルでなければならない (MUST)。実行時に依存してよいのは、OS のシステムライブラリと、Windows では GPU ドライバが提供する Vulkan ローダ（`vulkan-1.dll`）だけである (MUST)。外部に公開するシンボルは `speech_` で始まる C API だけでなければならない (MUST)。同じプロセスに入る audio.cpp と qwen3-tts.cpp の ggml と、シンボルがぶつからないようにするためである。

#### Scenario: macOS の依存
- **WHEN** `macos/Frameworks/libspeech_cpp.dylib` を `otool -L` で確認する
- **THEN** 自身以外の依存はすべて `/System/Library/` 配下か `/usr/lib/` 配下である

#### Scenario: macOS の公開シンボル
- **WHEN** dylib の外部定義シンボルを `nm -gU` で列挙する
- **THEN** `speech_` で始まらないシンボルは含まれず、Dart のバインディングが参照する関数がすべて含まれる

#### Scenario: Windows の依存
- **WHEN** `speech_cpp.dll` の依存 DLL を `dumpbin /dependents` で確認する
- **THEN** 依存は Windows に同梱されるシステム DLL と `vulkan-1.dll` だけで、MSVC ランタイムの DLL は含まれない

### Requirement: macOS 成果物の検証スクリプト

`scripts/test/verify_speech_macos.sh` は、macOS の成果物に関する要件（アーキテクチャ、install name、依存関係、公開シンボル、Metal シェーダーの埋め込み）を検査し、項目ごとの合否を報告しなければならない (MUST)。いずれかが不合格なら、非ゼロで終了しなければならない (MUST)。

#### Scenario: 正常な成果物の検証
- **WHEN** `scripts/build_speech_macos.sh` の直後に `scripts/test/verify_speech_macos.sh` を実行する
- **THEN** 全項目が合格と報告され、終了コードは 0 である

#### Scenario: 成果物が無い場合
- **WHEN** `macos/Frameworks/libspeech_cpp.dylib` が無い状態で検証スクリプトを実行する
- **THEN** dylib が無いことと、ビルドスクリプトを実行するよう促すメッセージが表示され、非ゼロで終了する

### Requirement: デスクトップで 3 つの ggml が同居しても合成が成り立つ

デスクトップのアプリは、audio.cpp の variant、speech.cpp の variant、Qwen3-TTS を、アプリを再起動せずに切り替えて合成できなければならない (MUST)。macOS（Metal）と Windows（Vulkan）の両方で確かめなければならない (MUST)。

#### Scenario: variant を行き来する
- **WHEN** 1 回の起動の中で、`v3` で 1 文、`v5` で 1 文、もう一度 `v3` で 1 文を読み上げる
- **THEN** 3 回とも、無音でも雑音でもない音声が返り、アプリは強制終了しない

#### Scenario: 別のエンジンを挟む
- **WHEN** `v5` で読み上げた後に Qwen3-TTS で読み上げ、また `v5` に戻す
- **THEN** どの読み上げも音声が返り、アプリは強制終了しない

#### Scenario: speech.cpp の variant どうしを行き来する
- **WHEN** 1 回の起動の中で、`v5` で 1 文、`v5-pdd4` で 1 文、`v3` で 1 文、もう一度 `v5-pdd4` で 1 文を読み上げる
- **THEN** どの読み上げも無音でも雑音でもない音声が返り、アプリは強制終了しない
