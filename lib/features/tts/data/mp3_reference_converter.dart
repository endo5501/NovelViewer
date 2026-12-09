import 'dart:io';

import 'package:path/path.dart' as p;

import 'mp3_decoder.dart';
import 'wav_writer.dart';

/// Turns an MP3 reference voice into a WAVE file that speech.cpp can read
/// (spec `mp3-reference-decoding`, design D3).
///
/// Each conversion writes a file of its own under [tempDir], named
/// `irodori-ref-<n>.wav`. The caller deletes it once speech.cpp has taken the
/// voice. The decoder is opened on the first conversion, so a build without
/// the LAME library fails only when an MP3 is actually used.
class Mp3ReferenceConverter {
  Mp3ReferenceConverter({
    required this.tempDir,
    required Mp3Decoder Function() openDecoder,
  }) : _openDecoder = openDecoder;

  final String tempDir;
  final Mp3Decoder Function() _openDecoder;
  Mp3Decoder? _decoder;
  var _count = 0;

  /// Decodes [mp3Path] and writes it as a 16-bit PCM WAVE at its own rate and
  /// channel count. Returns the WAVE's path. Writes nothing when decoding
  /// fails.
  String toWav(String mp3Path) {
    final decoder = _decoder ??= _openDecoder();
    final decoded = decoder.decodeFile(mp3Path);
    final path = p.join(tempDir, 'irodori-ref-${_count++}.wav');
    File(path).writeAsBytesSync(
      WavWriter.pcm16ToBytes(
        samples: decoded.samples,
        sampleRate: decoded.sampleRate,
        channels: decoded.channels,
      ),
    );
    return path;
  }
}
