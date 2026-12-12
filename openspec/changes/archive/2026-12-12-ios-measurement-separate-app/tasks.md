## 1. 分離を確かめるスクリプト（テストを先に）

- [x] 1.1 `scripts/test/verify_ios_measurement_separation.sh` を作る（design D4）。手順は次の2つ。(a) `xcodebuild -showBuildSettings` で、Runner の Release / Profile / Debug の `PRODUCT_BUNDLE_IDENTIFIER`・`APP_DISPLAY_NAME`・`APP_URL_SCHEME` を design D2 の表と照合する。(b) 起動済みの Simulator（UDID を引数で受け取る）に、ID を `com.endo5501.novelViewer` に書き換えて ad-hoc 署名した代わりのアプリを入れ、データコンテナに目印のファイルを置く。そのうえで `--keep-app-running` を付けない `flutter drive` で `integration_test/ios_device_kind_test.dart` を実行し、代わりのアプリが残っていること、コンテナのパスが同じこと、目印のファイルがあることを確かめる。(b) は `--static-only` で省けるようにする。実機には触れない。
- [x] 1.2 変更前の構成でスクリプトを実行し、(a) が失敗することと、(b) で代わりのアプリが消えて失敗することを確かめる（ID が同じなので `flutter drive` に削除される）。失敗の出力を確認したら、スクリプトをコミットする。

## 2. 構成ごとのバンドル ID・表示名・URL スキーム

- [x] 2.1 `ios/Runner.xcodeproj/project.pbxproj` の Runner ターゲットで、Debug / Profile の `PRODUCT_BUNDLE_IDENTIFIER` を `com.endo5501.novelViewer.measure` にする。3構成に `APP_DISPLAY_NAME` と `APP_URL_SCHEME` を design D2 の表のとおり加える。RunnerTests ターゲットは変えない。1.1 の (a) が通ることを確かめる。
- [x] 2.2 `ios/Runner/Info.plist` の `CFBundleDisplayName` を `$(APP_DISPLAY_NAME)`、`CFBundleURLSchemes` の要素を `$(APP_URL_SCHEME)` にする。`fvm flutter build ios --simulator --debug` のアプリバンドルの `Info.plist` を `plutil -p` で見て、ID が `.measure`、表示名が `NV Measure`、スキームが `novelviewer-measure` であることを確かめる。`fvm flutter build ios --release --no-codesign` のバンドルで、ID・`Novel Viewer`・`novelviewer` であることを確かめる。
- [x] 2.3 Simulator で 1.1 のスクリプトを（`--static-only` なしで）実行し、すべて通ることを確かめる。ビルドのあとに、追跡しているファイルが書き換わっていないことを `git status` で確かめる。

## 3. 計測手順とコメントの更新

- [x] 3.1 `test_driver/integration_test.dart` の冒頭コメントを改める。`flutter drive` が削除するのは計測用のアプリ（`com.endo5501.novelViewer.measure`）であること、実機では `--keep-app-running` を付けて残すこと。内容を読んで確かめる。
- [x] 3.2 `integration_test/speech_cpp_ios_test.dart`・`piper_ios_synthesis_test.dart`・`on_device_llm_runaway_test.dart` の冒頭コメントのコマンドに、実機では `--keep-app-running` を付ける。「アプリのデータをバックアップする」「実行後にアプリが消える」という説明は、計測用のアプリに合わせて改める。`grep -n "back up\|uninstall" integration_test/*.dart` で古い記述が残っていないことを確かめる。
- [x] 3.3 `docs/ios.md` を改める。計測用のアプリの節を足す（ID・表示名・URL スキーム、debug / profile が計測用のアプリになること、同期が使えないこと、削除コマンド `xcrun devicectl device uninstall app` と `xcrun simctl uninstall`）。各計測コマンドに `--keep-app-running` を付ける。計測前のバックアップの手順と、計測後に release を入れ直して書き戻す手順は外す。`flutter drive` がアプリを削除するという説明は、計測用のアプリのことだと改める。`ios-build-target` の spec 差分のシナリオと照らして確かめる。
- [x] 3.4 `.claude/CLAUDE.md` の開発コマンドに `scripts/test/verify_ios_measurement_separation.sh` を加え、iOS の計測が別アプリ（`.measure`）で動くことを一行で書く。内容を読んで確かめる。

