import 'dart:async';

import 'package:flutter/foundation.dart';

/// Which neighbour a boundary input is reaching for.
enum EpisodeBoundaryDirection { next, previous }

/// The two-step confirmation shared by the vertical and horizontal viewers.
///
/// A viewer feeds it inputs it could not satisfy inside the file — the page
/// index was pinned at the first/last page, or the scroll view was already
/// parked at its boundary — and this decides whether that input arms a hint or
/// confirms the episode switch. Anything the viewer *could* satisfy in-file is
/// reported through [reset], which drops a pending hint.
///
/// It owns no navigation: [hitBoundary] returns `true` and the caller performs
/// the switch. That keeps this free of Riverpod and testable with `fake_async`
/// alone.
class EpisodeBoundaryPrompt extends ChangeNotifier {
  EpisodeBoundaryPrompt({
    this.promptTimeout = const Duration(seconds: 4),
    this.confirmCooldown = const Duration(milliseconds: 300),
  });

  /// How long an armed hint survives without further input.
  final Duration promptTimeout;

  /// How quiet the same direction must go before it can confirm. A single
  /// wheel turn, key repeat or overscroll fling emits a burst of events;
  /// without this one gesture would both arm and confirm.
  ///
  /// Measured from the last input rather than from arming: a macOS trackpad
  /// flick keeps emitting momentum events for about a second after the fingers
  /// leave, so a window anchored to the first event would let one flick cross
  /// a file boundary — exactly what the two-step confirmation exists to stop.
  final Duration confirmCooldown;

  EpisodeBoundaryDirection? _pending;
  bool _atEnd = false;
  Timer? _timeoutTimer;
  Timer? _cooldownTimer;

  /// The armed direction, or null while idle.
  EpisodeBoundaryDirection? get pending => _pending;

  /// Whether the reader has tried to go on past the end of the last episode
  /// and there is something to offer them there. Unlike [pending] it confirms
  /// nothing and never times out: it is there to be read and pressed. Never
  /// true while a direction is pending.
  bool get atEnd => _atEnd;

  bool get _inCooldown => _cooldownTimer?.isActive ?? false;

  /// Feeds one boundary input in [direction]. [hasAdjacent] says whether a
  /// neighbouring file exists that way. [offerEnd] says whether to report
  /// [atEnd] when there is none after this one.
  ///
  /// Returns true when the caller should navigate; the prompt is already
  /// disarmed by then.
  bool hitBoundary(
    EpisodeBoundaryDirection direction, {
    required bool hasAdjacent,
    bool offerEnd = false,
  }) {
    // Nothing to move to: neither arm a hint nor disturb one already armed in
    // the other direction.
    if (!hasAdjacent) {
      if (offerEnd &&
          direction == EpisodeBoundaryDirection.next &&
          _pending == null &&
          !_atEnd) {
        _atEnd = true;
        notifyListeners();
      }
      return false;
    }

    if (_pending == direction) {
      // Still inside the cooldown, so this is the same gesture that armed the
      // hint rather than a second, deliberate input. Restart the cooldown so
      // the confirm needs a real gap in the input, but leave the timeout alone
      // — the hint expires 4s after arming, not 4s after the last event of a
      // fling.
      if (_inCooldown) {
        _startCooldown();
        return false;
      }
      // Publish the disarm like every other transition, so a viewer that
      // paints the hint drops it on its own rather than relying on the
      // navigation that follows to rebuild it.
      _disarm();
      notifyListeners();
      return true;
    }

    _arm(direction);
    return false;
  }

  /// Drops a pending hint and [atEnd]. Called when the viewer moved inside the
  /// file, when the file changed, or when they no longer apply.
  void reset() {
    if (_pending == null && !_atEnd) {
      // Still clear the cooldown so a later arm is not silently suppressed.
      _cooldownTimer?.cancel();
      _cooldownTimer = null;
      return;
    }
    _disarm();
    notifyListeners();
  }

  void _arm(EpisodeBoundaryDirection direction) {
    _timeoutTimer?.cancel();
    _cooldownTimer?.cancel();
    _pending = direction;
    _atEnd = false;
    _startCooldown();
    _timeoutTimer = Timer(promptTimeout, () {
      _disarm();
      notifyListeners();
    });
    notifyListeners();
  }

  /// (Re)starts the quiet period the next same-direction input must clear.
  void _startCooldown() {
    _cooldownTimer?.cancel();
    _cooldownTimer = Timer(confirmCooldown, () {});
  }

  void _disarm() {
    _timeoutTimer?.cancel();
    _timeoutTimer = null;
    _cooldownTimer?.cancel();
    _cooldownTimer = null;
    _pending = null;
    _atEnd = false;
  }

  @override
  void dispose() {
    _timeoutTimer?.cancel();
    _cooldownTimer?.cancel();
    super.dispose();
  }
}
