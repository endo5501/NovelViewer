# Proposal

## Why

PR の CI は約 17 分、Release は約 44 分かかる。PR の時間のほとんど（約 14 分）は、1 台の Windows ランナーで 488 ファイルのテストを順に処理する時間である。Release は、main への push で実行したテストを同じコミットでもう一度実行している（約 12 分）。どちらも読み上げエンジンの数とは別の問題なので、エンジンの集約（`consolidate-tts-engines`）を待たずに直せる。

## What Changes

- PR と main への push のテストを、テストファイル単位で 4 つの並列ジョブに分ける。全ファイルをちょうど 1 回ずつ実行し、テストの件数や内容は変えない。
- 静的解析を、テストとは別の並列ジョブにする。
- Release のワークフローから静的解析とテストを外す。代わりに、同じコミットの main のテストが成功したことを、公開の条件にする。
- main のテストを、後から来た push で取り消さないようにする。公開の条件として結果を使うためである。
- Piper と speech.cpp の Windows 用 DLL を、ソースとビルド手順が変わらない限りキャッシュから使う。キャッシュは main への push で用意する。

Qwen3-TTS と audio.cpp の DLL は `consolidate-tts-engines` で廃止するので、キャッシュの対象にしない。

## Capabilities

### New Capabilities

- `ci-test-workflow`: PR と main への push で、静的解析と全テストを並列に実行し、1 つの結果にまとめる。

### Modified Capabilities

- `github-actions-release`: 公開の前に、同じコミットのテストの成功を確かめる。
- `ci-tts-dll-build`: Piper と speech.cpp の DLL を、条件が同じならキャッシュから使う。

## Impact

- `.github/workflows/test.yml`、`.github/workflows/release.yml`、DLL のキャッシュを用意する新しいワークフロー
- `scripts/` に、テストの分割とテスト結果の確認のスクリプトと、それぞれのテストを追加
- 同時に使うランナーの数が増える。このリポジトリは公開なので、費用は変わらない
- アプリのコード、配布物の内容、リリースの手順（`scripts/release.sh`）は変わらない
