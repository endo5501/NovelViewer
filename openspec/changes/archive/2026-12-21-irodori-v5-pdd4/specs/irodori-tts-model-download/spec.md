## ADDED Requirements

### Requirement: v5 Small PDD 4step の GGUF を版を固定して取得する

variant `v5-pdd4` の GGUF は、`sakasegawa/Irodori-TTS-v5-Small-PDD-4step-GGUF` のリビジョン `555e378bc9b97d75ea17888bfc2c03dcd256d479` から `Irodori-TTS-1.3B-PDD-4step-v5-Q8_0.gguf`（Q8_0）を取得し、`Irodori-TTS-v5-Small-PDD-4step-GGUF/` に置かなければならない (MUST)。サイズは 1,759,757,216 バイト、SHA-256 は `33b87bec3b9bcc7d777b7ecdaebd2b987584883098e119949f9aaf40cb3ad25d` でなければならない (MUST)。確かめ方はほかの variant と同じである。

#### Scenario: v5-pdd4 は固定したリビジョンから取得される
- **WHEN** variant `v5-pdd4` のダウンロードを開始する
- **THEN** 取得する URL は `sakasegawa/Irodori-TTS-v5-Small-PDD-4step-GGUF` の、リビジョン `555e378bc9b97d75ea17888bfc2c03dcd256d479` の `Irodori-TTS-1.3B-PDD-4step-v5-Q8_0.gguf` を指す

#### Scenario: v5-pdd4 のダウンロード完了
- **WHEN** variant `v5-pdd4` のダウンロードが完走し、サイズと SHA-256 が固定値と一致する
- **THEN** `Irodori-TTS-v5-Small-PDD-4step-GGUF/Irodori-TTS-1.3B-PDD-4step-v5-Q8_0.gguf` が存在し、ダウンロード済みと判定される

#### Scenario: v5-pdd4 のハッシュ不一致は破棄される
- **WHEN** variant `v5-pdd4` の転送が完了し、サイズは一致するが SHA-256 が一致しない
- **THEN** そのファイルは削除され、ダウンロード済みとは判定されない

#### Scenario: v5 と v5-pdd4 のダウンロードは互いに影響しない
- **WHEN** `v5` をダウンロード済みの状態で `v5-pdd4` をダウンロードする
- **THEN** `v5` の GGUF は残り、`v5` も `v5-pdd4` もダウンロード済みと判定される
