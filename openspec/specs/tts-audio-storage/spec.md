## Purpose

Store generated TTS audio per episode and segment in a per-novel-folder SQLite database, exposing typed DTOs and a Riverpod-managed lifetime so consumers do not pay re-open costs or unsafe Map casts.
## Requirements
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

### Requirement: TTS episodes table schema
The `tts_episodes` table SHALL store per-episode audio generation state with the following columns: `id` (INTEGER PRIMARY KEY AUTOINCREMENT), `file_name` (TEXT NOT NULL UNIQUE — the episode file name e.g. "0001_プロローグ.txt"), `sample_rate` (INTEGER NOT NULL — audio sample rate e.g. 24000), `status` (TEXT NOT NULL — "generating", "partial", or "completed"), `ref_wav_path` (TEXT — voice cloning reference WAV path, nullable), `text_hash` (TEXT — SHA-256 hash of the episode text content, nullable for backward compatibility), `created_at` (TEXT NOT NULL), `updated_at` (TEXT NOT NULL).

#### Scenario: Insert episode record when generation starts
- **WHEN** audio generation starts for episode "0001_プロローグ.txt" with text content hash "abc123..."
- **THEN** a record is inserted with status "generating", the configured sample_rate, text_hash, and current timestamp

#### Scenario: Update episode status on generation complete
- **WHEN** all segments for an episode have been generated
- **THEN** the episode status is updated to "completed" and `updated_at` is set to the current timestamp

#### Scenario: Update episode status to partial on stop
- **WHEN** generation is stopped before all segments are generated
- **THEN** the episode status is updated to "partial" and `updated_at` is set to the current timestamp

#### Scenario: file_name uniqueness enforced
- **WHEN** an attempt is made to insert a duplicate file_name
- **THEN** the operation fails with a uniqueness constraint violation

#### Scenario: Migrate existing database to add text_hash column
- **WHEN** an existing `tts_audio.db` database without the `text_hash` column is opened
- **THEN** the `text_hash` column is added via `ALTER TABLE` with NULL default, and existing episodes continue to function (NULL text_hash triggers regeneration on next access)

### Requirement: TTS segments table schema
The `tts_segments` table SHALL store per-sentence audio data with the following columns: `id` (INTEGER PRIMARY KEY AUTOINCREMENT), `episode_id` (INTEGER NOT NULL — foreign key to tts_episodes), `segment_index` (INTEGER NOT NULL — 0-based sentence order), `text` (TEXT NOT NULL — the sentence text, may be edited by user for pronunciation correction), `text_offset` (INTEGER NOT NULL — position in original text), `text_length` (INTEGER NOT NULL — length in original text), `audio_data` (BLOB — WAV file bytes with header, NULL when segment has no generated audio), `sample_count` (INTEGER — number of audio samples, NULL when segment has no generated audio), `ref_wav_path` (TEXT — voice cloning reference for this segment, nullable), `memo` (TEXT — user memo for future control instruction support, nullable), `skip` (INTEGER NOT NULL DEFAULT 0 — 1 when the segment is excluded from synthesis, playback, and export; 0 otherwise), `created_at` (TEXT NOT NULL). A unique index SHALL exist on `(episode_id, segment_index)`. A foreign key constraint on `episode_id` SHALL reference `tts_episodes(id)` with CASCADE delete.

A segment with `skip = 1` MAY still hold non-NULL `audio_data`: marking a segment as skipped SHALL NOT delete its stored audio, so that un-skipping restores playback without regeneration.

#### Scenario: Insert segment with WAV BLOB
- **WHEN** a sentence audio is generated and saved
- **THEN** a record is inserted with the WAV binary data as BLOB, segment_index, text metadata, and sample_count

#### Scenario: Insert segment without audio (edit-only record)
- **WHEN** a user edits segment text in the edit dialog for a segment that has no existing DB record
- **THEN** a record is inserted with the edited text, audio_data=NULL, sample_count=NULL, and the provided text_offset and text_length

#### Scenario: Cascade delete segments when episode deleted
- **WHEN** an episode record is deleted from `tts_episodes`
- **THEN** all associated segment records are automatically deleted

