import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/now_playing_center.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('novel_viewer/now_playing');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;

  setUp(() {
    calls = [];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  /// Sends [method] to the Dart side as the host would.
  Future<void> sendFromHost(String method) async {
    await messenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(MethodCall(method)),
      (_) {},
    );
  }

  group('MethodChannelNowPlayingCenter', () {
    test(
      'update sends the title, the episode, the playing flag and the speed',
      () async {
        await MethodChannelNowPlayingCenter().update(
          title: '小説',
          episode: '第1話',
          playing: true,
          speed: 1.5,
        );

        expect(calls, hasLength(1));
        expect(calls.single.method, 'update');
        expect(calls.single.arguments, {
          'title': '小説',
          'episode': '第1話',
          'playing': true,
          'speed': 1.5,
        });
      },
    );

    test('clear asks the host to remove the display', () async {
      await MethodChannelNowPlayingCenter().clear();

      expect(calls.map((c) => c.method), ['clear']);
    });

    test('commands from the host reach the handler', () async {
      final received = <NowPlayingCommand>[];
      MethodChannelNowPlayingCenter().onCommand = received.add;

      await sendFromHost('play');
      await sendFromHost('pause');
      await sendFromHost('toggle');
      await sendFromHost('next');
      await sendFromHost('previous');

      expect(received, [
        NowPlayingCommand.play,
        NowPlayingCommand.pause,
        NowPlayingCommand.toggle,
        NowPlayingCommand.next,
        NowPlayingCommand.previous,
      ]);
    });

    test('an unknown command is ignored', () async {
      final received = <NowPlayingCommand>[];
      MethodChannelNowPlayingCenter().onCommand = received.add;

      await sendFromHost('nextTrack');

      expect(received, isEmpty);
    });
  });
}
