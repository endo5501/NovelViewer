import 'package:flutter_test/flutter_test.dart';

// Temporary: shows that one failing shard fails the CI result while the other
// shards finish. Reverted right after the run.
void main() {
  test('fails on purpose', () => expect(true, isFalse));
}
