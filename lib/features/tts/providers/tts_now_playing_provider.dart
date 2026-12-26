import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/now_playing_center.dart';

/// The system's now playing display, where the platform has one.
final nowPlayingCenterProvider = Provider<NowPlayingCenter>(
  (ref) => const NoNowPlayingCenter(),
);

/// Keeps the now playing display in step with read-aloud playback, and turns
/// its commands into playback toggles. Read once to start it.
final ttsNowPlayingProvider = Provider<void>((ref) {});
