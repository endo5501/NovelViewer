import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/synthesis_foreground_gate.dart';

void main() {
  group('AppLifecycleForegroundGate', () {
    test('can start in the background', () {
      final gate = AppLifecycleForegroundGate(
        initialState: AppLifecycleState.hidden,
      );
      expect(gate.isForeground, isFalse);
      expect(gate.backgroundCount, 1);
    });

    test('starts in the foreground', () {
      final gate = AppLifecycleForegroundGate();
      expect(gate.isForeground, isTrue);
      expect(gate.backgroundCount, 0);
    });

    test('paused and hidden are the background', () {
      for (final state in [
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.detached,
      ]) {
        final gate = AppLifecycleForegroundGate();
        gate.didChangeAppLifecycleState(state);
        expect(gate.isForeground, isFalse, reason: '$state');
        expect(gate.backgroundCount, 1, reason: '$state');
      }
    });

    test('inactive is still the foreground', () {
      // Opening Control Center, or a call banner, makes the app inactive
      // while it stays in front.
      final gate = AppLifecycleForegroundGate();
      gate.didChangeAppLifecycleState(AppLifecycleState.inactive);
      expect(gate.isForeground, isTrue);
      expect(gate.backgroundCount, 0);
    });

    test('one trip to the background counts once', () {
      final gate = AppLifecycleForegroundGate();
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        gate.didChangeAppLifecycleState(state);
      }
      expect(gate.isForeground, isTrue);
      expect(gate.backgroundCount, 1);

      gate.didChangeAppLifecycleState(AppLifecycleState.paused);
      expect(gate.backgroundCount, 2);
    });

    test('whenForeground completes at once in front', () async {
      await AppLifecycleForegroundGate().whenForeground();
    });

    test('whenForeground waits for the return to the front', () async {
      final gate = AppLifecycleForegroundGate(
        initialState: AppLifecycleState.paused,
      );
      var returned = 0;
      final waits = [
        gate.whenForeground().then((_) => returned++),
        gate.whenForeground().then((_) => returned++),
      ];
      await pumpEventQueue();
      expect(returned, 0);

      gate.didChangeAppLifecycleState(AppLifecycleState.inactive);
      await Future.wait(waits);
      expect(returned, 2);
    });
  });

  test('the always-foreground gate never reports the background', () async {
    const gate = AlwaysForegroundGate();
    await gate.whenForeground();
    expect(gate.isForeground, isTrue);
    expect(gate.backgroundCount, 0);
  });
}
