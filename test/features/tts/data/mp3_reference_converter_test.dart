import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/mp3_decoder.dart';
import 'package:novel_viewer/features/tts/data/mp3_reference_converter.dart';
import 'package:path/path.dart' as p;

/// Converts the MP3 fixtures to WAVE through the LAME library the app ships
/// (spec `mp3-reference-decoding`). Runs where that library has been built.
void main() {
  final libraryPath = switch (Platform.operatingSystem) {
    'macos' => p.join('macos', 'Frameworks', 'liblame_enc_ffi.dylib'),
    'windows' => p.join(
      'build',
      'windows',
      'x64',
      'runner',
      'Release',
      'lame_enc_ffi.dll',
    ),
    _ => null,
  };
  final skip = libraryPath == null || !File(libraryPath).existsSync()
      ? 'The LAME library is not built here'
      : null;

  late Directory tempDir;
  late Mp3ReferenceConverter converter;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('mp3_reference_converter');
    if (skip != null) return;
    converter = Mp3ReferenceConverter(
      tempDir: tempDir.path,
      openDecoder: () => Mp3Decoder(
        LameDecoderBindings(
          DynamicLibrary.open(File(libraryPath!).absolute.path),
        ),
      ),
    );
  });

  tearDown(() => tempDir.deleteSync(recursive: true));

  String fixture(String name) => p.join('test', 'fixtures', 'mp3', name);

  test('writes a stereo MP3 as a 16-bit PCM WAVE at its own rate', () {
    final wavPath = converter.toWav(fixture('stereo_44k.mp3'));

    expect(p.dirname(wavPath), tempDir.path);
    expect(p.extension(wavPath), '.wav');
    final bytes = File(wavPath).readAsBytesSync();
    final header = ByteData.sublistView(bytes);
    expect(String.fromCharCodes(bytes.sublist(8, 12)), 'WAVE');
    expect(header.getUint16(20, Endian.little), 1);
    expect(header.getUint16(22, Endian.little), 2);
    expect(header.getUint32(24, Endian.little), 44100);
    expect(header.getUint16(34, Endian.little), 16);
  }, skip: skip);

  test('names each conversion apart', () {
    final first = converter.toWav(fixture('mono_24k.mp3'));
    final second = converter.toWav(fixture('mono_24k.mp3'));
    expect(first, isNot(second));
    expect(p.basename(first), startsWith('irodori-ref-'));
  }, skip: skip);

  test('converters sharing a directory name their files apart', () {
    // Each worker has its own converter, and they share the app's temporary
    // directory.
    final other = Mp3ReferenceConverter(
      tempDir: tempDir.path,
      openDecoder: () => Mp3Decoder(
        LameDecoderBindings(
          DynamicLibrary.open(File(libraryPath!).absolute.path),
        ),
      ),
    );
    final first = converter.toWav(fixture('mono_24k.mp3'));
    final second = other.toWav(fixture('mono_24k.mp3'));
    expect(first, isNot(second));
  }, skip: skip);

  test('a file that is not MP3 fails and leaves no WAVE behind', () {
    expect(
      () => converter.toWav(fixture('not_mp3.mp3')),
      throwsA(isA<Mp3DecodeException>()),
    );
    expect(tempDir.listSync(), isEmpty);
  }, skip: skip);

  test('the decoder is opened only when a file is converted', () {
    var opened = 0;
    final lazy = Mp3ReferenceConverter(
      tempDir: tempDir.path,
      openDecoder: () {
        opened++;
        throw const Mp3DecoderUnavailableException(
          'lame_enc_ffi.framework/lame_enc_ffi',
          'scripts/build_lame_ios.sh',
        );
      },
    );
    expect(opened, 0);
    expect(
      () => lazy.toWav(fixture('mono_24k.mp3')),
      throwsA(
        isA<Mp3DecoderUnavailableException>().having(
          (e) => e.toString(),
          'message',
          allOf(contains('lame_enc_ffi'), contains('build_lame_ios.sh')),
        ),
      ),
    );
    expect(opened, 1);
  });
}
