import 'dart:ffi';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/mp3_decoder.dart';
import 'package:path/path.dart' as p;

/// Decodes the fixtures in test/fixtures/mp3 through the LAME library the app
/// ships (spec `mp3-reference-decoding`). Runs where that library has been
/// built: `scripts/build_lame_macos.sh` on macOS,
/// `scripts/build_lame_windows.bat` on Windows.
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
      ? 'The LAME library is not built here; run scripts/build_lame_macos.sh '
            'or scripts\\build_lame_windows.bat'
      : null;

  group('LameDecoderBindings.libraryNameFor', () {
    test('names the library on each platform', () {
      expect(
        LameDecoderBindings.libraryNameFor('ios'),
        'lame_enc_ffi.framework/lame_enc_ffi',
      );
      expect(
        LameDecoderBindings.libraryNameFor('macos'),
        'liblame_enc_ffi.dylib',
      );
      expect(LameDecoderBindings.libraryNameFor('windows'), 'lame_enc_ffi.dll');
    });

    test('a platform without a build is unsupported', () {
      expect(
        () => LameDecoderBindings.libraryNameFor('linux'),
        throwsA(isA<UnsupportedError>()),
      );
    });
  });

  group('LameDecoderBindings.openLibrary', () {
    for (final (os, script) in [
      ('ios', 'scripts/build_lame_ios.sh'),
      ('macos', 'scripts/build_lame_macos.sh'),
      ('windows', r'scripts\build_lame_windows.bat'),
    ]) {
      test('a missing library on $os names it and $script', () {
        expect(
          () => LameDecoderBindings.openLibrary(
            'missing_lame_enc_ffi',
            operatingSystem: os,
          ),
          throwsA(
            isA<Mp3DecoderUnavailableException>().having(
              (e) => e.toString(),
              'message',
              allOf(contains('missing_lame_enc_ffi'), contains(script)),
            ),
          ),
        );
      });
    }
  });

  group('LameDecoderBindings.bind', () {
    test('a library without the decoder names the script that builds it', () {
      // A LAME library built before the decoder was added opens but lacks
      // its functions.
      expect(
        () => LameDecoderBindings.bind(
          DynamicLibrary.open('/usr/lib/libz.1.dylib'),
          name: 'liblame_enc_ffi.dylib',
          operatingSystem: 'macos',
        ),
        throwsA(
          isA<Mp3DecoderUnavailableException>().having(
            (e) => e.toString(),
            'message',
            allOf(
              contains('liblame_enc_ffi.dylib'),
              contains('scripts/build_lame_macos.sh'),
            ),
          ),
        ),
      );
    }, skip: Platform.isMacOS ? null : 'uses a macOS system library');
  });

  late Mp3Decoder decoder;
  setUpAll(() {
    if (skip != null) return;
    decoder = Mp3Decoder(
      LameDecoderBindings(
        DynamicLibrary.open(File(libraryPath!).absolute.path),
      ),
    );
  });

  String fixture(String name) => p.join('test', 'fixtures', 'mp3', name);

  // An MP3 carries the encoder's delay and padding, at most a frame or two of
  // 1,152 samples, on top of the audio's own length.
  const frameTolerance = 2 * 1152;

  group('Mp3Decoder', () {
    test('decodes a mono MP3', () {
      final decoded = decoder.decodeFile(fixture('mono_24k.mp3'));
      expect(decoded.sampleRate, 24000);
      expect(decoded.channels, 1);
      expect(decoded.frameCount, closeTo(72000, frameTolerance));
      expect(decoded.samples.length, decoded.frameCount);
    }, skip: skip);

    test('decodes a stereo MP3 with its channels interleaved', () {
      final decoded = decoder.decodeFile(fixture('stereo_44k.mp3'));
      expect(decoded.sampleRate, 44100);
      expect(decoded.channels, 2);
      expect(decoded.frameCount, closeTo(132300, frameTolerance));
      expect(decoded.samples.length, decoded.frameCount * 2);
      // 440 Hz on the left and 660 Hz on the right: the two channels differ.
      var differing = 0;
      for (var i = 0; i < decoded.samples.length; i += 2) {
        if (decoded.samples[i] != decoded.samples[i + 1]) differing++;
      }
      expect(differing, greaterThan(decoded.frameCount ~/ 2));
    }, skip: skip);

    test('skips a leading ID3v2 tag holding a cover image', () {
      final plain = decoder.decodeFile(fixture('mono_24k.mp3'));
      final tagged = decoder.decodeFile(fixture('mono_24k_id3v2_cover.mp3'));
      expect(tagged.sampleRate, plain.sampleRate);
      expect(tagged.channels, plain.channels);
      expect(tagged.frameCount, plain.frameCount);
    }, skip: skip);

    test('does not read a trailing ID3v1 tag as audio', () {
      final plain = decoder.decodeFile(fixture('mono_24k.mp3'));
      final tagged = decoder.decodeFile(fixture('mono_24k_id3v1.mp3'));
      expect(tagged.frameCount, plain.frameCount);
    }, skip: skip);

    test('decodes a VBR MP3 with a Xing header', () {
      final decoded = decoder.decodeFile(fixture('vbr_24k.mp3'));
      expect(decoded.sampleRate, 24000);
      expect(decoded.channels, 1);
      expect(decoded.frameCount, closeTo(72000, frameTolerance));
    }, skip: skip);

    test('decodes a short VBR MP3 given to the decoder at once', () {
      // mpglib returns 0 without decoding when it skips the Xing frame and
      // when it parses the first header, so the frames are only reached by
      // asking again after all input is given.
      final decoded = decoder.decodeFile(fixture('short_vbr_24k.mp3'));
      expect(decoded.sampleRate, 24000);
      expect(decoded.frameCount, closeTo(7200, frameTolerance));
    }, skip: skip);

    test('decodes a file whose path has Japanese in it', () {
      final dir = Directory.systemTemp.createTempSync('mp3_decoder_test');
      addTearDown(() => dir.deleteSync(recursive: true));
      final copy = File(p.join(dir.path, '参照音声.mp3'));
      File(fixture('mono_24k.mp3')).copySync(copy.path);
      expect(decoder.decodeFile(copy.path).sampleRate, 24000);
    }, skip: skip);

    test('a file that is not MP3 fails with its name and the reason', () {
      expect(
        () => decoder.decodeFile(fixture('not_mp3.mp3')),
        throwsA(
          isA<Mp3DecodeException>()
              .having((e) => e.toString(), 'message', contains('not_mp3.mp3'))
              .having((e) => e.toString(), 'message', contains('no MP3 frame')),
        ),
      );
    }, skip: skip);

    test('an empty file fails with its name', () {
      expect(
        () => decoder.decodeFile(fixture('empty.mp3')),
        throwsA(
          isA<Mp3DecodeException>().having(
            (e) => e.toString(),
            'message',
            contains('empty.mp3'),
          ),
        ),
      );
    }, skip: skip);

    test('a missing file fails with its name', () {
      expect(
        () => decoder.decodeFile(fixture('missing.mp3')),
        throwsA(
          isA<Mp3DecodeException>().having(
            (e) => e.toString(),
            'message',
            contains('missing.mp3'),
          ),
        ),
      );
    }, skip: skip);
  });
}
