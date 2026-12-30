import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'scripted_tts_isolate.dart';

void main() {
  /// Runs [body] and answers the timers it asked for that wait at all.
  Future<List<Duration>> sleepsOf(Future<void> Function() body) async {
    final sleeps = <Duration>[];
    await runZoned(
      body,
      zoneSpecification: ZoneSpecification(
        createTimer: (self, parent, zone, duration, f) {
          if (duration > Duration.zero) sleeps.add(duration);
          return parent.createTimer(zone, duration, f);
        },
      ),
    );
    return sleeps;
  }

  // The playback tests wait hundreds of times each, and Windows rounds every
  // sleep up to about 16 ms.
  test(
    'a condition met within a few turns is awaited without sleeping',
    () async {
      var turns = 0;
      final sleeps = await sleepsOf(() => waitUntil(() => ++turns > 5));

      expect(sleeps, isEmpty);
    },
  );

  test('a condition met later is awaited with sleeps in between', () async {
    var met = false;
    Timer(const Duration(milliseconds: 150), () => met = true);
    final sleeps = await sleepsOf(() => waitUntil(() => met));

    expect(met, isTrue);
    expect(sleeps, isNotEmpty);
  });

  test('a condition never met fails', () async {
    await expectLater(
      waitUntil(() => false, timeout: const Duration(milliseconds: 100)),
      throwsStateError,
    );
  });
}
