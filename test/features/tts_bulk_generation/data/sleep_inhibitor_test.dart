import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts_bulk_generation/data/sleep_inhibitor.dart';
import 'package:novel_viewer/shared/platform/platform_capabilities.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('novel_viewer/sleep');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('each platform has its own way', () {
    expect(
      sleepInhibitorFor(SleepInhibition.channel),
      isA<ChannelSleepInhibitor>(),
    );
    expect(
      sleepInhibitorFor(SleepInhibition.win32),
      isA<WindowsSleepInhibitor>(),
    );
    expect(sleepInhibitorFor(SleepInhibition.none), isA<NoSleepInhibitor>());
  });

  test('the channel is asked to acquire and to release', () async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return null;
    });

    final inhibitor = ChannelSleepInhibitor();
    await inhibitor.acquire();
    await inhibitor.release();

    expect(calls, ['acquire', 'release']);
  });

  test('a refusal or a missing host is swallowed', () async {
    final inhibitor = ChannelSleepInhibitor();
    await inhibitor.acquire();
    await inhibitor.release();

    messenger.setMockMethodCallHandler(
      channel,
      (_) async => throw PlatformException(code: 'refused'),
    );
    await inhibitor.acquire();
    await inhibitor.release();
  });

  test('without the Windows API, acquire and release do nothing', () async {
    final inhibitor = WindowsSleepInhibitor(
      openApi: () => throw ArgumentError('no kernel32'),
    );
    await inhibitor.acquire();
    expect(inhibitor.isHeld, isFalse);
    await inhibitor.release();
  });

  test('Windows accepts the request and its release', () async {
    final inhibitor = WindowsSleepInhibitor();
    await inhibitor.acquire();
    expect(inhibitor.isHeld, isTrue);
    await inhibitor.release();
    expect(inhibitor.isHeld, isFalse);
  }, skip: Platform.isWindows ? false : 'needs kernel32');
}
