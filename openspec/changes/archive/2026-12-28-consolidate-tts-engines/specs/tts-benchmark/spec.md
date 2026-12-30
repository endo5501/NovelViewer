# Spec Delta

## REMOVED Requirements

### Requirement: ベンチマークスクリプトがCLI経由でTTS推論を複数回実行し結果を集計する
**Reason**: 計測の対象が、廃止する qwen3-tts.cpp と audio.cpp の CLI だけであるため。
**Migration**: iOS の計測は `speech-cpp-ios-build` のテストを使う。デスクトップでは speech.cpp に付属する計測の手段を使う。過去の結果は `benchmarks/` に残す。

### Requirement: ベンチマーク結果がJSON形式で保存される
**Reason**: 計測の対象が、廃止する qwen3-tts.cpp と audio.cpp の CLI だけであるため。
**Migration**: iOS の計測は `speech-cpp-ios-build` のテストを使う。デスクトップでは speech.cpp に付属する計測の手段を使う。過去の結果は `benchmarks/` に残す。

### Requirement: ベンチマークは決定論的設定で実行される
**Reason**: 計測の対象が、廃止する qwen3-tts.cpp と audio.cpp の CLI だけであるため。
**Migration**: iOS の計測は `speech-cpp-ios-build` のテストを使う。デスクトップでは speech.cpp に付属する計測の手段を使う。過去の結果は `benchmarks/` に残す。

### Requirement: ベンチマークスクリプトがmax-tokensとタイムアウトを制御できる
**Reason**: 計測の対象が、廃止する qwen3-tts.cpp と audio.cpp の CLI だけであるため。
**Migration**: iOS の計測は `speech-cpp-ios-build` のテストを使う。デスクトップでは speech.cpp に付属する計測の手段を使う。過去の結果は `benchmarks/` に残す。

### Requirement: ベンチマークスクリプトはWindowsとmacOSの両方で動作する
**Reason**: 計測の対象が、廃止する qwen3-tts.cpp と audio.cpp の CLI だけであるため。
**Migration**: iOS の計測は `speech-cpp-ios-build` のテストを使う。デスクトップでは speech.cpp に付属する計測の手段を使う。過去の結果は `benchmarks/` に残す。

### Requirement: Irodori の計時ログを既存 JSON スキーマにマップする
**Reason**: 計測の対象が、廃止する qwen3-tts.cpp と audio.cpp の CLI だけであるため。
**Migration**: iOS の計測は `speech-cpp-ios-build` のテストを使う。デスクトップでは speech.cpp に付属する計測の手段を使う。過去の結果は `benchmarks/` に残す。

### Requirement: 計時ログのパースが TRACE 行・CRLF・追記に耐える
**Reason**: 計測の対象が、廃止する qwen3-tts.cpp と audio.cpp の CLI だけであるため。
**Migration**: iOS の計測は `speech-cpp-ios-build` のテストを使う。デスクトップでは speech.cpp に付属する計測の手段を使う。過去の結果は `benchmarks/` に残す。

### Requirement: Irodori のモデルスペック解決を明示する
**Reason**: 計測の対象が、廃止する qwen3-tts.cpp と audio.cpp の CLI だけであるため。
**Migration**: iOS の計測は `speech-cpp-ios-build` のテストを使う。デスクトップでは speech.cpp に付属する計測の手段を使う。過去の結果は `benchmarks/` に残す。

### Requirement: 計時ログのパーサが単体でテスト可能である
**Reason**: 計測の対象が、廃止する qwen3-tts.cpp と audio.cpp の CLI だけであるため。
**Migration**: iOS の計測は `speech-cpp-ios-build` のテストを使う。デスクトップでは speech.cpp に付属する計測の手段を使う。過去の結果は `benchmarks/` に残す。
