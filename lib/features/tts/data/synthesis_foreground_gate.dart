import 'dart:async';

import 'package:flutter/widgets.dart';

/// Tells the TTS pipeline whether it may synthesize now.
///
/// On iOS the app keeps playing audio in the background, but the system is
/// reported to refuse GPU work from there, and Irodori-TTS synthesizes on the
/// GPU. The pipeline therefore asks before it synthesizes, and asks
/// afterwards whether a failure may have been caused by going to the
/// background.
abstract interface class SynthesisForegroundGate {
  /// Whether the app is in front, so that synthesis may start.
  bool get isForeground;

  /// How many times the app has gone to the background. A synthesis that
  /// fails while this changed may have been cut off by it.
  int get backgroundCount;

  /// Completes once the app is in front: at once when it already is.
  Future<void> whenForeground();
}

/// The gate on platforms that keep synthesizing whatever the window does.
class AlwaysForegroundGate implements SynthesisForegroundGate {
  const AlwaysForegroundGate();

  @override
  bool get isForeground => true;

  @override
  int get backgroundCount => 0;

  @override
  Future<void> whenForeground() async {}
}

/// The gate on iOS: follows the app's lifecycle.
///
/// `inactive` counts as the front: the app is inactive while Control Center or
/// a call banner covers it, and it is still allowed to use the GPU then.
class AppLifecycleForegroundGate
    with WidgetsBindingObserver
    implements SynthesisForegroundGate {
  AppLifecycleForegroundGate({
    AppLifecycleState initialState = AppLifecycleState.resumed,
  }) {
    didChangeAppLifecycleState(initialState);
  }

  bool _isForeground = true;
  int _backgroundCount = 0;
  Completer<void>? _returned;

  @override
  bool get isForeground => _isForeground;

  @override
  int get backgroundCount => _backgroundCount;

  @override
  Future<void> whenForeground() async {
    // Again after each return: the app may have left before this resumed.
    while (!_isForeground) {
      await (_returned ??= Completer<void>()).future;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = switch (state) {
      AppLifecycleState.resumed || AppLifecycleState.inactive => true,
      AppLifecycleState.hidden ||
      AppLifecycleState.paused ||
      AppLifecycleState.detached => false,
    };
    if (_isForeground && !foreground) _backgroundCount++;
    _isForeground = foreground;
    if (foreground) {
      _returned?.complete();
      _returned = null;
    }
  }
}
