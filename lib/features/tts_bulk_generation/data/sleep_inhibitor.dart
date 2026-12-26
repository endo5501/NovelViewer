/// Keeps the system from going to sleep by itself while work runs.
///
/// Neither call throws: work that cannot be protected from sleep still runs.
abstract interface class SleepInhibitor {
  Future<void> acquire();
  Future<void> release();
}
