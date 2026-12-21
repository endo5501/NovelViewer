# Design

## Context

- 動機は proposal.md の Why を参照。
- speech.cpp の variant に固有の性質は、すべて `IrodoriModelVariant` の表に持たせている（`acceptsGuidance`、`readsTextTags`、`slowOnIos`、取得元とハッシュ）。worker・設定画面・辞書・iOS の計測テストは、variant の名前ではなく表の値を見て動く。そのため、新しい variant は表に 1 行足すだけでほぼ動く。
- `third_party/speech.cpp` は v0.15.0 にある。PDD（GGUF の layout 6）を読めるのは v0.19.0（`039751a`、#286）以降で、`codec_decoder` オプションは C API 4.7 で追加された。
- v0.15.0 から v0.20.0 までの C API の変更は追加だけ（minor 6 → 8、文字起こしの関数と `SPEECH_OPT_CODEC_DECODER`、`SPEECH_OPT_RIGHT_CONTEXT_MS`）。アプリはオプションを名前で設定するので、バインディングの変更は要らない。
- Windows の ggml バックエンドの動的ロード（#280）は、ggml をインストールして共有ライブラリとして使う配布物のビルドだけのものである。既定は今も `BUILD_SHARED_LIBS=OFF` の静的リンクで、`scripts/build_speech_windows.bat` の構成はそのまま使える見込み。
- 同じ範囲に、v5 の続きの読み上げ（continuation）の変更（#283、#284）が入っている。アプリは continuation を使っていないが、v5 の合成経路に関わるので回帰確認の対象にする。

## Goals / Non-Goals

**Goals:**
- 既存の variant を表で持つ仕組みの上に、`v5-pdd4` を追加する。新しい分岐はコーデックデコーダの 1 つだけにとどめる。
- speech.cpp を更新しても、`v5` と `v4.1-mf` が以前と同じように話すこと。

**Non-Goals:**
- 既存の `v5` の GGUF を、蒸留デコーダを含む新しい版に取り替えること。今のリビジョンのまま使う。
- 読者がデコーダや step 数を選ぶ UI。
- 長い文を分けて合成する基準の長さを PDD 向けに調整すること（`v5` と同じ値を使う）。

## Decisions

### D1. speech.cpp は v0.20.0 のタグ（`f1e4765`）に固定する

PDD に対応した v0.19.0 でも足りる。それでも v0.20.0 にするのは、#280 の Windows の修正（`ggml_fopen` を `open_file` に置き換え、FILE を同じ C ランタイムに保つ）も入るからである。リリースタグの付いたコミットに固定するのは、upstream の検証済みの状態に合わせるためである。v0.20.0 以降の main（`d3eba60`）はドキュメントだけの差なので、追わない。

### D2. variant の表に `codecDecoder`（null 可）を足し、ロード時にエンジンへ渡す

- `IrodoriModelVariant` に `codecDecoder` を加える。`v5-pdd4` は `'w768-48k'`、それ以外は null。
- worker は、`acceptsGuidance` と同じく、モデルをロードする時にこの値を受け取る（`tts_session` → isolate のメッセージ → `SpeechCppIrodoriEngine.loadModel`）。エンジンは null でなければ、毎回の合成の文字列オプションに `codec_decoder` を加える。
- 他の案：合成ごとに isolate のメッセージで送る。デコーダはモデルの性質であり、ガイダンスを受け付けるかどうかと同じ流れにそろえたほうが分かりやすいので、採らない。
- 他の案：エンジンの中で variant の名前を見て決める。エンジンは variant を知らない作りになっているので、採らない。

### D3. デコーダは `w768-48k` に固定する（読者との相談で決定）

upstream の測定では、`w768-48k` は元のデコーダと UTMOS も CER も同等で、M5 の RTFx は 8.9 から 16 に上がる。`w384-48k` はさらに速い（22）が、わずかに不自然になる。音質を落とさずに速くなる `w768-48k` を選び、設定には出さない。iOS で速さが足りないと分かったときは、表の値を変えるだけで切り替えられる。

### D4. `v5-pdd4` の表の値

