# Spec Delta

## MODIFIED Requirements

### Requirement: TTS audio database initialization
The system SHALL create a `tts_audio.db` SQLite database in each novel folder when TTS audio storage is first accessed. The database SHALL follow the same pattern as `EpisodeCacheDatabase` (folder-path-based initialization). The database SHALL contain `tts_episodes` and `tts_segments` tables and the Drive exchange record tables. The database SHALL be configured with `auto_vacuum = INCREMENTAL` to enable on-demand disk space reclamation after audio data deletion.

#### Scenario: Database created on first access
- **WHEN** TTS audio storage is accessed for a novel folder that does not yet contain `tts_audio.db`
- **THEN** the database file is created at `{novel_folder}/tts_audio.db` with the required schema and `auto_vacuum = INCREMENTAL` enabled

#### Scenario: Existing database reused
- **WHEN** TTS audio storage is accessed for a novel folder that already contains `tts_audio.db`
- **THEN** the existing database is opened without modification

#### Scenario: Existing database migrated to INCREMENTAL auto_vacuum
- **WHEN** TTS audio storage is accessed for an existing `tts_audio.db` without `auto_vacuum = INCREMENTAL`
- **THEN** the database is migrated by setting `PRAGMA auto_vacuum = INCREMENTAL` and executing `VACUUM` to rebuild the database with the new mode enabled. This migration is performed after database open (outside `onUpgrade`) because `VACUUM` cannot execute within a transaction.

#### Scenario: Migrate existing database to version 5
- **WHEN** an existing `tts_audio.db` database at version 4 is opened
- **THEN** the tables recording Drive exchanges are created empty, all existing episodes and segments are preserved, and every existing episode has no Drive exchange baseline

## ADDED Requirements

### Requirement: ドライブとやりとりした版の記録

システムは、TTS エピソードごとに、この端末が最後にドライブと書き込み・読み出しをしたときの版を記録しなければならない（SHALL）。記録には、その版を識別する値と、その版の文ごとの内容（読み上げるテキスト、スキップの有無、メモ、参照音声のファイル名、音声の識別値）を含め、記録だけを見て「この端末の版がその版から変わったか」を判定できなければならない（SHALL）。

書き込み・読み出しが終わったときは、記録をその版で置き換えなければならない（SHALL）。

#### Scenario: 読み出した後は変更なしと判定される

- **WHEN** 12 話を読み出し、その後この端末で 12 話を変えていない
- **THEN** 記録と現在のこの端末の版を比べると、変更なしと判定される

#### Scenario: メモを変えると変更ありと判定される

- **WHEN** 12 話を読み出した後、3 文目のメモだけを変える
- **THEN** 記録と現在のこの端末の版を比べると、変更ありと判定される

#### Scenario: やりとりしたことのない話

- **WHEN** 一度もドライブとやりとりしていない 3 話の記録を引く
- **THEN** 記録は無い

### Requirement: 文の元の MP3 の記録

システムは、文ごとに、その文の音声がドライブのどの MP3 から読み出したもの、またはどの MP3 として書き込んだものかを記録しなければならない（SHALL）。この記録は、手を加えていない文を MP3 にし直さずに書き込むために使う。

#### Scenario: 読み出した文に元の MP3 が記録される

- **WHEN** 12 話を読み出す
- **THEN** 12 話の音声を持つ各文に、読み出した MP3 の識別値が記録されている

#### Scenario: この端末で生成した文には記録が無い

- **WHEN** この端末で 12 話の音声を生成し、まだ書き込んでいない
- **THEN** 12 話の各文に元の MP3 の記録は無い

### Requirement: 文を変更したら元の MP3 の記録を消す

文の音声を差し替えたとき、または音声を消したとき（テキストの変更による無効化を含む）は、その文の元の MP3 の記録を消さなければならない（SHALL）。スキップの有無・メモ・参照音声のファイル名の変更では、音声が変わらないため、元の MP3 の記録を消してはならない（SHALL NOT）。

#### Scenario: 作り直した文

- **WHEN** 元の MP3 の記録がある 5 文目の音声を作り直す
- **THEN** 5 文目の元の MP3 の記録は無くなる

#### Scenario: スキップにしただけの文

- **WHEN** 元の MP3 の記録がある 5 文目をスキップにする
- **THEN** 5 文目の元の MP3 の記録は残る

### Requirement: ドライブの記録はエピソードとともに扱う

TTS エピソードを削除したときは、そのエピソードのドライブとやりとりした版の記録と、その文の元の MP3 の記録も削除しなければならない（SHALL）。TTS エピソードのファイル名を付け替えたときは、これらの記録を保持しなければならない（SHALL）。

#### Scenario: 音声を削除すると記録も消える

- **WHEN** ドライブとやりとりした記録がある 12 話の音声を削除する
- **THEN** 12 話のドライブとやりとりした版の記録と、各文の元の MP3 の記録は残っていない

#### Scenario: ファイル名の付け替えで記録が残る

- **WHEN** ドライブとやりとりした記録がある `3_x.txt` を `03_x.txt` に付け替える
- **THEN** `03_x.txt` のエピソードに、同じドライブとやりとりした版の記録と元の MP3 の記録がある
