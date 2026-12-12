## Why

iPad / iPhone の計測テスト（`integration_test/` の Piper・speech.cpp・オンデバイス LLM）は `flutter drive --profile` で実行する。このとき、普段使いの NovelViewer と同じバンドル ID（`com.endo5501.novelViewer`）でアプリがビルドされ、上書きでインストールされる。さらに `flutter drive` は、実行が終わると `stopApp` → `uninstallApp` を必ず呼ぶ（flutter_tools `drive/drive_service.dart` の `stop()`）。そのため、計測のたびに、読者の小説・読書進捗・設定がアプリごと消える。これまで iPad で何度か起きたデータの消失はこれが原因だった。そのため実機で計測する前には毎回バックアップと書き戻しが要り、手順を忘れれば取り返しがつかない（iCloud バックアップは無い）。

## What Changes

- iOS の Runner ターゲットで、**Debug と Profile の構成のバンドル ID を `com.endo5501.novelViewer.measure` に変える**。Release は `com.endo5501.novelViewer` のまま。実機での計測は profile ビルドでしか動かず、普段使いのアプリは release ビルドでしか入れない（`scripts/build_app.sh ios`、`scripts/install_ios.sh`）。そのため、flag を付けずに `flutter drive` を実行しても、普段使いのアプリには届かない。
- 計測用のアプリは、ホーム画面と Files アプリで区別できるよう、別の表示名にする。
- 計測用のアプリでは、カスタム URL スキームを `novelviewer` ではなく別の名前で登録する。両方のアプリが同じスキームを名乗ると、Safari のショートカットからのダウンロード要求が計測用のアプリに届くおそれがあるため。
- 実機の計測手順では `flutter drive` に `--keep-app-running` を付ける。計測用のアプリを端末に残し、モデル（v5 で約 1.7GB）を毎回取得し直さずに済むようにする。端末の `Documents/benchmarks/` のレポートや WAV もあとで取り出せる。容量を空けるときのために、計測用のアプリを削除するコマンドも docs に載せる。
- 計測の前にバックアップを取る手順と、計測のあとに release ビルドを入れ直してデータを書き戻す手順は、不要になるので docs から外す。`flutter drive` がアプリを削除するという説明は、「削除されるのは計測用のアプリ」に改める。
- **BREAKING（開発手順）**: 実機や Simulator で debug / profile ビルドを `flutter run` すると、普段使いのアプリではなく計測用のアプリ（空の蔵書）が起動する。この使い方はしていないことをユーザーに確認済み。

## Capabilities

### New Capabilities

なし

### Modified Capabilities

- `ios-build-target`: 構成ごとのバンドル ID と表示名の要件を追加する。docs の要件（計測前のバックアップ、`flutter drive` によるアプリ削除の説明）を、計測用のアプリが別アプリになったことに合わせて改める。
- `download-request-url-scheme`: iOS で `novelviewer` スキームを登録するのは Release 構成のアプリだけとし、計測用のアプリは別のスキームを登録する。

## Impact

- `ios/Runner.xcodeproj/project.pbxproj`: Runner ターゲットの Debug / Profile 構成のバンドル ID と、表示名・URL スキーム用のビルド設定。RunnerTests ターゲットは変えない。
- `ios/Runner/Info.plist`: `CFBundleDisplayName` と `CFBundleURLSchemes` をビルド設定で切り替える。
- `test_driver/integration_test.dart` と `integration_test/` の各計測テストの冒頭コメント、`docs/ios.md`、`.claude/CLAUDE.md`。
- 署名: 新しい App ID は、最初の実機ビルドのときに自動署名で登録される（無料のプロビジョニングでは App ID の数に上限がある）。
- 読書進捗の同期: iOS の OAuth クライアント ID は普段使いのバンドル ID に結びついているので、計測用のアプリでは同期を使えない。計測には不要なので対応しない。
- 新しく `scripts/measure_ios.sh`（実機の計測の入口、design D6）とそのテストを加える。
- `scripts/install_ios.sh` は、インストールする `Runner.app` が普段使いの ID であることを確かめる。debug / profile のビルドが同じ場所に置かれ、計測用のアプリになったため（レビューの指摘）。
- macOS / Windows のビルドと `scripts/build_app.sh` は変わらない。
