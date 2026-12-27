# Spec Delta

## ADDED Requirements

### Requirement: Irodori-TTS ではセグメントのメモを caption として使う
Irodori エンジンが選択されているとき、合成パイプライン (ストリーミング生成・編集ダイアログの再生成・保存済みセグメントの再合成) は対象セグメントの `TtsEditSegment.memo` を caption としてエンジンに渡さなければならない (SHALL)。メモが null または空文字のセグメントは caption なし (参照音声のみのクローン合成) で合成しなければならない (SHALL)。

caption 対応可否の判定は `TtsEngineConfig.captionFromMemo()` に集約し、合成の呼び出し側ごとに条件を書いてはならない (MUST NOT)。UI 層より下で閉じることで、UI 側の実装漏れがあっても、caption に対応しない Piper へ caption が渡らないことを保証する。

Piper エンジン選択時はメモを caption として使用してはならず (MUST NOT)、メモ欄の入力・保存仕様 (自由記述テキスト、DB 保存) は変更してはならない (MUST NOT)。

#### Scenario: メモ記入済みセグメントの再生成
- **WHEN** Irodori 選択中、メモに「怒って叫んでいる」と記入したセグメントを編集ダイアログで再生成する
- **THEN** 合成リクエストの caption に「怒って叫んでいる」が渡り、参照音声とともに両立合成される

#### Scenario: メモなしセグメントの合成
- **WHEN** Irodori 選択中、メモが空のセグメントを合成する
- **THEN** caption なし (クローンのみ) で合成される

#### Scenario: どの経路でも caption が渡る
- **WHEN** Irodori 選択中に、ストリーミング生成・編集ダイアログの再生成・保存済みセグメントの再合成のいずれの経路からでも合成する
- **THEN** いずれの経路でも同じく caption が渡る

#### Scenario: Piper 選択時はメモを caption にしない
- **WHEN** Piper 選択中にメモ記入済みセグメントを再生成する
- **THEN** メモは合成に影響せず、メモが空のときと同じ合成が行われる

## MODIFIED Requirements

### Requirement: 合成時パラメータとしての caption 伝搬
`TtsIsolate` の合成リクエストは省略可能な `caption` (String?) を受け付けなければならない (SHALL)。caption は合成時パラメータであり、変更してもモデル再ロードを引き起こしてはならない (MUST NOT)。`IrodoriEngineConfig` の `modelLoadKey` は caption / refWavPath を含んではならない (MUST NOT)。

#### Scenario: caption 変更でモデルは再ロードされない
- **WHEN** 同一モデルロード中に caption だけ異なる2つの合成を連続実行する
- **THEN** モデルロードは1回のままで、2回の合成が行われる

## REMOVED Requirements

### Requirement: guidance / steps パラメータの永続化と適用
**Reason**: Irodori-TTS のモデルを v5 Small PDD 4step だけにするため。PDD は guidance と step 数を学習に織り込んでおり、speech.cpp はこれらのオプションを拒否する。
**Migration**: 設定は無くなる。保存されている値は読まない。声の調子は、参照音声とセグメントのメモ（caption）で変える。

### Requirement: caption 併用時の尺補正の適用
**Reason**: audio.cpp の実行系を廃止するため。
**Migration**: 代わりは要らない。speech.cpp は話し終わりの無音で音声を終える。

### Requirement: セグメントメモを caption として合成に使用
**Reason**: 廃止したエンジンやモデルのシナリオを含むため、書き直した。
**Migration**: 「Irodori-TTS ではセグメントのメモを caption として使う」が引き継ぐ。
