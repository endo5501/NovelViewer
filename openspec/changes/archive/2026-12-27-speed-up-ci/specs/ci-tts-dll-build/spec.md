# Spec Delta

## MODIFIED Requirements

### Requirement: CIパイプラインでPiper TTS DLLをビルドする

`scripts/build_piper_windows.bat` を実行し、CPU onlyの `piper_plus.dll` と `onnxruntime.dll` をビルドするか、ビルド済みのキャッシュから取り出さなければならない（MUST）。このステップは `flutter build windows` の前に実行されなければならない（MUST）。

#### Scenario: Piper DLLが正常にビルドされる
- **WHEN** Piper TTS DLLビルドステップが完了する
- **THEN** `build/windows/x64/runner/Release/piper_plus.dll` と `build/windows/x64/runner/Release/onnxruntime.dll` が存在する

#### Scenario: Piper DLLビルドがflutter buildより先に実行される
- **WHEN** CIパイプラインが実行される
- **THEN** Piper TTS DLLビルドステップは `flutter build windows --release` ステップより前に実行される

#### Scenario: キャッシュから取り出す
- **WHEN** 条件の一致するキャッシュがある状態で、Piper TTS DLLのステップが完了する
- **THEN** ビルドは行われず、`piper_plus.dll` と `onnxruntime.dll` が同じ場所に存在し、配布物に入れる ONNX Runtime の `LICENSE` も利用できる

### Requirement: CIパイプラインで speech.cpp の DLL をビルドする

`scripts/build_speech_windows.bat` を実行し、Vulkan 対応の `speech_cpp.dll` をビルドするか、ビルド済みのキャッシュから取り出さなければならない (MUST)。このステップは `flutter build windows` の前に実行されなければならない (MUST)。`third_party/speech.cpp` とその中の ggml は、既存の `submodules: recursive` チェックアウトで取得される。Vulkan SDK は既存のインストールステップのものを使う。

#### Scenario: speech.cpp の DLL が正常にビルドされる
- **WHEN** speech.cpp の DLL ビルドステップが完了する
- **THEN** `build/windows/x64/runner/Release/speech_cpp.dll` が存在する

#### Scenario: speech.cpp の DLL ビルドが flutter build より先に実行される
- **WHEN** CI パイプラインが実行される
- **THEN** speech.cpp の DLL ビルドステップは `flutter build windows --release` ステップより前に実行される

#### Scenario: キャッシュから取り出す
- **WHEN** 条件の一致するキャッシュがある状態で、speech.cpp の DLL のステップが完了する
- **THEN** ビルドは行われず、`build/windows/x64/runner/Release/speech_cpp.dll` が存在する

## ADDED Requirements

### Requirement: DLL のキャッシュは、ソースとビルド手順が同じときだけ使う

Piper と speech.cpp の DLL のキャッシュは、サブモジュールのコミット、ビルドスクリプトの内容、ランナーの OS の版がすべて一致するときだけ使わなければならない (MUST)。一部だけ一致するキャッシュを使ってはならない (MUST NOT)。キャッシュが無いときは、その場でビルドしなければならない (MUST)。

#### Scenario: サブモジュールを更新する
- **WHEN** `third_party/speech.cpp` のコミットを変えた後に、DLL を用意する
- **THEN** 以前のキャッシュは使われず、新しいソースから `speech_cpp.dll` がビルドされる

#### Scenario: ビルドスクリプトを変える
- **WHEN** `scripts/build_piper_windows.bat` を変えた後に、DLL を用意する
- **THEN** 以前のキャッシュは使われず、Piper の DLL がビルドされる

#### Scenario: キャッシュが消えている
- **WHEN** 条件の一致するキャッシュが無い状態で、リリースワークフローを実行する
- **THEN** DLL はその場でビルドされ、ワークフローは続く

#### Scenario: 取り出した DLL も存在を確かめる
- **WHEN** DLL をキャッシュから取り出す
- **THEN** ビルドしたときと同じ存在の検証が行われ、足りなければパイプラインはエラー終了する

### Requirement: DLL のキャッシュを main への push で用意する

CI は、main への push のときに、Piper と speech.cpp の DLL のキャッシュがあることを確かめ、無ければビルドして保存しなければならない (MUST)。タグの実行で保存したキャッシュは、別のタグの実行からは読めないためである。

#### Scenario: キャッシュが無い状態で push する
- **WHEN** 条件の一致するキャッシュが無い状態で、main にコミットが push される
- **THEN** DLL がビルドされて保存され、後のタグの実行から読める

#### Scenario: キャッシュがある状態で push する
- **WHEN** 条件の一致するキャッシュがある状態で、main にコミットが push される
- **THEN** DLL のビルドは行われない
