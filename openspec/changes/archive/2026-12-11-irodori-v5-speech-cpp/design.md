# Design

## Context

- **variant の構成:** variant は `IrodoriModelVariant` の enum で、各 variant が実行系（`IrodoriRuntime.audioCpp` / `speechCpp`）を持つ。選択肢は「プラットフォームの実行系（`PlatformCapabilities.irodoriRuntime`）と同じ実行系の variant」で決まり、既定値はその先頭である。worker isolate は、variant の実行系でエンジンを選ぶ（`tts_isolate.dart`）。
- **speech.cpp のサブモジュール:** `d074e1b` を指している。v5 の対応は v0.15.0 のタグ（#267）に入った。Dart のバインディングが使う C API の関数（`speech_model_load`、`speech_request_set_string` / `_int`、`speech_synthesize`、`speech_voice_add` ほか）とコールバックの型は、`d074e1b` と v0.15.0 で同じであることを `include/speech.h` の差分で確かめた。
- **v4.1 MF の版:** speech.cpp のカタログの v4.1 MF は、今もアプリと同じリビジョン `9db7da1…` と SHA-256 `e237dc3e…` を指す。サブモジュールを上げても、v4.1 MF の再ダウンロードは要らない。
- **v5 の性質（speech.cpp の `docs/models/irodori-tts.md`、`src/families/irodori-tts/sampler.cpp`）:**
  - 既定は 40 step で、guidance を使う。
  - `instructions` は話し方の説明（最大 256 トークン）、`voice_caption` は参照音声なしのときの声の説明である。
  - 本文の `[...]` と `<...>` をタグとして読む。タグの無い本文は平板に読まれやすい。
  - 1 回のリクエストで最大 60 秒まで話せる。
  - **効果の無いオプションを含むリクエストは拒否される。** 参照音声なしで `cfg_scale_speaker` を既定値以外にしたとき、`instructions` なしで `cfg_scale_instructions` を既定値以外にしたとき、などである。
- **v5 の計測値（speech.cpp の README。Q8_0、40 step）:**

  | 環境 | RTFx | ピークメモリ / VRAM |
  |---|---|---|
  | M5（Metal） | 2.6 | 1.69 GiB |
  | RTX 2080（Vulkan） | 3.3 | 1.95 GiB |

  v4.1 MF（F16）は M5 で RTFx 9.6 である。
- **アプリの guidance の既定値:** speaker 5.0、caption 3.0、step 40。

## Goals / Non-Goals

**Goals:**
- デスクトップ（macOS、Windows）と iOS で、v5 Small を選んで読み上げられる
- デスクトップの v3 と v4、iOS の v4.1 MF と、既存の設定とモデルは、そのまま使える
- v5 で、既存の guidance と step 数の設定が効く

**Non-Goals:**
- v5 の本文タグを入れる UI、`voice_caption`、直前の音声の続きとして話す機能。後の change で扱う（原文の括弧がタグとして効かないようにする処理は、この change で行う。D6）
- 既定値の変更。デスクトップは `v3`、iOS は `v4.1-mf` のまま
- audio.cpp の撤去と、デスクトップへの v4.1 MF の追加
- Linux 向けのビルド

## Decisions

### D1. プラットフォームは「Irodori の顔ぶれ」を名指しし、variant は自分の属する顔ぶれを持つ

`PlatformCapabilities.irodoriRuntime` を `irodoriLineup`（`IrodoriLineup.desktop` / `IrodoriLineup.ios`）に置き換える。`IrodoriModelVariant` は、実行系に加えて、自分が属する顔ぶれの集合（`lineups`）を持つ。選択肢は「顔ぶれに含まれる variant を enum の順に」とする。

| variant | 実行系 | lineups |
|---|---|---|
| `v3` | audio.cpp | desktop |
| `v4` | audio.cpp | desktop |
| `v41Mf` | speech.cpp | ios |
| `v5` | speech.cpp | desktop, ios |

- **理由:** デスクトップに audio.cpp と speech.cpp の両方が入ると、「プラットフォームの実行系と同じ実行系の variant」という規則が成り立たない。「プラットフォームが動かせる実行系の variant」に変えると、デスクトップに v4.1 MF が出てしまう。デスクトップに v4.1 MF を出さないのは利用者の判断なので、variant の表に書く。
- **`v5` を enum の最後に置く:** 選択肢の先頭（＝既定値）は、デスクトップが `v3`、iOS が `v41Mf` のままになる。
- **`IrodoriRuntime` の置き場所:** capability のモデルから参照されなくなるので、`irodori_model_variant.dart` に移す。

### D2. speech.cpp は v0.15.0 のタグに固定する

サブモジュールは HEAD ではなくタグ `v0.15.0`（`13bb86b`）に合わせる。HEAD の `2ed21e9` はインストーラの修正だけで、ライブラリには関係しない。iOS の xcframework（`scripts/build_speech_ios.sh`）も作り直し、`scripts/test/verify_speech_ios.sh` で確かめる。

### D3. デスクトップの speech.cpp は 1 つの共有ライブラリにする

