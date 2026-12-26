# Proposal

## Why

メイン画面で読み上げを始めると、文字を選択していない限り必ず話の先頭から始まる。途中で停止して別の作業をした後、続きから聴くには、続きの文を自分で探して選択するしかない。

## What Changes

- 読み上げの開始位置を、次の順で決める。
  1. 選択した位置（従来どおり）
  2. 停止した文。その文の始まりが画面に見えている場合
  3. 画面内で始まる最初の文。無ければ、画面の先頭にかかっている文
- 停止した文は、アプリの起動中に直近の1か所だけ覚える。別の話を開く、本文が変わる、話の最後まで再生し終える、のいずれかで忘れる。
- 再生に使った選択は、次の再生では使わない。選択し直せば、また選択位置から始まる。
- 横書きの追従スクロールが、読んでいる文の行へ正しく移動するようにする。今は折り返しとルビを考慮しない計算のため、読んでいる文より手前に留まる。
- 「開始する文を DB の検索で決める」という、今の実装と食い違う仕様の記述を直す。

対象外:

- 停止した文の DB への保存と端末間の同期。再起動後は、復元された画面の先頭から始める。
- 連続再生と、次の話・前の話への移動の開始位置。従来どおり話の先頭から始める。
- 途中から再生した話の、開始位置より前の音声の自動生成。
- 編集画面の試聴。

## Capabilities

### New Capabilities

なし

### Modified Capabilities

- `tts-playback`: 選択が無いときの開始位置、停止した文の記憶、使用済みの選択の扱い、横書きの追従スクロールの位置
- `tts-stored-playback`: 開始位置の決め方の記述を `tts-playback` に合わせ、停止で先頭に戻るという記述を改める

## Impact

- 再生: `lib/features/tts/providers/tts_playback_session.dart`、`lib/features/tts/data/tts_streaming_controller.dart`、`lib/features/tts/data/text_segmenter.dart`
- 表示: `lib/features/text_viewer/` の `text_content_renderer.dart`、`vertical_text_viewer.dart`、`text_viewer_providers.dart`
- 改名の引き継ぎ: `lib/features/text_download/providers/episode_rename_propagation.dart`
- ブックマーク: 横書きで記録する行番号が、折り返しに関わらずファイルの行と一致するようになる
- 文書: `README.md`
- 依存パッケージの追加、DB の変更、保存済みの音声の変更はない
- 話の途中から始めることが増えるため、開始位置より前が未生成の話は「一部生成」のまま残りやすくなる。その話は連続再生の移動先にならず、MP3 には生成済みの部分しか入らない
