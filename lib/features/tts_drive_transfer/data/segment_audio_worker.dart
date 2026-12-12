import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'segment_mp3_codec.dart';

/// The codec could not be made: the LAME library is missing or out of date
/// (iOS keeps lame_enc_ffi.xcframework out of Git, so a build can lack it).
class SegmentAudioUnavailableException implements Exception {
  final String message;

  const SegmentAudioUnavailableException(this.message);

  @override
  String toString() => 'SegmentAudioUnavailableException: $message';
}

/// Turns segment WAVs into Drive MP3s and back, off the UI isolate.
abstract interface class SegmentAudioCodec {
  Future<EncodedSegmentAudio> encode(Uint8List wav, {required int sampleRate});

  Future<Uint8List> decodeToWav(
    Uint8List mp3, {
    required int sampleRate,
    required int sampleCount,
    required int encoderDelay,
  });
}

/// Runs [SegmentMp3Codec] in one background isolate, one request at a time:
/// the LAME encoder holds process-wide state, so encodes must never overlap
/// (design D5), and the UI isolate stays free while they run. Network
/// transfers run concurrently elsewhere.
class SegmentAudioWorker implements SegmentAudioCodec {
  SegmentAudioWorker._(
    this._isolate,
    this._requests,
    this._port,
    Stream<Object?> responses,
  ) {
    responses.listen(_onResponse);
  }

  /// Starts the worker. [createCodec] runs inside the worker isolate, so it
  /// must be a top-level or static function.
  static Future<SegmentAudioWorker> spawn({
    SegmentMp3Codec Function() createCodec = _nativeCodec,
  }) async {
    final responses = ReceivePort();
    final isolate = await Isolate.spawn(_main, (
      responses.sendPort,
      createCodec,
    ), debugName: 'SegmentAudioWorker');
    // The worker's first message is its request port, or why it could not
    // make its codec; nothing else arrives before a request is sent, so the
    // broadcast stream loses nothing.
    final broadcast = responses.asBroadcastStream();
    final requests = await broadcast.first;
    if (requests is! SendPort) {
      isolate.kill(priority: Isolate.immediate);
      responses.close();
      throw SegmentAudioUnavailableException('$requests');
    }
    return SegmentAudioWorker._(isolate, requests, responses, broadcast);
  }

  static SegmentMp3Codec _nativeCodec() => SegmentMp3Codec.native();

  final Isolate _isolate;
  final SendPort _requests;
  final ReceivePort _port;
  final _pending = <int, Completer<Object?>>{};
  var _nextId = 0;
  var _disposed = false;

  @override
  Future<EncodedSegmentAudio> encode(
    Uint8List wav, {
    required int sampleRate,
  }) async {
    final result = await _send(_Encode(wav, sampleRate));
    return result as EncodedSegmentAudio;
  }

  @override
  Future<Uint8List> decodeToWav(
    Uint8List mp3, {
    required int sampleRate,
    required int sampleCount,
    required int encoderDelay,
  }) async {
    final result = await _send(
      _Decode(mp3, sampleRate, sampleCount, encoderDelay),
    );
    return result as Uint8List;
  }

  /// Stops the worker. Requests still waiting fail with [StateError].
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _isolate.kill(priority: Isolate.immediate);
    _port.close();
    for (final pending in _pending.values) {
      pending.completeError(StateError('SegmentAudioWorker was disposed'));
    }
    _pending.clear();
  }

  Future<Object?> _send(_Request request) {
    if (_disposed) {
      return Future.error(StateError('SegmentAudioWorker was disposed'));
    }
    final id = _nextId++;
    final completer = Completer<Object?>();
    _pending[id] = completer;
    _requests.send((id, request));
    return completer.future;
  }

  void _onResponse(Object? message) {
    if (message is! (int, Object?)) return;
    final (id, result) = message;
    final completer = _pending.remove(id);
    if (completer == null) return;
    switch (result) {
      case _DecodeFailed(:final message):
        completer.completeError(SegmentAudioDecodeException(message));
      case _Failed(:final message):
        completer.completeError(StateError(message));
      default:
        completer.complete(result);
    }
  }

  static void _main((SendPort, SegmentMp3Codec Function()) args) {
    final (replies, createCodec) = args;
    final SegmentMp3Codec codec;
    try {
      codec = createCodec();
    } catch (e) {
      replies.send('$e');
      return;
    }
    final requests = ReceivePort();
    replies.send(requests.sendPort);
    requests.listen((message) {
      final (id, request) = message as (int, _Request);
      Object? result;
      try {
        result = switch (request) {
          _Encode(:final wav, :final sampleRate) => codec.encode(
            wav,
            sampleRate: sampleRate,
          ),
          _Decode(
            :final mp3,
            :final sampleRate,
            :final sampleCount,
            :final encoderDelay,
          ) =>
            codec.decodeToWav(
              mp3,
              sampleRate: sampleRate,
              sampleCount: sampleCount,
              encoderDelay: encoderDelay,
            ),
        };
      } on SegmentAudioDecodeException catch (e) {
        result = _DecodeFailed(e.message);
      } catch (e) {
        result = _Failed(e.toString());
      }
      replies.send((id, result));
    });
  }
}

sealed class _Request {}

class _Encode extends _Request {
  _Encode(this.wav, this.sampleRate);
  final Uint8List wav;
  final int sampleRate;
}

class _Decode extends _Request {
  _Decode(this.mp3, this.sampleRate, this.sampleCount, this.encoderDelay);
  final Uint8List mp3;
  final int sampleRate;
  final int sampleCount;
  final int encoderDelay;
}

class _DecodeFailed {
  _DecodeFailed(this.message);
  final String message;
}

class _Failed {
  _Failed(this.message);
  final String message;
}
