## Purpose

Irodori-TTS の実行に必要なモデル資産を Hugging Face からダウンロードする `IrodoriModelDownloadService` を提供する。資産は variant ごとに 1 本の GGUF（audio.cpp の `v3` / `v4` と `v4.1-mf` は F16、`v5` と `v5-pdd4` は Q8_0）であり、model spec / model_config / tokenizer / codec をすべて GGUF 内に埋め込むため兄弟ディレクトリを必要としない。variant ごとに独立した進捗表示・ダウンロード済み判定・キャンセル・失敗時の再試行 (完了済みファイルの skip) をサポートし、variant ディレクトリに GGUF が1本だけ残ることを保証する。あわせて旧形式 (safetensors 3ディレクトリ構成) の資産を検出し、ユーザの明示的な操作で後始末できるようにする。

## Requirements

### Requirement: Irodori モデル資産の一括ダウンロード
システムは `IrodoriModelDownloadService` を提供し、**選択中の variant に対応する単一の GGUF ファイル**をその variant の取得元からダウンロードしなければならない (SHALL)。

| variant | 取得元 | 相対パス | バイト数 | SHA-256 |
|---|---|---|---:|---|
| `v3` | endo5501 の Hugging Face リポジトリ | `Irodori-TTS-600M-v3-VoiceDesign-GGUF/irodori-tts-600m-v3-voicedesign-f16.gguf` | 1,463,787,680 | （検証しない） |
| `v4` | endo5501 の Hugging Face リポジトリ | `Irodori-TTS-v4-Small-GGUF/irodori-tts-v4-small-f16.gguf` | 1,762,161,536 | （検証しない） |
| `v4.1-mf` | `sakasegawa/Irodori-TTS-v4.1-Small-MF-GGUF`、リビジョン `9db7da1bec3d1069ef8e29732e0497be60c7b047` に固定 | `Irodori-TTS-v4.1-Small-MF-GGUF/Irodori-TTS-866M-MF-v4.1-F16.gguf` | 1,920,321,792 | `e237dc3eefe469b8bba87872beacf12fb7fe00dbdf85767edca8ec04ab910d13` |

audio.cpp の variant の精度は f16 でなければならない (MUST)。audio.cpp の variant に q8_0 を配布してはならない (MUST NOT)。その Vulkan バックエンドが q8_0 の重みで出力をフルスケールに張り付かせるためである（design D7）。`v4.1-mf` は、iPad の試聴で Q8_0 と Q4_K の音が崩れたため F16 とする（`v5` は別の要件）。

GGUF は model spec / model_config / tokenizer をすべて埋め込んでいる。そのため、兄弟ディレクトリ（`llm-jp-3-150m`、`Semantic-DACVAE-Japanese-32dim`）を配置してはならない (MUST NOT)。保存レイアウトは、variant ごとのディレクトリの下に `.gguf` を 1 本置く形でなければならない (MUST)。

ダウンロード完了後のサイズは、上表に固定した値と一致しなければならない (MUST)。SHA-256 を固定した variant では、ハッシュも一致しなければならない (MUST)。どちらかが一致しないときは、そのファイルを削除したうえでエラーとしなければならない (SHALL)。ハッシュの検証はダウンロードを完了するときに行う。ダウンロード済みかどうかの判定では、これまでどおりサイズだけを確かめる。

#### Scenario: v4 のダウンロード完了
- **WHEN** ユーザが variant `v4` を選択してモデルダウンロードを開始し、完走する
- **THEN** `Irodori-TTS-v4-Small-GGUF/irodori-tts-v4-small-f16.gguf` が存在し、サイズが 1,762,161,536 バイトである

#### Scenario: v4.1-mf は固定したリビジョンから取得される
- **WHEN** variant `v4.1-mf` のダウンロードを開始する
- **THEN** 取得する URL は `sakasegawa/Irodori-TTS-v4.1-Small-MF-GGUF` の、リビジョン `9db7da1bec3d1069ef8e29732e0497be60c7b047` のファイルを指す

#### Scenario: v4.1-mf のダウンロード完了
- **WHEN** variant `v4.1-mf` のダウンロードが完走し、サイズと SHA-256 が固定値と一致する
- **THEN** `Irodori-TTS-v4.1-Small-MF-GGUF/Irodori-TTS-866M-MF-v4.1-F16.gguf` が存在し、ダウンロード済みと判定される

#### Scenario: ハッシュ不一致は破棄される
- **WHEN** variant `v4.1-mf` の転送が完了し、サイズは一致するが SHA-256 が一致しない
- **THEN** そのファイルは削除され、ダウンロード済みとは判定されない

#### Scenario: GGUF 単体でモデルが解決できる
- **WHEN** ダウンロード完了後に variant のディレクトリをネイティブエンジンへ渡す
- **THEN** 兄弟ディレクトリなしでモデルのロードが成功する