## 4. 実機での確認（手作業）

- [x] 4.1 ユーザーに確認してから進める。実機に release ビルドの普段使いのアプリが入っていることを `xcrun devicectl device info apps --bundle-id com.endo5501.novelViewer` で確かめる。入っていなければ `scripts/install_ios.sh` で入れる。念のため、データを Mac に取り出しておく（`install_ios.sh` にはバックアップだけを取るオプションが無い。`--backup --no-build` は `build/ios/iphoneos` のビルドをインストールまでするので、そこに署名済みの release ビルドがあるときだけ使う。2026-12-12 は署名なしのビルドが残っていてインストールが失敗し、バックアップだけが取れた）。
- [x] 4.2 実機で `integration_test/ios_device_kind_test.dart` を `flutter drive --profile --keep-app-running` で実行する。最初のビルドで、自動署名が `com.endo5501.novelViewer.measure` の App ID を登録することを確かめる（失敗したら Xcode でターゲットの Signing を開いて登録する）。
- [x] 4.3 実行のあと、ホーム画面に `Novel Viewer` と `NV Measure` の2つがあること、`Novel Viewer` を開くと小説が残っていることを、ユーザーに確かめてもらう。`devicectl device info apps` で両方の ID が入っていることも確かめる。

## 5. 計測の入口スクリプト（レビューの指摘への対応、design D6）

- [x] 5.1 `scripts/test/measure_ios_test.sh` を先に書く。`scripts/measure_ios.sh` を一時ディレクトリの偽のプロジェクトにコピーし、スタブの `fvm` で実行する。確かめるのは次のこと。`Generated.xcconfig` の `CONFIGURATION_BUILD_DIR` の行だけが消え、ほかの行は残る。`build/ios/iphoneos/Runner.app` が消える。fvm に `flutter drive --profile --keep-app-running --driver=test_driver/integration_test.dart --target=<テスト>` と、残りの引数（`-d`・`--dart-define`）がそのまま渡る。`--release`・`--debug`・`--no-keep-app-running` を渡すと、片付けもせず fvm も呼ばずに失敗する。引数が無ければ使い方を出して失敗する。スクリプトが無い状態でテストが失敗することを確かめ、コミットする。
- [x] 5.2 `scripts/measure_ios.sh` を実装し、5.1 のテストが通ることを確かめる。
- [x] 5.3 `docs/ios.md`・各計測テストの冒頭コメント・`test_driver/integration_test.dart`・`.claude/CLAUDE.md` の実機の計測コマンドを `scripts/measure_ios.sh` に置き換える。「止まったあとは `fvm flutter clean`」の説明は、スクリプトが毎回片付けることに改める。`grep -rn "flutter drive --profile" docs integration_test test_driver .claude/CLAUDE.md` で、実機の直接のコマンドが残っていないことを確かめる。
- [x] 5.4 ユーザーに確認してから、iPad で `scripts/measure_ios.sh integration_test/ios_device_kind_test.dart -d <UDID> --dart-define=EXPECTED_IOS_DEVICE_KIND=pad` を実行し、通ることを確かめる。
- [x] 5.5 （2回目のレビューの指摘）`install_ios.sh` が、`build/ios/iphoneos/Runner.app` の `CFBundleIdentifier` が `com.endo5501.novelViewer` でなければ、バックアップもインストールもせずに止まるようにする。`scripts/test/install_ios_test.sh` に、計測用の ID と、ID が読めない場合のケースを先に足して失敗を確かめ、実装後に通ることを確かめる。`docs/ios.md` の「ビルドとインストール」に書く。
- [x] 5.6 （2回目のレビューの指摘）`measure_ios.sh` が `--use-application-binary`（`=` 付きも）と、`--no-keep-app-running=…`・`--keep-app-running=…` も拒否するようにする。`scripts/test/measure_ios_test.sh` に先にケースを足して失敗を確かめ、実装後に通ることを確かめる。

## 6. 最終確認

- [x] 6.1 code-reviewスキルを使用してコードレビューを実施
- [x] 6.2 codexスキルを使用して現在開発中のコードレビューを実施
- [x] 6.3 `fvm dart format lib test`でフォーマットを実行
- [x] 6.4 `fvm flutter analyze`でリントを実行
- [x] 6.5 `fvm flutter test`でテストを実行
