## Context

- iOS の Runner ターゲットは、Debug / Profile / Release の3構成とも `PRODUCT_BUNDLE_IDENTIFIER = com.endo5501.novelViewer` で、構成の値は `project.pbxproj` の Runner ターゲットの buildSettings にある。xcconfig は `Debug.xcconfig`（Debug）と `Release.xcconfig`（Profile と Release が共用）の2つだけで、どちらも `Local.xcconfig` と `Generated.xcconfig` を include するだけである。
- `Info.plist` の `CFBundleIdentifier` は `$(PRODUCT_BUNDLE_IDENTIFIER)` で、`CFBundleDisplayName` は `Novel Viewer`、`CFBundleURLSchemes` は `novelviewer` と、どちらも直接書かれている。
- flutter_tools（現在の stable）の `flutter drive` は、終了時に `FlutterDriverService.stop()` で `stopApp` と `uninstallApp` を呼ぶ（`drive/drive_service.dart`）。`--keep-app-running` を付けたときだけ `stop()` 自体が呼ばれない（`commands/drive.dart`）。
- アンインストールする ID は `IosProject.productBundleIdentifier(buildInfo)` で決まる。flavor が無ければ、scheme は `Runner`、構成はビルドモード名（`Profile` など）で、`xcodebuild -showBuildSettings` から読む（`xcode_project.dart`）。つまり、構成ごとに分けた ID が、インストールとアンインストールの両方に使われる。
- 普段使いのアプリを入れる経路は、`scripts/build_app.sh ios`（`flutter build ios` の既定の release）と `scripts/install_ios.sh`（release）だけである。
- iOS のアプリのデータのパスにはバンドル ID が入らない（コンテナは UUID）。そのため、`NovelLibraryService.migrateFromOldBundleId` はバンドル ID の変更の影響を受けない。

## Goals / Non-Goals

**Goals:**

- 付け忘れを起こしうる flag や手順に頼らず、構成そのもので、計測の実行が普段使いのアプリに届かないようにする。
- 計測用のアプリを残して、モデルを使い回せるようにする。

**Non-Goals:**

- 計測用のアプリのアイコンを変えること。表示名だけで区別する。
- 計測用のアプリで読書進捗の同期を使えるようにすること（OAuth クライアントの追加）。
- macOS / Windows の構成を変えること。macOS の `flutter drive -d macos` はアプリをアンインストールしない。
- 共有拡張（Share Extension）。ターゲットはまだ無い。将来追加するときは、拡張のバンドル ID がホストの ID で始まる必要があるので、構成ごとに `$(PRODUCT_BUNDLE_IDENTIFIER).Share` の形にする。

## Decisions

### D1: flavor ではなく、構成ごとにバンドル ID を分ける

Debug と Profile を `com.endo5501.novelViewer.measure` にし、Release だけを `com.endo5501.novelViewer` に残す。

- 選ばなかった案: flavor `measure` を追加する（scheme `measure` と構成 `Debug-measure` / `Profile-measure` / `Release-measure`）。`--flavor measure` を付けない `flutter drive --profile` は、これまでどおり普段使いのアプリを置き換えて削除する。docs やシェルの履歴、テストの冒頭コメントには flag の無いコマンドが残っている。そのため、付け忘れを防ぐラッパーが別に要り、症状への対処にとどまる。scheme と構成を3つ追加するので、pbxproj の差分も大きい。
- 失うもの: debug / profile の `flutter run` で、普段使いの蔵書を開けなくなる。この使い方はしていないことをユーザーに確認済み。

### D2: 表示名と URL スキームは、Runner ターゲットのユーザー定義のビルド設定で切り替える

Runner ターゲットの各構成の buildSettings に、`APP_DISPLAY_NAME` と `APP_URL_SCHEME` を `PRODUCT_BUNDLE_IDENTIFIER` と並べて置く。`Info.plist` の `CFBundleDisplayName` を `$(APP_DISPLAY_NAME)`、`CFBundleURLSchemes` の要素を `$(APP_URL_SCHEME)` にする。

