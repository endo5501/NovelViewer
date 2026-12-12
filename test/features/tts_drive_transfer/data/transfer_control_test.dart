import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts_drive_transfer/data/transfer_control.dart';

void main() {
  group('TransferCancelToken', () {
    test('throws once cancelled', () {
      final token = TransferCancelToken();

      token.throwIfCancelled();
      token.cancel();

      expect(token.isCancelled, isTrue);
      expect(
        token.throwIfCancelled,
        throwsA(isA<TransferCancelledException>()),
      );
    });
  });

  group('runLimited', () {
    test('runs at most the given number of tasks at once', () async {
      var running = 0;
      var peak = 0;

      final results = await runLimited<int, int>(List.generate(20, (i) => i), (
        i,
      ) async {
        running++;
        peak = running > peak ? running : peak;
        await Future<void>.delayed(const Duration(milliseconds: 2));
        running--;
        return i * 2;
      }, concurrency: 4);

      expect(peak, 4);
      expect(results, List.generate(20, (i) => i * 2));
    });

    test('starts no task after a cancel and reports it', () async {
      final token = TransferCancelToken();
      final started = <int>[];
      final gate = Completer<void>();

      final run = runLimited<int, void>(
        List.generate(10, (i) => i),
        (i) async {
          started.add(i);
          await gate.future;
        },
        concurrency: 4,
        cancel: token,
      );
      await Future<void>.delayed(Duration.zero);
      token.cancel();
      gate.complete();

      await expectLater(run, throwsA(isA<TransferCancelledException>()));
      expect(started, [0, 1, 2, 3]);
    });

    test('stops starting tasks after one fails and rethrows it', () async {
      final started = <int>[];

      await expectLater(
        runLimited<int, void>(List.generate(10, (i) => i), (i) async {
          started.add(i);
          await Future<void>.delayed(Duration.zero);
          if (i == 1) throw StateError('upload failed');
        }, concurrency: 2),
        throwsA(isA<StateError>()),
      );
      expect(started.length, lessThan(10));
    });

    test('an empty list finishes at once', () async {
      expect(await runLimited<int, int>([], (i) async => i), isEmpty);
    });
  });
}
