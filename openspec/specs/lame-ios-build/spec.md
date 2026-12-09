# lame-ios-build Specification

## Purpose

LAME のラッパー `lame_enc_ffi` を iOS 向けの xcframework としてビルドし、成果物を検証する方法を定める。iOS で参照音声の MP3 をデコードするために使う。

## Requirements

### Requirement: iOS ビルドスクリプトが lame_enc_ffi の xcframework を生成する

`scripts/build_lame_ios.sh` は、iOS 実機（`iphoneos`, arm64）と iOS Simulator（`iphonesimulator`, arm64）の 2 スライスを持つ `ios/Frameworks/lame_enc_ffi.xcframework` を生成しなければならない (MUST)。各スライスは、バイナリと `Info.plist` を含む動的 framework `lame_enc_ffi.framework` でなければならない (MUST)。最小 OS は Runner の `IPHONEOS_DEPLOYMENT_TARGET` を超えてはならない (MUST NOT)。成果物は Git で管理してはならない (MUST NOT)。

#### Scenario: xcframework が生成される
- **WHEN** macOS 上で `scripts/build_lame_ios.sh` を実行する
- **THEN** `ios/Frameworks/lame_enc_ffi.xcframework` が生成され、`ios-arm64` と `ios-arm64-simulator` の 2 スライスだけを含む

#### Scenario: 最小 OS が Runner を超えない
- **WHEN** 各スライスのバイナリの最小 OS バージョンを、Runner の `IPHONEOS_DEPLOYMENT_TARGET` と比べる
- **THEN** バイナリの最小 OS バージョンは Runner の値以下である

#### Scenario: 成果物は Git 管理外
- **WHEN** ビルド後に `git status --porcelain` を確認する
- **THEN** `ios/Frameworks/lame_enc_ffi.xcframework` は追跡対象にも未追跡ファイルにも現れない

### Requirement: ビルドの失敗と再実行で成果物を壊さない

スクリプトは既存の xcframework を置き換え、古いスライスを残してはならない (MUST NOT)。ビルドが途中で失敗したときは非ゼロで終了し、`ios/Frameworks/` の既存の成果物を変更してはならない (MUST NOT)。`third_party/lame` の作業ツリーを変更してはならない (MUST NOT)。

#### Scenario: 再実行で古い成果物が残らない
- **WHEN** xcframework が既に存在する状態でスクリプトを再実行する
- **THEN** 生成された xcframework には今回のビルドのスライスだけが含まれる

#### Scenario: ビルドしても submodule が汚れない
- **WHEN** `scripts/build_lame_ios.sh` を実行し終える
- **THEN** `git -C third_party/lame status --porcelain` の出力が空である

### Requirement: lame_enc_ffi framework の依存とシンボル

各スライスは、実行時に iOS のシステムライブラリ以外に依存してはならない (MUST NOT)。install name は `@rpath/lame_enc_ffi.framework/lame_enc_ffi` でなければならない (MUST)。Dart のバインディングが参照する関数は外部公開シンボルとして含まれなければならない (MUST)。`lame_enc_` で始まらないシンボル（静的にリンクした LAME と mpglib）は外部に公開してはならない (MUST NOT)。

#### Scenario: 依存の確認
- **WHEN** 各スライスのバイナリを `otool -L` で確認する
- **THEN** 自身以外の依存はすべて `/System/Library/` 配下か `/usr/lib/` 配下である

#### Scenario: 公開シンボルはラッパーの関数だけ
- **WHEN** 各スライスのバイナリの外部定義シンボルを `nm -gU` で列挙する
- **THEN** `lame_enc_` で始まらないシンボルは、リンカが生成する Mach-O のヘッダシンボルを除いて含まれず、Dart のバインディングが参照する関数がすべて含まれる

### Requirement: iOS 成果物の検証スクリプト

`scripts/test/verify_lame_ios.sh` は、本 capability の成果物に関する要件（スライス構成、アーキテクチャ、Info.plist、最小 OS、依存関係、install name、公開シンボル）を検査し、項目ごとの合否を報告しなければならない (MUST)。いずれかが不合格なら、非ゼロで終了しなければならない (MUST)。

#### Scenario: 正常な成果物の検証
- **WHEN** `scripts/build_lame_ios.sh` の直後に `scripts/test/verify_lame_ios.sh` を実行する
- **THEN** 全項目が合格と報告され、終了コードは 0 である

#### Scenario: 成果物が無い場合
- **WHEN** `ios/Frameworks/lame_enc_ffi.xcframework` が存在しない状態で検証スクリプトを実行する
- **THEN** xcframework が無いことと、ビルドスクリプトを実行するよう促すメッセージが表示され、非ゼロで終了する
