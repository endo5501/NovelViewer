/// The one Irodori-TTS model the app runs: v5 Small PDD 4step, DeNA's
/// distillation of v5 Small into 4 steps, on speech.cpp on every platform
/// (`irodori-speech-cpp-engine`).
abstract final class IrodoriModel {
  /// Directory under the models root that holds the GGUF and nothing else
  /// (`irodori-tts-model-download`).
  static const dirName = 'Irodori-TTS-v5-Small-PDD-4step-GGUF';

  /// Q8_0, speech.cpp's own choice for the PDD models, pinned as speech.cpp
  /// v0.20.0's catalog pins it. The file embeds the model spec, the model
  /// config and the tokenizer, so nothing else is downloaded.
  static const fileName = 'Irodori-TTS-1.3B-PDD-4step-v5-Q8_0.gguf';

  /// A pinned revision, never a branch: [fileSize] and [sha256] are the ones
  /// of this exact upload.
  static const downloadUrl =
      'https://huggingface.co/sakasegawa/$dirName/'
      'resolve/555e378bc9b97d75ea17888bfc2c03dcd256d479/$fileName';

  /// The size in bytes of [fileName]. A pinned size, rather than the one a
  /// download reported, keeps a corrupt but complete transfer from reading as
  /// valid.
  static const fileSize = 1759757216;

  /// SHA-256 of [fileName], checked once a download completes.
  static const sha256 =
      '33b87bec3b9bcc7d777b7ecdaebd2b987584883098e119949f9aaf40cb3ad25d';

  /// The decoder the model's latent is turned into audio with, sent to
  /// speech.cpp as `codec_decoder` with every request.
  ///
  /// The file holds DeNA's distilled decoders beside the codec's own. This one
  /// sounds as the codec's own does (UTMOS 2.610 against 2.607, the same CER)
  /// and is about 1.8 times as fast on an M5 (irodori-v5-pdd4 design D3).
  static const codecDecoder = 'w768-48k';
}
