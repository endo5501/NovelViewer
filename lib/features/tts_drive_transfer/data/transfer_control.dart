import 'dart:async';

/// The user cancelled a transfer.
class TransferCancelledException implements Exception {
  const TransferCancelledException();

  @override
  String toString() => 'TransferCancelledException';
}

/// Lets the user stop a transfer. Work checks it between requests, so a
/// request already sent finishes (design D7).
class TransferCancelToken {
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  void cancel() => _cancelled = true;

  /// Throws [TransferCancelledException] once [cancel] has been called.
  void throwIfCancelled() {
    if (_cancelled) throw const TransferCancelledException();
  }
}

/// Runs [task] for every item, at most [concurrency] at a time, and returns
/// the results in the order of [items]. After a cancel, or after a task
/// fails, starts no more tasks, waits for the running ones, and throws
/// [TransferCancelledException] or the first failure.
Future<List<R>> runLimited<T, R>(
  List<T> items,
  Future<R> Function(T item) task, {
  int concurrency = 4,
  TransferCancelToken? cancel,
}) async {
  final results = List<R?>.filled(items.length, null);
  var next = 0;
  Object? failure;
  StackTrace? failureTrace;

  Future<void> lane() async {
    while (failure == null && next < items.length) {
      if (cancel?.isCancelled ?? false) return;
      final index = next++;
      try {
        results[index] = await task(items[index]);
      } catch (e, st) {
        failure ??= e;
        failureTrace ??= st;
      }
    }
  }

  await Future.wait([
    for (var i = 0; i < concurrency && i < items.length; i++) lane(),
  ]);
  if (failure != null) Error.throwWithStackTrace(failure!, failureTrace!);
  cancel?.throwIfCancelled();
  return results.cast<R>();
}
