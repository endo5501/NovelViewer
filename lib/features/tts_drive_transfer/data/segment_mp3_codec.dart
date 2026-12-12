import 'dart:ffi';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:ffi/ffi.dart';

import '../../tts/data/lame_enc_bindings.dart';
import '../../tts/data/mp3_decoder.dart';
import '../../tts/data/wav_writer.dart';

/// Encodes mono 16-bit [pcm] at [sampleRate] to a complete MP3 file.
typedef Mp3PcmEncoder =
    Uint8List Function(
      Int16List pcm, {
      required int sampleRate,
      required int bitrateKbps,
    });

/// The sample rate in a 44-byte-header PCM WAV, as `WavWriter` writes it.
int wavSampleRate(Uint8List wav) =>
    ByteData.sublistView(wav).getUint32(24, Endian.little);

/// Decodes a complete MP3 file held in memory.
typedef Mp3BytesDecoder = DecodedMp3 Function(Uint8List mp3);

/// The bitrate segments go to Drive at (design D5): the same as the MP3
/// export, since listening found no difference worth the smaller files.
const defaultSegmentBitrateKbps = 128;

const _wavHeaderSize = 44;

/// Samples an encode-then-decode through the app's LAME build puts in front
/// of the audio at [sampleRate] (design D4): LAME's encoder delay and mpglib's
/// decoder delay (576 + 529), plus the Info frame LAME writes first, which
/// decodes as one frame of silence — 1152 samples for MPEG-1 (32 kHz and up),
/// 576 for MPEG-2 / 2.5. Fixed by segment_mp3_codec_native_test.
int lameRoundTripDelay(int sampleRate) =>
    1105 + (sampleRate >= 32000 ? 1152 : 576);

/// A segment's audio as it goes to Drive.
class EncodedSegmentAudio {
  final Uint8List bytes;

  /// SHA-256 of [bytes], hex: the audio's name on Drive (design D1).
  final String sha256;

  /// Samples in the WAV that was encoded.
  final int sampleCount;

  /// Samples a decode must drop from the front to get the WAV back.
  final int encoderDelay;

  const EncodedSegmentAudio({
    required this.bytes,
    required this.sha256,
    required this.sampleCount,
    required this.encoderDelay,
  });
}

/// A segment MP3 that cannot be turned back into the WAV it came from.
class SegmentAudioDecodeException implements Exception {
  final String message;

  const SegmentAudioDecodeException(this.message);

  @override
  String toString() => 'SegmentAudioDecodeException: $message';
}

/// Turns a segment's WAV into the MP3 that goes to Drive, and an MP3 from
/// Drive back into a WAV of the original length.
class SegmentMp3Codec {
  SegmentMp3Codec({
    required Mp3PcmEncoder encode,
    required Mp3BytesDecoder decode,
    this.bitrateKbps = defaultSegmentBitrateKbps,
  }) : _encode = encode,
       _decode = decode;

  /// The codec on the app's LAME build.
  factory SegmentMp3Codec.native({
    LameEncBindings? encoder,
    Mp3Decoder? decoder,
    int bitrateKbps = defaultSegmentBitrateKbps,
  }) {
    final enc = encoder ?? LameEncBindings.open();
    final dec = decoder ?? Mp3Decoder(LameDecoderBindings.open());
    return SegmentMp3Codec(
      encode: (pcm, {required sampleRate, required bitrateKbps}) =>
          encodePcmToMp3(
            enc,
            pcm,
            sampleRate: sampleRate,
            bitrateKbps: bitrateKbps,
          ),
      decode: (mp3) => dec.decodeBytes(mp3, label: 'segment audio'),
      bitrateKbps: bitrateKbps,
    );
  }

  final Mp3PcmEncoder _encode;
  final Mp3BytesDecoder _decode;
  final int bitrateKbps;

