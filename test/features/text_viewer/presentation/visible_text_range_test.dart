import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novel_viewer/features/bookmark/providers/bookmark_providers.dart';
import 'package:novel_viewer/features/file_browser/data/file_system_service.dart';
import 'package:novel_viewer/features/file_browser/providers/file_browser_providers.dart';
import 'package:novel_viewer/features/reading_progress/domain/body_position.dart';
import 'package:novel_viewer/features/reading_progress/domain/reading_progress.dart';
import 'package:novel_viewer/features/reading_progress/providers/reading_position_providers.dart';
import 'package:novel_viewer/features/settings/data/text_display_mode.dart';
import 'package:novel_viewer/features/settings/providers/settings_providers.dart';
import 'package:novel_viewer/features/text_viewer/data/ruby_text_parser.dart';
import 'package:novel_viewer/features/text_viewer/presentation/vertical_text_page.dart';
import 'package:novel_viewer/features/text_viewer/presentation/widgets/text_content_renderer.dart';
import 'package:novel_viewer/features/text_viewer/providers/text_viewer_providers.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_providers.dart';
import 'package:novel_viewer/l10n/app_localization_delegates.dart';
import 'package:novel_viewer/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Paragraphs that wrap, with ruby in each.
final _content = List.generate(
  60,
  (i) => '段落$iの<ruby>魔法<rt>まほう</rt></ruby>の話が続きます。' * 5,
).join('\n');
final _body = BodyPositionMap(parseRubyText(_content));

