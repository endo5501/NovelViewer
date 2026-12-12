import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/progress_sync/data/oauth/progress_sync_auth.dart';
import 'package:novel_viewer/features/progress_sync/providers/progress_sync_config_providers.dart';
import 'package:novel_viewer/features/progress_sync/providers/progress_sync_providers.dart';
import 'package:novel_viewer/features/tts_drive_transfer/providers/tts_drive_transfer_providers.dart';

TtsDriveAccess _access({
  required bool available,
  required SyncAccountState account,
}) {
  final container = ProviderContainer(
    overrides: [
      progressSyncAvailableProvider.overrideWithValue(available),
      syncAccountStateProvider.overrideWithValue(account),
    ],
  );
  addTearDown(container.dispose);
  return container.read(ttsDriveAccessProvider);
}

void main() {
  group('ttsDriveAccessProvider', () {
    test('signed in on a build with sync: offered', () {
      expect(
        _access(
          available: true,
          account: const SyncAccountState.signedIn('a@example.com'),
        ),
        TtsDriveAccess.signedIn,
      );
    });

    test('signed out: hidden', () {
      expect(
        _access(available: true, account: const SyncAccountState.signedOut()),
        TtsDriveAccess.hidden,
      );
    });

    test('a build without sync: hidden', () {
      expect(
        _access(
          available: false,
          account: const SyncAccountState.signedIn('a@example.com'),
        ),
        TtsDriveAccess.hidden,
      );
    });

    test('needing to sign in again: still offered, marked as such', () {
      final access = _access(
        available: true,
        account: const SyncAccountState.needsReauth('a@example.com'),
      );

      expect(access, TtsDriveAccess.needsReauth);
      expect(access.isShown, isTrue);
      expect(TtsDriveAccess.hidden.isShown, isFalse);
      expect(TtsDriveAccess.signedIn.isShown, isTrue);
    });
  });

  group('ttsDriveCoversFolder', () {
    test('novels from the sites are covered', () {
      expect(ttsDriveCoversFolder('narou_n1234ab'), isTrue);
      expect(ttsDriveCoversFolder('kakuyomu_1680'), isTrue);
    });

    test('generic-web collections are not', () {
      expect(ttsDriveCoversFolder('web_my_list'), isFalse);
    });
  });
}
