import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:novel_viewer/features/file_browser/providers/file_browser_providers.dart';
import 'package:novel_viewer/features/tts/providers/models_directory_provider.dart';

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('models_directory_test_');
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('modelsDirectoryPathProvider', () {
    test('returns parent of library path + models', () {
      final container = ProviderContainer(
        overrides: [
          libraryPathProvider.overrideWithValue('${tempDir.path}/NovelViewer'),
        ],
      );
      addTearDown(container.dispose);

      final modelsPath = container.read(modelsDirectoryPathProvider);
      expect(modelsPath, p.join(tempDir.path, 'models'));
    });

    test('returns null when library path is null', () {
      final container = ProviderContainer(
        overrides: [libraryPathProvider.overrideWithValue(null)],
      );
      addTearDown(container.dispose);

      final modelsPath = container.read(modelsDirectoryPathProvider);
      expect(modelsPath, isNull);
    });
  });
}