speech.cpp の CMake は、ggml を静的にリンクし（`BUILD_SHARED_LIBS` の既定は OFF）、C API だけを公開する（`speech` ターゲット）。その成果物の名前を変えて置く。

| | 構成 | 成果物 | 置き場所 |
|---|---|---|---|
| macOS（`build_speech_macos.sh`） | upstream のリリースと同じ `-DCMAKE_BUILD_TYPE=Release -DGGML_METAL_EMBED_LIBRARY=ON -DGGML_NATIVE=OFF`（Metal は macOS の既定で有効） | `libspeech.dylib` を `libspeech_cpp.dylib` に変え、`install_name_tool -id @rpath/libspeech_cpp.dylib` | `macos/Frameworks/` |
| Windows（`build_speech_windows.bat`） | upstream のリリースと同じ `-A x64 -DCMAKE_MSVC_RUNTIME_LIBRARY=MultiThreaded -DGGML_VULKAN=ON -DGGML_NATIVE=OFF -DGGML_OPENMP=OFF -DBUILD_SHARED_LIBS=OFF`。MSVC の準備は `build_irodori_windows.bat` と同じ | `speech.dll` を `speech_cpp.dll` に | `build/windows/x64/runner/Release/` |

- **フラグは upstream のリリースのワークフロー（v0.15.0 の `.github/workflows/build.yml`）に合わせる。** `GGML_NATIVE=OFF` にしないと、ビルドした CPU 向けに最適化され、ほかの PC で動かないおそれがある。Windows で MSVC ランタイムを静的にリンクし、OpenMP を切るのは、配布先に無い DLL（`VCRUNTIME*.dll`、`VCOMP*.dll`）への依存を作らないためである。upstream はリリースのたびに `dumpbin /dependents` でこれを確かめている。
- ビルド用のディレクトリは `build/speech-macos/`、`build/speech-windows/` とし、submodule は汚さない。
- macOS の Runner は `macos/Frameworks/*.dylib` をグロブで同梱する（`macos-native-library-embedding`）ので、Xcode プロジェクトは変えない。
- **名前を変える理由:** `libspeech` はありふれた名前で、ほかのライブラリと区別しにくい。iOS の `speech_cpp` とそろえる。
- **Windows の DLL:** ほかの DLL から名前で参照されないので、名前を変えても問題ない。

### D4. バインディングの変更は 2 つ

- `SpeechCppNativeBindings.libraryNameFor` に `macos` → `libspeech_cpp.dylib`、`windows` → `speech_cpp.dll` を足す。ライブラリが無いときのエラーには、プラットフォームごとのビルドスクリプトを入れる。
- `speech_request_set_float` を束縛する。`SpeechCppModel.newRequest` は `floats: Map<String, double>` も受け取り、ほかの型と同じく名前を識別子に変えて設定する。

### D5. エンジンは variant の性質を読み込み時に受け取る

`SpeechCppIrodoriEngine.loadModel` に、variant の `acceptsGuidance` を渡す。読み込みのメッセージで worker に運ぶ。

合成のとき、`acceptsGuidance` が true なら次のオプションを設定する。

| オプション | 型 | 設定する条件 |
|---|---|---|
| `steps` | int | 常に |
| `cfg_scale_speaker` | float | 参照音声があるとき |
| `cfg_scale_instructions` | float | キャプションがあるとき |

- **条件付きにする理由:** speech.cpp が効果の無いオプションを拒否するためである（Context 参照）。
- **値はアプリの設定をそのまま渡す。** caption の scale の既定値は、アプリが 3.0、speech.cpp の v5 が 5 で異なる。アプリの設定は v3 / v4 と共有しているので、v5 のためだけに既定値を変えることはしない。
- アプリの設定の範囲（step は 10〜80）が speech.cpp の受け付ける範囲に収まるかは、実装のときにテストで確かめる。

### D6. v5 のときは、原文のタグの括弧を、辞書の置き換えの前に外す

variant に `readsTextTags` を足す（`v5` だけが true）。これが true のとき、小説の原文から読み上げのテキストを作るところで、次の文字を消す。

- 半角の `[` `]` `<` `>`
- 全角の `［` `］` `＜` `＞`

原文の `[pause]` は `pause`、`<whisper>聞こえますか</whisper>` は `whisper聞こえますか/whisper` になる。

- **外す場所:** 辞書の置き換えをかけている 4 か所である。
  - 編集画面を開いたときの表示（`TtsEditController.loadSegments`）
  - DB に記録の無いセグメントの生成（`TtsEditController` の生成）
  - 連続再生での生成（`TtsStreamingController`）
  - 元に戻す操作（1 件 / すべて）
