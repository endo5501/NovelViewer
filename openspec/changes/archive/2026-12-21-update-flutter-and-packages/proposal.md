# Proposal

## Why

ローカルの Flutter は 3.50.1 で、stable は 3.50.3 まで進んでいる。依存パッケージも、lock の更新だけで上がるものが 27 件、制約の変更が要る直接依存が 10 件ある。溜めるほど一度に受ける破壊的変更が増えるので、挙動を保ったまま追随する。

## What Changes

- fvm の stable を 3.50.3 に更新する（`.fvmrc` は `stable` のまま）。
- `fvm flutter pub upgrade` で lock を更新する。
- win32 6 を共有する4パッケージを同時に上げる：`file_picker` 13、`package_info_plus` 10、`win32_registry` 3、`flutter_secure_storage` 11。
- `desktop_drop` 0.8、`cupertino_icons` 2 に上げる。
- `file_picker` 13 の `saveFile` は、保存先が決まった時点でファイルを書く。そのため MP3 エクスポートでは、書き出す音声があることを保存ダイアログの前に確かめ、失敗時には空のファイルを残さない。
- `window_manager`、`screen_retriever`、`flutter_web_auth_2` は据え置く（理由は design.md）。

## Capabilities

### New Capabilities

（なし）

### Modified Capabilities

- `tts-audio-export`: 既定のファイル名は拡張子を `.mp3` に変えたものにする（以前は `.txt.mp3` になっていた）。音声が無いときは保存ダイアログを出さずにエラーを通知する。失敗したときに空のファイルを残さない。
- `ios-build-target`: `Package.resolved` を追跡するのは、リモートの Swift パッケージがあるときだけにする（`file_picker` 12 以降で、最後のリモート依存がなくなった）。

## Impact

- `pubspec.yaml` / `pubspec.lock`
- `lib/features/app_update/data/registry_reader.dart`
- `lib/features/tts/providers/tts_settings_providers.dart`、`lib/features/tts/providers/tts_export_providers.dart`
- 同じマシンで fvm stable を使う他のプロジェクトの Flutter も上がる
