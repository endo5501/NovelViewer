## MODIFIED Requirements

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

## ADDED Requirements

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