  /// Encodes [wav] (a 44-byte header, then mono 16-bit PCM at [sampleRate]).
  EncodedSegmentAudio encode(Uint8List wav, {required int sampleRate}) {
    final pcm = wav.length <= _wavHeaderSize
        ? Int16List(0)
        : Int16List.fromList(
            Uint8List.fromList(
              wav.sublist(_wavHeaderSize),
            ).buffer.asInt16List(0, (wav.length - _wavHeaderSize) ~/ 2),
          );
    final bytes = _encode(
      pcm,
      sampleRate: sampleRate,
      bitrateKbps: bitrateKbps,
    );
    return EncodedSegmentAudio(
      bytes: bytes,
      sha256: crypto.sha256.convert(bytes).toString(),
      sampleCount: pcm.length,
      encoderDelay: lameRoundTripDelay(sampleRate),
    );
  }

  /// Decodes [mp3], drops [encoderDelay] samples from the front and keeps the
  /// next [sampleCount], as a WAV at [sampleRate]. Throws
  /// [SegmentAudioDecodeException] when the MP3 cannot hold that much, or is
  /// not mono at [sampleRate]: padding it out would play wrong audio.
  Uint8List decodeToWav(
    Uint8List mp3, {
    required int sampleRate,
    required int sampleCount,
    required int encoderDelay,
  }) {
    final DecodedMp3 decoded;
    try {
      decoded = _decode(mp3);
    } on Mp3DecodeException catch (e) {
      throw SegmentAudioDecodeException(e.toString());
    }
    if (decoded.channels != 1) {
      throw SegmentAudioDecodeException(
        'expected mono, got ${decoded.channels} channels',
      );
    }
    if (decoded.sampleRate != sampleRate) {
      throw SegmentAudioDecodeException(
        'expected $sampleRate Hz, got ${decoded.sampleRate} Hz',
      );
    }
    if (decoded.frameCount < encoderDelay + sampleCount) {
      throw SegmentAudioDecodeException(
        'decoded ${decoded.frameCount} samples, need '
        '${encoderDelay + sampleCount}',
      );
    }
    return WavWriter.pcm16ToBytes(
      samples: Int16List.sublistView(
        decoded.samples,
        encoderDelay,
        encoderDelay + sampleCount,
      ),
      sampleRate: sampleRate,
      channels: 1,
    );
  }
}

const _encodeChunkSize = 1152;
const _mp3BufSize = ((_encodeChunkSize * 5) ~/ 4) + 7200;

/// Encodes [pcm] to one complete MP3 file. The encoder holds process-wide
/// state, so callers must not run two of these at once (design D5).
Uint8List encodePcmToMp3(
  LameEncBindings bindings,
  Int16List pcm, {
  required int sampleRate,
  required int bitrateKbps,
}) {
  if (bindings.init(sampleRate, 1, bitrateKbps) != 0) {
    throw StateError('Failed to initialize the LAME encoder');
  }
  final out = BytesBuilder(copy: false);
  final mp3Buf = calloc<Uint8>(_mp3BufSize);
  final pcmBuf = calloc<Int16>(_encodeChunkSize);
  try {
    for (var start = 0; start < pcm.length; start += _encodeChunkSize) {
      final end = start + _encodeChunkSize < pcm.length
          ? start + _encodeChunkSize
          : pcm.length;
      pcmBuf.asTypedList(end - start).setRange(0, end - start, pcm, start);
      final written = bindings.encode(pcmBuf, end - start, mp3Buf, _mp3BufSize);
      if (written < 0) throw StateError('LAME encode error: $written');
      out.add(Uint8List.fromList(mp3Buf.asTypedList(written)));
    }
    final flushed = bindings.flush(mp3Buf, _mp3BufSize);
    if (flushed < 0) throw StateError('LAME flush error: $flushed');
    out.add(Uint8List.fromList(mp3Buf.asTypedList(flushed)));
    return out.takeBytes();
  } finally {
    calloc.free(pcmBuf);
    calloc.free(mp3Buf);
    bindings.close();
  }
}
