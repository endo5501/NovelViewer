# Tasks

前提: `irodori-mp3-reference-conversion` を先に適用しておく。

## 1. speech.cpp を v0.15.0 に上げる

- [x] 1.1 `third_party/speech.cpp` をタグ `v0.15.0`（`13bb86b`）に合わせ、入れ子の ggml も更新する（design D2）
  - 確認: `git submodule status` が `13bb86b` を指し、`git -C third_party/speech.cpp status --porcelain` が空である
- [x] 1.2 `scripts/build_speech_ios.sh` で xcframework を作り直す
  - 確認:
    - `scripts/test/verify_speech_ios.sh` の全項目が合格する
    - iPad 実機で v4.1 MF の計測テスト（F16）が、以前と同じ基準で合格する
  - 確認できたら、サブモジュールの更新をコミットする

## 2. デスクトップ向けに speech.cpp をビルドする

- [x] 2.1 `scripts/test/verify_speech_macos.sh` を、spec `speech-cpp-desktop-build` の検査項目で先に書く
  - 確認: dylib が無い状態で実行すると、ビルドスクリプトを案内して非ゼロで終了する
- [x] 2.2 `scripts/build_speech_macos.sh` を書く（design D3）
  - 確認:
    - 実行後に `scripts/test/verify_speech_macos.sh` の全項目が合格する
    - submodule が汚れていない
- [x] 2.3 `scripts/build_speech_windows.bat` を書く（design D3）。途中の失敗で止まるようにする
  - 確認:
    - Windows で実行すると `build/windows/x64/runner/Release/speech_cpp.dll` ができる
    - `dumpbin /dependents` の結果が spec の範囲に収まる
- [x] 2.4 `.github/workflows/release.yml` に、speech.cpp の DLL のビルドと存在確認のステップを、`flutter build windows` の前に足す（spec `ci-tts-dll-build`）
  - 確認: タグを打たずに workflow_dispatch か、ブランチでの試行で、ステップが成功する
  - 試行の方法: タグ専用のステップ（版の照合、梱包、公開）はタグのときだけ動かし、`workflow_dispatch` を足す。このブランチへの push でも動く一時的なきっかけを足し、試行の後、マージの前に外す。サブモジュールの更新（1.2）をコミットしてから試す
  - 結果（2026-12-11）: run 48588345770 で、speech.cpp の DLL のビルドと存在確認、analyze、テスト、`flutter build windows` が成功した。タグ専用のステップは飛ばされた。試行の後、一時的なきっかけを外した
- [x] 2.5 `.claude/CLAUDE.md` の開発コマンドと `README.md` のビルド前提に、2 つのビルドスクリプトと検証スクリプトを足す
  - 確認: 書いたとおりのコマンドでビルドと検証が通る

## 3. バインディングをデスクトップと小数のオプションに対応させる

- [x] 3.1 `speech_cpp_native_bindings_test.dart` に、次のテストを先に書く（spec `speech-cpp-native-bindings`）
  - macOS と Windows のライブラリ名
  - プラットフォームごとのビルドスクリプトの案内
  - 小数のオプションの設定
  - 確認: 新しいテストが失敗する。ここでコミットする
- [x] 3.2 ライブラリ名、案内、`speech_request_set_float` の束縛と `newRequest` の `floats` を実装する（design D4）
  - 確認:
    - 3.1 のテストが通る
    - macOS で、`libspeech_cpp.dylib` を開いて `speech_version()` が `0.15.0` を返す（ライブラリが無いときはスキップするテスト）

## 4. v5 の variant と顔ぶれ

- [x] 4.1 `platform_capabilities_test.dart`、`irodori_model_variant_test.dart`、variant のプロバイダのテストを、先に書き換える（spec `platform-capabilities`、`irodori-model-variant`）
  - 書き換える内容:
    - 顔ぶれ（desktop / ios）
    - `v5` の性質（実行系、caption、ガイダンス、尺補正、`readsTextTags`）
    - 選択肢の順序と既定値
    - デスクトップでの `v4.1-mf` の保存値の扱い
  - 確認: 書き換えたテストが失敗する。ここでコミットする
- [x] 4.2 `IrodoriLineup` と `irodoriLineup` を実装し、`IrodoriRuntime` を variant のファイルへ移し、`v5` を enum の最後に足す（design D1）
  - 確認: 4.1 のテストと、既存の TTS と設定のテストが通る
- [x] 4.3 `irodori_model_download_service_test.dart` に、v5 の URL、サイズ、SHA-256、ハッシュ不一致のテストを先に書いてから、variant の表に v5 の取得元を足す（spec `irodori-tts-model-download`）
  - 確認: テストが通る
- [x] 4.4 `irodori_settings_section_test.dart` に、次のテストを先に書いてから実装する
  - iOS でもドロップダウンが出て `v4.1-mf` と `v5` を選べる
  - `v5` ではガイダンスの UI が出る
  - 選択肢が 1 つのときは名前が出る
  - 確認: テストが通る。ja / en / zh の文言に抜けがない（`fvm flutter gen-l10n` が警告なく終わる）

## 5. v5 の合成