- **辞書との順序:** 括弧を外してから辞書をかける。辞書の読みに書いたタグ（例:「（笑）」→「`[laughs]`」）は残り、v5 に効く。代わりに、括弧を含む表記を辞書の見出しにしても当たらない。
- **辞書が空でも外す。** 今のコードは、辞書が無いか空のときは置き換えを飛ばしているので、その条件から切り離す。
- **編集画面で書いたテキストは外さない。** 書き換えたセグメントは DB に記録ができ、それ以降は辞書もかけずにそのまま使われる。そこに書いたタグは v5 に効く。
- **エンジンは本文を変えない。** speech.cpp に渡す本文は、受け取ったとおりである。外した後のテキストは編集画面に出るので、何を読むのかが見える。
- **全角も外す理由:** speech.cpp の v5 の正規化は、タグを見分けた後に NFKC で全角を半角に変える。全角の `［pause］` は、モデルにはタグ `[pause]` として見える。
- **退けた案: 括弧を別の文字に置き換える。** `（）`、`〈〉`、`「」`、`【】` に置き換えた本文を、実ライブラリで合成して聞いた。`（pause）` と `〈whisper〉` は、まだタグのように効いた。v5 は、括弧の種類にかかわらず、括弧の中の英語の指示語を指示として扱う。
- **タグの無い本文は平板に読まれやすい**、と upstream は書いている。平板さがどの程度かは聞き比べで確かめ、タグを入れる UI などは後の change で決める。
- **聞き比べの結果（2026-12-11、利用者、macOS / Windows / iPad）:** タグの無い v5 の平板さは、そこまで気にならない。むしろ v4.1 MF より全体に安定していて、雑音が入ることや、短いセリフを変に読むことが少ない。タグを入れる UI の優先度は、この印象をもとに後の change で決める。

### D7. 読点での分割は v5 でも同じ基準で行う

v5 は 1 回のリクエストで 60 秒まで話せる。それでも、`irodoriMaxPieceLength` と最小の無音は v4.1 MF と同じにする。

- **理由:**
  - アプリのセグメントは 1 文ずつで、ほとんどは基準の長さ以下なので、分割はめったに起きない。
  - 分割の規則を variant ごとに変えると、テストと説明が増える。
- **見直す時期:** 長い文をまとめて話させるかどうかは、直前の音声の続きとして話す機能と一緒に、後の change で考える。

### D8. iOS の速度は実機で測ってから扱いを決める

既存の計測テスト（`integration_test/speech_cpp_ios_test.dart`）で v5 の Q8_0 を選べるようにし、同じ基準で判定する。基準は、メモリの余裕の最小値が 512 MiB 以上、125 字の文の RTF が 1.0 未満である。

- **速度の基準を満たさないとき:** iOS の設定画面で v5 を選んだときに、遅いことを告げる注意書きを出す。v5 は選択肢から外さない。
  - step 数の設定（最小 10）は v5 でも効くので、読者が下げて速くできることも注意書きで示す。
  - 注意書きは spec に足し（`irodori-model-variant`）、ja / en / zh の文言を用意する。
- **メモリの基準を満たさないとき:** iOS の顔ぶれから v5 を外す。これは spec の変更になるので、利用者に相談してから行う。
- **結果（2026-12-11、iPad mini A17 Pro）:** メモリの余裕の最小値は 1,596 MiB で基準を満たした。125 字の文の RTF は 2.48 で、速度の基準を満たさなかった。そのため、注意書きを出す。注意書きを出すかどうかは、variant の `slowOnIos`（`v5` だけが true）と、顔ぶれが iOS であることで決める。

### D9. Windows の Vulkan での Q8_0 は、利用者の環境で聞いて確かめる

audio.cpp の ggml では、Vulkan と q8_0 の組み合わせで出力がフルスケールに張り付いた（`irodori-tts-model-download` design D7）。speech.cpp は RTX 2080 の Vulkan で v5 の Q8_0 を確かめている。それでも、利用者の Windows の GPU で 1 文を聞いて確かめる。

- **張り付いたとき:** v5 の Windows だけを F16（2.75 GB）にする。そのためには、variant が持つファイルをプラットフォームで変える仕組みが要る。spec の変更として、利用者に相談してから行う。

## Risks / Trade-offs

- **[3 つの ggml が同じプロセスに入る]** → どれもシンボルを外に出さない（speech.cpp は C API だけ）。読み込むモデルは常に 1 つで、切り替えるときは前のエンジンを破棄する。Metal と Vulkan の初期化が並ぶことの影響は、macOS と Windows で v3 → v5 → v3 と Qwen3-TTS を挟む確認（`speech-cpp-desktop-build`）で確かめる。
- **[v5 は MF より 3〜4 倍遅い]** → 連続再生は 1 文を生成してから再生するので、文ごとに生成の時間だけ待つ。デスクトップでは RTFx が 2.6〜3.3 なので、その待ち時間は音声の長さより短い見込みである。iOS は D8 のとおり実機で確かめる。
- **[サブモジュールの大きな更新]** → C API の互換は確かめた（Context）。iOS の v4.1 MF について、計測テスト（F16）と実アプリでの読み上げで、退行がないことを確かめる。
- **[原文の括弧を外すと、読みが変わる]** → 外すのは v5 だけで、外した後のテキストは編集画面に出る。ハイライトの範囲は原文のセグメントのままである。
- **[v5 の caption の scale の既定値が、speech.cpp の既定（5）より低い（3.0）]** → キャプションの効き方が弱めになる。聞き比べで問題があれば、v5 のときだけ既定値を変えることを後で考える。
