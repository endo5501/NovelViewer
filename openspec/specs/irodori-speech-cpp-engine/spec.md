## Purpose

speech.cpp を実行系とする Irodori-TTS エンジン（v5 Small PDD 4step）が、アプリの読み上げの中で満たす振る舞いを定める。対象は、モデルの読み込み、参照音声とキャプションの扱い、長い文の分割合成、中断、worker isolate でのエンジンの選び方、speech.cpp へ渡すオプションである。

## Requirements

### Requirement: 参照音声を voice として登録し、モデルを読み込んでいる間は再利用する

参照音声が指定された合成では、エンジンはそのファイルを speech.cpp の voice として登録し、その voice で合成しなければならない (MUST)。同じモデルを読み込んでいる間に同じファイルがもう一度指定されたときは、登録し直さずに、登録済みの voice を使わなければならない (MUST)。モデルを読み込み直したときは、前のモデルで登録した voice を使ってはならない (MUST NOT)。

参照音声が指定されないときは、voice `none`（モデルが声を選ぶ）で合成しなければならない (MUST)。

参照音声を読めないときは、合成をエラーとし、その詳細を含めなければならない (MUST)。読めない例は、壊れたファイル、120 秒を超える長さである。このとき voice `none` に切り替えて合成を続けてはならない (MUST NOT)。

#### Scenario: 同じ参照音声は一度だけ登録される
- **WHEN** 同じモデルで、同じ参照音声を指定した合成を 2 回行う
- **THEN** speech.cpp への voice の登録は 1 回だけ行われ、2 回とも同じ voice で合成される

#### Scenario: 参照音声なし
- **WHEN** 参照音声を指定せずに合成する
- **THEN** voice `none` で合成される

#### Scenario: 読めない参照音声はエラーになる
- **WHEN** 壊れた `.wav` ファイルを参照音声に指定して合成する
- **THEN** 合成は speech.cpp の詳細を含むエラーで終わり、音声は返らない

### Requirement: キャプションは instructions として渡す

セグメントのメモから得たキャプションがあるとき、エンジンはそれを speech.cpp の `instructions` オプションとして渡さなければならない (MUST)。キャプションが無いときは、`instructions` を設定してはならない (MUST NOT)。キャプションが長すぎて speech.cpp に拒否されたときは、切り詰めて送り直してはならず (MUST NOT)、エラーとして返さなければならない (MUST)。

speech.cpp は話し終わりの無音で音声を終えるので、このエンジンでは尺補正を使わない。

#### Scenario: キャプション付きの合成
- **WHEN** キャプションを付けて合成する
- **THEN** speech.cpp のリクエストの `instructions` にそのキャプションが設定される

#### Scenario: キャプションなしの合成
- **WHEN** キャプションを付けずに合成する
- **THEN** speech.cpp のリクエストに `instructions` は設定されない

### Requirement: 長い文は読点で分けて合成し、1 つの音声として返す

一定の長さを超える文を、エンジンは読点（`、`、`，`、`,`、`；`、`;`）の直後で分けなければならない (MUST)。分けた各部分は、その長さ以下になるようにする。各部分を、同じ voice、同じキャプション、同じ seed で順に合成し、つないだ 1 つの音声として返さなければならない (MUST)。基準の長さは design で定める。

つなぎ目には、前の部分の最後の音から次の部分の最初の音までの無音が一定の長さ以上になるよう、無音を補わなければならない (MUST)。補う無音の長さは design で定める。

基準の長さ以下の文は、分けずに 1 回で合成しなければならない (MUST)。読点が無く基準の長さを超える部分は、そのまま 1 回で合成しなければならない (MUST)。その部分を speech.cpp が長すぎるとして拒否したときは、語の途中で切ってはならず (MUST NOT)、その部分と speech.cpp の理由を含むエラーとしなければならない (MUST)。

分割はエンジンの中で行う。読み上げのセグメント、その保存単位、ハイライトの範囲は変えてはならない (MUST NOT)。

