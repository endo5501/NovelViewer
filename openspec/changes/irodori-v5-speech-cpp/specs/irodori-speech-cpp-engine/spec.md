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

### Requirement: v5 に渡す本文の括弧はタグとして読ませない

v5 は本文の `[...]` を自由記述のタグ、`<...>` を範囲のタグとして読む。v5 に渡す本文では、角括弧と山括弧（半角の `[` `]` `<` `>` と全角の `［` `］` `＜` `＞`）を、speech.cpp がタグとして読まない文字に置き換えなければならない (MUST)。小説の本文にある括弧を指示として読ませないためである。置き換えはエンジンの中で行い、読み上げのセグメント、その保存、ハイライトの範囲は変えてはならない (MUST NOT)。v5 以外の variant に渡す本文は変えてはならない (MUST NOT)。

#### Scenario: 角括弧を含む本文
- **WHEN** `v5` で「[注]この話は実話です。」を合成する
- **THEN** speech.cpp に渡す本文には `[` も `]` も含まれず、合成は成功する

#### Scenario: 山括弧を含む本文
- **WHEN** `v5` で「<whisper>聞こえますか</whisper>」を合成する
- **THEN** speech.cpp に渡す本文には `<` も `>` も含まれない

#### Scenario: 全角の括弧も置き換える
- **WHEN** `v5` で「［注］＜重要＞」を合成する
- **THEN** speech.cpp に渡す本文には `［` `］` `＜` `＞` が含まれない

#### Scenario: MF の本文は変えない
- **WHEN** `v4.1-mf` で「[注]この話は実話です。」を合成する
- **THEN** speech.cpp に渡す本文は元の本文と同じである