#### Scenario: サイズ不一致は破棄される
- **WHEN** 転送が完了したがファイルサイズが固定値と一致しない
- **THEN** そのファイルは削除され、「ダウンロード済み」と判定されない

### Requirement: ダウンロード進捗と状態表示
ダウンロード中はファイル単位の進捗 (受信バイト/総バイト) を UI に通知しなければならない (SHALL)。**ダウンロード済み判定は variant ごとに独立していなければならない (MUST)。** 選択中の variant の GGUF が存在しサイズが pin 値と一致する場合に「ダウンロード済み」状態を表示し、再ダウンロードを要求してはならない (MUST NOT)。ダウンロードは既存 TTS モデルダウンロードと同様にキャンセル可能でなければならない (SHALL)。

#### Scenario: 進捗の表示
- **WHEN** 1.5GB 級の GGUF をダウンロード中
- **THEN** 進捗インジケータが受信状況を反映して更新される

#### Scenario: variant ごとに独立した判定
- **WHEN** v3 のみダウンロード済みの状態で variant を v4 に切り替える
- **THEN** v4 は「未ダウンロード」と表示され、v3 に戻すと「ダウンロード済み」と表示される

#### Scenario: キャンセル
- **WHEN** ダウンロード中にユーザがキャンセルする
- **THEN** 転送が停止し、部分ファイルにより「ダウンロード済み」と誤判定されない

### Requirement: ダウンロード失敗時の再試行
ネットワークエラー等でダウンロードが失敗した場合、エラー状態を表示し再試行操作を提供しなければならない (SHALL)。再試行時に取得済みの完全なファイルを再ダウンロードしてはならない (SHOULD NOT に相当する動作として、ファイル存在+サイズ一致で skip しなければならない (SHALL))。

#### Scenario: 途中失敗からの再開
- **WHEN** 3ファイル目のダウンロード中に失敗し、ユーザが再試行する
- **THEN** 完了済みファイルはスキップされ、未完了ファイルのみ再取得される

### Requirement: variant ディレクトリに GGUF を複数残さない
ネイティブローダーは variant ディレクトリに `.gguf` が複数存在するとロードを拒否する (`model directory contains N GGUF files`)。したがってダウンロードサービスは、variant ディレクトリに**目的の GGUF 以外の `.gguf` を残してはならない (MUST NOT)**。

ダウンロード開始前に、目的のファイル名と異なる `.gguf` が variant ディレクトリに存在する場合は削除しなければならない (SHALL)。精度やファイル名を変更した際の旧ファイル、および中断した転送の残骸が、次回起動時にロード不能を引き起こすことを防ぐ。

#### Scenario: 旧精度の GGUF が残っていると除去される
- **WHEN** variant ディレクトリに旧いファイル名の `.gguf` が残った状態でダウンロードを実行する
- **THEN** 旧ファイルは削除され、ディレクトリには目的の `.gguf` が1本だけ残る

#### Scenario: ロード可能な状態が保たれる
- **WHEN** ダウンロード完了後に variant ディレクトリを検査する
- **THEN** `.gguf` はちょうど1本であり、ネイティブローダーが拒否しない

#### Scenario: 目的のファイルが揃っていても掃除は実行される
- **WHEN** 目的の GGUF が正しいサイズで存在し、かつ別名の `.gguf` が同居した状態でダウンロードを実行する
- **THEN** 転送はスキップされるが別名の `.gguf` は削除され、ロード可能な状態に復帰する

#### Scenario: 複数の GGUF がある間は「ダウンロード済み」と判定しない
- **WHEN** 目的の GGUF が正しいサイズで存在するが、別名の `.gguf` も同居している
- **THEN** 「未ダウンロード」と判定される (ロードできない状態を「準備完了」と表示してはならない)

### Requirement: ダウンロード中の variant 切替から状態を保護する
ダウンロードは複数分かかるため、その最中に variant が切り替わりうる。実行中の転送は**切り替え後の variant の状態として反映されてはならない (MUST NOT)**。

キャンセル操作は、切り替えの前後にかかわらず**実際に通信中の転送に届かなければならない (MUST)**。また、実行中の転送があるうちは新たなダウンロードを開始してはならない (MUST NOT)。

UI はダウンロード中の variant 切替操作を無効化しなければならない (SHALL)。

#### Scenario: 実行中の転送が別 variant を「ダウンロード済み」にしない
- **WHEN** v3 のダウンロード中に variant を v4 へ切り替え、その後 v3 の転送が完了する
- **THEN** v4 は「未ダウンロード」のままで、ダウンロード操作が提供される

#### Scenario: 切替後のキャンセルが実行中の転送に届く
- **WHEN** ダウンロード中に variant を切り替え、その後キャンセルする
- **THEN** 通信中の転送が停止し、完成したファイルは残らない

#### Scenario: 二重ダウンロードが開始されない
- **WHEN** 転送が実行中の状態でダウンロード開始を再度要求する
- **THEN** 2本目の転送は開始されない

