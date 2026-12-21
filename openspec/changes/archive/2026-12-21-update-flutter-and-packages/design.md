# Design

## Context

win32 5 と 6 は共存できない。`file_picker` 13、`package_info_plus` 10、`win32_registry` 3、`flutter_secure_storage` 11 は、どれか1つだけを上げる解決がすべて失敗するため、同時に上げる。

## Goals / Non-Goals

- Goals: Flutter と依存を最新へ寄せる。利用者から見た挙動は保つ。
- Non-Goals: 新しい API で機能を足すこと。Android のビルド環境の更新。

## Decisions

### D1. 段階ごとにコミットする

Flutter と lock、win32 6 の一括、独立した2件の順に分け、それぞれで analyze と全テストを通す。不具合の出どころを特定しやすくするため。

Flutter と lock も分ける予定だったが、`fvm flutter upgrade` が lock も更新したため、1つのコミットにまとめて検証した。Flutter だけを上げた状態では検証していない。

### D2. MP3 エクスポートはダイアログを先に出したまま、空の `bytes` を渡す

`saveFile` は `bytes` が必須になり、保存先が決まると plugin 自身が書く。エンコードしてからダイアログを出す案は、数十秒待たせた後でキャンセルされうるため採らない。空の `bytes` を渡し、返ったパスへ従来どおりエンコード結果を書く。

- 音声の有無はダイアログの前に、音声本体を読まない `getSegmentSummaries` で確かめる。WAV は保存先が決まってから読む。確認を後にすると、上書き先の既存ファイルが空になってからエラーになる。
- エンコードに失敗したら、残った0バイトのファイルを消す。
- 上書きを選んでエンコードに失敗した場合、元の内容は失われる。以前は書き込みの直前まで残っていた。利用者は上書きを承認済みであり、失敗もまれなので受け入れる。

### D3. 非推奨の引数を使わない

`flutter analyze` は info も失敗にする。`saveFile` の `type` / `allowedExtensions` は使わず、`DarwinOptions` / `WindowsOptions` の `saveExtensions` を使う。

### D4. 据え置くもの

| パッケージ | 理由 | 再開の条件 |
|---|---|---|
| `window_manager` 0.5.2、`screen_retriever` 0.2.2 | 2026年10〜11月に nativeapi へ全面的に置き換わり、破壊的変更が続いている。互換層 `legacy.dart` は全て非推奨で analyze を通らない。用途は Windows のサイズ復元と終了処理だけ | nativeapi が落ち着いたら別の変更で新 API へ移る。native 側のビルドは `hooks.user_defines.cnativeapi.skip_platforms` で Windows 以外を外せる。起動時の非表示ウィンドウへの `setSize`、表示倍率、終了時間を Windows で測る |
| `flutter_web_auth_2` 5.1.0 | 6.x は AGP 8 を切り捨てる（`android/` は 8.11.1）。使うのは iOS だけで、iOS に効く変更は見当たらない | Android を始めるときに AGP 9 と一緒に上げる |
| `desktop_drop` 0.9 | `cross_file` 0.4 が必要で、他の依存と一緒に解決できない | 解決できるようになったら上げる（`onDrop` への API 変更あり） |

## Risks / Trade-offs

- [Windows の挙動はこの Mac で確かめられない] → CI の Windows テストと、実機確認の項目を tasks.md に置く。
- [`flutter_secure_storage` 11 で保存済みの値が読めなくなる] → v10 で保存した値は読める。Darwin 側の差分は検索のフォールバックの追加だけ。実機で残っていることを確かめる。
- [`material_ui` 1.14 で見た目が少し変わる（モーダルの背景が薄くなるなど）] → 新しい既定に従う。
