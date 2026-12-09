import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;

import 'mp3_decoder.dart';
import 'wav_writer.dart';

/// Turns an MP3 reference voice into a WAVE file that speech.cpp can read
/// (spec `mp3-reference-decoding`, design D3).
///
/// Each conversion writes a file of its own under [tempDir], named
/// `irodori-ref-<id>-<n>.wav`. The id is drawn per converter, because each
/// worker has one and they share the app's temporary directory. The caller deletes it once speech.cpp has taken the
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
  final _id = Random.secure().nextInt(1 << 32).toRadixString(16);

  /// Decodes [mp3Path] and writes it as a 16-bit PCM WAVE at its own rate and
  /// channel count. Returns the WAVE's path. Writes nothing when decoding
  /// fails.
  String toWav(String mp3Path) {
    final decoder = _decoder ??= _openDecoder();
    final decoded = decoder.decodeFile(mp3Path);
    final file = File(p.join(tempDir, 'irodori-ref-$_id-${_count++}.wav'));
    try {
      file.writeAsBytesSync(
        WavWriter.pcm16ToBytes(
          samples: decoded.samples,
          sampleRate: decoded.sampleRate,
          channels: decoded.channels,
        ),
      );
    } on FileSystemException {
      // A write that fails part way (a full disk) leaves a partial file.
      if (file.existsSync()) file.deleteSync();
      rethrow;
    }
    return file.path;
  }
}
