import 'package:flutter_test/flutter_test.dart';

/// Pumps until [done] answers true, letting real file I/O run in between.
///
/// Call inside `tester.runAsync`. Waiting for the outcome rather than a fixed
/// time keeps a test from failing when the machine is busy; when [done] never
/// comes true, the caller's own expectation reports what is missing.
Future<void> pumpUntil(
  WidgetTester tester,
  bool Function() done, {
  Duration timeout = const Duration(seconds: 10),
}) async {
  final elapsed = Stopwatch()..start();
  while (!done() && elapsed.elapsed < timeout) {
    await tester.pump();
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}