#### Scenario: 短い文は 1 回で合成される
- **WHEN** 基準の長さ以下の文を合成する
- **THEN** speech.cpp への合成は 1 回だけ行われる

#### Scenario: 長い文は読点で分けて合成される
- **WHEN** 基準の長さを超え、読点を含む文を合成する
- **THEN** 読点の直後で分けた各部分が順に合成され、つないだ 1 つの音声が返る

#### Scenario: つなぎ目には無音が補われる
- **WHEN** 分けて合成した部分をつなぐ
- **THEN** つなぎ目の無音は、design で定めた長さ以上になる

#### Scenario: 読点の無い長い部分が拒否される
- **WHEN** 読点を含まない部分を speech.cpp が長すぎるとして拒否する
- **THEN** 合成はその部分と speech.cpp の理由を含むエラーで終わる

### Requirement: 中断はプロセス内の中断フラグで行う

speech.cpp のエンジンの中断には、worker isolate を起動するときに一度だけ確保し、worker が終わってから解放する中断フラグを使わなければならない (MUST)。フラグのアドレスは、モデルを何度読み込み直しても変わらない。`TtsIsolate.abort()` はこのフラグを立てるだけで、speech.cpp のリクエストやモデルのポインタに、メイン isolate から触れてはならない (MUST NOT)。

合成中、speech.cpp の進捗コールバックと音声コールバックは、フラグが立っていれば speech.cpp に停止を求めなければならない (MUST)。中断された合成は、中断されたことを他の失敗と区別できる形で返さなければならない (MUST)。長い文を分けて合成している途中で中断されたときは、残りの部分を合成してはならない (MUST NOT)。次の合成を始める前に、フラグを下ろさなければならない (MUST)。

#### Scenario: 合成中の中断
- **WHEN** speech.cpp のエンジンが合成している間に、メイン isolate から中断する
- **THEN** 合成は中断の結果で終わり、メイン isolate は speech.cpp のリクエストのポインタを使わない

#### Scenario: 分割合成の途中での中断
- **WHEN** 長い文の最初の部分を合成している間に中断する
- **THEN** 残りの部分の合成は行われない

#### Scenario: 中断の後の合成
- **WHEN** 中断の後に次の合成を依頼する
- **THEN** フラグが下ろされてから合成が始まり、中断されずに完了する

#### Scenario: モデルの読み込み中の中断も安全
- **WHEN** モデルを読み込み直している間に中断する
- **THEN** 中断はフラグに書くだけで、解放済みのメモリには触れない

### Requirement: MP3 の参照音声は WAV に変換してから登録する

参照音声が MP3 のとき、エンジンは登録の前に MP3 を一時ディレクトリの WAV に変換し（`mp3-reference-decoding`）、その WAV を登録しなければならない (MUST)。一時 WAV は、登録の成否にかかわらず登録の直後に削除しなければならない (MUST)。登録済みの voice の再利用は、元の MP3 のパスで判断しなければならない (MUST)。一時 WAV を `voices/` に書いてはならない (MUST NOT)。変換に失敗したときは、変換の詳細を含むエラーとし、voice `none` で合成してはならない (MUST NOT)。

#### Scenario: MP3 の参照音声は変換してから登録される
- **WHEN** MP3 ファイルを参照音声に指定して合成する
- **THEN** 変換した WAV が speech.cpp の voice として登録され、その voice で合成され、一時 WAV は残らない

#### Scenario: 同じ MP3 は一度だけ変換される
- **WHEN** 同じモデルで、同じ MP3 を参照音声に指定した合成を 2 回行う
- **THEN** MP3 の変換と voice の登録は 1 回だけ行われる

#### Scenario: 登録に失敗しても一時 WAV は残らない
- **WHEN** MP3 から変換した WAV の登録を speech.cpp が拒否する（120 秒を超える長さなど）
- **THEN** 合成は speech.cpp の詳細を含むエラーで終わり、一時 WAV は残らない

