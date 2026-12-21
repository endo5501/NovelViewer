import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show NotifierProvider, Notifier;
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;

import '../data/lame_encoder_lock.dart';
import '../data/tts_audio_export_service.dart';
import '../data/tts_audio_repository.dart';
import '../domain/tts_segment.dart';
import 'tts_playback_providers.dart';

final _log = Logger('tts.export');

// --- Export state ---

enum TtsExportState { idle, exporting }

final ttsExportStateProvider =
    NotifierProvider<TtsExportStateNotifier, TtsExportState>(
      TtsExportStateNotifier.new,
    );

class TtsExportStateNotifier extends Notifier<TtsExportState> {
  @override
  TtsExportState build() => TtsExportState.idle;

  void set(TtsExportState value) => state = value;
}

// --- Export progress (reuses TtsGenerationProgress) ---

final ttsExportProgressProvider =
    NotifierProvider<TtsExportProgressNotifier, TtsGenerationProgress>(
      TtsExportProgressNotifier.new,
    );

class TtsExportProgressNotifier extends Notifier<TtsGenerationProgress> {
  @override
  TtsGenerationProgress build() => TtsGenerationProgress.zero;

  void set(TtsGenerationProgress value) => state = value;
}

// --- Export action ---

/// The WAV blobs an MP3 export should concatenate, in `segment_index` order.
///
/// Skipped segments are dropped even when they still hold audio: marking a
/// segment as skipped never deletes its recording, so filtering on audio
/// alone would splice a sentence the user excluded back into the file — and
/// silently, since nothing about it fails.
List<Uint8List> exportableWavSegments(List<TtsSegment> segments) {
  final wavSegments = <Uint8List>[];
  for (final segment in segments) {
    if (segment.skip) continue;
    final audioData = segment.audioData;
    if (audioData != null) {
      wavSegments.add(audioData);
    }
  }
  return wavSegments;
}

/// Encodes WAV segments into the MP3 file at `outputPath`.
typedef Mp3Exporter =
    Future<void> Function({
      required List<Uint8List> wavSegments,
      required String outputPath,
      required int sampleRate,
      required int bitrate,
      required void Function(int current, int total) onProgress,
    });

/// Prompts user for save location and exports episode audio to MP3.
/// Returns true if export completed, false if user cancelled.
///
/// Throws on error. Caller is responsible for UI feedback.
Future<bool> exportEpisodeToMp3({
  required TtsExportStateNotifier stateNotifier,
  required TtsExportProgressNotifier progressNotifier,
  required TtsAudioRepository repository,
  required int episodeId,
  required String episodeFileName,
  required int sampleRate,
  Mp3Exporter exporter = exportToMp3WithProgress,
}) async {
  // Checked before the dialog: saveFile replaces the chosen file as soon as
  // it is confirmed, so a later failure would cost the user an earlier export.
  // The summaries leave out the audio itself, which can be large.
  final summaries = await repository.getSegmentSummaries(episodeId);
  if (!summaries.any((s) => s.hasAudio && !s.skip)) throw _noAudio();

  const extensions = ['mp3'];
  final saveUri = await FilePicker.saveFile(
    dialogTitle: 'MP3ファイルの保存先を選択',
    fileName: '${p.basenameWithoutExtension(episodeFileName)}.mp3',
    // Only the path is wanted here; the MP3 is encoded once it is known.
    bytes: Uint8List(0),
    mimeType: 'audio/mpeg',
    darwinOptions: const DarwinOptions(saveExtensions: extensions),
    windowsOptions: const WindowsOptions(saveExtensions: extensions),
  );

  if (saveUri == null) return false;
  final savePath = saveUri.toFilePath();

  stateNotifier.set(TtsExportState.exporting);
  progressNotifier.set(TtsGenerationProgress.zero);

  try {
    final wavSegments = exportableWavSegments(
      await repository.getSegments(episodeId),
    );
    // The audio can be deleted while the dialog is open.
    if (wavSegments.isEmpty) throw _noAudio();

    // A Drive write of TTS audio may be encoding; the encoder is shared.
    await lameEncoderLock.run(
      () => exporter(
        wavSegments: wavSegments,
        outputPath: savePath,
        sampleRate: sampleRate,
        bitrate: 128,
        onProgress: (current, total) {
          progressNotifier.set(
            TtsGenerationProgress(current: current, total: total),
          );
        },
      ),
    );
    return true;
  } catch (_) {
    await _deleteIfEmpty(savePath);
    rethrow;
  } finally {
    stateNotifier.set(TtsExportState.idle);
    progressNotifier.set(TtsGenerationProgress.zero);
  }
}

Exception _noAudio() => Exception('エクスポートする音声データがありません');

/// Removes the empty file saveFile created at [path] when nothing was written
/// to it. Never throws, so the export's own error is the one reported.
Future<void> _deleteIfEmpty(String path) async {
  try {
    final file = File(path);
    if (await file.exists() && await file.length() == 0) await file.delete();
  } on FileSystemException catch (e, stack) {
    _log.warning('Could not remove the empty export file', e, stack);
  }
}
