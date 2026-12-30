# Spec Delta

## REMOVED Requirements

### Requirement: audio.cpp フォークの submodule 追加と共有ライブラリビルド
**Reason**: audio.cpp の実行系を廃止するため。
**Migration**: Irodori-TTS の合成・参照音声・キャプション・中断は `irodori-speech-cpp-engine` が定める。

### Requirement: C API によるコンテキストライフサイクル
**Reason**: audio.cpp の実行系を廃止するため。
**Migration**: Irodori-TTS の合成・参照音声・キャプション・中断は `irodori-speech-cpp-engine` が定める。

### Requirement: 統合合成関数 (素TTS / クローン / caption / 両立)
**Reason**: audio.cpp の実行系を廃止するため。
**Migration**: Irodori-TTS の合成・参照音声・キャプション・中断は `irodori-speech-cpp-engine` が定める。

### Requirement: 中断 (abort) 機構
**Reason**: audio.cpp の実行系を廃止するため。
**Migration**: Irodori-TTS の合成・参照音声・キャプション・中断は `irodori-speech-cpp-engine` が定める。

### Requirement: Dart FFI バインディングと IrodoriTtsEngine ラッパー
**Reason**: audio.cpp の実行系を廃止するため。
**Migration**: Irodori-TTS の合成・参照音声・キャプション・中断は `irodori-speech-cpp-engine` が定める。

### Requirement: 参照音声の WAV / MP3 対応
**Reason**: audio.cpp の実行系を廃止するため。
**Migration**: Irodori-TTS の合成・参照音声・キャプション・中断は `irodori-speech-cpp-engine` が定める。

### Requirement: 未対応フォーマットの診断可能なエラー
**Reason**: audio.cpp の実行系を廃止するため。
**Migration**: Irodori-TTS の合成・参照音声・キャプション・中断は `irodori-speech-cpp-engine` が定める。

### Requirement: 発話長に依存しない有界メモリでの codec デコード
**Reason**: audio.cpp の実行系を廃止するため。
**Migration**: Irodori-TTS の合成・参照音声・キャプション・中断は `irodori-speech-cpp-engine` が定める。

### Requirement: バックエンド特性に応じた既定タイルサイズ
**Reason**: audio.cpp の実行系を廃止するため。
**Migration**: Irodori-TTS の合成・参照音声・キャプション・中断は `irodori-speech-cpp-engine` が定める。

### Requirement: upstream マージ後も既存のフォーク独自機能が維持されること
**Reason**: audio.cpp の実行系を廃止するため。
**Migration**: Irodori-TTS の合成・参照音声・キャプション・中断は `irodori-speech-cpp-engine` が定める。

### Requirement: 尺補正オプションの受け渡し
**Reason**: audio.cpp の実行系を廃止するため。
**Migration**: Irodori-TTS の合成・参照音声・キャプション・中断は `irodori-speech-cpp-engine` が定める。

### Requirement: 尺補正は caption から導出する
**Reason**: audio.cpp の実行系を廃止するため。
**Migration**: Irodori-TTS の合成・参照音声・キャプション・中断は `irodori-speech-cpp-engine` が定める。
