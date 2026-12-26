# Proposal

## Why

iOS 版の読み上げは、アプリが前面にあるあいだしか再生できず、画面をロックしたり別のアプリに切り替えたりすると止まる。生成済みの音声を持っていても「画面を消して聴く」使い方ができないため、まず生成済みの1話を最後まで安定して再生できるようにする。

## What Changes

- iOS アプリがバックグラウンドでの音声再生を宣言し、生成済みの話を、画面ロック中や別のアプリの使用中も最後まで再生する。
- 再生中はロック画面とコントロールセンターに作品名と話名を表示し、そこから、またはイヤホンのボタンから、再生と一時停止を操作できるようにする。
- 電話やイヤホンの抜き差しなどで OS 側から再生が止められたとき、画面の再生状態も「一時停止」に合わせる。
- バックグラウンドで未生成の文に当たったときは、合成を始めずに一時停止する。アプリに戻って再開すると、その文の生成から続ける。
- 文と文の間で一時停止したとき、次の文が始まってしまう不具合を直す（全プラットフォーム共通）。

対象外:

- 次の話への自動再生
- バックグラウンドでの音声生成（Piper を含む）と、前面での先行生成
- ロック画面での前後の文への移動、早送り、再生位置の表示
- デスクトップでの OS のメディア操作への対応
- 編集ダイアログの試聴に対するロック画面の操作

## Capabilities

### New Capabilities

- `tts-background-playback`: iOS でアプリが前面にないあいだの読み上げの継続、ロック画面・イヤホンからの操作、OS による割り込みへの追従、未生成の文での一時停止

### Modified Capabilities

- `tts-streaming-pipeline`: 文と文の間での一時停止が、再開するまで次の文を始めないことを要件に加える
- `tts-stored-playback`: 未生成の文では生成を待つという要件に、iOS で背面にいるときの例外を加える
- `ios-build-target`: iOS アプリがバックグラウンドの音声再生だけを宣言すること、およびその制約を文書に書くことを要件に加える

## Impact

- iOS: `ios/Runner/Info.plist`（`UIBackgroundModes`）、`ios/Runner/AppDelegate.swift`（再生情報と操作のチャネル）
- Dart: `lib/features/tts/data/` の `segment_player.dart`、`tts_streaming_controller.dart`、`tts_adapters.dart`、`tts_playback_controller.dart`、および `lib/features/text_viewer/presentation/widgets/tts_controls_bar.dart`
- 文書: `docs/ios.md`（「画面ロック中の読み上げ」が未対応という記述の更新）
- `audio_session` を直接の依存として `pubspec.yaml` に明記する。`just_audio` を通じて同じ版がすでに入っているので、新しいパッケージは増えない。DB の変更は無い。
- 実機（iPhone / iPad）での確認が必要。
