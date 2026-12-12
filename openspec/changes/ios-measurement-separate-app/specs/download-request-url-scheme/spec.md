## MODIFIED Requirements

### Requirement: カスタム URL スキームの登録

システムは、アプリ外部からダウンロード要求を受け取るためのカスタム URL スキーム `novelviewer` を、iOS（Release 構成）と macOS のアプリバンドルに登録しなければならない (MUST)。登録は各プラットフォームの `Info.plist` の `CFBundleURLTypes` で行うものとする (SHALL)。

Windows および Linux にはスキームを登録してはならない (MUST NOT)。Windows はスキーム起動が既存プロセスとは別のプロセスを立ち上げるため、同一の SQLite ファイルを複数プロセスが掴む問題を先に解決する必要があり、本仕様の対象外とする。

#### Scenario: iOS でスキームが登録されている
- **WHEN** iOS 向けに Release 構成でビルドされたアプリバンドルの `Info.plist` を検査する
- **THEN** `CFBundleURLTypes` に `novelviewer` スキームが含まれる

#### Scenario: macOS でスキームが登録されている
- **WHEN** macOS 向けにビルドされたアプリバンドルの `Info.plist` を検査する
- **THEN** `CFBundleURLTypes` に `novelviewer` スキームが含まれる

#### Scenario: Windows にはスキームを登録しない
- **WHEN** Windows 向けのインストーラ定義およびアプリ起動処理を検査する
- **THEN** `novelviewer` スキームのハンドラ登録は行われていない

## ADDED Requirements

### Requirement: iOS の計測用アプリは別のスキームを登録する

Debug / Profile 構成でビルドされる iOS の計測用アプリ（バンドル ID `com.endo5501.novelViewer.measure`）は、`novelviewer` を登録してはならず (MUST NOT)、代わりに `novelviewer-measure` を登録するものとする (SHALL)。両方のアプリが同じスキームを名乗ると、ショートカットからのダウンロード要求がどちらに届くかが定まらないためである。

#### Scenario: 計測用アプリのスキーム
- **WHEN** iOS 向けに Profile 構成または Debug 構成でビルドされたアプリバンドルの `Info.plist` を検査する
- **THEN** `CFBundleURLTypes` に `novelviewer-measure` スキームが含まれ、`novelviewer` スキームは含まれない
