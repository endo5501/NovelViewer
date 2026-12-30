# Spec Delta

## REMOVED Requirements

### Requirement: Irodori モデル variant の選択と永続化
**Reason**: Irodori-TTS のモデルを v5 Small PDD 4step だけにするため。選ぶ対象が無くなる。
**Migration**: 使うモデルとその性質は `irodori-speech-cpp-engine`、取得元は `irodori-tts-model-download` が定める。保存されている `irodori_model_variant` は読まない。

### Requirement: variant ごとの caption 対応可否
**Reason**: Irodori-TTS のモデルを v5 Small PDD 4step だけにするため。選ぶ対象が無くなる。
**Migration**: 使うモデルとその性質は `irodori-speech-cpp-engine`、取得元は `irodori-tts-model-download` が定める。保存されている `irodori_model_variant` は読まない。

### Requirement: variant 選択 UI と制約の提示
**Reason**: Irodori-TTS のモデルを v5 Small PDD 4step だけにするため。選ぶ対象が無くなる。
**Migration**: 使うモデルとその性質は `irodori-speech-cpp-engine`、取得元は `irodori-tts-model-download` が定める。保存されている `irodori_model_variant` は読まない。

### Requirement: variant ごとの尺補正の要否
**Reason**: Irodori-TTS のモデルを v5 Small PDD 4step だけにするため。選ぶ対象が無くなる。
**Migration**: 使うモデルとその性質は `irodori-speech-cpp-engine`、取得元は `irodori-tts-model-download` が定める。保存されている `irodori_model_variant` は読まない。
