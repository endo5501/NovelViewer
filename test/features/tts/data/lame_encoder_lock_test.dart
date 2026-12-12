import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/lame_encoder_lock.dart';

void main() {
  test('runs one body at a time, in the order they asked', () async {
    final lock = LameEncoderLock();
    final events = <String>[];
    final firstGate = Completer<void>();

    final first = lock.run(() async {
      events.add('first start');
      await firstGate.future;
      events.add('first end');
    });
    final second = lock.run(() async => events.add('second'));
    await Future<void>.delayed(Duration.zero);

    expect(events, ['first start']);
    firstGate.complete();
    await Future.wait([first, second]);
    expect(events, ['first start', 'first end', 'second']);
  });

  test('a body that fails still lets the next one run', () async {
    final lock = LameEncoderLock();

    await expectLater(
      lock.run<void>(() async => throw StateError('boom')),
      throwsStateError,
    );
    expect(await lock.run(() async => 7), 7);
  });
}
