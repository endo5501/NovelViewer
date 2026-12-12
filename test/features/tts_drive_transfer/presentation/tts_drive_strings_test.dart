import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novel_viewer/features/tts_drive_transfer/data/transfer_control.dart';
import 'package:novel_viewer/features/tts_drive_transfer/data/tts_drive_transfer_service.dart';
import 'package:novel_viewer/features/tts_drive_transfer/presentation/tts_drive_transfer_screen.dart';
import 'package:novel_viewer/features/tts_drive_transfer/providers/tts_drive_transfer_providers.dart';

import '../../../helpers/localized_material_app.dart';

class _Empty implements TtsDriveNovelTransfers {
  @override
  Future<Map<int, EpisodeTransferRow>> loadStatuses() async => {};

  @override
  Future<List<TransferConfirmation>> confirmationsFor(
    TransferDirection direction,
    List<int> episodes,
  ) async => [];

  @override
  Future<BatchOutcome> runBatch(
    TransferDirection direction,
    List<int> episodes, {
    TransferCancelToken? cancel,
    TransferProgressCallback? onProgress,
  }) async => throw UnimplementedError();

  @override
  Future<void> deleteFromDrive(List<int> episodes) async {}
}

void main() {
  for (final (locale, pushAll, empty) in [
    (
      'en',
      'Write all',
      'This novel has no TTS audio on this device or on Drive.',
    ),
    ('zh', '全部写入', '此小说在本设备和云端硬盘上都没有朗读音频。'),
  ]) {
    testWidgets('the screen speaks $locale', (tester) async {
      tester.view.physicalSize = const Size(1000, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ttsDriveAccessProvider.overrideWithValue(TtsDriveAccess.signedIn),
            ttsDriveServiceFactoryProvider.overrideWithValue(
              ({required folderPath, required title}) async => _Empty(),
            ),
          ],
          child: LocalizedMaterialApp(
            locale: Locale(locale),
            home: const Scaffold(
              body: TtsDriveTransferView(folderPath: '/l/narou_a', title: 'A'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(pushAll), findsOneWidget);
      expect(find.text(empty), findsOneWidget);
    });
  }
}
