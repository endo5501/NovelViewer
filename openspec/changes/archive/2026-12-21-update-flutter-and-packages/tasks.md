# Tasks

## 1. Flutter

- [x] 1.1 `fvm flutter upgrade` で stable を 3.50.3 にし、`fvm flutter clean --include-xcode-workspace` を実行する（検証は 2.1 とまとめて行う）

## 2. lock の更新

- [x] 2.1 lock を更新し（1.1 の `fvm flutter upgrade` が同時に行った）、analyze と全テストが通ることを確認して、1.1 と一緒にコミットする

## 3. win32 6 への一括更新

- [x] 3.1 テストを先に書き、失敗を確認する：参照音声の選択（複数、キャンセル）、MP3 エクスポート（音声なしではダイアログを出さない、キャンセル、失敗時に空のファイルを残さない、日本語と空白を含むパス）、レジストリの値の読み取り（Windows のみ）
- [x] 3.2 4パッケージの制約を上げ、`registry_reader.dart`、`tts_settings_providers.dart`、`tts_export_providers.dart` を新しい API に合わせる。analyze と全テストが通ることを確認してコミットする
- [x] 3.3 MP3 の既定のファイル名を、`.txt.mp3` ではなく拡張子を `.mp3` に変えたものにする（6.2 の実機確認の後に変更。テストで確認）

## 4. 独立した更新

- [x] 4.1 `desktop_drop ^0.8.4` と `cupertino_icons ^2.0.0` に上げ、analyze と全テストが通ることを確認してコミットする

## 5. ビルドの確認

- [x] 5.1 `scripts/build_app.sh macos` と `scripts/build_app.sh ios` が通ることを確認する
- [x] 5.2 スクリプトのテストと `foundation_models_llm` の `swift test` が通ることを確認する

## 6. 実機での確認（ユーザー）

- [x] 6.1 更新前に保存した API キーと Google ログインが、更新後も残っている
- [x] 6.2 macOS / Windows：MP3 の書き出し（新規、上書き、キャンセル、日本語名）、参照音声の選択とドラッグ＆ドロップ
- [x] 6.3 Windows：リリースビルド、インストーラ版とポータブル版の判定、ウィンドウの復元と終了
- [x] 6.4 iPad / iPhone：参照音声の追加、Google ログイン（先に `scripts/install_ios.sh --backup` で退避する）

## 7. 最終確認

- [x] 7.1 code-reviewスキルを使用してコードレビューを実施
- [x] 7.2 codexスキルを使用して現在開発中のコードレビューを実施
- [x] 7.3 `fvm dart format lib test`でフォーマットを実行
- [x] 7.4 `fvm flutter analyze`でリントを実行
- [x] 7.5 `fvm flutter test`でテストを実行
