import 'dart:io';
import 'dart:typed_data';

class WavWriter {
  static Uint8List toBytes({
    required Float32List audio,
    required int sampleRate,
  }) {
    final buffer = _withHeader(
      sampleRate: sampleRate,
      channels: 1,
      sampleCount: audio.length,
    );
    // Convert float samples to 16-bit PCM
    var offset = _headerSize;
    for (var i = 0; i < audio.length; i++) {
      final clamped = audio[i].clamp(-1.0, 1.0);
      final sample = clamped >= 0
          ? (clamped * 32767).round()
          : (clamped * 32768).round();
      buffer.setInt16(offset, sample, Endian.little);
      offset += 2;
    }
    return buffer.buffer.asUint8List();
  }

  /// A 16-bit PCM WAVE of [samples] as they are: [channels] interleaved, at
  /// [sampleRate], with no resampling or downmixing.
  static Uint8List pcm16ToBytes({
    required Int16List samples,
    required int sampleRate,
    required int channels,
  }) {
    final buffer = _withHeader(
      sampleRate: sampleRate,
      channels: channels,
      sampleCount: samples.length,
    );
    var offset = _headerSize;
    for (final sample in samples) {
      buffer.setInt16(offset, sample, Endian.little);
      offset += 2;
    }
    return buffer.buffer.asUint8List();
  }

  static const _headerSize = 44;

  /// A buffer holding the RIFF header of a 16-bit PCM WAVE of [sampleCount]
  /// samples in all, with room after it for those samples.
  static ByteData _withHeader({
    required int sampleRate,
    required int channels,
    required int sampleCount,
  }) {
    const bitsPerSample = 16;
    const bytesPerSample = bitsPerSample ~/ 8;
    final byteRate = sampleRate * channels * bytesPerSample;
    final blockAlign = channels * bytesPerSample;
    final dataSize = sampleCount * bytesPerSample;
    final fileSize = _headerSize + dataSize;

    final buffer = ByteData(fileSize);
    var offset = 0;

    // RIFF header
    _writeString(buffer, offset, 'RIFF');
    offset += 4;
    buffer.setUint32(offset, fileSize - 8, Endian.little);
    offset += 4;
    _writeString(buffer, offset, 'WAVE');
    offset += 4;

    // fmt chunk
    _writeString(buffer, offset, 'fmt ');
    offset += 4;
    buffer.setUint32(offset, 16, Endian.little); // chunk size
    offset += 4;
    buffer.setUint16(offset, 1, Endian.little); // PCM format
    offset += 2;
    buffer.setUint16(offset, channels, Endian.little);
    offset += 2;
    buffer.setUint32(offset, sampleRate, Endian.little);
    offset += 4;
    buffer.setUint32(offset, byteRate, Endian.little);
    offset += 4;
    buffer.setUint16(offset, blockAlign, Endian.little);
    offset += 2;
    buffer.setUint16(offset, bitsPerSample, Endian.little);
    offset += 2;

    // data chunk
    _writeString(buffer, offset, 'data');
    offset += 4;
    buffer.setUint32(offset, dataSize, Endian.little);
    return buffer;
  }

  static Future<void> write({
    required String path,
    required Float32List audio,
    required int sampleRate,
  }) async {
    final bytes = toBytes(audio: audio, sampleRate: sampleRate);
    final file = File(path);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes);
  }

  static void _writeString(ByteData buffer, int offset, String str) {
    for (var i = 0; i < str.length; i++) {
      buffer.setUint8(offset + i, str.codeUnitAt(i));
    }
  }
}
