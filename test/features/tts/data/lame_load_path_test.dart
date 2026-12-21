import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Drift guard: the LAME encoder is loaded only by an MP3 export and by the
/// per-segment MP3 codec of the TTS audio Drive transfer. An export is
/// started only from the controls bar's export button, which is absent where
/// export is unsupported (spec tts-audio-export). The transfer codec also
/// runs on iOS, where the encoder ships in lame_enc_ffi.xcframework
/// (design D5 of tts-audio-drive-transfer).
///
/// Opening the library or starting an export from anywhere else would bypass
/// those gates; this test fails if either appears elsewhere in lib/.
void main() {
  List<String> filesContaining(String needle) => [
    for (final file in Directory('lib').listSync(recursive: true))
      if (file is File &&
          file.path.endsWith('.dart') &&
          file.readAsStringSync().contains(needle))
        file.path.replaceAll(r'\', '/'),
  ]..sort();

  test('only the export service and the segment codec open the LAME '
      'library', () {
    // lame_enc_bindings.dart is where the factory is declared.
    expect(
      filesContaining(
        'LameEncBindings.open(',
      ).where((f) => !f.endsWith('lame_enc_bindings.dart')).toList(),
      [
        'lib/features/tts/data/tts_audio_export_service.dart',
        'lib/features/tts_drive_transfer/data/segment_mp3_codec.dart',
      ],
    );
  });

  test('only the controls bar starts an MP3 export', () {
    expect(
      filesContaining(
        'exportEpisodeToMp3(',
      ).where((f) => !f.endsWith('tts_export_providers.dart')).toList(),
      ['lib/features/text_viewer/presentation/widgets/tts_controls_bar.dart'],
    );
    expect(
      // Without the parenthesis, so passing the function as a value counts too.
      filesContaining(
        'exportToMp3WithProgress',
      ).where((f) => !f.endsWith('tts_audio_export_service.dart')).toList(),
      ['lib/features/tts/providers/tts_export_providers.dart'],
    );
  });
}
