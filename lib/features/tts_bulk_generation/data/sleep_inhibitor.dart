import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';

import '../../../shared/platform/platform_capabilities.dart';

final _log = Logger('tts.bulk.sleep');

/// Keeps the system from going to sleep by itself while work runs.
///
/// Neither call throws: work that cannot be protected from sleep still runs.
abstract interface class SleepInhibitor {
  Future<void> acquire();
  Future<void> release();
}

SleepInhibitor sleepInhibitorFor(SleepInhibition way) => switch (way) {
  SleepInhibition.channel => ChannelSleepInhibitor(),
  SleepInhibition.win32 => WindowsSleepInhibitor(),
  SleepInhibition.none => const NoSleepInhibitor(),
};

class NoSleepInhibitor implements SleepInhibitor {
  const NoSleepInhibitor();

  @override
  Future<void> acquire() async {}

  @override
  Future<void> release() async {}
}

/// macOS and iOS, answered by `MainFlutterWindow.swift` and
/// `AppDelegate.swift`.
class ChannelSleepInhibitor implements SleepInhibitor {
  static const _channel = MethodChannel('novel_viewer/sleep');

  @override
  Future<void> acquire() => _invoke('acquire');

  @override
  Future<void> release() => _invoke('release');

  Future<void> _invoke(String method) async {
    try {
      await _channel.invokeMethod<void>(method);
    } on PlatformException catch (e) {
      _log.warning('Sleep inhibition: $method was refused: $e');
    } on MissingPluginException catch (e) {
      _log.warning('Sleep inhibition: no host for $method: $e');
    }
  }
}

/// `REASON_CONTEXT` with a simple reason string. The reason is a union whose
/// other member is 24 bytes long, hence the padding.
final class _ReasonContext extends Struct {
  @Uint32()
  external int version;
  @Uint32()
  external int flags;
  external Pointer<Utf16> simpleReason;
  external Pointer<Void> unionPadding1;
  external Pointer<Void> unionPadding2;
}

/// The power request functions of kernel32.
class WindowsPowerApi {
  WindowsPowerApi._(DynamicLibrary kernel32)
    : _create = kernel32
          .lookupFunction<
            IntPtr Function(Pointer<_ReasonContext>),
            int Function(Pointer<_ReasonContext>)
          >('PowerCreateRequest'),
      _set = kernel32
          .lookupFunction<
            Int32 Function(IntPtr, Int32),
            int Function(int, int)
          >('PowerSetRequest'),
      _clear = kernel32
          .lookupFunction<
            Int32 Function(IntPtr, Int32),
            int Function(int, int)
          >('PowerClearRequest'),
      _close = kernel32
          .lookupFunction<Int32 Function(IntPtr), int Function(int)>(
            'CloseHandle',
          );

  factory WindowsPowerApi.open() =>
      WindowsPowerApi._(DynamicLibrary.open('kernel32.dll'));

  /// POWER_REQUEST_CONTEXT_SIMPLE_STRING. The version is 0.
  static const _simpleString = 1;

  /// PowerRequestSystemRequired: the display may still turn off.
  static const _systemRequired = 1;
  static const _invalidHandle = -1;

  final int Function(Pointer<_ReasonContext>) _create;
  final int Function(int, int) _set;
  final int Function(int, int) _clear;
  final int Function(int) _close;

  /// Holds off idle sleep and returns the request's handle, or null when the
  /// system refused.
  int? hold(String reason) => using((arena) {
    final context = arena<_ReasonContext>();
    context.ref
      ..version = 0
      ..flags = _simpleString
      ..simpleReason = reason.toNativeUtf16(allocator: arena);
    final handle = _create(context);
    if (handle == _invalidHandle) return null;
    if (_set(handle, _systemRequired) == 0) {
      _close(handle);
      return null;
    }
    return handle;
  });

  void letGo(int handle) {
    _clear(handle, _systemRequired);
    _close(handle);
  }
}

/// Windows, with a power request rather than `SetThreadExecutionState`: that
/// one belongs to the calling thread, and Dart does not promise to release it
/// from the same one.
class WindowsSleepInhibitor implements SleepInhibitor {
  WindowsSleepInhibitor({
    WindowsPowerApi Function() openApi = WindowsPowerApi.open,
  }) : _openApi = openApi;

  final WindowsPowerApi Function() _openApi;
  WindowsPowerApi? _api;
  int? _handle;

  bool get isHeld => _handle != null;

  @override
  Future<void> acquire() async {
    if (isHeld) return;
    try {
      _handle = (_api ??= _openApi()).hold('Generating read-aloud audio');
      if (!isHeld) _log.warning('Sleep inhibition: the request was refused');
    } catch (e) {
      _log.warning('Sleep inhibition is not available: $e');
    }
  }

  @override
  Future<void> release() async {
    final handle = _handle;
    if (handle == null) return;
    _handle = null;
    _api?.letGo(handle);
  }
}
