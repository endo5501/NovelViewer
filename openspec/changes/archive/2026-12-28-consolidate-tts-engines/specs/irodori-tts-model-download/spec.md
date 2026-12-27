# Spec Delta

## ADDED Requirements

### Requirement: モデルのディレクトリに GGUF を複数残さない

ダウンロードサービスは、v5 Small PDD 4step のディレクトリに、目的の GGUF 以外の `.gguf` を残してはならない (MUST NOT)。ファイル名を変えた後の旧ファイルや、中断した転送の残りが容量を占め続けないようにするためである。別のディレクトリにあるファイルを消してはならない (MUST NOT)。

#### Scenario: 別名の GGUF が残っている
- **WHEN** モデルのディレクトリに別名の `.gguf` が残った状態でダウンロードを実行する
- **THEN** 別名のファイルは削除され、ディレクトリには目的の `.gguf` が 1 本だけ残る

#### Scenario: 目的のファイルが揃っていても掃除は実行される
- **WHEN** 目的の GGUF が正しいサイズで存在し、別名の `.gguf` も同居した状態でダウンロードを実行する
- **THEN** 転送は行われず、別名の `.gguf` は削除される

#### Scenario: 廃止したモデルのディレクトリには触れない
- **WHEN** `Irodori-TTS-v4-Small-GGUF/` に以前のモデルが残った状態でダウンロードを実行する
- **THEN** そのディレクトリのファイルは変更されずに残る

### Requirement: Irodori-TTS のモデルを 1 本の GGUF としてダウンロードする
システムは `IrodoriModelDownloadService` を提供し、v5 Small PDD 4step の**単一の GGUF ファイル**をダウンロードしなければならない (SHALL)。

取得元のリビジョン、ファイル名、サイズ、SHA-256 は「Irodori-TTS の GGUF を版を固定して取得する」に固定した値とする。

GGUF は model spec / model_config / tokenizer をすべて埋め込んでいる。そのため、兄弟ディレクトリ（`llm-jp-3-150m`、`Semantic-DACVAE-Japanese-32dim`）を配置してはならない (MUST NOT)。保存レイアウトは、モデルのディレクトリの下に `.gguf` を 1 本置く形でなければならない (MUST)。

ダウンロード完了後のサイズは、固定した値と一致しなければならない (MUST)。SHA-256 も一致しなければならない (MUST)。どちらかが一致しないときは、そのファイルを削除したうえでエラーとしなければならない (SHALL)。ハッシュの検証はダウンロードを完了するときに行う。ダウンロード済みかどうかの判定では、これまでどおりサイズだけを確かめる。

#### Scenario: ハッシュ不一致は破棄される
- **WHEN** 転送が完了し、サイズは一致するが SHA-256 が一致しない
- **THEN** そのファイルは削除され、ダウンロード済みとは判定されない

#### Scenario: GGUF 単体でモデルが解決できる
- **WHEN** ダウンロード完了後にモデルのディレクトリをネイティブエンジンへ渡す
- **THEN** 兄弟ディレクトリなしでモデルのロードが成功する

#### Scenario: サイズ不一致は破棄される
- **WHEN** 転送が完了したがファイルサイズが固定値と一致しない
- **THEN** そのファイルは削除され、「ダウンロード済み」と判定されない

### Requirement: ダウンロードの進捗と状態を表示する
ダウンロード中はファイル単位の進捗 (受信バイト/総バイト) を UI に通知しなければならない (SHALL)。GGUF が存在しサイズが pin 値と一致する場合に「ダウンロード済み」状態を表示し、再ダウンロードを要求してはならない (MUST NOT)。ダウンロードは途中でキャンセル可能でなければならない (SHALL)。実行中の転送があるうちは、新たなダウンロードを開始してはならない (MUST NOT)。

#### Scenario: 進捗の表示
- **WHEN** 1.5GB 級の GGUF をダウンロード中
- **THEN** 進捗インジケータが受信状況を反映して更新される

#### Scenario: キャンセル
- **WHEN** ダウンロード中にユーザがキャンセルする
- **THEN** 転送が停止し、部分ファイルにより「ダウンロード済み」と誤判定されない

