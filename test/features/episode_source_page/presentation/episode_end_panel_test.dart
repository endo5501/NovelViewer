import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novel_viewer/features/episode_source_page/providers/episode_source_providers.dart';
import 'package:novel_viewer/features/file_browser/data/file_system_service.dart';
import 'package:novel_viewer/features/file_browser/providers/file_browser_providers.dart';
import 'package:novel_viewer/features/novel_metadata_db/domain/novel_metadata.dart';
import 'package:novel_viewer/features/novel_metadata_db/providers/novel_metadata_providers.dart';
import 'package:novel_viewer/features/reading_context/providers/reading_context_providers.dart';
import 'package:novel_viewer/features/settings/data/text_display_mode.dart';
import 'package:novel_viewer/features/settings/providers/settings_providers.dart';
import 'package:novel_viewer/features/text_viewer/presentation/text_viewer_panel.dart';
import 'package:novel_viewer/features/text_viewer/presentation/vertical_text_page.dart';
import 'package:novel_viewer/features/text_viewer/presentation/widgets/tts_controls_bar.dart';
import 'package:novel_viewer/features/text_viewer/providers/text_viewer_providers.dart';
import 'package:novel_viewer/features/tts/providers/tts_audio_state_provider.dart';
import 'package:novel_viewer/features/tts/providers/tts_availability_provider.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_providers.dart';
import 'package:novel_viewer/shared/providers/external_browser_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../helpers/localized_material_app.dart';
import '../../../helpers/phone_display.dart';

const _message = 'ダウンロード済みの最後の話です';
const _failure = 'この話のページを開けませんでした';
const _dir = '/library/kakuyomu_1';
const _work = 'https://kakuyomu.jp/works/1';
const _ep1 = FileEntry(name: '1_第1話.txt', path: '$_dir/1_第1話.txt');
const _ep2 = FileEntry(name: '2_第2話.txt', path: '$_dir/2_第2話.txt');

class _StubDisplayMode extends DisplayModeNotifier {
  _StubDisplayMode(this._mode);
  final TextDisplayMode _mode;
  @override
  TextDisplayMode build() => _mode;
}

