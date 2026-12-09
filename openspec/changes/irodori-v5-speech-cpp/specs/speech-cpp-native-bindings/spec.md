## MODIFIED Requirements

### Requirement: プラットフォームごとのライブラリ名

バインディングは、次のライブラリを開かなければならない (MUST)。

| プラットフォーム | ライブラリ名 |
|---|---|
| iOS | `speech_cpp.framework/speech_cpp` |
| macOS | `libspeech_cpp.dylib` |
| Windows | `speech_cpp.dll` |

speech.cpp のライブラリを用意していないプラットフォームでは、ライブラリ名を求めたときに、未対応であることを示すエラーを返さなければならない (MUST)。

#### Scenario: iOS のライブラリ名
- **WHEN** iOS 向けのライブラリ名を求める
- **THEN** `speech_cpp.framework/speech_cpp` が返る

#### Scenario: macOS のライブラリ名
- **WHEN** macOS 向けのライブラリ名を求める
- **THEN** `libspeech_cpp.dylib` が返る

#### Scenario: Windows のライブラリ名
- **WHEN** Windows 向けのライブラリ名を求める
- **THEN** `speech_cpp.dll` が返る

#### Scenario: 未対応のプラットフォーム
- **WHEN** speech.cpp のライブラリを用意していないプラットフォーム（Linux）のライブラリ名を求める
- **THEN** 未対応であることを示すエラーになる

### Requirement: ライブラリが無いときはビルド手順を案内する

ライブラリを開けなかったとき、バインディングは、開こうとしたライブラリ名と、それを作るビルドスクリプトを含むエラーを返さなければならない (MUST)。ビルドスクリプトは、iOS では `scripts/build_speech_ios.sh`、macOS では `scripts/build_speech_macos.sh`、Windows では `scripts/build_speech_windows.bat` である。

#### Scenario: iOS で framework が無い
- **WHEN** 存在しない framework を iOS 向けの手順で開こうとする
- **THEN** 開こうとしたライブラリ名と `scripts/build_speech_ios.sh` を含むエラーになる

#### Scenario: macOS で dylib が無い
- **WHEN** 存在しない dylib を macOS 向けの手順で開こうとする
- **THEN** 開こうとしたライブラリ名と `scripts/build_speech_macos.sh` を含むエラーになる

#### Scenario: Windows で DLL が無い
- **WHEN** 存在しない DLL を Windows 向けの手順で開こうとする
- **THEN** 開こうとしたライブラリ名と `scripts/build_speech_windows.bat` を含むエラーになる

## ADDED Requirements

### Requirement: 小数のオプションを設定できる

バインディングは、リクエストの小数のオプション（`cfg_scale_speaker` など）を、名前と値で設定できなければならない (MUST)。名前は、ほかのオプションと同じく speech.cpp が実行時に返す識別子に変換して渡す。値が有限でないとき、または speech.cpp が範囲外として拒否したときは、オプションの名前と speech.cpp の詳細を含むエラーにしなければならない (MUST)。

#### Scenario: 小数のオプションの設定
- **WHEN** v5 のリクエストに `cfg_scale_speaker` 6.0 を設定する
- **THEN** speech.cpp が `cfg_scale_speaker` に対して返した識別子で、6.0 がリクエストに設定される

#### Scenario: 拒否された値
- **WHEN** speech.cpp が範囲外として拒否する値を小数のオプションに設定する
- **THEN** オプションの名前と speech.cpp の詳細を含むエラーになる
