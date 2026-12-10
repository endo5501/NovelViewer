## MODIFIED Requirements

### Requirement: worker は variant の実行系に応じてエンジンを選ぶ

Irodori のモデルを読み込むとき、worker isolate は、選択中の variant の実行系に対応するエンジンを開かなければならない (MUST)。実行系が speech.cpp の variant では speech.cpp のエンジンを、audio.cpp の variant ではこれまでの audio.cpp のエンジンを開く。エンジンの種類（`irodori`）とプラットフォームの判定から実行系を推測してはならない (MUST NOT)。

ガイダンスの設定（2 つのスケールと step 数）を受け付けない variant では、speech.cpp のエンジンはそれらを使ってはならない (MUST NOT)。MF はこれらを受け付けず、speech.cpp に渡すとリクエストが拒否されるためである。これらの値が渡されても、合成は失敗してはならない (MUST NOT)。

#### Scenario: MF variant は speech.cpp のエンジンで読み込まれる
- **WHEN** 実行系が speech.cpp の variant を指定してモデルを読み込む
- **THEN** speech.cpp のエンジンがその variant の GGUF を読み込み、audio.cpp のライブラリは開かれない

#### Scenario: audio.cpp の variant はこれまでどおり読み込まれる
- **WHEN** variant `v3` または `v4` を指定してモデルを読み込む
- **THEN** audio.cpp のエンジンが読み込まれる

#### Scenario: ガイダンスの値は MF の合成に影響しない
- **WHEN** `v4.1-mf` の speech.cpp のエンジンに、ガイダンスのスケールと step 数を付けて合成を依頼する
- **THEN** speech.cpp のリクエストにそれらのオプションは設定されず、合成は成功する

## ADDED Requirements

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