void main() {
  late SharedPreferences prefs;
  late List<String> opened;
  late bool browserAnswer;
  late List<FileEntry> listed;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    opened = [];
    browserAnswer = true;
    listed = const [_ep1, _ep2];
  });

  final longText = List.generate(200, (i) => 'これは${i + 1}行目の内容です。').join('\n');
  final message = find.text(_message);
  final openButton = find.text('kakuyomu.jp で開く');
  final closeButton = find.byTooltip('閉じる');

  Future<ProviderContainer> pumpViewer(
    WidgetTester tester,
    TextDisplayMode mode, {
    FileEntry file = _ep2,
    String? text,
    String siteType = 'kakuyomu',
    Future<List<FileEntry>>? episodes,
    bool tts = false,
    FileEntry? only,
  }) async {
    if (only != null) listed = [only];
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        displayModeProvider.overrideWith(() => _StubDisplayMode(mode)),
        libraryPathProvider.overrideWithValue('/library'),
        ttsSupportedProvider.overrideWithValue(tts),
        ttsAudioStateProvider.overrideWith(
          (ref, _) async => TtsAudioState.none,
        ),
        allNovelsProvider.overrideWith(
          (ref) => [
            NovelMetadata(
              siteType: siteType,
              novelId: '1',
              title: '作品',
              url: _work,
              folderName: 'kakuyomu_1',
              episodeCount: 2,
              downloadedAt: DateTime(2026),
            ),
          ],
        ),
        readingEpisodesProvider.overrideWith(
          (ref) => episodes ?? Future.value(listed),
        ),
        fileContentProvider.overrideWith((ref) async {
          final name = ref.watch(selectedFileProvider)?.name;
          return name == null ? null : '$name\n${text ?? longText}';
        }),
        resolveEpisodeSourceProvider.overrideWithValue(
          () async => Uri.parse('$_work/episodes/2'),
        ),
        openInBrowserProvider.overrideWithValue((uri) async {
          opened.add('$uri');
          return browserAnswer;
        }),
      ],
    );
    addTearDown(container.dispose);
    await container.read(allNovelsProvider.future);
    container.read(selectedFileProvider.notifier).selectFile(file);
    if (episodes == null) await container.read(readingEpisodesProvider.future);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const LocalizedMaterialApp(
          home: Scaffold(body: TextViewerPanel()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  ScrollPosition scroll(WidgetTester tester) =>
      tester.stateList<ScrollableState>(find.byType(Scrollable)).first.position;

  String? pageNumber(WidgetTester tester) {
    final finder = find.textContaining(RegExp(r'^\d+ / \d+$'));
    return finder.evaluate().isEmpty ? null : tester.widget<Text>(finder).data;
  }

  for (final mode in TextDisplayMode.values) {
    final vertical = mode == TextDisplayMode.vertical;
    final forward = vertical
        ? LogicalKeyboardKey.arrowLeft
        : LogicalKeyboardKey.arrowDown;
    final back = vertical
        ? LogicalKeyboardKey.arrowRight
        : LogicalKeyboardKey.arrowUp;

    Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    Future<void> goToEnd(WidgetTester tester) async {
      if (!vertical) {
        scroll(tester).jumpTo(scroll(tester).maxScrollExtent);
        await tester.pumpAndSettle();
        return;
      }
      for (var i = 0; i < 100; i++) {
        final parts = pageNumber(tester)?.split(' / ');
        if (parts == null || parts[0] == parts[1]) return;
        await press(tester, forward);
      }
      fail('never reached the last page');
    }

    Future<void> showPanel(WidgetTester tester) async {
      await goToEnd(tester);
      expect(message, findsNothing);
      await press(tester, forward);
      expect(message, findsOneWidget);
    }

    group('$mode', () {
      testWidgets('a key past the end shows it and stays on the episode', (
        tester,
      ) async {
        final container = await pumpViewer(tester, mode);
        await showPanel(tester);

        expect(openButton, findsOneWidget);
        await press(tester, forward);
        expect(message, findsOneWidget);
        expect(container.read(selectedFileProvider), _ep2);
        expect(opened, isEmpty);
      });

      testWidgets('the wheel past the end shows it', (tester) async {
        await pumpViewer(tester, mode);
        await goToEnd(tester);
        await tester.sendEventToBinding(
          PointerScrollEvent(
            position: tester.getCenter(find.byType(TextViewerPanel)),
            scrollDelta: const Offset(0, 100),
          ),
        );
        await tester.pumpAndSettle();
        expect(message, findsOneWidget);
      });

      testWidgets('a swipe past the end shows it', (tester) async {
        await pumpViewer(tester, mode);
        await goToEnd(tester);
        await tester.flingFrom(
          tester.getCenter(find.byType(TextViewerPanel)),
          vertical ? const Offset(200, 0) : const Offset(0, -200),
          1000,
        );
        await tester.pumpAndSettle();
        expect(message, findsOneWidget);
      });

      testWidgets('the button opens the page and the panel stays', (
        tester,
      ) async {
        await pumpViewer(tester, mode);
        await showPanel(tester);
        await tester.tap(openButton);
        await tester.pumpAndSettle();
        expect(opened, ['$_work/episodes/2']);
        expect(message, findsOneWidget);
        expect(find.text(_failure), findsNothing);
      });

      testWidgets('a page that cannot be opened is reported', (tester) async {
        browserAnswer = false;
        await pumpViewer(tester, mode);
        await showPanel(tester);
        await tester.tap(openButton);
        await tester.pumpAndSettle();
        expect(find.text(_failure), findsOneWidget);
      });

      testWidgets('it stays with time', (tester) async {
        await pumpViewer(tester, mode);
        await showPanel(tester);
        await tester.pump(const Duration(seconds: 10));
        await tester.pumpAndSettle();
        expect(message, findsOneWidget);
      });

      testWidgets('closing it keeps the position, and it can come back', (
        tester,
      ) async {
        await pumpViewer(tester, mode);
        await showPanel(tester);
        final page = pageNumber(tester);
        final pixels = vertical ? null : scroll(tester).pixels;
        await tester.tap(closeButton);
        await tester.pumpAndSettle();
        expect(message, findsNothing);
        expect(pageNumber(tester), page);
        if (!vertical) expect(scroll(tester).pixels, pixels);

        await press(tester, forward);
        expect(message, findsOneWidget);
      });

      for (final (name, button) in [
        ('open', openButton),
        ('close', closeButton),
      ]) {
        testWidgets('keys still turn back after pressing $name', (
          tester,
        ) async {
          await pumpViewer(tester, mode);
          await showPanel(tester);
          final page = pageNumber(tester);
          final pixels = vertical ? null : scroll(tester).pixels;
          await tester.tap(button);
          await tester.pumpAndSettle();
          await press(tester, back);
          expect(message, findsNothing);
          if (vertical) {
            expect(pageNumber(tester), isNot(page));
          } else {
            expect(scroll(tester).pixels, lessThan(pixels!));
          }
        });
      }

      testWidgets('it moves neither the pages nor the scroll extent', (
        tester,
      ) async {
        await pumpViewer(tester, mode);
        await goToEnd(tester);
        final page = pageNumber(tester);
        final extent = vertical ? null : scroll(tester).maxScrollExtent;
        final size = vertical
            ? tester.getSize(find.byType(VerticalTextPage))
            : null;
        await press(tester, forward);
        expect(message, findsOneWidget);
        expect(pageNumber(tester), page);
        if (vertical) {
          expect(tester.getSize(find.byType(VerticalTextPage)), size);
        } else {
          expect(scroll(tester).maxScrollExtent, extent);
          expect(scroll(tester).pixels, extent);
        }
      });

      testWidgets('the text around it still takes gestures', (tester) async {
        await pumpViewer(tester, mode);
        await showPanel(tester);
        await tester.flingFrom(
          tester.getCenter(find.byType(TextViewerPanel)),
          vertical ? const Offset(-200, 0) : const Offset(0, 200),
          1000,
        );
        await tester.pumpAndSettle();
        expect(message, findsNothing);
      });

      testWidgets('opening another episode drops it', (tester) async {
        final container = await pumpViewer(tester, mode, text: '短い。');
        await press(tester, forward);
        expect(message, findsOneWidget);
        container.read(selectedFileProvider.notifier).selectFile(_ep1);
        await tester.pumpAndSettle();
        expect(message, findsNothing);
        container.read(selectedFileProvider.notifier).selectFile(_ep2);
        await tester.pumpAndSettle();
        expect(message, findsNothing);
      });

      testWidgets('switching the display mode drops it', (tester) async {
        final container = await pumpViewer(tester, mode, text: '短い。');
        await press(tester, forward);
        expect(message, findsOneWidget);
        final notifier = container.read(displayModeProvider.notifier);
        notifier.state = vertical
            ? TextDisplayMode.horizontal
            : TextDisplayMode.vertical;
        await tester.pumpAndSettle();
        expect(message, findsNothing);
        notifier.state = mode;
        await tester.pumpAndSettle();
        expect(message, findsNothing);
      });

      testWidgets('on a one-screen episode, going back gives way to the hint', (
        tester,
      ) async {
        await pumpViewer(tester, mode, text: '短い。');
        await press(tester, forward);
        expect(message, findsOneWidget);
        await press(tester, back);
        expect(message, findsNothing);
        expect(find.textContaining('前話「1_第1話.txt」'), findsOneWidget);
      });

      testWidgets('a larger font that leaves more to read drops it', (
        tester,
      ) async {
        final container = await pumpViewer(tester, mode);
        await showPanel(tester);
        container.read(fontSizeProvider.notifier).previewFontSize(32);
        await tester.pumpAndSettle();
        if (vertical) {
          final parts = pageNumber(tester)!.split(' / ');
          expect(parts[0], isNot(parts[1]), reason: 'sanity: more pages now');
        } else {
          expect(
            scroll(tester).pixels,
            lessThan(scroll(tester).maxScrollExtent),
            reason: 'sanity: more to scroll now',
          );
        }
        expect(message, findsNothing);
      });

      testWidgets('it goes away when more episodes arrive', (tester) async {
        final container = await pumpViewer(
          tester,
          mode,
          file: _ep1,
          only: _ep1,
        );
        await showPanel(tester);
        listed = const [_ep1, _ep2];
        container.invalidate(readingEpisodesProvider);
        await tester.pumpAndSettle();
        expect(message, findsNothing);
      });

      testWidgets('it is not shown before the last episode', (tester) async {
        await pumpViewer(tester, mode, file: _ep1);
        await goToEnd(tester);
        await press(tester, forward);
        expect(message, findsNothing);
        expect(find.textContaining('次話「2_第2話.txt」'), findsOneWidget);
      });

      testWidgets('it is not shown for another site', (tester) async {
        await pumpViewer(tester, mode, siteType: 'aozora');
        await goToEnd(tester);
        await press(tester, forward);
        expect(message, findsNothing);
      });

      testWidgets('it is not shown while the episodes are loading', (
        tester,
      ) async {
        await pumpViewer(
          tester,
          mode,
          episodes: Completer<List<FileEntry>>().future,
        );
        await goToEnd(tester);
        await press(tester, forward);
        expect(message, findsNothing);
      });

      testWidgets('on a phone it is clear of the reading controls', (
        tester,
      ) async {
        usePhoneDisplay(tester);
        await pumpViewer(tester, mode, tts: true);
        await showPanel(tester);
        final bar = find.descendant(
          of: find.byType(TtsControlsBar),
          matching: find.byType(FloatingActionButton),
        );
        expect(bar, findsWidgets);
        final barTop = tester.getRect(bar.first).top;
        for (final part in [message, openButton, closeButton]) {
          final rect = tester.getRect(part);
          expect(rect.bottom, lessThanOrEqualTo(barTop));
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(kPhoneDisplaySize.width));
        }
        await tester.tap(openButton);
        await tester.pumpAndSettle();
        expect(opened, hasLength(1));
      });

      testWidgets('without the controls it clears the home indicator', (
        tester,
      ) async {
        usePhoneDisplay(tester);
        await pumpViewer(tester, mode);
        await showPanel(tester);
        expect(
          tester.getRect(openButton).bottom,
          lessThanOrEqualTo(kPhoneDisplaySize.height - kPhoneBottomInset),
        );
      });
    });
  }

  testWidgets('one wheel tick from the end to the top drops it', (
    tester,
  ) async {
    // Slightly taller than the viewport, so no update lands in between.
    var lines = 1;
    late ProviderContainer container;
    do {
      container = await pumpViewer(
        tester,
        TextDisplayMode.horizontal,
        text: List.filled(lines++, '行').join('\n'),
      );
    } while (scroll(tester).maxScrollExtent == 0);
    expect(scroll(tester).maxScrollExtent, lessThan(100));
    expect(container.read(selectedFileProvider), _ep2);

    scroll(tester).jumpTo(scroll(tester).maxScrollExtent);
    await tester.pumpAndSettle();
    final center = tester.getCenter(find.byType(TextViewerPanel));
    await tester.sendEventToBinding(
      PointerScrollEvent(position: center, scrollDelta: const Offset(0, 100)),
    );
    await tester.pumpAndSettle();
    expect(message, findsOneWidget);

    await tester.sendEventToBinding(
      PointerScrollEvent(position: center, scrollDelta: const Offset(0, -100)),
    );
    await tester.pumpAndSettle();
    expect(scroll(tester).pixels, 0);
    expect(message, findsNothing);
  });
}
