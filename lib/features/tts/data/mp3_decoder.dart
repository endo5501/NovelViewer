import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;

/// Thrown when a file cannot be decoded as MP3. Names the file and the reason.
class Mp3DecodeException implements Exception {
  const Mp3DecodeException(this.path, this.reason);

  final String path;
  final String reason;

  @override
  String toString() =>
      'Mp3DecodeException: ${p.basename(path)} could not be decoded: $reason';
}

/// Thrown when the library holding the MP3 decoder cannot be opened, or is
/// older than the decoder. Names the library and the script that builds it.
class Mp3DecoderUnavailableException implements Exception {
  const Mp3DecoderUnavailableException(this.libraryName, this.buildScript);

  final String libraryName;
  final String buildScript;

  @override
  String toString() =>
      'Mp3DecoderUnavailableException: $libraryName is missing or out of '
      'date. '
      'Build it with $buildScript, then rebuild the app.';
}

/// PCM decoded from an MP3: 16-bit samples, channels interleaved.
class DecodedMp3 {
  const DecodedMp3({
    required this.sampleRate,
    required this.channels,
    required this.samples,
  });

  final int sampleRate;

  /// 1 or 2.
  final int channels;

  final Int16List samples;

  /// Samples per channel.
  int get frameCount => samples.length ~/ channels;
}

typedef _DecodeC =
    Int32 Function(
      Pointer<Uint8> mp3,
      Size mp3Size,
      Pointer<Pointer<Int16>> pcm,
      Pointer<Size> numFrames,
      Pointer<Int32> sampleRate,
      Pointer<Int32> numChannels,
      Pointer<Char> error,
      Size errorSize,
    );
typedef _DecodeDart =
    int Function(
      Pointer<Uint8> mp3,
      int mp3Size,
      Pointer<Pointer<Int16>> pcm,
      Pointer<Size> numFrames,
      Pointer<Int32> sampleRate,
      Pointer<Int32> numChannels,
      Pointer<Char> error,
      int errorSize,
    );
typedef _FreePcmC = Void Function(Pointer<Int16>);
typedef _FreePcmDart = void Function(Pointer<Int16>);

/// The MP3 decoder in the app's LAME library (`lame_enc_ffi`), which the
/// export's encoder shares. A separate class from [LameEncBindings] so that
/// decoding never touches the encoder's global state.
class LameDecoderBindings {
  LameDecoderBindings(DynamicLibrary library)
    : _decode = library.lookupFunction<_DecodeC, _DecodeDart>(
        'lame_enc_decode_mp3',
      ),
      _freePcm = library.lookupFunction<_FreePcmC, _FreePcmDart>(
        'lame_enc_free_pcm',
      );

  /// Opens the LAME library this build ships.
  factory LameDecoderBindings.open() {
    final os = Platform.operatingSystem;
    final name = libraryNameFor(os);
    return bind(
      openLibrary(name, operatingSystem: os),
      name: name,
      operatingSystem: os,
    );
  }

  /// Looks the decoder up in [library], opened as [name]. Throws
  /// [Mp3DecoderUnavailableException] when it is not there: a library built
  /// before the decoder was added opens, but lacks it.
  static LameDecoderBindings bind(
    DynamicLibrary library, {
    required String name,
    required String operatingSystem,
  }) {
    try {
      return LameDecoderBindings(library);
    } on ArgumentError {
      throw Mp3DecoderUnavailableException(
        name,
        _buildScriptFor(operatingSystem),
      );
    }
  }

  /// Opens [name], or throws [Mp3DecoderUnavailableException] naming it and
  /// the script that builds it on [operatingSystem]. On iOS the framework is
  /// built separately and kept out of Git, so a build without it is a real
  /// case; WAVE references keep working there.
  static DynamicLibrary openLibrary(
    String name, {
    required String operatingSystem,
  }) {
    try {
      return DynamicLibrary.open(name);
    } on ArgumentError {
      throw Mp3DecoderUnavailableException(
        name,
        _buildScriptFor(operatingSystem),
      );
    }
  }

  /// The name [DynamicLibrary.open] takes on [operatingSystem] (a
  /// `Platform.operatingSystem` value).
  static String libraryNameFor(String operatingSystem) =>
      switch (operatingSystem) {
        'ios' => 'lame_enc_ffi.framework/lame_enc_ffi',
        'macos' => 'liblame_enc_ffi.dylib',
        'windows' => 'lame_enc_ffi.dll',
        _ => throw UnsupportedError(
          'No MP3 decoder library is built for $operatingSystem',
        ),
      };

  static String _buildScriptFor(String operatingSystem) =>
      switch (operatingSystem) {
        'windows' => r'scripts\build_lame_windows.bat',
        _ => 'scripts/build_lame_$operatingSystem.sh',
      };

  final _DecodeDart _decode;
  final _FreePcmDart _freePcm;
}

/// Decodes MP3 files to PCM (spec `mp3-reference-decoding`).
class Mp3Decoder {
  Mp3Decoder(this._bindings);

  final LameDecoderBindings _bindings;

  static const _errorSize = 256;

  /// Reads [path] and decodes it. The bytes are read here rather than in C so
  /// that a path with non-ASCII characters opens on Windows too.
  DecodedMp3 decodeFile(String path) {
    final Uint8List bytes;
    try {
      bytes = File(path).readAsBytesSync();
    } on FileSystemException catch (e) {
      throw Mp3DecodeException(path, e.message);
    }
    if (bytes.isEmpty) throw Mp3DecodeException(path, 'the file is empty');
    return _decode(path, bytes);
  }

  /// Decodes an MP3 held in memory. [label] names it in a failure, where
  /// [decodeFile] names the file.
  DecodedMp3 decodeBytes(Uint8List bytes, {required String label}) {
    if (bytes.isEmpty) throw Mp3DecodeException(label, 'the data is empty');
    return _decode(label, bytes);
  }

  DecodedMp3 _decode(String path, Uint8List bytes) {
    return using((arena) {
      final input = arena<Uint8>(bytes.length);
      input.asTypedList(bytes.length).setAll(0, bytes);
      final pcm = arena<Pointer<Int16>>();
      final numFrames = arena<Size>();
      final sampleRate = arena<Int32>();
      final numChannels = arena<Int32>();
      final error = arena<Char>(_errorSize);

      final status = _bindings._decode(
        input,
        bytes.length,
        pcm,
        numFrames,
        sampleRate,
        numChannels,
        error,
        _errorSize,
      );
      if (status != 0) {
        throw Mp3DecodeException(path, error.cast<Utf8>().toDartString());
      }
      try {
        final channels = numChannels.value;
        final samples = Int16List.fromList(
          pcm.value.asTypedList(numFrames.value * channels),
        );
        return DecodedMp3(
          sampleRate: sampleRate.value,
          channels: channels,
          samples: samples,
        );
      } finally {
        _bindings._freePcm(pcm.value);
      }
    });
  }
}