| 構成 | `PRODUCT_BUNDLE_IDENTIFIER` | `APP_DISPLAY_NAME` | `APP_URL_SCHEME` |
|---|---|---|---|
| Release | `com.endo5501.novelViewer` | `Novel Viewer` | `novelviewer` |
| Profile | `com.endo5501.novelViewer.measure` | `NV Measure` | `novelviewer-measure` |
| Debug | `com.endo5501.novelViewer.measure` | `NV Measure` | `novelviewer-measure` |

- 選ばなかった案: Profile 用の xcconfig を新しく作り、値をそこに置く。Profile と Release は `Release.xcconfig` を共用しているので、新しいファイルと `baseConfigurationReference` の付け替えが要る。バンドル ID はもともと pbxproj にあるので、同じ場所に並べたほうが、構成ごとの違いが一か所で見える。
- URL スキームは、外すのではなく別の名前にする。plist の配列要素を構成によって消すことはビルド設定ではできず、別の名前なら、計測用のアプリでもスキームの受信を試せる。

### D3: 実機の計測コマンドには `--keep-app-running` を付ける

実機の計測では `flutter drive` に `--keep-app-running` を付ける。この flag は、計測の入口 `scripts/measure_ios.sh` が付ける（D6）。docs と各計測テストの冒頭コメントは、このスクリプトのコマンドを示す。計測用のアプリと、その `Documents/models/` のモデル、`Documents/benchmarks/` のレポートが端末に残る。speech.cpp の計測テストは、モデルのファイルがすでにあってサイズが一致すれば取得せず、SHA-256 の照合だけを行う（`integration_test/speech_cpp_ios_test.dart`）。そのため、2回目以降は取得を省ける。Piper のテストも、モデルが揃っていればモデルの取得を省く（`integration_test/piper_ios_synthesis_test.dart`）。

- 容量を空けるときは `xcrun devicectl device uninstall app --device <UDID> com.endo5501.novelViewer.measure` を使う（Simulator では `xcrun simctl uninstall <UDID> com.endo5501.novelViewer.measure`）。docs に載せる。
- flag を付け忘れても、消えるのは計測用のアプリだけである（D1）。この flag は利便のためのもので、安全のためのものではない。
- `--keep-app-running` を付けると、テストが終わってもアプリは動いたままになる。次の `flutter drive` は同じ ID のアプリをインストールし直すので、そのときに止まる。

### D4: 分離の確認は、Simulator で自動化したスクリプトで行う

`scripts/test/verify_ios_measurement_separation.sh` を作る。実機には触れない。

1. `xcodebuild -showBuildSettings` で、Release / Profile / Debug の `PRODUCT_BUNDLE_IDENTIFIER`、`APP_DISPLAY_NAME`、`APP_URL_SCHEME` を確かめる。
2. Simulator で、普段使いのアプリの代わりを用意する。Release は Simulator 向けにビルドできないので、debug の Simulator 用ビルドの `Info.plist` の `CFBundleIdentifier` を `com.endo5501.novelViewer` に書き換え、ad-hoc 署名し直したものを `simctl install` する。データコンテナに目印のファイルを置く。
3. 軽い計測テスト（`integration_test/ios_device_kind_test.dart`、`--dart-define=EXPECTED_IOS_DEVICE_KIND` は Simulator の種類に合わせる）を、`--keep-app-running` を付けない `flutter drive` で実行する。flag を付け忘れた場合と同じ条件で確かめるためである。
4. 代わりのアプリが残り、データコンテナのパスが変わらず、目印のファイルがあることを確かめる。

変更前の構成でこのスクリプトを実行すると、手順1と手順4で失敗する。これを TDD の「失敗するテスト」にする。

- 選ばなかった案: 実機で確かめる。データが消える事故の原因そのものなので、Simulator で通ったあとに、計測用のアプリが別に入ることだけを実機で目視する。

### D5: 実機での最初のビルドで、新しい App ID を自動署名に登録させる

`com.endo5501.novelViewer.measure` は、最初の実機ビルドのとき、Xcode の自動署名が App ID とプロビジョニングプロファイルを作る。`Local.xcconfig` の `DEVELOPMENT_TEAM` はそのまま使える。この手順は tasks の手作業の確認に入れる。

