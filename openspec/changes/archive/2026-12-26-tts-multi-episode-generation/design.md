# Design

## Context

動機は proposal.md の Why を参照。設計に効く現状は次のとおり。

- 1話の全文生成は `TtsEditController.generateAllUngenerated` にある。文ごとの準備（辞書、空文のスキップ、参照音声の解決、キャプション）、合成、DB への保存を行う。ただし、このクラスは試聴用のプレイヤーとモデルのセッション（`TtsSession`）を自分で持ち、`dispose` で両方を破棄するので、話ごとに作るとモデルを読み込み直す。
- `generateAllUngenerated` は1文の失敗で止まり、結果を返さない。終わってもエピソードの状態を更新しないため、編集画面で全文を生成した話は `partial` のまま残る。`updateSegmentText` も音声を消すのに状態を更新しない。
- 本文のハッシュが違う話を編集画面で開くと、古い文と今の文を番号で突き合わせる。再生時（`TtsStreamingController`）は、エピソードごと削除して作り直す。
- iOS では `SynthesisForegroundGate` で前面かどうかを調べている。前面に戻ったことの通知は無い。編集画面の全生成はこの仕組みを使っていない。
- iOS の Irodori-TTS は、モデル1つでアプリのメモリ上限の半分以上を使う。2つ同時には載らない。
- `TtsControlsBar` は、合成中のプロセス終了がネイティブ側の異常終了を招くのを避けるため、`didRequestAppExit` で合成を止めている。
- 話ごとの一覧・選択・進捗・キャンセルを持つ画面の前例に `TtsDriveTransferView` がある（広い画面はダイアログ、狭い画面は全画面）。

## Goals / Non-Goals

**Goals:**

- 文の生成処理を1か所に保ち、編集画面と一括生成で結果が変わらないようにする。
- 一括生成の進め方（順序、失敗、中断、前面の制約）を、画面やネイティブに依存しないクラスに置き、`fvm flutter test` で検証できるようにする。

**Non-Goals:**

- `TtsStreamingController` の合成処理を共用部に移すこと。再生と合成が絡み合っており、この変更には不要である。
- 編集画面が改稿された話を番号で突き合わせる動作の変更。
- 編集画面の全生成に iOS の前面の制約を入れること。

## Decisions

### D1. 文の生成処理を `TtsEpisodeGenerator` に分ける

`TtsEditController` から、話の読み込み（`loadSegments`）、1文の生成、全文の生成、エピソードの作成と状態の更新を `TtsEpisodeGenerator` に移す。`TtsEditController` はこれを使い、試聴と文ごとの編集を受け持つ。公開しているメソッドは変えず、既存のテストを変更せずに通す。

`TtsEpisodeGenerator` は `TtsSession` を外から受け取り、破棄しない。一括生成は1つのセッションを全話で使い回す。

全文の生成は、結果を `completed` / `cancelled` / `failed(理由, 種類)` で返す。種類は「モデルの読み込み」「文の合成」を区別する。

- 代替案: 話ごとに `TtsEditController` を作り、セッションだけ差し替える。使わないプレイヤーが話ごとに作られ、破棄の責任も曖昧になるので採らない。
- 代替案: `TtsStreamingController` を再生なしで動かす。再生の状態やハイライトを更新する処理が付いてくるので採らない。

### D2. エピソードの状態は、保存された文から求め直す

状態の更新を、文の充足が変わる操作（全文の生成の終了、1文の生成、テキストの編集）の後に必ず行う。生成する文が無かった場合も更新するので、以前の版で `partial` のまま残った話は、全生成か一括生成で直る。

一覧画面の判定は `tts_episodes.status` を使わず、文の行を数える。エピソードごとに「音声があるかスキップされている文」の数を1回の集計クエリで取り、音声本体は読まない。全体の文の数は、本文を `TextSegmenter` で分けて数える。`text_hash` が無い古いエピソードは、編集画面と同じく本文が一致しているとみなす。

- 代替案: 起動時に全話の状態を直す移行処理。本文の読み込みと分割が全話に必要で重く、見た目の印だけの問題なので採らない。

### D3. 一括生成の進め方を `TtsMultiEpisodeRunner` に置く

```
for each selected episode (list order):
    wait until foreground (iOS)
    read text, compare hash with the one seen at selection
      changed & rebuild confirmed -> load model, then delete old episode
    TtsEpisodeGenerator.load -> generateAll(shared session)
      completed        -> next
      cancelled        -> stop
      sentence failed  -> record reason, next
      load failed / worker died / store failed -> stop with reason
finally: dispose session, release sleep inhibition
```

- 本文はその話の順番が来たときに読む。選んだ後に話が更新されて本文が変わり、確認を得ていない場合は、削除せずその話を失敗として記録し、次へ進む。
- 合成のワーカーが終了した場合は、セッションが以後の要求を拒むので全体を止める。ワーカーの自動復旧はしない。原因の多くはメモリ不足かネイティブの不具合で、作り直しても繰り返すためである。
- 改稿された話の古い内容は、モデルを読み込めてから消す。読み込みに失敗したり、読み込み中に中断したりしても、古い音声と編集内容が残る。
- 本文のハッシュを持たない古い話は、一覧を作るときに今の本文のハッシュを記録する。再生はハッシュの無い話を改稿とみなして消すので、「完了」と表示した話が再生時に失われるのを防ぐ。
- 中断は `TtsSession.abort()` で合成を止める。
- 同じ原因で全話が失敗する場合（参照音声が無いなど）も、話ごとに最初の文で失敗して進むだけなので、特別な打ち切りはしない。