#### Scenario: Segment ordering by index
- **WHEN** segments for an episode are queried
- **THEN** they are returned ordered by `segment_index` ascending

#### Scenario: Migrate existing database to version 3
- **WHEN** an existing `tts_audio.db` database at version 2 is opened
- **THEN** the `tts_segments` table is recreated with `audio_data` and `sample_count` as nullable columns and `memo` column added, all existing data is preserved, and the unique index is recreated

#### Scenario: Migrate existing database to version 4
- **WHEN** an existing `tts_audio.db` database at version 3 is opened
- **THEN** the `skip` column is added to `tts_segments` via `ALTER TABLE ... ADD COLUMN skip INTEGER NOT NULL DEFAULT 0`, all existing data is preserved, and every existing segment reads `skip = 0`

#### Scenario: Newly inserted segments default to not skipped
- **WHEN** `insertSegment()` is called without an explicit skip value
- **THEN** the created record has `skip = 0`

#### Scenario: Skipped segment retains its audio
- **WHEN** a segment with non-NULL `audio_data` is marked with `skip = 1`
- **THEN** the `audio_data` and `sample_count` columns are left unchanged

### Requirement: TTS audio repository CRUD operations
The system SHALL provide a `TtsAudioRepository` class with methods to: create an episode record (with text_hash), insert segment records (with or without audio_data, and with an optional skip flag defaulting to not-skipped), update a segment's text (setting audio_data and sample_count to NULL), update a segment's audio_data and sample_count, update a segment's ref_wav_path, update a segment's memo, update a segment's skip flag, query episode status by file_name, retrieve all segments for an episode ordered by segment_index, get the count of stored segments for an episode, get the count of segments that are considered satisfied — those with non-NULL audio_data **or** `skip = 1` — for an episode, get the count of segments that hold audio (non-NULL audio_data only, regardless of skip) for an episode, delete a single segment by episode_id and segment_index, delete an episode (cascading to segments), and retrieve all episode statuses as a map of file_name to TtsEpisodeStatus. Updating a segment's skip flag SHALL NOT modify its audio_data or sample_count. The repository SHALL NOT provide a text-offset-based segment lookup: resolving a playback start position is the responsibility of the streaming controller, which resolves it against the freshly segmented text rather than against the sparse set of stored rows. All read methods that return row data SHALL return typed DTO instances (`TtsEpisode`, `TtsSegment`) or `null`/empty collections; raw `Map<String, Object?>` SHALL NOT be returned across the repository boundary.

#### Scenario: Check if episode has audio
- **WHEN** `findEpisodeByFileName("0001_プロローグ.txt")` is called
- **THEN** a `TtsEpisode` instance is returned if the episode exists, or `null` if no audio has been generated

#### Scenario: Retrieve segments for playback
- **WHEN** `getSegments(episodeId)` is called for an episode with 15 segments
- **THEN** a `List<TtsSegment>` of length 15 is returned ordered by segment_index, each carrying typed `audioData` (or `null` if not generated)

#### Scenario: No text-offset lookup is exposed
- **WHEN** the public surface of `TtsAudioRepository` is inspected
- **THEN** no method resolves a segment from a text offset; the start position is computed by the streaming controller from the segment list

#### Scenario: Delete episode and all audio data
- **WHEN** `deleteEpisode(episodeId)` is called
- **THEN** the episode record and all associated segments are deleted from the database

#### Scenario: Get segment count for resume detection
- **WHEN** `getSegmentCount(episodeId)` is called for an episode with 5 stored segments
- **THEN** the count 5 is returned

#### Scenario: Create episode with text hash
- **WHEN** `createEpisode()` is called with fileName, sampleRate, status, and textHash
- **THEN** a new episode record is created with the provided text_hash value

#### Scenario: Update segment text with audio invalidation
- **WHEN** `updateSegmentText(episodeId, segmentIndex, newText)` is called for a segment with existing audio
- **THEN** the text is updated, audio_data and sample_count are set to NULL

#### Scenario: Insert segment without audio
- **WHEN** `insertSegment()` is called with audio_data=NULL and sample_count=NULL
- **THEN** a segment record is created with NULL audio fields

