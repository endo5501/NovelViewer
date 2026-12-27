# Spec Delta

## REMOVED Requirements

### Requirement: qwen3_tts_ffi がVulkanバックエンドをリンクする
**Reason**: Qwen3-TTS を廃止するため。
**Migration**: Windows の Vulkan 対応は speech.cpp のビルド（`speech-cpp-desktop-build`）が担う。

### Requirement: target_link_directoriesにVulkanディレクトリを含む
**Reason**: Qwen3-TTS を廃止するため。
**Migration**: Windows の Vulkan 対応は speech.cpp のビルド（`speech-cpp-desktop-build`）が担う。

### Requirement: qwen3-tts-cli がVulkanバックエンドをリンクする
**Reason**: Qwen3-TTS を廃止するため。
**Migration**: Windows の Vulkan 対応は speech.cpp のビルド（`speech-cpp-desktop-build`）が担う。

### Requirement: ビルドスクリプトのコメント明確化
**Reason**: Qwen3-TTS を廃止するため。
**Migration**: Windows の Vulkan 対応は speech.cpp のビルド（`speech-cpp-desktop-build`）が担う。
