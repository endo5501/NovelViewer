# NovelViewer 開発ガイド

NovelViewerはWeb小説サイト（なろう、カクヨム）から小説をダウンロードし、ローカルで閲覧するためのFlutterデスクトップアプリケーション。

## 開発コマンド

 - `scripts/build_speech_macos.sh` - speech.cpp（Irodori-TTS の実行系）のビルド(mac)
 - `scripts/build_piper_macos.sh` - Piperビルド(mac)
 - `scripts/build_lame_macos.sh` - LAMEビルド(mac)
 - `fvm flutter build macos` - 本番ビルド(mac)
 - `scripts/build_speech_windows.bat` - speech.cpp（Irodori-TTS の実行系）のビルド(windows、要 Vulkan SDK)
 - `scripts/build_piper_windows.bat` - Piperビルド(windows)
 - `scripts/build_lame_windows.bat` - LAMEビルド(windows)
 - `fvm flutter build windows` - 本番ビルド(windows)
 - `fvm flutter test` - テスト実行
 - `fvm flutter analyze` - リント実行
 - `fvm flutter pub get` - 依存パッケージ取得
 - `scripts/release.ps1 <X.Y.Z>` / `scripts/release.sh <X.Y.Z>` - リリース実行(windows/unix)。pubspec.yamlのversionを`X.Y.Z+(N+1)`に更新→commit→`vX.Y.Z`タグ付け→pushを一括実行（事前検証込み）。手動の`git tag`は使わずこのスクリプト経由でリリースする

## 必須ルール(MUST)

1. TDD厳守: テストファースト開発を必ず実施→ `/test-driven-development` スキルを使用
2. デバッグ: デバッグ時、 `/systematic-debugging` スキルを使用
3. OpenSpecで`/opsx:archive`の際は、必ず同期してからアーカイブをしてください

## tasks.md作成時の注意

OpenSpecのスキルでtasks.mdを作成する際、最終確認のため以下の項目を追加してください

```md
## X. 最終確認

- [ ] X.1 code-reviewスキルを使用してコードレビューを実施
- [ ] X.2 `fvm flutter analyze`でリントを実行
- [ ] X.3 `fvm flutter test`でテストを実行
```