- [x] 5.1 `speech_cpp_irodori_engine_test.dart` に、次のテストを先に書く（spec `irodori-speech-cpp-engine`、design D5 / D6）
  - ガイダンスを受け付ける variant での `steps`、`cfg_scale_speaker`、`cfg_scale_instructions` の条件付きの設定
  - MF でのガイダンスの不使用（既存）
  - `readsTextTags` での括弧の置き換え（半角と全角）。5.3 で、括弧を外す方針に改めた
  - MF で本文を変えないこと
  - 確認: 新しいテストが失敗する。ここでコミットする
- [x] 5.2 エンジンの読み込みに variant の 2 つの性質を渡す経路（`tts_session.dart` → 読み込みのメッセージ → `tts_isolate.dart` → エンジン）と、合成のオプションの組み立てと本文の置き換えを実装する
  - 確認:
    - 5.1 のテストと、`tts_session_test.dart`、`tts_isolate_test.dart` が通る
    - アプリの step の範囲（10〜80）と guidance の範囲の端の値で、speech.cpp がリクエストを拒否しないことを、macOS の実ライブラリを使うテストで確かめる（ライブラリとモデルが無いときはスキップする）

- [x] 5.3 括弧の置き換えをやめる方針（design D6 の改訂）のテストを先に書く（spec `irodori-speech-cpp-engine`、`tts-dictionary`）
  - エンジンが v5 の本文（半角と全角の括弧）をそのまま渡す
  - 括弧を外す関数と、外してから辞書をかける関数
  - 編集画面: 開いたときの表示、DB に記録の無いセグメントの生成、元に戻す操作で外す。書き換えたテキストからは外さない。辞書が無くても外す。v5 以外では外さない
  - 連続再生: DB に記録の無いセグメントで外す。v5 以外では外さない
  - 確認: 新しいテストが失敗する。ここでコミットする
- [x] 5.4 エンジンの置き換え（`replaceTextTagBrackets`）と、`readsTextTags` をエンジンに運ぶ経路を取り除く。原文から読み上げのテキストを作る 4 か所で、括弧を外してから辞書をかける
  - 確認: 5.3 のテストと、TTS の既存のテストが通る
- [x] 5.5 macOS の実ライブラリを使うテストの、括弧を置き換えた本文の合成を、タグを含む本文の合成に改める
  - 確認: モデルを指定して実行し、通る

## 6. 結合確認

- [x] 6.1 macOS で、v5 をダウンロードして読み上げる
  - 確認:
    - ダウンロードがサイズと SHA-256 の確認まで終わる
    - 参照音声（WAV と、日本語のファイル名の MP3）あり、参照音声なし、キャプションあり、`[` `<` を含む本文で、それぞれ音声が返る
    - 原文の `[pause]` などがタグとして効かず、`pause` と読まれる。編集画面に括弧を外したテキストが出る
    - 編集画面で書いた `[pause]` や `<whisper>…</whisper>` がタグとして効く
- [x] 6.2 macOS で、1 回の起動の中で `v3` → `v5` → `v3` と切り替え、`v5` の後に Qwen3-TTS を挟んでまた `v5` に戻して読み上げる（spec `speech-cpp-desktop-build`）
  - 確認: どの読み上げも音声が返り、アプリは強制終了しない
- [x] 6.3 Windows で 6.1 と 6.2 を行う。v5 の Q8_0 の出力がフルスケールに張り付いていないことを、聞いて確かめる（design D9）
  - 確認: 6.1、6.2 と同じ。張り付いていたら、design D9 のとおり利用者に相談する
- [x] 6.4 iPad 実機で、計測テストを v5 の Q8_0 で実行し、レポートの判定を記録する（design D8）
  - 確認:
    - レポートの合否が `docs/ios.md` に記録されている
    - 速度の基準を満たさないときは、注意書きを spec に足し、テストを先に書いてから実装する
    - メモリの基準を満たさないときは、利用者に相談する
- [x] 6.5 iPad 実機のアプリで、v5 を選び、WAV と MP3 の参照音声で読み上げる。続けて v4.1 MF に戻して読み上げる
  - 確認: どちらも音声が返る。v5 の最初の音声までの時間と、再生が途切れるかどうかを記録する
- [x] 6.6 本文タグの無い v5 の読み上げを、v4.1 MF（iOS）または v3（デスクトップ）と聞き比べ、平板さの程度を記録する（design D6）
  - 確認: 記録を残し、本文タグの change で使えるようにする

## 7. 最終確認

- [x] 7.1 code-reviewスキルを使用してコードレビューを実施
- [x] 7.2 codexスキルを使用して現在開発中のコードレビューを実施
- [x] 7.3 `fvm dart format lib test`でフォーマットを実行
- [x] 7.4 `fvm flutter analyze`でリントを実行
- [x] 7.5 `fvm flutter test`でテストを実行

## Workflow follow-up

- アーカイブの際に、次の spec の Purpose を v5 とデスクトップの speech.cpp に合わせて書き直す（Purpose はデルタでは変わらないため）: `irodori-speech-cpp-engine`（v4.1 MF だけを対象と書いている）、`irodori-model-variant`（`v3` / `v4` だけを挙げている）、`irodori-tts-model-download`（`v3` / `v4` だけを挙げている）、`ci-tts-dll-build`（ビルドする DLL の一覧）