### Requirement: 旧 safetensors 資産の検出と後始末
システムは旧形式 (safetensors 3ディレクトリ構成) の Irodori 資産を検出しなければならない (SHALL)。検出対象は `Irodori-TTS-600M-v3-VoiceDesign/`、`llm-jp-3-150m/`、`Semantic-DACVAE-Japanese-32dim/` である。

旧資産が存在する場合、その旨と**約 2.90GB を解放できること**をユーザに提示し、**ユーザの明示的な操作によって**削除できるようにしなければならない (SHALL)。

削除の実行前に**確認を求めなければならない (MUST)**。削除ボタンが存在するだけでは「明示的な操作」として不十分であり、一度の誤操作で復旧不能な削除が走ってはならない (MUST NOT)。

検出の可否は**ディレクトリの存在**で判定しなければならない (MUST)。解放可能なバイト数がゼロでも (部分削除で空ディレクトリだけが残った場合など) 削除導線を提示しなければならない (SHALL)。さもなければ残骸がアプリから到達不能になる。

容量表示は**10進 GB** (1,000,000,000 バイト = 1 GB) でなければならない (MUST)。本仕様および提案が記載するモデルサイズと同じ単位系に揃える。

削除が失敗した場合 (Windows でファイルがロックされている場合など) はエラーをユーザに提示しなければならない (SHALL)。例外を握り潰してはならない (MUST NOT)。部分的に削除された場合でも、残量の表示は更新されなければならない (SHALL)。

旧資産の存在は新形式のダウンロード済み判定に影響してはならない (MUST NOT)。

#### Scenario: 旧資産の検出と提示
- **WHEN** 旧形式の safetensors 資産が残った状態で Irodori 設定セクションを開く
- **THEN** 旧資産が残っている旨と解放可能な容量が表示され、削除操作が提供される

#### Scenario: 削除前に確認を求める
- **WHEN** ユーザが旧資産の削除ボタンを押す
- **THEN** 確認ダイアログが表示され、この時点では何も削除されていない

#### Scenario: 確認を取り消すと残る
- **WHEN** 確認ダイアログを取り消す
- **THEN** 旧資産は削除されない

#### Scenario: 確認後の削除
- **WHEN** 確認ダイアログで削除を承認する
- **THEN** 3ディレクトリが削除され、新形式の GGUF は影響を受けない

#### Scenario: 空の残骸でも削除導線が出る
- **WHEN** 旧ディレクトリが存在するが中身が空 (解放可能容量ゼロ) の状態で設定画面を開く
- **THEN** 削除導線が表示される

#### Scenario: 削除失敗が通知される
- **WHEN** ファイルがロックされていて削除に失敗する
- **THEN** エラーがユーザに提示され、残量の表示も更新される

#### Scenario: 確認なしには削除されない
- **WHEN** 新形式の GGUF をダウンロードして完了する
- **THEN** 旧資産は自動削除されず、そのまま残る

#### Scenario: 旧資産があってもダウンロード済み判定は新形式で行われる
- **WHEN** 旧 safetensors だけが存在し新形式の GGUF が無い状態で設定画面を開く
- **THEN** 「未ダウンロード」と判定される

### Requirement: v5 Small の GGUF を版を固定して取得する

variant `v5` の GGUF は、`sakasegawa/Irodori-TTS-v5-Small-GGUF` のリビジョン `2ee8d8a2446038ea34ef09d55f5c0ad51251af33` から `Irodori-TTS-1.3B-v5-Q8_0.gguf`（Q8_0）を取得し、`Irodori-TTS-v5-Small-GGUF/` に置かなければならない (MUST)。サイズは 1,658,369,632 バイト、SHA-256 は `b7e32a22df96c0de6c720b8f1fefcb44e4f4f2660e8e55d1ca310e703ac6cda7` でなければならない (MUST)。確かめ方はほかの variant と同じである。

#### Scenario: v5 は固定したリビジョンから取得される
- **WHEN** variant `v5` のダウンロードを開始する
- **THEN** 取得する URL は `sakasegawa/Irodori-TTS-v5-Small-GGUF` の、リビジョン `2ee8d8a2446038ea34ef09d55f5c0ad51251af33` の `Irodori-TTS-1.3B-v5-Q8_0.gguf` を指す

#### Scenario: v5 のダウンロード完了
- **WHEN** variant `v5` のダウンロードが完走し、サイズと SHA-256 が固定値と一致する
- **THEN** `Irodori-TTS-v5-Small-GGUF/Irodori-TTS-1.3B-v5-Q8_0.gguf` が存在し、ダウンロード済みと判定される

#### Scenario: v5 のハッシュ不一致は破棄される
- **WHEN** variant `v5` の転送が完了し、サイズは一致するが SHA-256 が一致しない
- **THEN** そのファイルは削除され、ダウンロード済みとは判定されない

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
