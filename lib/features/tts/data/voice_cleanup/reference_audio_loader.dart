import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../mp3_decoder.dart';
import 'reference_audio.dart';
import 'wav_reader.dart';

/// Reads the reference at [path] as mono audio at its own sample rate: a
/// `.wav` with [readWav], an `.mp3` with [decodeMp3].
///
/// Every failure is an [UnsupportedReferenceAudioException] naming the file,
/// so the dialog has one thing to show.
MonoAudio loadReferenceAudio(
  String path, {
  required DecodedMp3 Function(String path) decodeMp3,
}) {
  final fileName = p.basename(path);
  switch (p.extension(path).toLowerCase()) {
    case '.wav':
      final Uint8List bytes;
      try {
        bytes = File(path).readAsBytesSync();
      } on FileSystemException catch (e) {
        throw UnsupportedReferenceAudioException(
          fileName,
          e.osError?.message ?? e.message,
          problem: ReferenceAudioProblem.unreadable,
        );
      }
      return readWav(bytes, fileName: fileName);
    case '.mp3':
      final DecodedMp3 decoded;
      try {
        decoded = decodeMp3(path);
      } on Mp3DecoderUnavailableException catch (e) {
        throw UnsupportedReferenceAudioException(
          fileName,
          e.toString(),
          problem: ReferenceAudioProblem.mp3DecoderUnavailable,
        );
      } on Mp3DecodeException catch (e) {
        throw UnsupportedReferenceAudioException(fileName, e.reason);
      }
      if (decoded.frameCount == 0) {
        throw UnsupportedReferenceAudioException(fileName, 'no audio decoded');
      }
      return _mono(decoded);
    case final ext:
      throw UnsupportedReferenceAudioException(
        fileName,
        '$ext is not supported; use .wav or .mp3',
      );
  }
}

MonoAudio _mono(DecodedMp3 decoded) {
  final channels = decoded.channels;
  final frames = decoded.frameCount;
  final out = Float32List(frames);
  for (var f = 0; f < frames; f++) {
    var sum = 0;
    for (var c = 0; c < channels; c++) {
      sum += decoded.samples[f * channels + c];
    }
    out[f] = sum / channels / 32768.0;
  }
  return MonoAudio(samples: out, sampleRate: decoded.sampleRate);
}
