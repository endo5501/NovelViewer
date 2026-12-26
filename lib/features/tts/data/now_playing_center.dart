import 'package:flutter/services.dart';

/// A command the system sends from the lock screen, Control Center or a
/// headphone button.
enum NowPlayingCommand { play, pause, toggle }

/// The system's now playing display and its remote commands.
abstract interface class NowPlayingCenter {
  /// Shows [title] and [episode], and whether audio is [playing].
  Future<void> update({
    required String title,
    required String episode,
    required bool playing,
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
  }) async {}

  @override
  Future<void> clear() async {}

  @override
  set onCommand(void Function(NowPlayingCommand command)? handler) {}
}
