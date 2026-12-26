# Proposal

## Why

読み上げの音声は常に生成されたままの速さで再生され、聴く側で速さを変えられない。連続再生で何話も続けて聴けるようになり、慣れた声をより速く聴きたい場面が増えた。Piper には生成時の速さの設定があるが、Piper だけのもので、変えるには音声を生成し直す必要がある。

## What Changes

- 読み上げの再生速度を 1.0 / 1.25 / 1.5 / 1.75 / 2.0 倍から選べるようにする。声の高さは変えない。保存済みの音声をそのまま使い、生成し直さない。すべてのエンジンの音声に効く。
- 読み上げの操作バーに、再生中・一時停止中・生成待ちの間だけ、今の速度を示すボタンを出す。押すと選択肢のメニューが開く。停止中のボタンは変えない。
- 選んだ速度は再生中の文からすぐに効き、次の話へ進んでも保たれる。全小説共通で保存し、次回の起動後も使う。初期値は 1.0 倍。
- 速度のメニューが開いている間の Escape は、メニューだけを閉じ、読み上げや検索を終わらせない。
- iOS のロック画面などに伝える再生の速さを、実際の速度に合わせる。

対象外:

- 1.0 倍より遅い再生。想定する使い方がない。
- 文と文の間の 500ms の待ちの短縮。
- MP3 の書き出し、Google ドライブへの受け渡し、編集画面の試聴。いずれも元の速さのままとする。
- 速度を変えるショートカットキーと、ロック画面からの速度の変更。

## Capabilities

### New Capabilities

- `tts-playback-speed`: 読み上げの再生速度の選択、再生への反映、保存、効く範囲

### Modified Capabilities

- `tts-stored-playback`: 再生中・一時停止中・生成待ちの操作に、再生速度のボタンを加える
- `tts-background-playback`: システムの再生中の表示に、実際の再生速度を伝える

## Impact

- 再生: `lib/features/tts/data/` の `tts_playback_controller.dart`（`TtsAudioPlayer`）、`tts_adapters.dart`、`segment_player.dart`、`tts_streaming_controller.dart`、`now_playing_center.dart`、`lib/features/tts/providers/` の `tts_playback_session.dart`、`tts_now_playing_provider.dart`
- 設定: `settings_repository.dart`、`tts_settings_providers.dart`。SharedPreferences のキーが1つ増える
- 画面: `tts_controls_bar.dart`、`text_viewer_panel.dart`、`home_screen.dart`、文言（ja・en・zh）
- iOS: `ios/Runner/AppDelegate.swift`
- 文書: `README.md`、`docs/ios.md`
- 依存パッケージの追加、DB の変更、保存済みの音声の変更はない
