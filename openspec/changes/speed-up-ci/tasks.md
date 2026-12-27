# Tasks

## 1. テストの分割

- [x] 1.1 `scripts/test/list_test_shard_test.sh` を先に書く。全ジョブの和が全ファイルと一致すること、重複が無いこと、割り当てが毎回同じこと、空の割り当て・不正な引数で失敗することを確かめ、スクリプトが無いために失敗することを確認する
- [x] 1.2 `scripts/list_test_shard.sh` を実装し、1.1 のテストが通ることを確認する
- [x] 1.3 `test.yml` を、静的解析 1 ジョブ・テスト 4 ジョブ・集約ジョブ `test` に分ける（`fail-fast: false`、`flutter test` は、`cmd.exe` の長さの上限を避けて呼び出しを分ける `scripts/run_test_shard.sh` から呼ぶ。テスト `scripts/test/run_test_shard_test.sh` を先に書く）。`actionlint` でエラーが無いことを確認する
- [x] 1.4 `test.yml` のサブモジュールの取得を `third_party/audio.cpp` だけにし、`irodori_model_spec_asset_test` がスキップされずに通ることを CI のログで確認する
- [x] 1.5 取り消しを PR だけにし、main の並行実行のグループにコミットのハッシュを含める。`actionlint` でエラーが無いことを確認する

## 2. Release のテストの待ち合わせ

- [x] 2.1 `scripts/test/wait_for_test_run_test.sh` を、スタブの `gh` を使って先に書く。成功、実行中から成功、失敗、取り消し、見つからない、時間切れ、一時的な API エラーからの回復を確かめ、失敗することを確認する
- [x] 2.2 `scripts/wait_for_test_run.sh` を実装し、2.1 のテストが通ることを確認する
- [x] 2.3 `release.yml` から静的解析とテストを外し（LAME の DLL を読み込む 5 ファイルだけは、DLL のビルドの後に残す）、公開の直前にタグのときだけ 2.2 を呼ぶ。`actions: read` を加え、`actionlint` でエラーが無いことを確認する

## 3. DLL のキャッシュ

- [ ] 3.1 Piper と speech.cpp の DLL を、キャッシュから取り出すか、無ければビルドする複合アクションを作る（鍵は design D6）。DLL の存在の検証も含め、`release.yml` から使う。`workflow_dispatch` の実行が成功することを確認する
- [ ] 3.2 ONNX Runtime の `LICENSE` をキャッシュに含め、キャッシュから取り出した実行でも `ONNXRUNTIME_LICENSE_MIT.txt` が配布物に入ることを確認する
- [x] 3.3 main への push でキャッシュを用意するワークフローを加え、`actionlint` でエラーが無いことを確認する

## 4. ドキュメント

- [x] 4.1 `.claude/CLAUDE.md` の開発コマンドに、新しいスクリプトとそのテストの実行方法を加え、書いたコマンドがそのまま動くことを確認する
- [x] 4.2 `docs/specs/maintenance/08-operations.md` に、テストが失敗して公開されなかったときの再実行の手順と、キャッシュを作り直す方法を書き、ワークフローの実際の名前と一致することを確認する

## 5. CI での確認

- [x] 5.1 PR の CI で、全ジョブのテストの合計が、成功とスキップのそれぞれで分割前の main（成功 5,345、スキップ 41）と一致することと、かかった時間を確認し、結果を design.md に記録する
- [ ] 5.2 テストを 1 件わざと失敗させたコミットで、残りのジョブが最後まで走り、集約ジョブ `test` が失敗することを確認してから、そのコミットを取り除く
- [ ] 5.3 `workflow_dispatch` を 2 回実行し、2 回目に DLL がキャッシュから使われることと、短くなった時間を確認する

## 6. 最終確認

- [x] 6.1 code-reviewスキルを使用してコードレビューを実施
- [x] 6.2 codexスキルを使用して現在開発中のコードレビューを実施
- [x] 6.3 `fvm dart format lib test`でフォーマットを実行
- [x] 6.4 `fvm flutter analyze`でリントを実行
- [x] 6.5 `fvm flutter test`でテストを実行

## Workflow follow-up

- main へのマージ後、キャッシュが保存されたことを確かめる。
- 次のリリースで、テストの待ち合わせの後に公開されることを確かめる。
