import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/synthesis_foreground_gate.dart';
import 'package:novel_viewer/features/tts/providers/synthesis_foreground_gate_provider.dart';
import 'package:novel_viewer/shared/platform/platform_capabilities.dart';
import 'package:novel_viewer/shared/providers/platform_capabilities_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  SynthesisForegroundGate gateOn({required bool isIOS}) {
    final container = ProviderContainer(
      overrides: [
        platformCapabilitiesProvider.overrideWithValue(
          PlatformCapabilities.forPlatform(isIOS: isIOS, isMacOS: !isIOS),
        ),
      ],
    );
    addTearDown(container.dispose);
    return container.read(synthesisForegroundGateProvider);
  }

  test('iOS follows the app lifecycle', () {
    expect(gateOn(isIOS: true), isA<AppLifecycleForegroundGate>());
  });

  test('the desktop always synthesizes', () {
    expect(gateOn(isIOS: false), isA<AlwaysForegroundGate>());
  });

  test('the iOS gate starts from the current lifecycle state', () {
    TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
      AppLifecycleState.paused,
    );
    addTearDown(
      () => TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    final gate = gateOn(isIOS: true);
    expect(gate.isForeground, isFalse);
    expect(gate.backgroundCount, 1);
  });

  test('the iOS gate sees lifecycle changes from the binding', () {
    final gate = gateOn(isIOS: true);
    TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
      AppLifecycleState.hidden,
    );
    addTearDown(
      () => TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    expect(gate.isForeground, isFalse);
  });
}
