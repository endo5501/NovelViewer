import 'package:flutter/services.dart';

/// A command the system sends from the lock screen, Control Center, a
/// headphone button or a car's controls.
enum NowPlayingCommand { play, pause, toggle, next, previous }

/// The system's now playing display and its remote commands.
abstract interface class NowPlayingCenter {
  /// Shows [title] and [episode], and whether audio is [playing] and how
  /// fast, 1.0 being as generated.
  Future<void> update({
    required String title,
    required String episode,
    required bool playing,
    required double speed,
  });

  /// Removes the display and stops taking commands.
  Future<void> clear();

  /// Receives the commands the system sends.
  set onCommand(void Function(NowPlayingCommand command)? handler);
}

/// Where the platform has no now playing display.
class NoNowPlayingCenter implements NowPlayingCenter {
  const NoNowPlayingCenter();

  @override
  Future<void> update({
    required String title,
    required String episode,
    required bool playing,
    required double speed,
  }) async {}

  @override
  Future<void> clear() async {}

  @override
  set onCommand(void Function(NowPlayingCommand command)? handler) {}
}

/// The iOS implementation, answered by `AppDelegate.swift`.
class MethodChannelNowPlayingCenter implements NowPlayingCenter {
  MethodChannelNowPlayingCenter({
    MethodChannel channel = const MethodChannel('novel_viewer/now_playing'),
  }) : _channel = channel;

  final MethodChannel _channel;

  @override
  Future<void> update({
    required String title,
    required String episode,
    required bool playing,
    required double speed,
  }) => _channel.invokeMethod<void>('update', {
    'title': title,
    'episode': episode,
    'playing': playing,
    'speed': speed,
  });

  @override
  Future<void> clear() => _channel.invokeMethod<void>('clear');

  @override
  set onCommand(void Function(NowPlayingCommand command)? handler) {
    if (handler == null) {
      _channel.setMethodCallHandler(null);
      return;
    }
    _channel.setMethodCallHandler((call) async {
      final command = NowPlayingCommand.values
          .where((c) => c.name == call.method)
          .firstOrNull;
      if (command != null) handler(command);
    });
  }
}