#### Scenario: 変換できない MP3 はエラーになる
- **WHEN** MP3 として読めない `.mp3` ファイルを参照音声に指定して合成する
- **THEN** 合成は変換の詳細を含むエラーで終わり、音声は返らず、voice `none` での合成も行われない

### Requirement: Irodori-TTS は v5 Small PDD 4step だけを speech.cpp で動かす

Irodori-TTS は、すべてのプラットフォームで、v5 Small PDD 4step のモデルを speech.cpp で動かさなければならない (MUST)。読者にモデルを選ばせてはならない (MUST NOT)。以前の版で別のモデルを選んだ設定が残っていても、このモデルを使わなければならない (MUST)。

#### Scenario: どのプラットフォームでも同じモデルを使う
- **WHEN** macOS、Windows、iOS のそれぞれで Irodori-TTS のモデルを読み込む
- **THEN** どれでも speech.cpp が v5 Small PDD 4step の GGUF を読み込む

#### Scenario: 以前に別のモデルを選んでいた
- **WHEN** `irodori_model_variant` に `v3`、`v4`、`v4.1-mf`、`v5` のどれかが保存された状態で Irodori-TTS を使う
- **THEN** v5 Small PDD 4step が使われ、エラーにはならない

#### Scenario: 以前のモデルしか無い
- **WHEN** v5 Small PDD 4step のモデルが無く、以前のモデルだけがある状態で読み上げを始める
- **THEN** 読み上げは始まらず、設定画面でモデルをダウンロードするよう案内される

### Requirement: ガイダンスと step 数を speech.cpp に渡さない

Irodori-TTS のエンジンは、`steps`、`cfg_scale_speaker`、`cfg_scale_instructions` をリクエストに設定してはならない (MUST NOT)。PDD はこれらを学習に織り込んでおり、speech.cpp はこれらを含むリクエストを拒否するためである。

#### Scenario: 参照音声とキャプションを付けて合成する
- **WHEN** 参照音声とキャプションを指定して合成する
- **THEN** speech.cpp のリクエストに `steps`、`cfg_scale_speaker`、`cfg_scale_instructions` は設定されず、合成は成功する

### Requirement: 蒸留版のコーデックデコーダで音声にする

Irodori-TTS のエンジンは、毎回の合成リクエストの `codec_decoder` に `w768-48k` を設定しなければならない (MUST)。元のデコーダと音質が同等で、生成が速いためである。読者がデコーダを選ぶ設定は設けない。

#### Scenario: デコーダを指定して合成する
- **WHEN** Irodori-TTS で合成する
- **THEN** speech.cpp のリクエストの `codec_decoder` に `w768-48k` が設定され、合成は成功する

#### Scenario: 長い文を分けて合成しても同じデコーダを使う
- **WHEN** 読点で分けて合成される長い文を合成する
- **THEN** 分けたどの部分のリクエストにも `codec_decoder` に `w768-48k` が設定される

### Requirement: エンジンは本文を置き換えずに speech.cpp へ渡す
speech.cpp のエンジンは、受け取った本文の文字を置き換えずに speech.cpp に渡さなければならない (MUST)。Irodori-TTS v5 Small PDD 4step では、本文の `[...]` と `<...>` はタグとして効く。原文のタグの括弧を外すのは、読み上げのテキストを作るところ（spec `tts-dictionary`）であり、エンジンではない。編集画面で書いたタグをモデルに効かせるためである。

#### Scenario: タグを含む本文を渡す
- **WHEN** 「[pause]今日は<whisper>いい天気</whisper>です。」を合成する
- **THEN** speech.cpp に渡す本文は「[pause]今日は<whisper>いい天気</whisper>です。」である

#### Scenario: 全角の括弧もそのまま渡す
- **WHEN** 「［注］＜重要＞」を合成する
- **THEN** speech.cpp に渡す本文は「［注］＜重要＞」である
