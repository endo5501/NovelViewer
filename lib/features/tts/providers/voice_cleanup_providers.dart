import 'dart:io';
import 'dart:isolate';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novel_viewer/features/tts/data/mp3_decoder.dart';
import 'package:novel_viewer/features/tts/data/tts_adapters.dart';
import 'package:novel_viewer/features/tts/data/tts_playback_controller.dart';
import 'package:novel_viewer/features/tts/data/voice_cleanup/reference_audio_loader.dart';
import 'package:novel_viewer/features/tts/data/voice_cleanup/voice_cleanup.dart';
import 'package:novel_viewer/shared/utils/temp_directory_utils.dart';

/// Cleans the reference at a path with the given options.
typedef VoiceCleanupRunner =
    Future<CleanupResult> Function(String path, CleanupOptions options);

/// Reads and cleans a reference on a background isolate (design D1), so the
/// interface keeps responding. A failure to read the file arrives as the
/// `UnsupportedReferenceAudioException` the loader throws.
Future<CleanupResult> runVoiceCleanupInIsolate(
  String path,
  CleanupOptions options,
) => Isolate.run(
  () => cleanReference(
    loadReferenceAudio(
      path,
      decodeMp3: (mp3) =>
          Mp3Decoder(LameDecoderBindings.open()).decodeFile(mp3),
    ),
    options,
  ),
);

final voiceCleanupRunnerProvider = Provider<VoiceCleanupRunner>(
  (ref) => runVoiceCleanupInIsolate,
);

/// Makes the player the cleanup dialog plays the original and the result
/// with.
final voiceCleanupPlayerFactoryProvider = Provider<TtsAudioPlayer Function()>(
  (ref) => JustAudioPlayer.new,
);

/// Where the dialog writes the processed audio until it is saved.
final voiceCleanupTempDirProvider = Provider<Future<Directory> Function()>(
  (ref) => ensureTemporaryDirectory,
);
