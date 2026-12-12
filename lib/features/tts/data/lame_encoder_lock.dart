import 'dart:async';

/// Takes turns with the LAME encoder. It keeps process-wide state, not
/// per-isolate state, so an MP3 export (which encodes in its own isolate) and
/// a TTS audio Drive write must never encode at the same time. Held by the
/// UI isolate, which starts both.
class LameEncoderLock {
  Future<void> _last = Future.value();

  /// Runs [body] once every body asked for before it has finished.
  Future<T> run<T>(Future<T> Function() body) {
    final previous = _last;
    final done = Completer<void>();
    _last = done.future;
    return previous.then((_) => body()).whenComplete(done.complete);
  }
}

/// The one lock the app's export and Drive writes share.
final lameEncoderLock = LameEncoderLock();
