# Spec Delta

## ADDED Requirements

### Requirement: Irodori-TTS の設定セクションはモデルのダウンロードを扱う
設定ダイアログの TTS 設定は `IrodoriSettingsSection` を独立した `ConsumerStatefulWidget` (ローカル可変状態が不要なら `ConsumerWidget`) として含まなければならない (SHALL)。シェル (`settings_dialog.dart`) は当該セクション固有のコントローラ・状態を保持してはならない (MUST NOT)。セクションは Irodori モデルダウンロード UI (進捗 / ダウンロード済み表示 / 再試行) を含まなければならない (SHALL)。すべてのユーザ可視ラベルは `AppLocalizations.of(context)!.<key>` で取得し、対応する ARB キーを `app_ja.arb` / `app_en.arb` / `app_zh.arb` のすべてに追加しなければならない (MUST)。

#### Scenario: セクションが独立ウィジェットとして存在
- **WHEN** Irodori エンジン選択中に設定ダイアログのウィジェットツリーを検査する
- **THEN** `IrodoriSettingsSection` がシェルのインラインビルドヘルパーではなく独立ウィジェットとして存在する

#### Scenario: モデルの選択とガイダンスの設定を出さない
- **WHEN** Irodori 設定セクションが表示される
- **THEN** モデルを選ぶ欄、ガイダンスのスケール、step 数の設定は表示されない

#### Scenario: 3言語すべてに翻訳が存在
- **WHEN** `IrodoriSettingsSection` が使用する ARB キーを `app_ja.arb` / `app_en.arb` / `app_zh.arb` で検索する
- **THEN** いずれの ARB ファイルにも非空の翻訳が存在する

## MODIFIED Requirements

### Requirement: Settings dialog is composed of section ConsumerStatefulWidgets
The settings dialog SHALL be implemented as a thin shell widget hosting `TabBar`/`TabBarView`, plus a set of dedicated section widgets — one per coherent settings group. The shell SHALL NOT directly own controllers, focus nodes, or transient state belonging to any section. Each section SHALL be a `ConsumerStatefulWidget` (or `ConsumerWidget` if no local mutable state is needed) that owns the controllers, focus nodes, and ephemeral UI state for that section's inputs.

#### Scenario: Sections are independent widgets
- **WHEN** the settings dialog widget tree is inspected
- **THEN** sections (`GeneralSettingsSection`, `LlmSettingsSection`, `IrodoriSettingsSection`, `PiperSettingsSection`, `VoiceReferenceSection`) are present as separate `ConsumerStatefulWidget` (or `ConsumerWidget`) instances rather than inline build helpers on the shell

#### Scenario: Shell does not own section state
- **WHEN** the shell `_SettingsDialogState` (or equivalent) is inspected
- **THEN** it does NOT declare `TextEditingController`, `FocusNode`, drag-drop hover flags, or fetch-generation counters belonging to any specific settings group; only the `TabController` is owned by the shell

#### Scenario: Section disposal releases its own resources
- **WHEN** a section widget is disposed (e.g., the parent dialog is closed)
- **THEN** the section's `dispose` releases its own controllers and focus nodes; the shell does not need to be aware of these resources

## REMOVED Requirements

### Requirement: Irodori 設定セクション
**Reason**: 廃止したエンジンやモデルのシナリオを含むため、書き直した。
**Migration**: 「Irodori-TTS の設定セクションはモデルのダウンロードを扱う」が引き継ぐ。
