import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:novel_viewer/features/reading_progress/domain/body_position.dart';
import 'package:novel_viewer/features/settings/providers/settings_providers.dart';
import 'package:novel_viewer/features/text_viewer/data/ruby_text_parser.dart';
import 'package:novel_viewer/features/text_viewer/presentation/text_viewer_panel.dart';
import 'package:novel_viewer/features/text_viewer/providers/text_viewer_providers.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_providers.dart';
import 'package:novel_viewer/features/tts/providers/tts_settings_providers.dart';
import 'package:novel_viewer/l10n/app_localizations.dart';
import 'package:novel_viewer/l10n/app_localization_delegates.dart';

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  group('TextViewerPanel - TTS auto scroll (horizontal)', () {
    testWidgets('scrolls to TTS highlight position', (tester) async {
      final longText = List.generate(
        200,
        (i) => '行${i + 1}: テストテキスト内容',
      ).join('\n');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            fileContentProvider.overrideWith((ref) async => longText),
            ttsModelDirProvider.overrideWithValue('/models'),
          ],
          child: const MaterialApp(
            locale: Locale('ja'),
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: SizedBox(height: 400, child: TextViewerPanel()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Get initial scroll offset
      final scrollView = tester.widget<SingleChildScrollView>(
        find.byType(SingleChildScrollView),
      );
      expect(scrollView.controller!.offset, 0.0);

      // Set TTS highlight to a position deep in the text
      final element = tester.element(find.byType(TextViewerPanel));
      final container = ProviderScope.containerOf(element);

      // Calculate offset for line ~150
      final offset = longText.indexOf('行150');
      container
          .read(ttsHighlightRangeProvider.notifier)
          .set(TextRange(start: offset, end: offset + 10));
      await tester.pumpAndSettle();

      // Should have scrolled down
      expect(scrollView.controller!.offset, greaterThan(0.0));
    });

    /// Follows to [sentence] of [content], and expects the line it starts on
    /// to be within the viewport.
    Future<void> expectFollowed(
      WidgetTester tester,
      String content,
      String sentence,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            fileContentProvider.overrideWith((ref) async => content),
            ttsModelDirProvider.overrideWithValue('/models'),
          ],
          child: const MaterialApp(
            locale: Locale('ja'),
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: SizedBox(
                width: 300,
                height: 400,
                child: TextViewerPanel(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final body = BodyPositionMap(parseRubyText(content));
      final start = body.text.indexOf(sentence);
      ProviderScope.containerOf(tester.element(find.byType(TextViewerPanel)))
          .read(ttsHighlightRangeProvider.notifier)
          .set(TextRange(start: start, end: start + sentence.length));
      await tester.pumpAndSettle();

      final editable = tester
          .state<EditableTextState>(find.byType(EditableText))
          .renderEditable;
      final caret = editable.getLocalRectForCaret(
        TextPosition(offset: body.toDisplayOffset(start)),
      );
      final line = MatrixUtils.transformRect(
        editable.getTransformTo(null),
        caret,
      );
      final viewport = tester.getRect(find.byType(SingleChildScrollView));
      expect(line.center.dy, inInclusiveRange(viewport.top, viewport.bottom));
    }

    testWidgets('shows a sentence after paragraphs that wrap', (tester) async {
      final paragraphs = List.generate(40, (i) => '段落$iの長い文章です。' * 12);
      await expectFollowed(
        tester,
        [...paragraphs, '読んでいる文。', ...paragraphs].join('\n'),
        '読んでいる文。',
      );
    });

    testWidgets('shows a sentence after ruby', (tester) async {
      final lines = List.generate(
        80,
        (i) => '行$i<ruby>魔法<rp>(</rp><rt>まほう</rt><rp>)</rp></ruby>の話。',
      );
      await expectFollowed(
        tester,
        [...lines, '読んでいる文。', ...lines].join('\n'),
        '読んでいる文。',
      );
    });

    testWidgets('shows a sentence deep inside one paragraph', (tester) async {
      final filler = '長い段落の中の文章です。' * 100;
      await expectFollowed(tester, '$filler読んでいる文。$filler', '読んでいる文。');
    });
  });
}
