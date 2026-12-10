## ADDED Requirements

### Requirement: CIパイプラインで speech.cpp の DLL をビルドする

`scripts/build_speech_windows.bat` を実行し、Vulkan 対応の `speech_cpp.dll` をビルドしなければならない (MUST)。このステップは `flutter build windows` の前に実行されなければならない (MUST)。`third_party/speech.cpp` とその中の ggml は、既存の `submodules: recursive` チェックアウトで取得される。Vulkan SDK は既存のインストールステップのものを使う。

#### Scenario: speech.cpp の DLL が正常にビルドされる
- **WHEN** speech.cpp の DLL ビルドステップが完了する
- **THEN** `build/windows/x64/runner/Release/speech_cpp.dll` が存在する

#### Scenario: speech.cpp の DLL ビルドが flutter build より先に実行される
- **WHEN** CI パイプラインが実行される
- **THEN** speech.cpp の DLL ビルドステップは `flutter build windows --release` ステップより前に実行される

### Requirement: CIパイプラインで speech.cpp の DLL の存在を検証する

speech.cpp の DLL ビルドの後に、`build/windows/x64/runner/Release/speech_cpp.dll` の存在を検証しなければならない (MUST)。存在しない場合、パイプラインをエラー終了しなければならない (MUST)。

#### Scenario: DLL が存在する場合は成功
- **WHEN** 検証ステップが実行され、`speech_cpp.dll` が存在する
- **THEN** ステップは正常終了する

#### Scenario: DLL が存在しない場合はエラー
- **WHEN** 検証ステップが実行され、`speech_cpp.dll` が存在しない
- **THEN** パイプラインはエラー終了する
