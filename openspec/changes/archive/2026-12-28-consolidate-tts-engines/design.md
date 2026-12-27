# Design

## Context

動機は proposal.md の Why を参照。設計に関わる現状は次のとおり。

- `TtsEngineType` は `qwen3` / `piper` / `irodori` の 3 値で、既定値は `qwen3`。iOS では Qwen3-TTS が使えないため、既定値は Piper として解決されている。
- Irodori-TTS は `IrodoriModelVariant` の 5 つのモデルを持ち、モデルごとに実行系（audio.cpp / speech.cpp）とプラットフォームの顔ぶれが決まる。
- いくつかの共有部品が、廃止するファイルの中にある。`TtsSynthesisResult` と `TtsEngineException` は Qwen3-TTS の `tts_engine.dart` にあり、`modelsDirectoryPathProvider` は `tts_model_download_providers.dart` にある。
- speech.cpp の中断フラグはアプリが確保する 32 bit の領域で、ほかのエンジンのライブラリに依存しない。
- 生成した音声には、文ごとのサンプルレートが保存されている。

## Goals / Non-Goals

**Goals:**
- GPU 向けは speech.cpp、CPU 向けは Piper の 2 系統にする。
- 選ぶ余地の無くなった抽象（variant、実行系、顔ぶれ、中断フラグの種類）を残さない。
- 以前の版から更新しても、設定と生成済みの音声が壊れない。

**Non-Goals:**
- iOS のバックグラウンドでの生成。Piper を残すことで、後で検討できる状態にとどめる。
- GPU の無い Windows で、自動的に Piper へ切り替えること。
- テスト全体の見直し。廃止した機能のテストを取り除くだけにする。
- speech.cpp の更新。

## Decisions

### D1. variant の仕組みごと取り除く

`IrodoriModelVariant`、`IrodoriRuntime`、`IrodoriLineup` を無くし、モデルのファイル名・サイズ・ハッシュ・取得元・デコーダを、1 つの定数の組にする。`IrodoriEngineConfig` は、モデルのパス、サンプルレート、参照音声だけを持つ。

- **1 つの値だけの enum として残さない**: 分岐の無い判定とそのテストが残り続ける。モデルを増やすときは、その時の違いに合わせて作り直すほうが簡単である。
- **`IrodoriSynthesisEngine` のインターフェース**: 実行系を差し替えるためのものだったので取り除く。テストでの差し替えに要る場合だけ残す。

### D2. 以前の設定は、書き換えずに読み替える

`tts_engine_type` が今のエンジンの名前でなければ、既定値として読む。保存値は、読者が選び直すまで書き換えない。`irodori_model_variant`、ガイダンス、step 数、`tts_model_size`、`tts_language` は、読むコードごと取り除く。

- **移行処理は作らない**: 読むときの既定値だけで足り、版を戻したときに以前の設定も残る。

既定値は、デスクトップでは `irodori`、iOS では `piper` とする。iOS で一度もエンジンを選んでいない読者は今 Piper を使っており、更新で約 1.76 GB のモデルのダウンロードを求めないためである（2026-12-27 に読者が決定）。プラットフォームの違いは `PlatformCapabilities` から求め、設定の読み出しに `Platform` の判定を書かない。

### D3. 古いモデルは消さずに案内する

合計で数 GB になりうるが、利用者のデータの置き場所（`models/`）にあるので、自動では消さない。README とリリースノートに、消してよいディレクトリの一覧を書く。

| ディレクトリ（`models/` の下） | 以前の用途 |
|---|---|
| `0.6b/`、`1.7b/` | Qwen3-TTS |
| `Irodori-TTS-600M-v3-VoiceDesign-GGUF/` | Irodori-TTS v3 |
| `Irodori-TTS-v4-Small-GGUF/` | Irodori-TTS v4 |
| `Irodori-TTS-v4.1-Small-MF-GGUF/` | Irodori-TTS v4.1 MF（iOS） |
| `Irodori-TTS-v5-Small-GGUF/` | Irodori-TTS v5 |