### D4. iOS の前面の制約は、待って自動で続ける

`SynthesisForegroundGate` に「前面になるまで待つ」操作を加える。デスクトップの実装はすぐに返る。文の合成の前に待ち、合成または読み込みが失敗したときに `backgroundCount` が変わっていれば、失敗とせずに同じ文をやり直す。合成の失敗ではセッションを作り直す。読み込みの失敗では同じワーカーに読み込み直させる。アプリが止まっていたために時間切れになっただけで、ワーカーがまだ読み込みの途中ということがあり、別のワーカーを作るとモデルが2つメモリに載るためである。再生と違って利用者の再開の操作は求めない。鳴り始めて驚かせることが無いためである。

このため、`TtsEpisodeGenerator` の全文の生成は、文を始める前の待ち合わせを差し込めるようにする。待っているあいだも中断できるようにする。

### D5. 読み上げとの排他は、両側で確かめる

一括生成の実行中を示すプロバイダを1つ設ける。

- 開始時: `activeStreamingFileProvider` が空でなければ開始しない。
- 実行中: `TtsControlsBar._startStreaming` はこのプロバイダを見て始めない。画面はモーダルだが、ショートカットやロック画面からの操作は画面とは別の経路で届きうるので、入口で止める。

デスクトップではメモリに余裕があるが、同じ規則にする。GPU を取り合って双方が遅くなり、同じ話への書き込みも競合するためである。

### D6. 画面は転送画面と同じ形にし、実行中は閉じさせない

`showTtsDriveTransferScreen` と同じく、広い画面ではダイアログ、狭い画面では全画面のページにする。実行中は `PopScope` で閉じる操作を受け止め、中断の確認を出す。ダイアログの外側を押して閉じる操作も同じ扱いにする。

実行は画面の State が持つ。`didRequestAppExit` で中断し、セッションの破棄を待ってから終了を許す。

ファイル一覧の印を更新するため、1話が終わるごとに `ttsAudioStateProvider` と話の一覧のプロバイダを無効にする。

「今読んでいる話」は、選択中のファイルがその小説のものならそれを、そうでなければ保存された読書位置の話を使い、どちらも無ければ最初の話とする。一覧の順序と話の対応付けはファイル名で行う。話の番号を持たないファイルや、汎用 Web から取り込んだコレクションでも使えるようにするためである。

### D7. スリープの抑止は OS の API を直接使う

`SleepInhibitor`（`acquire` / `release`）を境界にし、テストでは偽物に差し替える。

| OS | 方法 |
| --- | --- |
| macOS | チャネル `novel_viewer/sleep` から `ProcessInfo.beginActivity`（`.userInitiated`）。画面の消灯は妨げない |
| Windows | Dart の FFI で `PowerCreateRequest` / `PowerSetRequest`（`PowerRequestSystemRequired`） / `PowerClearRequest` / `CloseHandle` |
| iOS | 同じチャネルから `UIApplication.isIdleTimerDisabled` |
| その他 | 何もしない |

- macOS は、検討時に挙げた `IOPMAssertion` ではなく `beginActivity` にする。システムのスリープに加えて App Nap も抑えられ、ウィンドウを隠した状態で生成が遅くなるのを防げるためである。
- Windows は `SetThreadExecutionState` を使わない。効果が呼び出したスレッドに結び付くので、Dart から呼ぶと、設定と解除が同じスレッドになる保証が要る。
- `wakelock_plus` は採らない。画面を点けたままにするためのパッケージで、PC では画面を消せるほうがよい。
- `acquire` の失敗はログに残し、生成は続ける。`release` は実行の `finally` で必ず呼ぶ。

## Risks / Trade-offs

- [D1 の分割で編集画面の動作が変わる] → 先に D2 の修正をテスト付きで入れ、その後で動作を変えずに分ける。既存の `tts_edit_controller_test.dart` は変更しない。
- [バッテリー駆動の Windows ノート（Modern Standby）では、OS が電源要求を約5分で打ち切る] → 防げないので、長時間の実行では電源につなぐよう文書に書く。止まっても、続きから再開できる。
- [蓋を閉じる、手動でスリープする] → 抑止の対象外。復帰後に合成が失敗した場合は、その話が一部のみで残り、やり直せる。
- [音声の容量が大きい（48 kHz で10分の話が約 58 MB）] → 「N 話」の初期値を10にし、目安を文書に書く。空き容量の事前確認はしない。保存に失敗したら止まり、理由を表示する。
- [途中まで別のエンジンで生成した話を続けると、1話に違う声とサンプルレートが混ざる] → 編集画面と再生時の生成にもある既存の動作なので、この変更では変えない。
- [長い小説で、一覧の表示に全話の読み込みと分割が必要になる] → 計測では、1話 6,800 字の 300話の分割とハッシュが計 0.4 秒、1話あたり最大 11 ms だった（M3 Max、デバッグ実行）。1話ごとに非同期で読むので、Isolate には移さない。

## Migration Plan

DB スキーマの変更は無い。変更を戻しても、生成した音声はそのまま使える。
