# Tasks

## 1. 共有部品を移す

- [x] 1.1 `TtsSynthesisResult` と `TtsEngineException` を `tts_engine.dart` から独立したファイルに移し、`fvm flutter analyze` とエンジンのテストが通ることを確認する
- [x] 1.2 `modelsDirectoryPathProvider` を独立したファイルに移し、Piper と Irodori-TTS のダウンロードのテストが通ることを確認する

## 2. Qwen3-TTS を取り除く

- [x] 2.1 エンジンの既定値がデスクトップで `irodori`、iOS で `piper` であること、保存値 `qwen3` が既定値と読まれて書き換えられないことのテストを先に書き、失敗を確認する
- [x] 2.2 `TtsEngineType` を 2 値にし、エンジン・バインディング・ダウンロード・モデルの大きさ・言語・設定画面のコードとテストを取り除く。2.1 と、残る全テストが通ることを確認する
- [x] 2.3 24000 Hz の生成済みの音声がそのまま再生されること、途中まで生成した話の続きが今のエンジンで生成されることのテストを加え、通ることを確認する
- [x] 2.4 `platform-capabilities` から Qwen3-TTS を取り除き、iOS とデスクトップの両方で 2 つのエンジンが選べることをテストで確認する

## 3. audio.cpp と variant を取り除く

- [x] 3.1 Irodori-TTS がどのプラットフォームでも PDD 4step を使うこと、以前の `irodori_model_variant` があっても同じであること、ガイダンスと step 数がリクエストに入らないこと、デコーダが `w768-48k` であることのテストを先に書き、失敗を確認する
- [x] 3.2 audio.cpp のエンジン・バインディング・model spec の配置と、`pubspec.yaml` の model spec のアセットを取り除き、全テストが通ることを確認する
- [x] 3.3 `IrodoriModelVariant`、`IrodoriRuntime`、`IrodoriLineup` を取り除き、モデルの情報を定数の組にする。3.1 のテストが通ることを確認する
- [x] 3.4 ガイダンスと step 数の設定、モデルの選択欄を設定画面から取り除き、使わなくなった文言を 3 言語の ARB から消す。設定画面のテストと、文言のキーが 3 言語で揃っていることを確認する
- [x] 3.5 中断フラグを 1 つにまとめ、エンジンのライブラリが無くてもセッションを始められること、モデルを読み直しても同じフラグが使われることをテストで確認する
- [x] 3.6 小数のオプションのバインディングを取り除き、speech.cpp のバインディングのテストが通ることを確認する
- [x] 3.7 iOS の計測テストとそのレポートを PDD 4step だけにし、`test/integration_support` のテストが通ることを確認する
- [x] 3.8 サンプルレートの違う文が混ざった話の MP3 書き出しのテストを先に書き、低い方を高い方へ変換してから書き出すようにする（読者の了承を得て追加）

## 4. ビルドと配布物

- [x] 4.1 Qwen3-TTS と audio.cpp のビルド・検証・ベンチマークのスクリプトとそのテストを取り除き、リポジトリの中に参照が残っていないことを検索で確認する
- [x] 4.2 `third_party/qwen3-tts.cpp` と `third_party/audio.cpp` を `.gitmodules` と Git の管理から外す。作業ディレクトリは、中身を示して読者の了承を得てから消す。新しい clone で `git submodule update --init --recursive` が成功することを確認する
- [x] 4.3 macOS の dylib の期待する集合を 4 件に直し、ビルドしたアプリに対して `scripts/test/verify_macos_bundle.sh` が通ることを確認する
- [x] 4.4 `windows_installer_files_test.dart` に、`[InstallDelete]` が決めた 3 つだけを対象とし、`models\` などの利用者のデータに触れないことのテストを先に書く。`novel_viewer.iss` を直し、テストが通ることを確認する
- [x] 4.5 `release.yml` から Qwen3-TTS と audio.cpp のステップを取り除き、`test.yml` のサブモジュールの取得をやめる。`speed-up-ci` が入っていれば、キャッシュを使えたときに Vulkan SDK の導入を省く。`workflow_dispatch` の実行が成功し、配布物に廃止したファイルが無いことを確認する

- [x] 4.6 `Embed Native Libraries` フェーズが、`macos/Frameworks/` から無くなった dylib をアプリから取り除くことのテストを先に書いて直し、差分ビルドしたアプリに対して `scripts/test/verify_macos_bundle.sh` が通ることを確認する（検証で見つかったため追加）

## 5. ドキュメント

- [x] 5.1 README（日・英・中）を直す。残るエンジン、GPU が無い場合の Piper の案内、廃止した機能、古いモデルの消し方（design D3 の表）を書き、3 言語の内容が揃っていることを確認する
- [x] 5.2 `docs/ios.md`、`docs/specs/maintenance/`、`.claude/CLAUDE.md` から廃止したものの記述を取り除き、書かれたコマンドとスクリプトが実在することを確認する
- [x] 5.3 リリースノートの下書きを作り、廃止した機能、モデルの再取得、古いモデルの消し方が含まれることを確認する
- [x] 5.4 変更した spec の Purpose のうち、廃止したエンジンに触れているものを `openspec/specs/` で直し、`openspec validate --specs` が通ることを確認する。対象は `tts-engine-config`、`tts-engine-selection`、`tts-model-download`、`irodori-caption-synthesis`、`irodori-speech-cpp-engine`、`irodori-tts-model-download`、`speech-cpp-desktop-build`、`speech-cpp-ios-build`、`ci-tts-dll-build`

## 6. 実機での確認

- [x] 6.1 macOS で、以前の版の設定と音声を残したまま更新し、Irodori-TTS、Piper、もう一度 Irodori-TTS の順に読み上げ、以前の音声も再生できることを確認する
- [x] 6.2 Windows で 6.1 と同じことを確認し、インストーラでの更新後に古い DLL が無く、`models\` が残っていることを確認する
- [x] 6.3 iPad または iPhone で、データのバックアップを取ってから更新し、両方のエンジンの読み上げと以前の音声の再生を確認する

## 7. 最終確認

- [x] 7.1 code-reviewスキルを使用してコードレビューを実施
- [x] 7.2 codexスキルを使用して現在開発中のコードレビューを実施
- [x] 7.3 `fvm dart format lib test`でフォーマットを実行
- [x] 7.4 `fvm flutter analyze`でリントを実行
- [x] 7.5 `fvm flutter test`でテストを実行

## Workflow follow-up

- 次のリリースで、ビルドの時間を以前の約 44 分と比べる。
- `speed-up-ci` とこの change の両方が入った後に、テストの時間を測り直し、テスト内容の見直しが要るかを決める。