#### Scenario: 二重ダウンロードが開始されない
- **WHEN** 転送が実行中の状態でダウンロード開始を再度要求する
- **THEN** 2本目の転送は開始されない

#### Scenario: 以前のモデルは影響しない
- **WHEN** 以前の版で取得した別の Irodori-TTS のモデルだけがある状態で設定画面を開く
- **THEN** 「未ダウンロード」と表示され、以前のモデルのファイルは変更されない

### Requirement: Irodori-TTS の GGUF を版を固定して取得する
Irodori-TTS の GGUF は、`sakasegawa/Irodori-TTS-v5-Small-PDD-4step-GGUF` のリビジョン `555e378bc9b97d75ea17888bfc2c03dcd256d479` から `Irodori-TTS-1.3B-PDD-4step-v5-Q8_0.gguf`（Q8_0）を取得し、`Irodori-TTS-v5-Small-PDD-4step-GGUF/` に置かなければならない (MUST)。サイズは 1,759,757,216 バイト、SHA-256 は `33b87bec3b9bcc7d777b7ecdaebd2b987584883098e119949f9aaf40cb3ad25d` でなければならない (MUST)。確かめ方は「Irodori-TTS のモデルを 1 本の GGUF としてダウンロードする」に従う。

#### Scenario: v5 Small PDD 4step は固定したリビジョンから取得される
- **WHEN** Irodori-TTS のダウンロードを開始する
- **THEN** 取得する URL は `sakasegawa/Irodori-TTS-v5-Small-PDD-4step-GGUF` の、リビジョン `555e378bc9b97d75ea17888bfc2c03dcd256d479` の `Irodori-TTS-1.3B-PDD-4step-v5-Q8_0.gguf` を指す

#### Scenario: v5 Small PDD 4step のダウンロード完了
- **WHEN** Irodori-TTS のダウンロードが完走し、サイズと SHA-256 が固定値と一致する
- **THEN** `Irodori-TTS-v5-Small-PDD-4step-GGUF/Irodori-TTS-1.3B-PDD-4step-v5-Q8_0.gguf` が存在し、ダウンロード済みと判定される

#### Scenario: v5 Small PDD 4step のハッシュ不一致は破棄される
- **WHEN** Irodori-TTS の転送が完了し、サイズは一致するが SHA-256 が一致しない
- **THEN** そのファイルは削除され、ダウンロード済みとは判定されない

## REMOVED Requirements

### Requirement: variant ディレクトリに GGUF を複数残さない
**Reason**: Irodori-TTS のモデルを v5 Small PDD 4step だけにするため。
**Migration**: 「モデルのディレクトリに GGUF を複数残さない」が引き継ぐ。

### Requirement: ダウンロード中の variant 切替から状態を保護する
**Reason**: Irodori-TTS のモデルを v5 Small PDD 4step だけにするため。切り替えが起きなくなる。
**Migration**: 二重にダウンロードを始めない規則は「ダウンロードの進捗と状態を表示する」に移す。

### Requirement: v5 Small の GGUF を版を固定して取得する
**Reason**: Irodori-TTS のモデルを v5 Small PDD 4step だけにするため。
**Migration**: v5 Small PDD 4step を使う。取得済みのファイルは自動では消さず、消し方を README に書く。

### Requirement: Irodori モデル資産の一括ダウンロード
**Reason**: 廃止したエンジンやモデルのシナリオを含むため、書き直した。
**Migration**: 「Irodori-TTS のモデルを 1 本の GGUF としてダウンロードする」が引き継ぐ。

### Requirement: ダウンロード進捗と状態表示
**Reason**: 廃止したエンジンやモデルのシナリオを含むため、書き直した。
**Migration**: 「ダウンロードの進捗と状態を表示する」が引き継ぐ。

### Requirement: v5 Small PDD 4step の GGUF を版を固定して取得する
**Reason**: 廃止したエンジンやモデルのシナリオを含むため、書き直した。
**Migration**: 「Irodori-TTS の GGUF を版を固定して取得する」が引き継ぐ。
