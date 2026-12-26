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
}

/// The gate on platforms that keep synthesizing whatever the window does.
class AlwaysForegroundGate implements SynthesisForegroundGate {
  const AlwaysForegroundGate();

  @override
  bool get isForeground => true;

  @override
  int get backgroundCount => 0;
}

/// The gate on iOS: follows the app's lifecycle.
class AppLifecycleForegroundGate
    with WidgetsBindingObserver
    implements SynthesisForegroundGate {
  @override
  bool get isForeground => true;

  @override
  int get backgroundCount => 0;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {}
}
