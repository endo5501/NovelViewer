# Tasks

## 1. speech.cpp の更新と各 OS のビルド

- [ ] 1.1 更新前の `v5` と `v4.1-mf` の基準の音声を残す：macOS で、決めた 2〜3 文を同じ seed・同じ参照音声で合成して WAV を保存する（比べるための元。保存先を記録する）
- [ ] 1.2 `third_party/speech.cpp` を v0.20.0（`f1e4765`）に更新し、`git submodule update --init --recursive third_party/speech.cpp` で入れ子の ggml も記録されたコミットで取れることを確かめる（design D1）
- [ ] 1.3 macOS：`scripts/build_speech_macos.sh` と `scripts/test/verify_speech_macos.sh` が通り、`git -C third_party/speech.cpp status --porcelain` が空であることを確かめる
- [ ] 1.4 iOS：`scripts/build_speech_ios.sh` と `scripts/test/verify_speech_ios.sh` が通ることを確かめる
- [ ] 1.5 Windows：`scripts/build_speech_windows.bat` が通り、dumpbin の依存の確認（MSVC ランタイムと OpenMP に依存しない）も通ることを確かめる（読者が Windows 機で実施）
- [ ] 1.6 既存のテスト `fvm flutter test test/features/tts/` が更新後のライブラリで通ることを確かめる（`speech_cpp_native_bindings_test.dart`、`speech_cpp_v5_range_test.dart` を含む）
- [ ] 1.7 回帰確認：1.1 と同じ文・seed・参照音声で `v5` と `v4.1-mf` を合成し、聞き比べて話し方が変わっていないことを確かめる。差があれば記録し、読者と相談する

## 2. variant の表に v5-pdd4 を加える

- [ ] 2.1 `irodori_model_variant_test.dart` に失敗するテストを書く：`v5-pdd4` の表の値（design D4：保存キー、ラベル、ディレクトリ、ファイル名、サイズ、SHA-256、取得 URL のリビジョン、`acceptsGuidance` false、`readsTextTags` true、`supportsCaption` true、`needsDurationCorrection` false、`slowOnIos` false、`codecDecoder` `w768-48k`）、他の variant の `codecDecoder` が null、`fromStorageKey('v5-pdd4')`、デスクトップと iOS の選択肢の順序。失敗を確かめてコミットする
- [ ] 2.2 `IrodoriModelVariant` に `codecDecoder` と `v5-pdd4` の行を加え、2.1 のテストを通す
- [ ] 2.3 variant のプロバイダのテスト（既存の置き場所）に、`v5-pdd4` の選択がデスクトップと iOS の両方で再起動後も保たれること、`v5` から `v5-pdd4` に変えると `modelLoadKey` が変わることを加えて通す

## 3. エンジンへのデコーダの受け渡し

- [ ] 3.1 `speech_cpp_irodori_engine_test.dart` に失敗するテストを書く：`codecDecoder` を `w768-48k` としてロードすると毎回のリクエストの文字列オプションに `codec_decoder` が入る、読点で分けた各部分にも入る、null のときは入らない、`v5-pdd4`（ガイダンスなし）で参照音声とキャプションとガイダンスの値を渡しても `steps` と `cfg_*` が入らない。失敗を確かめてコミットする
- [ ] 3.2 `SpeechCppIrodoriEngine.loadModel` に `codecDecoder` を加え、3.1 を通す
- [ ] 3.3 `tts_session_test.dart` と `tts_isolate_test.dart` に、選択中の variant の `codecDecoder` がロードのメッセージで worker のエンジンまで届くことのテストを書いて失敗を確かめ、`tts_session.dart` と `tts_isolate.dart` を直して通す（`acceptsGuidance` と同じ流れ、design D2）

## 4. ダウンロード

- [ ] 4.1 `irodori_model_download_service_test.dart` に失敗するテストを書く：`v5-pdd4` の取得 URL が固定したリビジョンを指す、サイズと SHA-256 が一致すればダウンロード済み、ハッシュが違えば削除される、`v5` と `v5-pdd4` のダウンロードが互いに影響しない。表の値だけで通るならそのまま通ることを確かめ、通らなければサービスを直す

## 5. 設定画面と辞書

- [ ] 5.1 Irodori 設定セクションのウィジェットテストに、`v5-pdd4` ではガイダンスの UI と caption 非対応の文言が出ないこと、iOS の `v5-pdd4` では遅いことの注意書きが出ないこと、iOS のドロップダウンで `v4.1-mf`、`v5`、`v5-pdd4` を選べることを加えて通す
- [ ] 5.2 `tts_engine_config_test.dart` と `tts_dictionary_repository_test.dart`（または括弧を外す処理の既存のテスト）に、`v5-pdd4` でも原文の括弧が外れることを加えて通す
- [ ] 5.3 ラベル `v5 Small PDD 4step` が ja / en / zh で表示されることを確かめる（l10n に文言を足す場合は 3 言語すべてに足し、`fvm flutter gen-l10n` 後にテストを通す）

## 6. iOS 計測テストと実機での確認

- [ ] 6.1 `speech_cpp_ios_report_test.dart` に失敗するテストを書く：`v5-pdd4` の Q8_0 を選べる、そのときの合成オプションに `codec_decoder` `w768-48k` が入り `steps` と `cfg_*` が入らない、レポートにデコーダの名前が載る。`integration_test/speech_cpp/speech_cpp_ios_report.dart` を直して通す
- [ ] 6.2 Simulator で `scripts/test/verify_ios_measurement_separation.sh` を使い、計測テストが framework のバージョンを読めて成功することを確かめる
- [ ] 6.3 iPad mini（A17 Pro）で `scripts/measure_ios.sh` により `v5-pdd4` を計測する（読者が実施）。レポートの RTF・メモリの余裕・判定と、保存された WAV の試聴の結果を記録する
- [ ] 6.4 6.3 の結果で design D5 に従って判断する：合格なら `slowOnIos` は false のまま。RTF 1.0 以上やメモリ不足なら、読者と相談して spec と表を直してから進める
- [ ] 6.5 `docs/ios.md` の計測の節に、`v5-pdd4` の計測の方法と 6.3 の結果を追記する

## 7. デスクトップでの確認

- [ ] 7.1 macOS で、`v5-pdd4` を選んでダウンロードし、参照音声あり・キャプションありで読み上げて試聴する。1 回の起動の中で `v5` → `v5-pdd4` → `v3` → `v5-pdd4` と切り替えて、どれも音声が返り強制終了しないことを確かめる
- [ ] 7.2 Windows（Vulkan）で 7.1 と同じことを確かめ、Q8_0 の出力が張り付いていないことを試聴で確かめる（読者が実施）
- [ ] 7.3 `.claude/CLAUDE.md` の speech.cpp の説明と、`docs/` の Irodori の variant を説明している箇所があれば、`v5-pdd4` を追記する

## 8. 最終確認

- [ ] 8.1 code-reviewスキルを使用してコードレビューを実施
- [ ] 8.2 codexスキルを使用して現在開発中のコードレビューを実施
- [ ] 8.3 `fvm dart format lib test`でフォーマットを実行
- [ ] 8.4 `fvm flutter analyze`でリントを実行
- [ ] 8.5 `fvm flutter test`でテストを実行
