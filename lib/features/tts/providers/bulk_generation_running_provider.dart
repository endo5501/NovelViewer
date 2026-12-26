import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether a bulk run is going on, during which read-aloud does not start.
final bulkGenerationRunningProvider =
    NotifierProvider<BulkGenerationRunningNotifier, bool>(
      BulkGenerationRunningNotifier.new,
    );

class BulkGenerationRunningNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) => state = value;
}
