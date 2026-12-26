# Design

## Context

動機は proposal.md の Why を、求める動作は specs を参照。設計に関わる現状は次のとおり。

- 再生は `TtsPlaybackSession`（アプリの寿命を通して存在）が再生ごとに `TtsStreamingController` と `SegmentPlayer` とプレーヤーを作り、終わると捨てる。1回の再生は複数の話にまたがる。
- 文は1つずつ WAV に書き出し、同じプレーヤーに順に読み込ませる。
- 操作バー `TtsControlsBar` は、表示中の話が変わるたびに作り直される。
- `just_audio` 0.10.6 の `setSpeed` は未使用。iOS / macOS では AVPlayer の `TimeDomain`、Windows では media_kit（mpv）の `scaletempo` が声の高さを保つ。パッケージのコードを読んで確かめたもので、音は未確認。
- `home_screen.dart` の `_handleGlobalEscape` は `HardwareKeyboard` のハンドラで、フォーカスツリーより先に呼ばれ、戻り値によらずフォーカスツリーにもキーが届く。

## Goals / Non-Goals

**Goals:**

- 速度の持ち主を設定の1か所にし、再生・ボタン・ロック画面がそこから読む。
- `SegmentPlayer` の、読み込みと監視と再生の順序には手を付けない。

**Non-Goals:**

- 音声データの加工による速度変更。
- 編集画面の `SegmentPlayer` への適用。

## Decisions

### D1. 生成時ではなく再生時に変える

`TtsAudioPlayer` に `setSpeed(double)` を加え、`JustAudioPlayer` が `just_audio` に渡す。保存済みの音声にそのまま効き、全エンジンで使え、再生中に変えられる。

代案の Piper の `lengthScale` は、他のエンジンに無く、音声の作り直しになる。この設定は残し、新しい方は文言を「再生速度」として区別する。

### D2. 速度は設定のプロバイダが持ち、セッションがプレーヤーへ伝える

`ttsPlaybackSpeedProvider`（`Notifier<double>`、SharedPreferences に保存）を唯一の持ち主とする。選択肢は定数の一覧とし、保存値が一覧に無ければ 1.0 とする。

```
 menu --> ttsPlaybackSpeedProvider --+--> TtsPlaybackSession --> controller
              (saved)                |      --> SegmentPlayer --> player
                                     +--> ttsNowPlayingProvider --> iOS
                                     +--> speed button label
```

`TtsPlaybackSession` は再生の開始時に今の速度をコントローラに渡し、以後は `ref.listen` で変更を伝える。操作バーは作り直され、iOS の背面では作り直しも起きないため、伝達役にしない。

開始時の速度は、最初の文が鳴る前にプレーヤーへ適用し終える。コントローラを作った後、最初の文までに変わった場合も新しい値が使われるようにする。`just_audio` は速度を保持し、`stop()` の後の読み込みでも適用し直すので、文ごとの設定はしない。

`setSpeed` は再生状態に触れない。一時停止中や文の間に呼んでも再生を始めず、`SegmentPlayer` の状態も変えない。停止・破棄の後の呼び出しは無視する。失敗したときは記録に残し、再生は続ける。

### D3. メニューは `showMenu` で開き、選択はプロバイダへ直接渡す

`PopupMenuButton` は、開いている間に自分が破棄されると選択を捨てる。連続再生では、メニューを開いている間に話が替わって操作バーが作り直されることがある。`showMenu` を直接使い、開く前に取得した notifier に結果を渡せば、バーが無くなっても選択が効く。

再生が終わってもメニューは閉じない。そこで選んだ速度は保存され、次の再生から効く。

### D4. Escape はメニューの開閉を示すプロバイダで見分ける

メニューが開いている間だけ真になるプロバイダを置き、`_handleGlobalEscape` は文字入力の判定の次にこれを見て、真なら何もせず `false` を返す。メニューはフォーカスツリーに届いた同じ Escape で閉じる。ハンドラが先に呼ばれるので、判定の時点でメニューはまだ開いている。話が替わると、新しい本文が `autofocus` でフォーカスを取り、Escape がメニューに届かなくなる。そのため、キーの配送が終わった時点でメニューがまだ残っていれば `_handleGlobalEscape` の側から閉じる。

偽に戻すのは `showMenu` の完了時とし、操作バーが破棄されていても必ず戻す。

代案の `ModalRoute.isCurrent` での判定は、ほかのダイアログが開いているときの Escape の動作まで変えるため採らない。

### D5. 狭い画面では生成の進捗を縮める

最も幅を取るのは生成待ちの状態で、ボタンを加えると約 325px になる見込み（コードからの概算）。進捗の幅を 120px までの可変にし、ほかのボタンは縮めない。

今の `Positioned` は `right` だけを指定していて子に幅の上限が渡らない。`left` も指定し、右寄せにして上限を渡す。空いた部分がタップや選択を奪わず、本文に届くことをテストで確かめる。

### D6. ロック画面へは速さの値を渡す

`NowPlayingCenter.update` に速度を加え、Swift 側は再生中ならその値、一時停止中なら 0 を `MPNowPlayingInfoPropertyPlaybackRate` に入れる。速度の変更でも更新する。`changePlaybackRateCommand` は無効のままにする。

### D7. 時間で決めている動作は変えない

- 文の後の 500ms の待ちは、出力バッファに残った音を鳴らし切るための実時間なので、速度で割らない。このため、全体の所要時間は速度の比ほどには縮まない。
- 「前のトラック」で前の話へ移る 3 秒の判定は、操作の猶予なので実時間のままとする。

## Risks / Trade-offs

- [2.0 倍で声が不自然になる、または文の頭や末尾が欠ける] → 実装の早い段階で macOS と Windows の実機で聴く。問題があれば先へ進まず、選択肢か方式を利用者と相談する。
- [Windows で、文の切り替わりや `stop()` の後に速度が 1.0 倍に戻る] → 複数の文にまたがる再生と、一時停止・再開の後を Windows の実機で確認する。戻るなら、文の読み込みの後に速度を設定し直す。
- [文の間の 500ms が、速くするほど長く感じられる] → 受け入れる。実機で気になれば別の change で検討する。
- [生成しながらの再生では、速いほど生成待ちが増える] → 受け入れる。待ちの表示は既にある。
- [Piper の `lengthScale` と掛け合わさって速くなりすぎる] → 「再生速度」と呼び分け、README で違いを説明する。