#### Scenario: Update segment audio after regeneration
- **WHEN** `updateSegmentAudio(episodeId, segmentIndex, audioData, sampleCount)` is called
- **THEN** the segment's audio_data and sample_count are updated with the new values

#### Scenario: Update segment ref_wav_path
- **WHEN** `updateSegmentRefWavPath(episodeId, segmentIndex, refWavPath)` is called
- **THEN** the segment's ref_wav_path is updated

#### Scenario: Update segment memo
- **WHEN** `updateSegmentMemo(episodeId, segmentIndex, memo)` is called
- **THEN** the segment's memo is updated

#### Scenario: Update segment skip flag
- **WHEN** `updateSegmentSkip(episodeId, segmentIndex, true)` is called
- **THEN** the segment's skip column is set to 1

#### Scenario: Updating the skip flag preserves stored audio
- **WHEN** `updateSegmentSkip(episodeId, segmentIndex, true)` is called for a segment holding audio_data
- **THEN** the segment's audio_data and sample_count are unchanged

#### Scenario: Insert a segment already marked as skipped
- **WHEN** `insertSegment()` is called with skip=true for a segment whose synthesis input was blank
- **THEN** a segment record is created with `skip = 1`, audio_data=NULL, and sample_count=NULL

#### Scenario: Delete single segment
- **WHEN** `deleteSegment(episodeId, segmentIndex)` is called
- **THEN** only the specified segment record is deleted

#### Scenario: Get count of generated segments
- **WHEN** `getGeneratedSegmentCount(episodeId)` is called for an episode with 10 segments total, 7 having audio_data and no skipped segments
- **THEN** the count 7 is returned

#### Scenario: Skipped segments count as satisfied
- **WHEN** `getGeneratedSegmentCount(episodeId)` is called for an episode with 10 segments total, 7 having audio_data and 3 having `skip = 1` with no audio_data
- **THEN** the count 10 is returned, so the episode can reach "completed"

#### Scenario: A skipped segment holding audio is counted once
- **WHEN** `getGeneratedSegmentCount(episodeId)` is called for an episode where one segment has both audio_data and `skip = 1`
- **THEN** that segment contributes exactly 1 to the count

#### Scenario: An audio-only count excludes skipped segments without audio
- **WHEN** `getAudioSegmentCount(episodeId)` is called for an episode with 1 segment holding audio and 1 skipped segment holding none
- **THEN** the count 1 is returned, distinguishing "nothing playable exists" from "no work remains"

#### Scenario: The audio-only count includes a skipped segment that kept its audio
- **WHEN** `getAudioSegmentCount(episodeId)` is called for an episode whose single segment has both audio_data and `skip = 1`
- **THEN** the count 1 is returned

#### Scenario: Get all episode statuses
- **WHEN** `getAllEpisodeStatuses()` is called on a repository with episodes in various states
- **THEN** a `Map<String, TtsEpisodeStatus>` is returned mapping each episode's file_name to its status

### Requirement: Disk space reclamation after episode deletion
The system SHALL reclaim disk space after TTS episode deletion by executing `PRAGMA incremental_vacuum(0)` on the affected database. The reclaim SHALL NOT run synchronously inside `deleteEpisode`. Instead, `deleteEpisode` SHALL mark the database's folder as "vacuum-pending" and the actual `incremental_vacuum(0)` SHALL run when the application transitions to `AppLifecycleState.detached` (i.e., on app exit) for every folder that was marked dirty during the session. The repository SHALL retain a public `reclaimSpace()` method for explicit callers (e.g., a future "reclaim disk space" UI action).

#### Scenario: deleteEpisode does not run vacuum synchronously
- **WHEN** `deleteEpisode(episodeId)` is called
- **THEN** the episode and segments are deleted, the folder is marked vacuum-pending in the in-session lifecycle tracker, and `incremental_vacuum(0)` is NOT executed in the same call

#### Scenario: vacuum runs on app exit for marked folders
- **WHEN** the application transitions to `AppLifecycleState.detached` and one or more folders were marked vacuum-pending during the session
- **THEN** `incremental_vacuum(0)` is executed once per marked folder, reclaiming free pages from each database file

