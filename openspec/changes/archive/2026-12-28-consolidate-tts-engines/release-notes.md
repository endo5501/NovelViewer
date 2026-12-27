# リリースノートの下書き

GitHub Release の本文に使う。アプリの更新ダイアログにもそのまま表示される。

---

## 読み上げエンジンを整理しました

読み上げエンジンは Irodori-TTS と Piper の 2 つになりました。

### 更新後に必要なこと

- **Irodori-TTS を使う場合**: モデルは v5 Small PDD 4step（約 1.8 GB）だけになりました。ほかのモデルを使っていた場合は、設定 > 読み上げ からダウンロードし直してください。
- **Qwen3-TTS を使っていた場合**: macOS と Windows では Irodori-TTS に切り替わります。GPU の無い PC では Piper を選んでください。

### 廃止した機能

- Qwen3-TTS（モデルの大きさの選択、日本語以外の読み上げ言語を含む）
- Irodori-TTS の v3 / v4 / v4.1 Small MF / v5 Small と、モデルの選択・ガイダンス・推論ステップ数の設定

作成済みの音声、参照音声、辞書、メモはそのまま使えます。

### 古いモデルの消し方

以前のモデルは自動では消えません。`models` フォルダの中の次のフォルダは消して構いません。

| フォルダ | 以前の用途 |
|---|---|
| `0.6b/` | Qwen3-TTS |
| `1.7b/` | Qwen3-TTS |
| `Irodori-TTS-600M-v3-VoiceDesign-GGUF/` | Irodori-TTS v3 |
| `Irodori-TTS-v4-Small-GGUF/` | Irodori-TTS v4 |
| `Irodori-TTS-v4.1-Small-MF-GGUF/` | Irodori-TTS v4.1 Small MF (iOS) |
| `Irodori-TTS-v5-Small-GGUF/` | Irodori-TTS v5 Small |

`models` フォルダの場所:

- Windows: `novel_viewer.exe` と同じフォルダ
- macOS: `~/Library/Containers/com.endo5501.novelViewer/Data/Documents/models/`
- iPad / iPhone: Files アプリの NovelViewer フォルダの中
