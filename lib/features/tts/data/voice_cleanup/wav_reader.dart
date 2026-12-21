import 'dart:convert';
import 'dart:typed_data';

import 'reference_audio.dart';

const _formatPcm = 1;
const _formatFloat = 3;
const _formatExtensible = 0xFFFE;

/// The fixed part of the sub-format GUID after its two-byte format code:
/// `xxxx0000-0000-0010-8000-00AA00389B71`.
const _guidTail = [
  0x00, 0x00, 0x00, 0x00, 0x10, 0x00, 0x80, 0x00, //
  0x00, 0xAA, 0x00, 0x38, 0x9B, 0x71,
];

/// Reads a WAVE file of 16-bit or 24-bit PCM or 32-bit IEEE float, plain or
/// in `WAVE_FORMAT_EXTENSIBLE`, and mixes its channels to mono at its own
/// sample rate.
///
/// Throws [UnsupportedReferenceAudioException] naming [fileName] for any
/// other file.
MonoAudio readWav(Uint8List bytes, {required String fileName}) {
  Never refuse(String reason) =>
      throw UnsupportedReferenceAudioException(fileName, reason);

  final view = ByteData.sublistView(bytes);
  String idAt(int offset) =>
      ascii.decode(bytes.sublist(offset, offset + 4), allowInvalid: true);

  if (bytes.length < 12 || idAt(0) != 'RIFF' || idAt(8) != 'WAVE') {
    refuse('not a WAVE file');
  }

  int? format, channels, sampleRate, bits;
  int? dataStart, dataLength;
  var at = 12;
  while (at + 8 <= bytes.length) {
    final id = idAt(at);
    final size = view.getUint32(at + 4, Endian.little);
    final body = at + 8;
    if (id == 'fmt ') {
      if (size < 16 || body + size > bytes.length) refuse('broken fmt chunk');
      format = view.getUint16(body, Endian.little);
      channels = view.getUint16(body + 2, Endian.little);
      sampleRate = view.getUint32(body + 4, Endian.little);
      bits = view.getUint16(body + 14, Endian.little);
      if (format == _formatExtensible) {
        if (size < 40) refuse('broken WAVE_FORMAT_EXTENSIBLE chunk');
        for (var i = 0; i < _guidTail.length; i++) {
          if (bytes[body + 26 + i] != _guidTail[i]) {
            refuse('WAVE_FORMAT_EXTENSIBLE sub-format is not PCM or float');
          }
        }
        format = view.getUint16(body + 24, Endian.little);
      }
    } else if (id == 'data') {
      dataStart = body;
      // A writer that streamed the file may leave the size too large.
      dataLength = size > bytes.length - body ? bytes.length - body : size;
      break;
    }
    at = body + size + (size.isOdd ? 1 : 0);
  }

  if (format == null ||
      channels == null ||
      sampleRate == null ||
      bits == null) {
    refuse('no fmt chunk');
  }
  if (dataStart == null || dataLength == null) refuse('no data chunk');
  if (channels < 1) refuse('no channels');
  if (sampleRate < 1) refuse('no sample rate');

  final double Function(int offset) read;
  switch ((format, bits)) {
    case (_formatPcm, 16):
      read = (o) => view.getInt16(o, Endian.little) / 32768.0;
    case (_formatPcm, 24):
      read = (o) {
        var v = bytes[o] | (bytes[o + 1] << 8) | (bytes[o + 2] << 16);
        if (v & 0x800000 != 0) v -= 0x1000000;
        return v / 8388608.0;
      };
    case (_formatFloat, 32):
      read = (o) => view.getFloat32(o, Endian.little);
    case (_formatPcm, final b):
      refuse('$b-bit PCM is not supported; use 16-bit, 24-bit or 32-bit float');
    case (_formatFloat, final b):
      refuse('$b-bit float is not supported; use 32-bit float');
    case (final f, _):
      refuse('format code $f is not supported; use PCM or IEEE float');
  }

  final bytesPerSample = bits ~/ 8;
  final frameSize = bytesPerSample * channels;
  final frames = dataLength ~/ frameSize;
  if (frames == 0) refuse('no audio in the data chunk');
  final samples = Float32List(frames);
  for (var f = 0; f < frames; f++) {
    var sum = 0.0;
    final base = dataStart + f * frameSize;
    for (var c = 0; c < channels; c++) {
      sum += read(base + c * bytesPerSample);
    }
    samples[f] = sum / channels;
  }
  return MonoAudio(samples: samples, sampleRate: sampleRate);
}
