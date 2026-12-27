# Spec Delta

## ADDED Requirements

### Requirement: 廃止したエンジンのファイルを更新時に取り除く
インストーラは、以前の版が `{app}` に置いた `qwen3_tts_ffi.dll`、`audiocpp_ffi.dll`、`model_specs\` を、更新のときに削除しなければならない（MUST）。新しい版はこれらを使わないためである。ユーザデータのパス（「ユーザデータの保護」）にあるファイルは、廃止したエンジンのモデルも含めて、削除してはならない（MUST NOT）。

#### Scenario: 以前の版から更新する
- **GIVEN** `{app}` に、以前の版の `qwen3_tts_ffi.dll`、`audiocpp_ffi.dll`、`model_specs\irodori_tts.json` がある
- **WHEN** 新しい版のインストーラを実行する
- **THEN** これらのファイルは無くなり、アプリは起動して読み上げができる

#### Scenario: 取得済みのモデルは残る
- **GIVEN** `{app}\models\` に、廃止したエンジンのモデルがある
- **WHEN** 新しい版のインストーラを実行する
- **THEN** `{app}\models\` のファイルは変更されずに残る

#### Scenario: 新規にインストールする
- **WHEN** 以前の版が無い環境でインストーラを実行する
- **THEN** インストールは成功し、廃止したエンジンのファイルは置かれない