#### Scenario: vacuum is idempotent across re-deletes
- **WHEN** `deleteEpisode` is called multiple times for the same folder during one session
- **THEN** the folder is marked vacuum-pending only once and the exit-time vacuum runs exactly once

#### Scenario: explicit reclaimSpace remains callable
- **WHEN** caller code (e.g., a future UI button) calls `TtsAudioRepository.reclaimSpace()` directly
- **THEN** `incremental_vacuum(0)` is executed immediately on that database, regardless of the lifecycle marker state

#### Scenario: No effect when no free pages exist
- **WHEN** `incremental_vacuum(0)` runs at exit for a folder where all deleted episodes had NULL audio_data (no BLOBs to free)
- **THEN** the operation completes successfully with no change to file size

### Requirement: TTS audio database closure
The system SHALL close the `tts_audio.db` database connection when the Riverpod provider entry holding the database is invalidated or when the owning `ProviderContainer` is disposed (e.g., the user navigates away from the current novel folder, or the application terminates).

#### Scenario: Close database when leaving novel
- **WHEN** the user navigates away from the current novel folder and the provider entry for that folder is invalidated
- **THEN** the `TtsAudioDatabase.close` is invoked via `ref.onDispose` and the underlying connection is released

### Requirement: TTS audio data transfer objects
The system SHALL expose typed data transfer objects for `tts_episodes` and `tts_segments` rows. The `TtsEpisode` class SHALL have typed fields for `id` (int), `fileName` (String), `sampleRate` (int), `status` (TtsEpisodeStatus enum), `refWavPath` (String?), `textHash` (String?), `createdAt` (DateTime), and `updatedAt` (DateTime). The `TtsSegment` class SHALL have typed fields for `id` (int), `episodeId` (int), `segmentIndex` (int), `text` (String), `textOffset` (int), `textLength` (int), `audioData` (Uint8List?), `sampleCount` (int?), `refWavPath` (String?), `memo` (String?), `skip` (bool), and `createdAt` (DateTime). Both classes SHALL provide a `fromRow(Map<String, Object?>)` factory that asserts column types and throws on unexpected schema.

#### Scenario: Build TtsEpisode from a complete row
- **WHEN** `TtsEpisode.fromRow` is called with a `Map<String, Object?>` containing all expected columns with valid types
- **THEN** a `TtsEpisode` instance is returned with all fields populated and the status string mapped to the corresponding `TtsEpisodeStatus` enum value

#### Scenario: TtsEpisode parsing rejects unexpected status value
- **WHEN** `TtsEpisode.fromRow` is called with a row whose `status` is not one of `"generating"`, `"partial"`, `"completed"`
- **THEN** a `FormatException` (or equivalent) is thrown so the inconsistency is not silently propagated

#### Scenario: Build TtsSegment with NULL audio
- **WHEN** `TtsSegment.fromRow` is called with a row whose `audio_data` and `sample_count` are NULL
- **THEN** the resulting `TtsSegment` has `audioData == null` and `sampleCount == null`

#### Scenario: Build TtsSegment from a skipped row
- **WHEN** `TtsSegment.fromRow` is called with a row whose `skip` column is 1
- **THEN** the resulting `TtsSegment` has `skip == true`

#### Scenario: Build TtsSegment from a non-skipped row
- **WHEN** `TtsSegment.fromRow` is called with a row whose `skip` column is 0
- **THEN** the resulting `TtsSegment` has `skip == false`

### Requirement: Reference WAV path tri-state resolution
The system SHALL provide a single `TtsRefWavResolver.resolve` helper that maps the stored `ref_wav_path` value (`null`, empty string, or non-empty path) to an effective reference WAV path according to the contract: `null` → fall back to caller-supplied default; empty string → no reference (explicit "none"); non-empty path → use as-is. Both `TtsStreamingController` and `TtsEditController` SHALL use this helper rather than reimplementing the tri-state logic.

#### Scenario: Stored value is null, fallback exists
- **WHEN** `resolve(storedPath: null, fallbackPath: '/voice/default.wav')` is called
- **THEN** the helper returns `'/voice/default.wav'`

