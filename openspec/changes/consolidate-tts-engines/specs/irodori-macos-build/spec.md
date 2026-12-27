# Spec Delta

## REMOVED Requirements

### Requirement: macOS ビルドスクリプトが libomp を静的リンクする
**Reason**: audio.cpp の実行系を廃止するため。
**Migration**: macOS のビルドは `speech-cpp-desktop-build` が定める。libomp は不要になる。

### Requirement: 成果物 dylib が外部ライブラリに依存しない
**Reason**: audio.cpp の実行系を廃止するため。
**Migration**: macOS のビルドは `speech-cpp-desktop-build` が定める。libomp は不要になる。

### Requirement: libomp 未導入時に原因を示して失敗する
**Reason**: audio.cpp の実行系を廃止するため。
**Migration**: macOS のビルドは `speech-cpp-desktop-build` が定める。libomp は不要になる。

### Requirement: Metal バックエンドを有効にしてビルドする
**Reason**: audio.cpp の実行系を廃止するため。
**Migration**: macOS のビルドは `speech-cpp-desktop-build` が定める。libomp は不要になる。

### Requirement: model spec を共有ライブラリへコンパイル時埋め込みする
**Reason**: audio.cpp の実行系を廃止するため。
**Migration**: macOS のビルドは `speech-cpp-desktop-build` が定める。libomp は不要になる。

### Requirement: 成果物を macos/Frameworks に配置する
**Reason**: audio.cpp の実行系を廃止するため。
**Migration**: macOS のビルドは `speech-cpp-desktop-build` が定める。libomp は不要になる。

### Requirement: Runner.app に dylib を同梱する
**Reason**: audio.cpp の実行系を廃止するため。
**Migration**: macOS のビルドは `speech-cpp-desktop-build` が定める。libomp は不要になる。

### Requirement: macOS ビルド前提条件を README に明記する
**Reason**: audio.cpp の実行系を廃止するため。
**Migration**: macOS のビルドは `speech-cpp-desktop-build` が定める。libomp は不要になる。

### Requirement: macOS 実機で Irodori-TTS の合成が成立する
**Reason**: audio.cpp の実行系を廃止するため。
**Migration**: macOS のビルドは `speech-cpp-desktop-build` が定める。libomp は不要になる。
