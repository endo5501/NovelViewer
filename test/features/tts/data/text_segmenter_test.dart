import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/text_segmenter.dart';

void main() {
  late TextSegmenter segmenter;

  setUp(() {
    segmenter = const TextSegmenter();
  });

  group('TextSegmenter - sentence splitting', () {
    test('splits at full-width period', () {
      final segments = segmenter.splitIntoSentences('今日は天気です。明日も晴れるでしょう。');

      expect(segments.length, 2);
      expect(segments[0].text, '今日は天気です。');
      expect(segments[0].offset, 0);
      expect(segments[0].length, 8);
      expect(segments[1].text, '明日も晴れるでしょう。');
      expect(segments[1].offset, 8);
      expect(segments[1].length, 11);
    });

    test('splits at exclamation mark', () {
      final segments = segmenter.splitIntoSentences('走れ！速く走れ！');

      expect(segments.length, 2);
      expect(segments[0].text, '走れ！');
      expect(segments[1].text, '速く走れ！');
    });

    test('splits at question mark', () {
      final segments = segmenter.splitIntoSentences('どこへ行くの？知らない。');

      expect(segments.length, 2);
      expect(segments[0].text, 'どこへ行くの？');
      expect(segments[1].text, '知らない。');
    });
  });

  group('TextSegmenter - bracket handling', () {
    test('includes closing bracket after punctuation', () {
      final segments = segmenter.splitIntoSentences('「走れ！」彼は叫んだ。');

      expect(segments.length, 2);
      expect(segments[0].text, '「走れ！」');
      expect(segments[1].text, '彼は叫んだ。');
    });

    test('includes closing double bracket after punctuation', () {
      final segments = segmenter.splitIntoSentences('『本当か？』そう聞いた。');

      expect(segments.length, 2);
      expect(segments[0].text, '『本当か？』');
      expect(segments[1].text, 'そう聞いた。');
    });

    test('includes closing parenthesis after punctuation', () {
      final segments = segmenter.splitIntoSentences('（そうだ。）次の話。');

      expect(segments.length, 2);
      expect(segments[0].text, '（そうだ。）');
      expect(segments[1].text, '次の話。');
    });
  });

  group('TextSegmenter - newline splitting', () {
    test('splits at newlines', () {
      final segments = segmenter.splitIntoSentences('第一章\n物語の始まり。');

      expect(segments.length, 2);
      expect(segments[0].text, '第一章');
      expect(segments[1].text, '物語の始まり。');
    });

    test('skips empty segments from consecutive newlines', () {
      final segments = segmenter.splitIntoSentences('前文。\n\n後文。');

      expect(segments.length, 2);
      expect(segments[0].text, '前文。');
      expect(segments[1].text, '後文。');
    });
  });

  group('TextSegmenter - ruby tag stripping', () {
    test('strips ruby tags and uses ruby text for reading', () {
      final segments = segmenter.splitIntoSentences(
        '<ruby>漢字<rp>(</rp><rt>かんじ</rt><rp>)</rp></ruby>を読む。',
      );

      expect(segments.length, 1);
      expect(segments[0].text, 'かんじを読む。');
    });

    test('strips multiple ruby tags', () {
      final segments = segmenter.splitIntoSentences(
        '<ruby>東京<rt>とうきょう</rt></ruby>の<ruby>空<rt>そら</rt></ruby>。',
      );

      expect(segments.length, 1);
      expect(segments[0].text, 'とうきょうのそら。');
    });
  });

  group('TextSegmenter - offset tracking', () {
    test('tracks offsets correctly through segments', () {
      final segments = segmenter.splitIntoSentences('あ。い。う。');

      expect(segments.length, 3);
      expect(segments[0].offset, 0);
      expect(segments[0].length, 2);
      expect(segments[1].offset, 2);
      expect(segments[1].length, 2);
      expect(segments[2].offset, 4);
      expect(segments[2].length, 2);
    });

    test('tracks offsets with newlines', () {
      final segments = segmenter.splitIntoSentences('あ\nい');

      expect(segments.length, 2);
      expect(segments[0].offset, 0);
      expect(segments[0].length, 1);
      expect(segments[1].offset, 2);
      expect(segments[1].length, 1);
    });
  });

  group('TextSegmenter - ruby tag with rb element', () {
    test('strips ruby tags with rb element', () {
      final segments = segmenter.splitIntoSentences(
        '<ruby><rb>漢字</rb><rt>かんじ</rt></ruby>を読む。',
      );

      expect(segments.length, 1);
      expect(segments[0].text, 'かんじを読む。');
      expect(segments[0].offset, 0);
      expect(segments[0].length, 6); // base text length: 漢字を読む。
    });

    test('strips ruby tags with rb and rp elements', () {
      final segments = segmenter.splitIntoSentences(
        '<ruby><rb>漢字</rb><rp>(</rp><rt>かんじ</rt><rp>)</rp></ruby>を読む。',
      );

      expect(segments.length, 1);
      expect(segments[0].text, 'かんじを読む。');
      expect(segments[0].offset, 0);
      expect(segments[0].length, 6); // base text length: 漢字を読む。
    });

    test('produces same ruby text for rb format', () {
      const input =
          '<ruby><rb>東京</rb><rt>とうきょう</rt></ruby>の<ruby>空<rt>そら</rt></ruby>。';
      final segments = segmenter.splitIntoSentences(input);

      final plainText = segments.map((s) => s.text).join();
      expect(plainText, 'とうきょうのそら。');
    });
  });

  group('TextSegmenter - trim offset correction', () {
    test('adjusts offset for leading whitespace at newline split', () {
      final segments = segmenter.splitIntoSentences('テスト。\n　第二章\n次の行。');

      expect(segments.length, 3);
      expect(segments[0].text, 'テスト。');
      expect(segments[0].offset, 0);

      // '　第二章' has leading full-width space, trim should adjust offset
      expect(segments[1].text, '第二章');
      expect(segments[1].offset, 6); // position of '第', not '　'
      expect(segments[1].length, 3);

      expect(segments[2].text, '次の行。');
      expect(segments[2].offset, 10);
    });

    test('adjusts offset for trailing whitespace at remaining text', () {
      final segments = segmenter.splitIntoSentences('テスト。\n　章末　');

      expect(segments.length, 2);
      expect(segments[1].text, '章末');
      expect(segments[1].offset, 6); // after leading full-width space
      expect(segments[1].length, 2);
    });
  });

  group('TextSegmenter - sentence ender trim', () {
    test('trims leading whitespace in sentence ender path after newline', () {
      // After newline, leading whitespace before sentence with punctuation
      final segments = segmenter.splitIntoSentences('前文。\n　後文。');

      expect(segments.length, 2);
      expect(segments[0].text, '前文。');
      // '　後文。' has leading full-width space; offset should skip it
      expect(segments[1].text, '後文。');
      expect(segments[1].offset, 5); // position of '後', not '　'
      expect(segments[1].length, 3);
    });
  });

  group('TextSegmenter - ruby text with base text offsets', () {
    test('offset and length use base text coordinates', () {
      final segments = segmenter.splitIntoSentences(
        '<ruby>魔法杖職人<rt>ワンドメーカー</rt></ruby>は言った。次の文。',
      );

      expect(segments.length, 2);
      // text uses ruby text (furigana) for TTS
      expect(segments[0].text, 'ワンドメーカーは言った。');
      // offset/length use base text coordinates for UI highlight
      expect(segments[0].offset, 0);
      expect(segments[0].length, 10); // base: 魔法杖職人は言った。
      expect(segments[1].text, '次の文。');
      expect(segments[1].offset, 10);
      expect(segments[1].length, 4);
    });

    test('falls back to base text when rt is empty', () {
      final segments = segmenter.splitIntoSentences(
        '<ruby>漢字<rt></rt></ruby>を読む。',
      );

      expect(segments.length, 1);
      expect(segments[0].text, '漢字を読む。');
    });

    test('falls back to base text when rt is whitespace-only', () {
      final segments = segmenter.splitIntoSentences(
        '<ruby>漢字<rt> </rt></ruby>を読む。',
      );

      expect(segments.length, 1);
      expect(segments[0].text, '漢字を読む。');
    });

    test('handles punctuation inside rt without crashing', () {
      final segments = segmenter.splitIntoSentences(
        '<ruby>漢字<rt>かんじ。</rt></ruby>を読む。',
      );

      expect(segments, isNotEmpty);
    });
  });

  group('TextSegmenter - length-based splitting', () {
    test('does not split sentence under 200 characters', () {
      final text = 'あ' * 150;
      final segments = segmenter.splitIntoSentences(text);

      expect(segments.length, 1);
      expect(segments[0].text, text);
    });

    test('splits sentence over 200 characters at comma', () {
      // 180 chars + comma + 69 chars = 250 chars total
      final text = '${'あ' * 180}、${'い' * 69}';
      final segments = segmenter.splitIntoSentences(text);

      expect(segments.length, 2);
      expect(segments[0].text, '${'あ' * 180}、');
      expect(segments[1].text, 'い' * 69);
    });

    test('force-splits sentence over 200 characters with no comma', () {
      final text = 'あ' * 300;
      final segments = segmenter.splitIntoSentences(text);

      expect(segments.length, 2);
      expect(segments[0].text, 'あ' * 200);
      expect(segments[1].text, 'あ' * 100);
    });

    test('splits at last comma within 200 characters when multiple commas', () {
      // commas at 80, 160, 280 in a 400 char sentence
      final text = '${'あ' * 80}、${'い' * 79}、${'う' * 119}、${'え' * 119}';
      final segments = segmenter.splitIntoSentences(text);

      // First split at position 161 (comma at 160+1 for the comma char)
      // The last comma within first 200 chars is at position 161
      expect(segments.length >= 2, isTrue);
      // First segment should end at or before 200 characters
      expect(segments[0].text.length, lessThanOrEqualTo(201));
    });

    test(
      'sentence-ending punctuation takes priority over length splitting',
      () {
        // Period at position 120, total 250 chars
        final text = '${'あ' * 120}。${'い' * 129}';
        final segments = segmenter.splitIntoSentences(text);

        expect(segments.length, 2);
        expect(segments[0].text, '${'あ' * 120}。');
        // Second segment is 129 chars, under 200, so no further split
        expect(segments[1].text, 'い' * 129);
      },
    );

    test('recursively splits very long sentence (500+ chars)', () {
      // 500 chars with commas at 150 and 320
      final text = '${'あ' * 150}、${'い' * 169}、${'う' * 179}';
      final segments = segmenter.splitIntoSentences(text);

      // Should be split into 3 segments
      expect(segments.length, 3);
      for (final segment in segments) {
        expect(segment.text.length, lessThanOrEqualTo(201));
      }
    });

    test('ruby text with long reading preserves ruby in segments', () {
      // Display text is short (6 chars), spoken text is long (225 chars)
      final reading = 'あ' * 220;
      final input = '<ruby>難読語<rt>$reading</rt></ruby>です。';
      final segments = segmenter.splitIntoSentences(input);

      // Spoken text should contain the ruby reading, not base text
      final allText = segments.map((s) => s.text).join();
      expect(allText, contains('あ'));
      expect(allText, isNot(contains('難読語')));
    });
  });

  group('TextSegmenter - English sentence splitting', () {
    test('splits English text at period followed by space', () {
      final segments = segmenter.splitIntoSentences(
        'Hello world. Goodbye world.',
      );

      expect(segments.length, 2);
      expect(segments[0].text, 'Hello world.');
      expect(segments[1].text, 'Goodbye world.');
    });

    test('splits at question mark and exclamation mark', () {
      final segments = segmenter.splitIntoSentences(
        'Who are you? Run away! Now.',
      );

      expect(segments.length, 3);
      expect(segments[0].text, 'Who are you?');
      expect(segments[1].text, 'Run away!');
      expect(segments[2].text, 'Now.');
    });

    test('does not split at a decimal point', () {
      final segments = segmenter.splitIntoSentences('The value is 3.14 today.');

      expect(segments.length, 1);
      expect(segments[0].text, 'The value is 3.14 today.');
    });

    test('splits long English sentence at comma, not mid-word', () {
      // 1 long clause (>200 chars) with commas; must split at a comma.
      final clauseA = 'word ' * 30; // 150 chars incl trailing space
      final clauseB = 'item ' * 30;
      final text = '${clauseA.trim()}, ${clauseB.trim()}.';
      final segments = segmenter.splitIntoSentences(text);

      expect(segments.length, greaterThanOrEqualTo(2));
      // First segment must end exactly at the comma boundary.
      expect(segments[0].text, endsWith(','));
    });

    test('force-splits long English sentence at a space, never mid-word', () {
      // >200 chars, no comma, words separated by spaces.
      final text = 'alpha ' * 60; // 360 chars, no punctuation
      final segments = segmenter.splitIntoSentences(text.trim());

      expect(segments.length, greaterThanOrEqualTo(2));
      // No segment may end in the middle of the word "alpha".
      for (final segment in segments) {
        final words = segment.text.trim().split(RegExp(r'\s+'));
        for (final word in words) {
          expect(word, 'alpha');
        }
      }
    });

    test('splits dialogue at period before closing quote', () {
      final segments = segmenter.splitIntoSentences(
        'He said "OK." She replied.',
      );

      expect(segments.length, 2);
      expect(segments[0].text, 'He said "OK."');
      expect(segments[1].text, 'She replied.');
    });

    test('splits after closing paren that follows a period', () {
      final segments = segmenter.splitIntoSentences(
        '(Note: optional.) Continue on.',
      );

      expect(segments.length, 2);
      expect(segments[0].text, '(Note: optional.)');
      expect(segments[1].text, 'Continue on.');
    });

    test('does not split when closing bracket is followed by a word', () {
      // Period + closing quote immediately followed by a letter (no space):
      // the bracket-skipped lookahead is not whitespace, so it is not a
      // sentence boundary and the text stays as one segment.
      final segments = segmenter.splitIntoSentences(
        'A."Bcd and more text follows here.',
      );

      expect(segments.length, 1);
      expect(segments[0].text, 'A."Bcd and more text follows here.');
    });

    test('offsets stay aligned when long English sentence is space-split', () {
      // ~450 chars, no comma → forces multiple whitespace splits.
      final text = ('alpha ' * 75).trim();
      final segments = segmenter.splitIntoSentences(text);

      expect(segments.length, greaterThanOrEqualTo(2));
      // For plain (non-ruby) text, each segment's [offset, offset+length)
      // range must map back to exactly the segment text in the source.
      for (final segment in segments) {
        expect(
          text.substring(segment.offset, segment.offset + segment.length),
          segment.text,
        );
      }
    });

    test('reported paragraph splits at sentence/comma boundaries', () {
      const text =
          'Getting an agent into production takes more than a good prompt. '
          'The agent needs somewhere to run the code it writes, credentials '
          'to reach your data, observable sessions, and infrastructure that '
          'scales with usage. On the Applied AI team, we work at the '
          'intersection of product, research, and the customers building on '
          'Claude—and we see the same pattern repeatedly: infrastructure is '
          'what separates a prototype from a production agent. All too often, '
          'teams burn development cycles on security, state management, '
          'permissioning, and harness tuning.';

      final segments = segmenter.splitIntoSentences(text);

      // First sentence is short and must stand alone.
      expect(
        segments.first.text,
        'Getting an agent into production takes more than a good prompt.',
      );

      // Every non-final segment must end at a clause/sentence boundary
      // (period or comma), never in the middle of a word.
      for (var i = 0; i < segments.length - 1; i++) {
        final segText = segments[i].text;
        final last = segText.substring(segText.length - 1);
        expect(
          {'.', ',', '!', '?'}.contains(last),
          isTrue,
          reason: 'segment "${segments[i].text}" ends mid-word with "$last"',
        );
      }
    });
  });

  group('TextSegmenter - edge cases', () {
    test('returns empty list for empty string', () {
      final segments = segmenter.splitIntoSentences('');
      expect(segments, isEmpty);
    });

    test('returns single segment for text without sentence enders', () {
      final segments = segmenter.splitIntoSentences('ここにはまだ続きがある');

      expect(segments.length, 1);
      expect(segments[0].text, 'ここにはまだ続きがある');
    });

    test('handles only whitespace', () {
      final segments = segmenter.splitIntoSentences('\n\n\n');
      expect(segments, isEmpty);
    });
  });

  group('startSegmentIndexForOffset', () {
    // Resolves the playback start segment from a selection offset. It works
    // off the freshly segmented text, so a segment with no stored audio is
    // still a valid start position.
    // Built here rather than from the `late segmenter` above, which is only
    // assigned in setUp and so is not available while the group body runs.
    final segments = const TextSegmenter().splitIntoSentences('文1。文2。文3。');
    // offsets: 0, 3, 6

    test('null offset starts at segment 0', () {
      expect(startSegmentIndexForOffset(segments, null), 0);
    });

    test('offset inside a segment selects that segment', () {
      expect(startSegmentIndexForOffset(segments, 4), 1);
      expect(startSegmentIndexForOffset(segments, 5), 1);
    });

    test('offset exactly on a segment boundary selects that segment', () {
      expect(startSegmentIndexForOffset(segments, 3), 1);
      expect(startSegmentIndexForOffset(segments, 6), 2);
    });

    test('offset past the last segment selects the last segment', () {
      expect(startSegmentIndexForOffset(segments, 9999), 2);
    });

    test('offset before the first segment falls back to segment 0', () {
      final indented = const TextSegmenter().splitIntoSentences('　文1。文2。');
      expect(indented.first.offset, greaterThan(0));
      expect(startSegmentIndexForOffset(indented, 0), 0);
    });

    test('empty segment list yields 0', () {
      expect(startSegmentIndexForOffset(const [], 42), 0);
    });
  });

  group('startOffsetInView', () {
    List<TextSegment> split(String text) =>
        const TextSegmenter().splitIntoSentences(text);
    // Starts at 0, 4 and 8.
    final sentences = split('一文目。二文目。三文目。');

    test('is the start of the first sentence that starts in view', () {
      expect(startOffsetInView(sentences, 4, 12), 4);
      expect(startOffsetInView(sentences, 0, 12), 0);
    });

    test('passes over the rest of a sentence from before the view', () {
      expect(startOffsetInView(sentences, 2, 12), 4);
    });

    test('is the sentence in view when none starts there', () {
      expect(startOffsetInView(sentences, 5, 7), 4);
      // The one after starts where the view ends, just out of it.
      expect(startOffsetInView(sentences, 5, 8), 4);
    });

    test('is the last sentence when only blank lines are in view', () {
      expect(startOffsetInView(split('一文目。二文目。\n\n\n'), 9, 11), 4);
    });

    test('is the first sentence when the view ends before it', () {
      expect(startOffsetInView(split('\n\n\n一文目。'), 0, 2), 3);
    });

    test('is the beginning when there is nothing to read', () {
      expect(startOffsetInView(const [], 0, 3), 0);
    });
  });
}
