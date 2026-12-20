## MODIFIED Requirements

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

## ADDED Requirements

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
