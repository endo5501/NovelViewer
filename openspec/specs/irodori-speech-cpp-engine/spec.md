## Purpose

speech.cpp を実行系とする Irodori-TTS エンジン（iOS の v4.1 Small MF、デスクトップと iOS の v5 Small と v5 Small PDD 4step）が、アプリの読み上げの中で満たす振る舞いを定める。対象は、モデルの読み込み、参照音声とキャプションの扱い、長い文の分割合成、中断、worker isolate でのエンジンの選び方、variant ごとに speech.cpp へ渡すオプションである。

## Requirements

### Requirement: worker は variant の実行系に応じてエンジンを選ぶ

Irodori のモデルを読み込むとき、worker isolate は、選択中の variant の実行系に対応するエンジンを開かなければならない (MUST)。実行系が speech.cpp の variant では speech.cpp のエンジンを、audio.cpp の variant ではこれまでの audio.cpp のエンジンを開く。エンジンの種類（`irodori`）とプラットフォームの判定から実行系を推測してはならない (MUST NOT)。

ガイダンスの設定（2 つのスケールと step 数）を受け付けない variant（`v4.1-mf` と `v5-pdd4`）では、speech.cpp のエンジンはそれらを使ってはならない (MUST NOT)。MF と PDD はこれらを受け付けず、speech.cpp に渡すとリクエストが拒否されるためである。これらの値が渡されても、合成は失敗してはならない (MUST NOT)。

#### Scenario: MF variant は speech.cpp のエンジンで読み込まれる
- **WHEN** 実行系が speech.cpp の variant を指定してモデルを読み込む
- **THEN** speech.cpp のエンジンがその variant の GGUF を読み込み、audio.cpp のライブラリは開かれない

#### Scenario: audio.cpp の variant はこれまでどおり読み込まれる
- **WHEN** variant `v3` または `v4` を指定してモデルを読み込む
- **THEN** audio.cpp のエンジンが読み込まれる

#### Scenario: ガイダンスの値は MF の合成に影響しない
- **WHEN** `v4.1-mf` の speech.cpp のエンジンに、ガイダンスのスケールと step 数を付けて合成を依頼する
- **THEN** speech.cpp のリクエストにそれらのオプションは設定されず、合成は成功する

#### Scenario: ガイダンスの値は PDD の合成に影響しない
- **WHEN** `v5-pdd4` の speech.cpp のエンジンに、参照音声とキャプションを指定し、ガイダンスのスケールと step 数を付けて合成を依頼する
- **THEN** speech.cpp のリクエストに `steps`、`cfg_scale_speaker`、`cfg_scale_instructions` は設定されず、合成は成功する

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

### Requirement: v5 にはガイダンスのうち効果のあるものだけを渡す

ガイダンスの設定を受け付ける speech.cpp の variant（`v5`）では、エンジンは step 数を `steps` として常に渡さなければならない (MUST)。speaker の scale は参照音声があるときだけ `cfg_scale_speaker` として、caption の scale はキャプションがあるときだけ `cfg_scale_instructions` として渡さなければならない (MUST)。speech.cpp は、効果の無いオプションを含むリクエストを拒否するためである。

#### Scenario: v5 は参照音声とキャプションがあればすべてのガイダンスを渡す
- **WHEN** `v5` で、参照音声とキャプションを指定し、speaker の scale 6.0、caption の scale 4.0、step 数 32 で合成する
- **THEN** speech.cpp のリクエストに `cfg_scale_speaker` 6.0、`cfg_scale_instructions` 4.0、`steps` 32 が設定され、合成は成功する

#### Scenario: v5 で参照音声が無ければ speaker の scale を渡さない
- **WHEN** `v5` で、参照音声もキャプションも指定せずに、speaker の scale 6.0 で合成する
- **THEN** speech.cpp のリクエストに `cfg_scale_speaker` と `cfg_scale_instructions` は設定されず、`steps` だけが設定され、合成は成功する

### Requirement: エンジンは本文をそのまま speech.cpp に渡す

speech.cpp のエンジンは、受け取った本文の文字を置き換えずに speech.cpp に渡さなければならない (MUST)。v5 では、本文の `[...]` と `<...>` はタグとして効く。原文のタグの括弧を外すのは、読み上げのテキストを作るところ（spec `tts-dictionary`）であり、エンジンではない。編集画面で書いたタグを v5 に効かせるためである。

#### Scenario: v5 にタグを含む本文を渡す
- **WHEN** `v5` で「[pause]今日は<whisper>いい天気</whisper>です。」を合成する
- **THEN** speech.cpp に渡す本文は「[pause]今日は<whisper>いい天気</whisper>です。」である

#### Scenario: 全角の括弧もそのまま渡す
- **WHEN** `v5` で「［注］＜重要＞」を合成する
- **THEN** speech.cpp に渡す本文は「［注］＜重要＞」である

### Requirement: variant が定めるコーデックデコーダで音声にする

variant がコーデックデコーダを定めているとき、speech.cpp のエンジンはその名前を `codec_decoder` オプションとして毎回の合成リクエストに設定しなければならない (MUST)。`v5-pdd4` は `w768-48k` を定める。定めていない variant では `codec_decoder` を設定してはならない (MUST NOT)。デコーダはモデルの性質として、モデルロード時にエンジンへ与えなければならない (MUST)。読者がデコーダを選ぶ設定は設けない。

#### Scenario: v5-pdd4 は w768-48k で音声にする
- **WHEN** `v5-pdd4` でモデルを読み込み、合成する
- **THEN** speech.cpp のリクエストの `codec_decoder` に `w768-48k` が設定され、合成は成功する

#### Scenario: 長い文を分けて合成しても同じデコーダを使う
- **WHEN** `v5-pdd4` で、読点で分けて合成される長い文を合成する
- **THEN** 分けたどの部分のリクエストにも `codec_decoder` に `w768-48k` が設定される

#### Scenario: デコーダを定めない variant には設定しない
- **WHEN** `v5` または `v4.1-mf` でモデルを読み込み、合成する
- **THEN** speech.cpp のリクエストに `codec_decoder` は設定されない
