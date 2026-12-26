# Proposal

## Why

読み上げは1話の終わりで止まるため、運転中のように画面に触れられない場面では、1話ごとに次の話を開いて再生し直すことができない。複数話の一括生成と Drive での受け渡しにより、PC で作った何話分もの音声を iPhone に置けるようになったので、それを続けて聴けるようにする。

## What Changes

- 設定に「次の話を続けて再生」を加える。初期値はオフで、オフのときは今と同じく1話で止まる。全プラットフォーム共通とする。
- オンのとき、話を最後まで再生したら次の話を開いて再生を続ける。進む先は**音声がすべて揃った話だけ**とし、揃っていなければその手前で止まって理由を知らせる。続けて再生するために音声を生成したり、保存済みの音声を削除したりはしない。
- iOS のロック画面、コントロールセンター、イヤホンや車のボタンから、次の話・前の話へ移れるようにする。連続再生がオフでも使える。
- 文と文の間に始まった割り込み（電話など）が終わったとき、iOS が再開を許可すれば自動で再生を続ける。今は一時停止したままになる。
- ナビの音声案内と重なったときに読み上げを一時停止させる設定（`spokenAudio`）を実機で試し、聴きやすければ採用する。
- 再生の管理を操作バーのウィジェットから切り離す。今は話を切り替えると操作バーが作り直され、再生が止まるためである。

対象外:

- アプリ画面上の前後の話のボタンと、デスクトップのメディアキー
- 自動停止タイマー
- 話の途中からの再開（最後に聴いた文の記憶）
- 再生しながらの次の話の生成
- 前後の文への移動、早送り、再生位置の表示

## Capabilities

### New Capabilities

- `tts-continuous-playback`: 話の終わりから次の話への読み上げの継続、進んでよい話の条件、前後の話への移動、止まった理由の通知

### Modified Capabilities

- `tts-background-playback`: 背面で話が終わったときに次の話へ進めるようにし、ロック画面などに前後の話への移動を加え、文の間の割り込みからも自動で再開する
- `tts-stored-playback`: 最後の文の後の動作と、別の話を開いたら止まるという要件に、連続再生の場合を加える
- `tts-streaming-pipeline`: 再生のコントローラを作り、失敗を知らせる場所が操作バーに限られなくなる
- `text-viewer-composition`: 再生のコントローラの寿命を操作バーが持つという要件を改める
- `tts-settings`: 「次の話を続けて再生」の設定を加える

## Impact

- Dart: `lib/features/tts/`（再生のセッション、`tts_streaming_controller.dart`、`segment_player.dart`、`tts_adapters.dart`、`now_playing_center.dart`、`tts_now_playing_provider.dart`）、`lib/features/text_viewer/presentation/`（`tts_controls_bar.dart`、本文の表示）、`lib/features/tts_bulk_generation/`（音声が揃っているかの判定を共用する）、設定の画面と保存、l10n
- iOS: `ios/Runner/AppDelegate.swift`（前後の話のコマンド）
- 文書: `README.md`、`docs/ios.md`
- 新しい依存パッケージと DB の変更は無い。