#### Scenario: Stored value is empty string
- **WHEN** `resolve(storedPath: '', fallbackPath: '/voice/default.wav')` is called
- **THEN** the helper returns `null`, indicating that no reference WAV is to be used

#### Scenario: Stored value is a non-empty path
- **WHEN** `resolve(storedPath: '/voice/custom.wav', fallbackPath: '/voice/default.wav')` is called
- **THEN** the helper returns `'/voice/custom.wav'`

### Requirement: Riverpod-managed TTS audio database lifetime
The system SHALL expose a Riverpod `Provider.family<TtsAudioDatabase, String>` keyed by novel folder path. The provider SHALL ensure a single `TtsAudioDatabase` instance per folder for as long as the provider is alive in the current `ProviderContainer`, and SHALL close the database via `ref.onDispose` when the provider is invalidated or disposed.

#### Scenario: Same folder yields the same instance
- **WHEN** the provider family is read twice with the same folder path within a single container
- **THEN** the second read returns the same `TtsAudioDatabase` instance as the first (no re-open)

#### Scenario: Folder change invalidates previous instance
- **WHEN** the active novel folder changes from path A to path B and the system invalidates the family entry for A
- **THEN** the database for A is closed via the `onDispose` callback before any new query touches the family entry for B

#### Scenario: Container disposal closes all cached databases
- **WHEN** the `ProviderContainer` holding the family is disposed
- **THEN** every cached `TtsAudioDatabase` is closed without leaving open file handles

### Requirement: TTS audio handle uses normalized folder path key

`tts_audio.db` のデータベースハンドルは、正規化済みのフォルダパスをキーとして管理されなければならない（SHALL）。`ttsAudioDatabaseProvider` の全ての利用箇所（参照・監視・無効化・解放）は、ハンドル参照前にフォルダパスを正規化（`folderDbKey` = `p.normalize`）した値をキーとして渡さなければならない（SHALL）。これにより、パス区切り文字（Windowsのバックスラッシュ／フォワードスラッシュ）の差異によって同一フォルダが別ハンドルとして開かれ、解放系（フォルダ切替・移動・リネーム・削除）が届かなくなることを防ぐ。キー空間は `episode_cache.db` および `tts_dictionary.db` と同一でなければならない（SHALL）。

#### Scenario: Same folder resolves to the same handle regardless of separators
- **WHEN** あるフォルダに対し、フォワードスラッシュを含むパスとバックスラッシュを含むパスのそれぞれで `tts_audio.db` ハンドルが参照される
- **THEN** 両者は同一の正規化済みキーに解決され、同一のハンドルを共有する

#### Scenario: 解放系と同一のキー空間に属する
- **WHEN** `tts_audio.db` ハンドルが開かれる
- **THEN** ハンドルのキーは `folderDbKey(folderPath)` を適用した値であり、ファイルブラウザの解放系（フォルダ切替・移動・リネーム・削除）と同一のキー空間に属する
- **AND** 別綴りのパスで開かれたハンドルが解放系から取り残されることはない

### Requirement: TTSエピソードのファイル名を付け替える

システムは、TTS エピソードが記録しているファイル名を、旧名から新名へ付け替える操作を提供しなければならない（SHALL）。付け替えでは、そのエピソードの生成状態とすべてのセグメント（音声データ、テキスト、編集内容）を保持しなければならない（SHALL）。

付け替え先の新名に TTS エピソードが既にある場合は、新名のエピソードを残し、旧名のエピソードをそのセグメントごと削除しなければならない（SHALL）。

#### Scenario: 生成済み音声が新しい名前で引ける

- **WHEN** `3_x.txt` に生成済みの TTS エピソードとセグメントがあり、`3_x.txt` → `03_x.txt` の付け替えが行われる
- **THEN** `03_x.txt` で TTS エピソードを引くと、同じ生成状態とセグメントが得られる

#### Scenario: 新名側にもエピソードがある

- **WHEN** `3_x.txt` と `03_x.txt` の両方に TTS エピソードがあり、`3_x.txt` → `03_x.txt` の付け替えが行われる
- **THEN** `03_x.txt` のエピソードが残り、`3_x.txt` のエピソードとそのセグメントは削除される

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
