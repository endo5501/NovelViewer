# Spec Delta

## MODIFIED Requirements

### Requirement: CIパイプラインでサブモジュールを再帰的にクローンする

`actions/checkout` ステップで `submodules: recursive` を指定し、`third_party/speech.cpp` とそのサブモジュール（ggml）、`third_party/piper-plus`、`third_party/lame` をクローンしなければならない（MUST）。

#### Scenario: サブモジュールが正常にクローンされる
- **WHEN** CIワークフローがcheckoutステップを実行する
- **THEN** `third_party/speech.cpp/` ディレクトリとその中の `ggml/` ディレクトリが存在する

### Requirement: CIパイプラインでVulkan SDKをインストールする

speech.cpp の DLL をビルドするときは、その前にVulkan SDKをサイレントインストールし、環境変数 `VULKAN_SDK` と `PATH` を設定しなければならない（MUST）。DLL をキャッシュから使うときは、インストールを省いてよい（MAY）。

#### Scenario: Vulkan SDKが正常にインストールされる
- **WHEN** Vulkan SDKインストールステップが完了する
- **THEN** `VULKAN_SDK` 環境変数が設定され、`glslc` コマンドがPATH上で利用可能になる

## REMOVED Requirements

### Requirement: CIパイプラインでTTS DLLをビルドする
**Reason**: Qwen3-TTS を廃止するため。
**Migration**: 対象の DLL を配布しなくなる。Irodori-TTS の DLL は speech.cpp のビルドステップが用意する。

### Requirement: CIパイプラインで audiocpp DLL をビルドする
**Reason**: audio.cpp の実行系を廃止するため。
**Migration**: 対象の DLL を配布しなくなる。Irodori-TTS の DLL は speech.cpp のビルドステップが用意する。

### Requirement: CIパイプラインで audiocpp DLL と model spec の存在を検証する
**Reason**: audio.cpp の実行系を廃止するため。
**Migration**: 対象の DLL を配布しなくなる。Irodori-TTS の DLL は speech.cpp のビルドステップが用意する。
