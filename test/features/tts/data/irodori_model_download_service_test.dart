import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:novel_viewer/features/tts/data/irodori_model_download_service.dart';
import 'package:novel_viewer/features/tts/data/irodori_model.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('irodori_model_test_');
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  /// Fake payload the mock clients below serve for the model.
  final payload = 'fake ${IrodoriModel.fileName}'.codeUnits;

  http.Client okClient({List<String>? requestedUrls}) =>
      MockClient.streaming((request, _) async {
        requestedUrls?.add(request.url.toString());
        return http.StreamedResponse(
          Stream.value(payload),
          200,
          contentLength: payload.length,
        );
      });

  /// A service that expects [payload] instead of the real 1.76 GB.
  IrodoriModelDownloadService serviceWith({
    http.Client? client,
    int? expectedSize,
    String? expectedSha256,
    Future<String> Function(String path)? hashFile,
  }) => IrodoriModelDownloadService(
    client: client ?? okClient(),
    expectedSize: expectedSize ?? payload.length,
    expectedSha256: expectedSha256 ?? sha256.convert(payload).toString(),
    hashFile: hashFile,
  );

  String modelsDir() => p.join(tempDir.path, 'models');

  Directory modelDirectory() =>
      Directory(p.join(modelsDir(), IrodoriModel.dirName));

  File modelFile() =>
      File(p.join(modelDirectory().path, IrodoriModel.fileName));

  File strayFile(String name) {
    modelDirectory().createSync(recursive: true);
    return File(p.join(modelDirectory().path, name))
      ..writeAsBytesSync([1, 2, 3]);
  }

  group('downloadModel', () {
    test('fetches the pinned file and places nothing beside it', () async {
      final urls = <String>[];
      final service = serviceWith(client: okClient(requestedUrls: urls));

      await service.downloadModel(modelsDir());

      expect(
        urls.single,
        'https://huggingface.co/sakasegawa/'
        'Irodori-TTS-v5-Small-PDD-4step-GGUF/'
        'resolve/555e378bc9b97d75ea17888bfc2c03dcd256d479/'
        'Irodori-TTS-1.3B-PDD-4step-v5-Q8_0.gguf',
      );
      expect(service.isModelDownloaded(modelsDir()), isTrue);
      // No sibling directories: the GGUF embeds spec, config and tokenizer.
      expect(
        [
          for (final e in Directory(modelsDir()).listSync(recursive: true))
            p.relative(e.path, from: modelsDir()),
        ],
        unorderedEquals([
          'Irodori-TTS-v5-Small-PDD-4step-GGUF',
          p.join(
            'Irodori-TTS-v5-Small-PDD-4step-GGUF',
            'Irodori-TTS-1.3B-PDD-4step-v5-Q8_0.gguf',
          ),
        ]),
      );
    });

    test('expects the pinned size and hash by default', () async {
      expect(IrodoriModel.fileSize, 1759757216);
      expect(
        IrodoriModel.sha256,
        '33b87bec3b9bcc7d777b7ecdaebd2b987584883098e119949f9aaf40cb3ad25d',
      );
      final service = IrodoriModelDownloadService(client: okClient());

      await expectLater(
        service.downloadModel(modelsDir()),
        throwsA(
          isA<IrodoriDownloadSizeMismatchException>().having(
            (e) => e.expectedSize,
            'expected size',
            1759757216,
          ),
        ),
      );
    });

    test('removes a .gguf of another name', () async {
      final stale = strayFile('Irodori-TTS-1.3B-PDD-4step-v5-Q4_K.gguf');

      await serviceWith().downloadModel(modelsDir());

      expect(stale.existsSync(), isFalse);
      expect(modelFile().existsSync(), isTrue);
    });

    test('removes a .gguf of another name beside a complete model, without '
        'fetching again', () async {
      final urls = <String>[];
      final service = serviceWith(client: okClient(requestedUrls: urls));
      await service.downloadModel(modelsDir());
      final stale = strayFile('Irodori-TTS-1.3B-PDD-4step-v5-Q4_K.gguf');

      await service.downloadModel(modelsDir());

      expect(stale.existsSync(), isFalse);
      expect(modelFile().existsSync(), isTrue);
      expect(urls, hasLength(1));
    });

    test('leaves the directory of a retired model alone', () async {
      final retired =
          File(
              p.join(
                modelsDir(),
                'Irodori-TTS-v4-Small-GGUF',
                'irodori-tts-v4-small-f16.gguf',
              ),
            )
            ..createSync(recursive: true)
            ..writeAsBytesSync([1, 2, 3]);

      await serviceWith().downloadModel(modelsDir());

      expect(retired.readAsBytesSync(), [1, 2, 3]);
    });

    test('removes a stray .part left by a killed process', () async {
      final orphan = strayFile('${IrodoriModel.fileName}.part');

      await serviceWith().downloadModel(modelsDir());

      expect(orphan.existsSync(), isFalse);
    });

    test('a hash mismatch deletes the file and throws', () async {
      final service = serviceWith(expectedSha256: '0' * 64);

      await expectLater(
        service.downloadModel(modelsDir()),
        throwsA(isA<IrodoriDownloadHashMismatchException>()),
      );
      expect(modelDirectory().listSync(), isEmpty);
      expect(service.isModelDownloaded(modelsDir()), isFalse);
    });

    test('a size mismatch deletes the file and throws, unhashed', () async {
      var hashed = false;
      final service = serviceWith(
        expectedSize: 1,
        hashFile: (_) async {
          hashed = true;
          return '';
        },
      );

      await expectLater(
        service.downloadModel(modelsDir()),
        throwsA(isA<IrodoriDownloadSizeMismatchException>()),
      );
      expect(modelDirectory().listSync(), isEmpty);
      expect(hashed, isFalse);
    });

    test('the file takes its final name only once its hash matched', () async {
      // A check cut short (the app killed while hashing 1.8 GB) must not
      // leave a file the size check alone would take as downloaded.
      bool? finalExistedWhileHashing;
      final service = serviceWith(
        hashFile: (path) async {
          finalExistedWhileHashing = modelFile().existsSync();
          return sha256.convert(File(path).readAsBytesSync()).toString();
        },
      );

      await service.downloadModel(modelsDir());

      expect(finalExistedWhileHashing, isFalse);
      expect(modelFile().existsSync(), isTrue);
    });

    test('a file left unverified by an interrupted check is fetched '
        'again', () async {
      final stale = strayFile('${IrodoriModel.fileName}.unverified')
        ..writeAsBytesSync(payload);
      final urls = <String>[];
      final service = serviceWith(client: okClient(requestedUrls: urls));

      expect(service.isModelDownloaded(modelsDir()), isFalse);
      await service.downloadModel(modelsDir());

      expect(urls, hasLength(1));
      expect(stale.existsSync(), isFalse);
      expect(service.isModelDownloaded(modelsDir()), isTrue);
    });

    test('cancel stops the transfer and leaves nothing that reads as '
        'complete', () async {
      late IrodoriModelDownloadService service;
      final controller = StreamController<List<int>>();
      service = serviceWith(
        client: MockClient.streaming((request, _) async {
          service.cancel();
          unawaited(
            Future(() async {
              controller.add([1, 2, 3]);
              await controller.close();
            }),
          );
          return http.StreamedResponse(
            controller.stream,
            200,
            contentLength: 3,
          );
        }),
      );

      await expectLater(
        service.downloadModel(modelsDir()),
        throwsA(isA<IrodoriDownloadCancelledException>()),
      );
      expect(service.isModelDownloaded(modelsDir()), isFalse);
    });

    test('cancel while the hash is checked discards the file', () async {
      late IrodoriModelDownloadService service;
      service = serviceWith(
        hashFile: (path) async {
          service.cancel();
          return sha256.convert(File(path).readAsBytesSync()).toString();
        },
      );

      await expectLater(
        service.downloadModel(modelsDir()),
        throwsA(isA<IrodoriDownloadCancelledException>()),
      );
      expect(modelDirectory().listSync(), isEmpty);
    });

    test('reports progress under the file name', () async {
      final seen = <String>[];

      await serviceWith().downloadModel(
        modelsDir(),
        onProgress: (fileName, _) => seen.add(fileName),
      );

      expect(seen.toSet(), {IrodoriModel.fileName});
    });
  });

  group('isModelDownloaded', () {
    test('is false before any download', () {
      expect(serviceWith().isModelDownloaded(modelsDir()), isFalse);
    });

    test('is false for a file of another size', () {
      strayFile(IrodoriModel.fileName);
      expect(serviceWith().isModelDownloaded(modelsDir()), isFalse);
    });
  });

  group('legacy safetensors assets', () {
    void createLegacy(String modelsDir, {int bytesPerFile = 10}) {
      for (final entry in {
        'Irodori-TTS-600M-v3-VoiceDesign': 'model.safetensors',
        'llm-jp-3-150m': 'tokenizer.json',
        'Semantic-DACVAE-Japanese-32dim': 'weights.safetensors',
      }.entries) {
        final dir = Directory(p.join(modelsDir, entry.key))
          ..createSync(recursive: true);
        File(
          p.join(dir.path, entry.value),
        ).writeAsBytesSync(List.filled(bytesPerFile, 0));
      }
    }

    test('detects the three legacy directories', () {
      final service = serviceWith();
      expect(service.hasLegacyAssets(modelsDir()), isFalse);

      createLegacy(modelsDir());
      expect(service.hasLegacyAssets(modelsDir()), isTrue);
    });

    test('reports the reclaimable byte total', () {
      createLegacy(modelsDir(), bytesPerFile: 100);
      final service = serviceWith();
      expect(service.legacyAssetBytes(modelsDir()), 300);
    });

    test('deleting removes the legacy dirs and spares the new GGUF', () async {
      final service = serviceWith();
      await service.downloadModel(modelsDir());
      createLegacy(modelsDir());

      await service.deleteLegacyAssets(modelsDir());

      expect(service.hasLegacyAssets(modelsDir()), isFalse);
      expect(
        modelFile().existsSync(),
        isTrue,
        reason: 'the new single-file model must survive the cleanup',
      );
    });

    test(
      'a completed download does not delete legacy assets on its own',
      () async {
        // Deleting 2.9 GB is not reversible, so it stays an explicit user action.
        createLegacy(modelsDir());
        final service = serviceWith();

        await service.downloadModel(modelsDir());

        expect(service.hasLegacyAssets(modelsDir()), isTrue);
      },
    );

    test('legacy assets alone do not make the model read as downloaded', () {
      createLegacy(modelsDir());
      final service = serviceWith();
      expect(service.isModelDownloaded(modelsDir()), isFalse);
    });
  });
}