旧 safetensors 形式の資産を検出して消す今の機能は、そのまま残す。

### D4. 共有部品を先に移してから消す

`TtsSynthesisResult`、`TtsEngineException`、`modelsDirectoryPathProvider` を独立したファイルに移し、テストが通ることを確かめてから、Qwen3-TTS を消す。続けて audio.cpp、最後に variant の順に進める。段階ごとにテストが通る状態でコミットし、問題が出たときに原因の段階を絞れるようにする。

実際には、audio.cpp と variant は 1 つのコミットで消した。variant のテーブルが実行系（audio.cpp か speech.cpp か）を決めていたためである。段階ごとのコミットになったのは、共有部品の移動、Qwen3-TTS の削除、この 2 つの削除の 3 つである。

### D5. 中断フラグは 1 つにする

`TtsAbortFamily` ごとのハンドルを、アプリが確保するフラグ 1 つにまとめる。Piper は今までどおりフラグを読まない。ワーカーが終わる前に解放しない規則は変えない。

### D6. 配布物から古いファイルを取り除く

インストーラの `[InstallDelete]` に、`qwen3_tts_ffi.dll`、`audiocpp_ffi.dll`、`model_specs\` を名前で列挙する。ワイルドカードは使わない。ZIP 版は上書きで古い DLL が残ることがあるが、読み込まれないので害は無い。

macOS では、`macos/Frameworks/` にある dylib がすべてアプリに同梱される。`libqwen3_tts_ffi.dylib` と `libaudiocpp_ffi.dylib` は Git で管理しているので、リポジトリから削除する。`scripts/test/verify_macos_bundle.sh` が期待する集合を 4 件に直し、残っていれば検出できるようにする。

差分ビルドでは前回のアプリが残るので、`macos/Frameworks/` から消した dylib もアプリに残り続ける。`Embed Native Libraries` フェーズは、コピーの前にアプリの中の dylib をすべて消す。

### D7. LAME は残す

MP3 の書き出し、参照音声の変換、Google ドライブへの受け渡しに使っており、エンジンとは関係が無い。

### D8. CI の Vulkan SDK

`speed-up-ci` が先に入っていれば、speech.cpp の DLL をキャッシュから使えたときは、Vulkan SDK の導入を省く。入っていなければ、いつも導入する。

## Risks / Trade-offs

- [GPU の無い、または Vulkan に対応しない Windows で、既定のエンジンが動かない] → README と失敗の通知で Piper を案内する。Qwen3-TTS も GPU を前提としていたので、新しい制限ではない。
- [日本語以外の本文を読み上げられなくなる] → 受け入れる。README とリリースノートに書く。
- [PDD 4step だけになり、問題が出たときの代わりのモデルが無い] → Piper に切り替えられる。以前の版にも戻せる。
- [参照音声の効き具合を数値で調整できなくなる] → 受け入れる。参照音声の選び方とメモ（caption）で調整する。
- [共有のコードを消しすぎる] → D4 の順で段階を分け、各段階で全テストと静的解析を通す。
- [`third_party/qwen3-tts.cpp` は手元で約 17 GB あり、未保存の作業を含むかもしれない] → 作業ディレクトリを消す前に中身を確かめ、読者の了承を得る。

## Migration Plan

1. 共有部品の移動、Qwen3-TTS、audio.cpp、variant の順に、段階ごとにコミットする。
2. macOS、Windows、iOS の実機で、以前の版の設定と音声を残したまま更新し、動作を確かめる。iOS は、入れる前にデータのバックアップを取る。
3. リリースノートに、廃止した機能、モデルの再取得、古いモデルの消し方を書く。

戻すときは、以前の版を入れ直す。保存されている設定と古いモデルは残しているので、以前の選択のまま動く。
