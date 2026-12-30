# Spec Delta

## MODIFIED Requirements

### Requirement: Refresh triggers download with stored URL

「更新」を選択した際、システムはフォルダ名から`NovelMetadata`を検索し、保存済みURLを使用して`DownloadNotifier.startDownload()`を呼び出さなければならない（SHALL）。再ダウンロードの保存先（`outputPath`）は、対象小説が現在物理的に存在するフォルダの親ディレクトリに解決されなければならない（SHALL）。すなわち更新は、ライブラリルート固定ではなく、対象小説の現在の物理位置へ上書きされなければならない（SHALL）。これにより、整理用サブフォルダへ保存・移動された小説を更新しても、ライブラリルート直下へ重複してダウンロードされてはならない（SHALL NOT）。

更新の呼び出し元は、対象小説フォルダの物理パスを保持しているため、その親ディレクトリを保存先として渡さなければならない（SHALL）。

更新は3つの入口から開始できる（SHALL）。ファイルブラウザで小説フォルダを右クリックして選ぶ「更新」、ファイルブラウザのツールバーの「…」ボタンから開くメニューの「更新」、および表示中の小説に対する AppBar のボタンである。いずれの入口から開始されたかにかかわらず、更新の処理・保存先の解決・進捗の提示・完了後のUI再読込は同一でなければならない（SHALL）。AppBar から開始する場合の対象小説の解決規則は `download-entry-points` が定める。

#### Scenario: Successful refresh initiation

- **WHEN** ユーザーがメタデータが存在する小説フォルダの「更新」を選択する
- **THEN** システムは保存済みURLを使用してダウンロード処理を開始する

#### Scenario: Refresh of a novel at library root

- **WHEN** ライブラリルート直下にある小説フォルダ（`<library_root>/{siteType}_{novelId}/`）の「更新」を選択する
- **THEN** システムは同じ場所（ライブラリルート直下）へ上書き再ダウンロードする

#### Scenario: Refresh of a novel inside a subfolder writes back to that subfolder

- **WHEN** 整理用サブフォルダ内の小説フォルダ（`<library_root>/完結済み/異世界/{siteType}_{novelId}/`）の「更新」を選択する
- **THEN** システムは同じサブフォルダ内の元の位置へ上書き再ダウンロードし、ライブラリルート直下に重複フォルダを作成しない

#### Scenario: Metadata not found

- **WHEN** ユーザーがメタデータが存在しない小説フォルダの「更新」を選択する
- **THEN** システムは進捗ダイアログにエラーメッセージ「小説のメタデータが見つかりません」を表示し、ダウンロードは開始しない
- **AND** この経路はコンテキストメニューにのみ存在する。AppBar のボタンは、メタデータのある小説を表示しているときにしか更新を意味しないため（`download-entry-points` 参照）、そこから到達することはない

#### Scenario: Refresh from the app bar takes the same path

- **WHEN** ユーザーが、整理用サブフォルダ内の小説のエピソードを表示した状態で AppBar の更新ボタンを押す
- **THEN** システムは右クリックの「更新」と同じ保存先（そのサブフォルダ内の元の位置）へ上書き再ダウンロードし、同じ進捗ダイアログを表示する

#### Scenario: Refresh from the toolbar menu

- **WHEN** 整理用サブフォルダ内の小説フォルダをファイルブラウザで開いた状態で、ツールバーの「…」メニューから「更新」を選択する
- **THEN** その小説の更新が開始され、同じサブフォルダ内の元の位置へ上書き再ダウンロードされる