| 項目 | 値 | 理由 |
|---|---|---|
| `storageKey` | `v5-pdd4` | 保存値。`v4.1-mf` と同じ書き方 |
| `label` | `v5 Small PDD 4step` | 元のモデル名に合わせる |
| `modelDirName` | `Irodori-TTS-v5-Small-PDD-4step-GGUF` | HF のリポジトリ名 |
| `ggufFileName` / サイズ / SHA-256 / リビジョン | speech.cpp v0.20.0 の `tools/catalog/catalog.json` の値 | upstream が検証して固定した版 |
| `acceptsGuidance` | false | PDD は `steps` とガイダンスのスケールを受け付けない |
| `readsTextTags` | true | v5 と同じテキストエンコーダでタグを読む |
| `supportsCaption` | true | `instructions` は v5 と同じく受け付ける |
| `needsDurationCorrection` | false | speech.cpp は話し終わりの無音で音声を終える |
| `slowOnIos` | false（D5 で確かめる） | |
| `lineups` | デスクトップ、iOS | |
| 量子化 | Q8_0 | upstream の既定。CER 1.2%、メモリ 1.78 GiB |

### D5. iOS の「遅い」注意書きは実機で測ってから確定する

`slowOnIos` は false で実装し、iPad mini（A17 Pro）で計測テストを `v5-pdd4` で走らせる。判定は既存の基準（125 字の文の RTF が 1.0 未満、メモリの余裕が 512 MiB 以上）を使う。
- RTF が 1.0 以上だったときは、`slowOnIos` を true にする。ただし今の注意書きは「step 数を下げると速くなる」と言うが、PDD には step 数の設定が無い。そのため、文言を PDD 用に分けるか D3 のデコーダを `w384-48k` にするかを読者と相談し、spec を直してから進める。
- メモリの余裕が足りないときは、iOS の顔ぶれから外すかどうかを読者と相談する。

### D6. 長い文を分ける基準は v5 と同じにする

PDD は v5 を蒸留したもので、テキストエンコーダは v5 と同じである。分ける基準の長さとつなぎ目の無音は、`v5` と同じ値をそのまま使う。

## Risks / Trade-offs

- [speech.cpp を 5 版上げると、`v5` と `v4.1-mf` の音が変わるかもしれない（#283、#284 の v5 の変更など）] → 3 つの OS で、更新の前後に同じ文と同じ seed で `v5` と `v4.1-mf` を合成し、聞き比べる。iOS は計測テストのレポートでも比べる。
- [Windows の静的 Vulkan ビルドが、#280 の変更で通らなくなる、または DLL の依存が増えるかもしれない] → `build_speech_windows.bat` の dumpbin の確認（MSVC ランタイムと OpenMP に依存しない）をそのまま通す。通らなければ、そこで止めて原因を調べる。
- [iOS でメモリが足りないかもしれない（v5 より約 90 MB 多く、2 つの蒸留デコーダも読み込まれる）] → D5 の計測で確かめる。
- [PDD は長い続きの読み上げで不明瞭になることがある（2step で顕著、4step でも CER 5.61%）] → アプリは文ごとに合成して continuation を使わないので、影響は小さいと見る。試聴で確かめる。
- [Vulkan で Q8_0 の出力が張り付くという audio.cpp の ggml の問題] → `v5` の Q8_0 は speech.cpp の ggml で問題なかった。`v5-pdd4` も Windows の GPU で試聴して確かめる。
- [ダウンロードが約 1.76 GB 増える] → 選んだ variant だけを取得する今の仕組みのままなので、`v5-pdd4` を選んだ読者だけが取得する。

## Migration Plan

- 保存値・DB・既存の GGUF には手を入れない。`v5-pdd4` を選ぶと、その GGUF を新しく取得する。
- 各 OS で speech.cpp のライブラリを作り直す必要がある（`scripts/build_speech_macos.sh`、`scripts/build_speech_windows.bat`、`scripts/build_speech_ios.sh`）。作り直さずに古いライブラリで `v5-pdd4` を読み込むと、speech.cpp が新しい layout の GGUF を拒否し、エラーで止まる（強制終了はしない）。
- 戻すときは submodule の参照を v0.15.0 に戻し、variant の表から `v5-pdd4` の行を消す。`v5-pdd4` を保存していた読者は、保存値が顔ぶれに無いときの既定の扱いで、選択肢の最初の variant に戻る。

## Open Questions

- 設定画面のラベルの訳（en / zh）。`v5 Small PDD 4step` のまま全言語で使うか。実装時に決めてよい。