### D6: 実機の計測は入口スクリプト `scripts/measure_ios.sh` から始め、前の実行の残りを毎回片付ける

途中で止まった `flutter drive` は、`ios/Flutter/Generated.xcconfig` に `CONFIGURATION_BUILD_DIR=build/ios/iphoneos` を残す（Xcode に起動させるために Flutter が書き込み、正常に終わったときだけ消える）。次の drive は、ビルドの前に読んだこの設定から、成果物が `build/ios/iphoneos` にあると判断する。ところが実際のビルドは `build/ios/Profile-iphoneos` に出力されるので、`build/ios/iphoneos/Runner.app` に残っている別のビルドを Xcode に起動させる（flutter_tools `ios/mac.dart` の rsync と、`ios/devices.dart` の `_startAppOnCoreDevice`）。そこに `install_ios.sh` の署名済みの release ビルドがあれば、普段使いのアプリに上書きでインストールされる。2026-12-12 に iPad で、署名なしの release ビルドが起動できずに止まることを確かめた（code-review と Codex のレビューでも指摘された）。

構成の分離だけでは、この経路は防げない。そこで、実機の計測は入口スクリプトから始める。スクリプトは、毎回 drive の前に `Generated.xcconfig` の `CONFIGURATION_BUILD_DIR` の行と `build/ios/iphoneos/Runner.app` を消す。そのうえで `fvm flutter drive --profile --keep-app-running --driver=test_driver/integration_test.dart --target=<テスト> ...` を実行する。`--release`・`--debug`・`--no-keep-app-running` は受け付けない。

- 選ばなかった案: `fvm flutter clean` を docs に書いて人に任せる。忘れれば同じことが起き、実際に起きた。スクリプトの中で `flutter clean` を呼ぶ案も選ばなかった。`build/` 全体と Swift Package のキャッシュまで消え、毎回のビルドが遅くなるためである。
- 選ばなかった案: drive の途中（ビルドのあと、起動の前）で成果物の ID を確かめる。flutter_tools の中の処理なので、外からは割り込めない。
- 根本の原因は Flutter にある。Flutter で直ったら、このスクリプトの片付けは外せる。

## Risks / Trade-offs

- [`flutter drive` のアンインストールの仕組みが将来の stable で変わる] → D4 のスクリプトを残し、Flutter を上げたあとの計測の前に実行できるようにする。ID が構成で分かれている限り、普段使いのアプリが消えることはない。
- [無料のプロビジョニングでは、7日間に作れる App ID の数に上限がある] → 増える App ID は1つだけである。上限に当たったら、Xcode のエラーで分かる。
- [`--keep-app-running` で端末の容量が増える（v4.1 と v5 のモデルで最大約 6GB）] → docs に削除コマンドを載せる（D3）。
- [Debug / Profile で `flutter run` すると空の蔵書が開く] → ユーザーは使っていない。docs にも書く。
- [計測用のアプリでは同期を使えない] → 計測には不要。docs に書く。
- [今入っている、profile ビルドで置き換わったままの普段使いのアプリ] → 次に release ビルドを `install_ios.sh` で入れれば普段使いに戻る。この変更自体では何もしない。

## Migration Plan

1. この変更の後、実機で最初に計測を実行する前に、release ビルドの普段使いのアプリが入っていることを確かめる（`devicectl device info apps --bundle-id com.endo5501.novelViewer`）。
2. 最初の実機での計測は、念のため普段使いのアプリのデータを Mac に取り出してから実行する。`xcrun devicectl device copy from --device <UDID> --domain-type appDataContainer --domain-identifier com.endo5501.novelViewer --source <Documents か Library> --destination <Mac のフォルダ>` を使う。`install_ios.sh --backup` はバックアップのあとにインストールまで行うので、バックアップだけを取る目的には使わない（`--no-build` と組み合わせると、`build/ios/iphoneos/Runner.app` をインストールしようとする）。普段使いのアプリが残っていれば、以後はバックアップを省ける。
3. 戻すときは、pbxproj と `Info.plist` の変更を元に戻すだけでよい。端末に残った計測用のアプリは、D3 のコマンドで削除する。
