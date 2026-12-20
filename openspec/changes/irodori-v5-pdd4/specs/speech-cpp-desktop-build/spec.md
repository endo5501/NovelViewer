## MODIFIED Requirements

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