void main() {
  late ProviderContainer container;

  Future<void> show(
    WidgetTester tester,
    TextDisplayMode mode, {
    Future<ReadingProgress?>? progress,
    double width = 300,
    String? content,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        readingPositionForFileProvider.overrideWith(
          (ref, _) => progress ?? Future.value(null),
        ),
      ],
    );
    await container.read(displayModeProvider.notifier).setMode(mode);
    container
        .read(selectedFileProvider.notifier)
        .selectFile(const FileEntry(name: 'a.txt', path: '/book/a.txt'));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('ja'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                height: 400,
                child: TextContentRenderer(content: content ?? _content),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    container.dispose();
  }

  TextRange? visible() => container.read(visibleTextProvider).measure();

  group('horizontal', () {
    /// The top of the line holding body [offset], measured from the top of
    /// the viewer.
    double lineCenter(WidgetTester tester, int offset) {
      final editable = tester
          .state<EditableTextState>(find.byType(EditableText))
          .renderEditable;
      return MatrixUtils.transformRect(
        editable.getTransformTo(null),
        editable.getLocalRectForCaret(
          TextPosition(offset: _body.toDisplayOffset(offset)),
        ),
      ).center.dy;
    }

    void expectMatchesScreen(WidgetTester tester) {
      final range = visible()!;
      expect(lineCenter(tester, range.start), inInclusiveRange(0, 40));
      if (range.start > 0) {
        expect(lineCenter(tester, range.start - 1), lessThan(20));
      }
      expect(lineCenter(tester, range.end - 1), inInclusiveRange(360, 400));
    }

    testWidgets('is the lines in the viewport', (tester) async {
      await show(tester, TextDisplayMode.horizontal);
      expect(visible()!.start, 0);
      expectMatchesScreen(tester);

      final controller = tester
          .widget<SingleChildScrollView>(find.byType(SingleChildScrollView))
          .controller!;
      controller.jumpTo(controller.position.maxScrollExtent / 2);
      await tester.pumpAndSettle();
      expect(visible()!.start, greaterThan(500));
      expectMatchesScreen(tester);

      controller.jumpTo(controller.position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(visible()!.end, _body.text.length);
      await close(tester);
    });

    // One character more or less on each line adds up to many lines.
    for (final (what, widths, scale) in [
      ('at any width', [for (var w = 300.0; w < 314; w += 2) w], 1.0),
      ('with larger system text', [300.0], 1.3),
    ]) {
      testWidgets('is the lines in the viewport $what', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final content = '長い段落の中の文章です。' * 400;
        for (final width in widths) {
          await show(
            tester,
            TextDisplayMode.horizontal,
            width: width,
            content: content,
          );
          final controller = tester
              .widget<SingleChildScrollView>(find.byType(SingleChildScrollView))
              .controller!;
          controller.jumpTo(controller.position.maxScrollExtent * 0.9);
          await tester.pumpAndSettle();
          final editable = tester
              .state<EditableTextState>(find.byType(EditableText))
              .renderEditable;
          final top = editable.getLineAtOffset(
            editable.getPositionForPoint(const Offset(17, 10)),
          );
          expect(visible()!.start, top.start, reason: 'width $width');

          // Following it leads to the same line.
          container
              .read(ttsHighlightRangeProvider.notifier)
              .set(TextRange(start: top.start, end: top.start + 5));
          await tester.pumpAndSettle();
          expect(visible()!.start, top.start, reason: 'width $width');
          await close(tester);
        }
      });
    }

    testWidgets('the current line is the one in the file', (tester) async {
      await show(tester, TextDisplayMode.horizontal);
      final start = _body.text.indexOf('段落40の');
      container
          .read(ttsHighlightRangeProvider.notifier)
          .set(TextRange(start: start, end: start + 5));
      await tester.pumpAndSettle();
      expect(container.read(currentViewLineProvider), 41);
      await close(tester);
    });
  });

  group('vertical', () {
    void expectMatchesPage(WidgetTester tester) {
      final page = tester.widget<VerticalTextPage>(
        find.byType(VerticalTextPage),
      );
      final range = visible()!;
      expect(range.start, page.pageStartTextOffset);
      // What the page shows, less the breaks its layout added.
      final shown = BodyPositionMap(page.segments).text.replaceAll('\n', '');
      expect(
        _body.text.substring(range.start, range.end).replaceAll('\n', ''),
        shown,
      );
    }

    testWidgets('is the current page', (tester) async {
      await show(tester, TextDisplayMode.vertical);
      expect(visible()!.start, 0);
      expectMatchesPage(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(visible()!.start, greaterThan(0));
      expectMatchesPage(tester);

      container.read(fontSizeProvider.notifier).previewFontSize(24);
      await tester.pumpAndSettle();
      expectMatchesPage(tester);

      for (var i = 0; i < 200; i++) {
        if (visible()!.end == _body.text.length) break;
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pumpAndSettle();
      }
      expect(visible()!.end, _body.text.length);
      expectMatchesPage(tester);
      await close(tester);
    });

    testWidgets('follows a change of the writing mode', (tester) async {
      await show(tester, TextDisplayMode.vertical);
      final page = visible()!;
      final mode = container.read(displayModeProvider.notifier);
      await mode.setMode(TextDisplayMode.horizontal);
      await tester.pumpAndSettle();
      final lines = visible()!;
      expect(lines, isNot(page));
      await mode.setMode(TextDisplayMode.vertical);
      await tester.pumpAndSettle();
      expect(visible(), page);
      await close(tester);
    });
  });

  for (final mode in TextDisplayMode.values) {
    testWidgets('${mode.name}: is unknown until the place is restored', (
      tester,
    ) async {
      final saved = Completer<ReadingProgress?>();
      await show(tester, mode, progress: saved.future);
      expect(visible(), isNull);

      saved.complete(
        ReadingProgress(
          novelId: 'book',
          fileName: 'a.txt',
          updatedAt: DateTime(2026),
          bodyOffset: 1500,
          bodyHash: _body.hash,
        ),
      );
      await tester.pumpAndSettle();
      final range = visible()!;
      expect(range.start, inInclusiveRange(1000, 1500));
      expect(range.end, greaterThan(1500));
      await close(tester);
    });

    testWidgets('${mode.name}: is unknown with no viewer', (tester) async {
      await show(tester, mode);
      expect(visible(), isNotNull);
      await tester.pumpWidget(const SizedBox());
      expect(visible(), isNull);
      container.dispose();
    });
  }
}
