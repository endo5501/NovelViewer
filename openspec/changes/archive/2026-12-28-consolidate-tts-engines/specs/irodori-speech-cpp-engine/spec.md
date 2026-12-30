# Spec Delta

## ADDED Requirements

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

## REMOVED Requirements

### Requirement: worker は variant の実行系に応じてエンジンを選ぶ
**Reason**: Irodori-TTS のモデルを v5 Small PDD 4step だけにするため。実行系も speech.cpp だけになり、選ぶ必要が無い。
**Migration**: 「Irodori-TTS は v5 Small PDD 4step だけを speech.cpp で動かす」と「ガイダンスと step 数を speech.cpp に渡さない」が引き継ぐ。

### Requirement: v5 にはガイダンスのうち効果のあるものだけを渡す
**Reason**: Irodori-TTS のモデルを v5 Small PDD 4step だけにするため。
**Migration**: 「ガイダンスと step 数を speech.cpp に渡さない」が代わる。

### Requirement: variant が定めるコーデックデコーダで音声にする
**Reason**: Irodori-TTS のモデルを v5 Small PDD 4step だけにするため。
**Migration**: 「蒸留版のコーデックデコーダで音声にする」が引き継ぐ。

### Requirement: エンジンは本文をそのまま speech.cpp に渡す
**Reason**: 廃止したエンジンやモデルのシナリオを含むため、書き直した。
**Migration**: 「エンジンは本文を置き換えずに speech.cpp へ渡す」が引き継ぐ。
