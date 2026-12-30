import 'dart:async';
import 'package:novel_viewer/features/reading_progress/domain/body_position.dart';
import 'package:novel_viewer/features/reading_progress/domain/reading_progress.dart';
import 'package:novel_viewer/features/reading_progress/data/reading_position_writer.dart';
import 'package:novel_viewer/features/reading_progress/providers/reading_position_providers.dart';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show RenderEditable;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:novel_viewer/features/bookmark/providers/bookmark_providers.dart';
import 'package:novel_viewer/features/episode_navigation/domain/episode_boundary_prompt.dart';
import 'package:novel_viewer/features/episode_navigation/domain/file_entry_start_intent.dart';
import 'package:novel_viewer/features/episode_navigation/providers/adjacent_files_provider.dart';
import 'package:novel_viewer/features/episode_navigation/providers/episode_navigation_controller.dart';
import 'package:novel_viewer/features/episode_navigation/providers/pending_file_entry_intent_provider.dart';
import 'package:novel_viewer/features/episode_source_page/presentation/episode_end_panel.dart';
import 'package:novel_viewer/features/episode_source_page/providers/episode_source_providers.dart';
import 'package:novel_viewer/features/file_browser/providers/file_browser_providers.dart';
import 'package:novel_viewer/features/llm_summary/domain/mark_matcher.dart';
import 'package:novel_viewer/features/llm_summary/presentation/analysis_runner.dart';
import 'package:novel_viewer/features/llm_summary/providers/hover_popup_provider.dart';
import 'package:novel_viewer/features/llm_summary/providers/llm_summary_providers.dart';
import 'package:novel_viewer/features/llm_summary/providers/marked_words_provider.dart';
import 'package:novel_viewer/features/settings/data/text_display_mode.dart';
import 'package:novel_viewer/features/settings/providers/settings_providers.dart';
import 'package:novel_viewer/features/text_search/providers/text_search_providers.dart';
import 'package:novel_viewer/features/text_viewer/data/scroll_boundary_detection.dart';
import 'package:novel_viewer/features/text_viewer/data/parsed_segments_cache_provider.dart';
import 'package:novel_viewer/features/text_viewer/data/ruby_text_parser.dart';
import 'package:novel_viewer/features/text_viewer/data/text_segment.dart';
import 'package:novel_viewer/features/text_viewer/presentation/ruby_text_builder.dart';
import 'package:novel_viewer/features/keyboard_shortcuts/data/shortcut_intents.dart';
import 'package:novel_viewer/features/text_viewer/presentation/vertical_text_viewer.dart';
import 'package:novel_viewer/features/text_viewer/presentation/widgets/vertical_context_menu.dart';
import 'package:novel_viewer/features/text_viewer/providers/text_viewer_providers.dart';
import 'package:novel_viewer/features/tts/data/tts_dictionary_repository.dart';
import 'package:novel_viewer/features/tts/presentation/dictionary_context_menu.dart';
import 'package:novel_viewer/features/tts/presentation/tts_dictionary_dialog.dart';
import 'package:novel_viewer/features/tts/providers/tts_audio_database_provider.dart';
import 'package:novel_viewer/features/tts/providers/tts_availability_provider.dart';
import 'package:novel_viewer/shared/gestures/pointer_kinds.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_providers.dart';
import 'package:novel_viewer/shared/database/folder_db_key.dart';
import 'package:novel_viewer/l10n/app_localizations.dart';
import 'package:novel_viewer/shared/utils/content_hash.dart';

/// Returns the global character offset where each line starts in [content].
/// Index N (0-based) holds the start offset of the (N+1)th line.
///
/// This counts raw content characters and so is **not** suitable for feeding
/// into [TextPainter.getOffsetForCaret] when the TextSpan tree contains
/// [WidgetSpan]s (each [WidgetSpan] collapses a multi-character markup run
/// in the raw content down to a single placeholder character in the painter).
/// For TextPainter-space offsets, use [computeTextPainterLineStartOffsets].
@visibleForTesting
List<int> computeLineStartOffsets(String content) {
  final offsets = <int>[0];
  for (var i = 0; i < content.length; i++) {
    if (content.codeUnitAt(i) == 0x0A) offsets.add(i + 1);
  }
  return offsets;
}

/// Returns the TextPainter caret offset where each line starts when [segments]
/// are flattened into the `TextSpan` tree built by `buildRubyTextSpans` (one
/// caret unit per plain character, one caret unit per ruby [WidgetSpan]
/// regardless of the markup length in the original file).
///
/// This is the offset space [TextPainter.getOffsetForCaret] expects, so it is
/// what `_measureLineNumberOffset` and `_bookmarkLineYsFor` must use to land
/// on the correct rendered line.
@visibleForTesting
List<int> computeTextPainterLineStartOffsets(List<TextSegment> segments) {
  final offsets = <int>[0];
  var painterOffset = 0;
  for (final seg in segments) {
    switch (seg) {
      case PlainTextSegment(:final text):
        for (var i = 0; i < text.length; i++) {
          if (text.codeUnitAt(i) == 0x0A) {
            offsets.add(painterOffset + i + 1);
          }
        }
        painterOffset += text.length;
      case RubyTextSegment():
        painterOffset += 1; // WidgetSpan placeholder = 1 caret unit
    }
  }
  return offsets;
}

/// Returns the Y coordinate of the caret at [globalCharOffset] when
/// [textSpan] is laid out with [maxWidth].
///
/// [globalCharOffset] is in TextPainter caret-offset space — for content
/// containing ruby annotations, compute it via
/// [computeTextPainterLineStartOffsets] (which collapses each
/// [WidgetSpan] to one caret unit) rather than from raw content offsets.
///
/// Each [WidgetSpan] is given placeholder dimensions by
/// [_placeholderDimensionsFor]: for [RubyTextWidget] the width is measured
/// exactly with a sub-TextPainter over the base and ruby text (so half-width
/// glyphs are not double-counted) and the height is approximated as
/// `1.5 × fontSize` to account for the ruby gloss stacked above the base.
@visibleForTesting
double measureCharOffsetY({
  required InlineSpan textSpan,
  required int globalCharOffset,
  required double maxWidth,
  required double fontSize,
}) {
  final dims = _placeholderDimensionsFor(textSpan, fontSize);
  final painter = TextPainter(
    text: textSpan,
    textDirection: TextDirection.ltr,
    textWidthBasis: TextWidthBasis.parent,
  );
  if (dims.isNotEmpty) painter.setPlaceholderDimensions(dims);
  painter.layout(maxWidth: maxWidth);
  final offset = painter.getOffsetForCaret(
    TextPosition(offset: globalCharOffset),
    Rect.zero,
  );
  painter.dispose();
  return offset.dy;
}

List<PlaceholderDimensions> _placeholderDimensionsFor(
  InlineSpan span,
  double fontSize,
) {
  final dims = <PlaceholderDimensions>[];
  span.visitChildren((child) {
    if (child is WidgetSpan) {
      final w = child.child;
      if (w is RubyTextWidget) {
        // Width estimate: `chars * fontSize` is correct for full-width CJK
        // glyphs (~1em each) but ~2× too wide for half-width Latin / kana.
        // Measure both base and ruby text via TextPainter so the placeholder
        // matches the actual `Column[rubyText, base]` width exactly, which
        // keeps line wrap aligned with SelectableText.rich.
        final baseLineStyle = (w.baseStyle ?? const TextStyle()).copyWith(
          height: 1.0,
        );
        final basePainter = TextPainter(
          text: TextSpan(text: w.base, style: baseLineStyle),
          textDirection: TextDirection.ltr,
        )..layout();
        final baseWidth = basePainter.width;
        basePainter.dispose();

        final rubyStyle = baseLineStyle.copyWith(fontSize: fontSize * 0.5);
        final rubyPainter = TextPainter(
          text: TextSpan(text: w.rubyText, style: rubyStyle),
          textDirection: TextDirection.ltr,
        )..layout();
        final rubyWidth = rubyPainter.width;
        rubyPainter.dispose();

        final width = baseWidth > rubyWidth ? baseWidth : rubyWidth;
        // Ruby (≈0.5 × fontSize) stacked above base (≈1.0 × fontSize).
        final height = fontSize * 1.5;
        dims.add(
          PlaceholderDimensions(
            size: Size(width, height),
            alignment: child.alignment,
          ),
        );
      } else {
        dims.add(
          PlaceholderDimensions(size: Size.zero, alignment: child.alignment),
        );
      }
    }
    return true;
  });
  return dims;
}

/// Renders the text content of the currently open file in either horizontal
/// (SelectableText.rich) or vertical (VerticalTextViewer) mode. Owns the
/// scroll controller, search/TTS highlight application, ruby parsing cache
/// lookup, dictionary context-menu launch, bookmark indicators, and the
/// auto-scroll-to-TTS-highlight + manual-scroll-stops-TTS interactions.
class TextContentRenderer extends ConsumerStatefulWidget {
  const TextContentRenderer({super.key, required this.content});

  final String content;

  @override
  ConsumerState<TextContentRenderer> createState() =>
      _TextContentRendererState();
}

class _TextContentRendererState extends ConsumerState<TextContentRenderer> {
  /// Vertical inset between the scroll view's origin and the first text line
  /// (the `SingleChildScrollView`'s `EdgeInsets.all(16)`). Painter coordinates
  /// are relative to the text, scroll offsets to the scroll view, so every
  /// conversion between the two has to cross this gap — capture subtracts it,
  /// restore adds it back. Skipping either side makes the saved position creep
  /// by a line on each round trip.
  static const double _scrollPadding = 16.0;

  BodyPositionMap? _bodyMap;
  ReadingProgress? _positionRecord;
  String? _positionFile;
  String? _positionContent;
  bool _positionLoaded = false;
  bool _positionCancelled = false;
  bool _positionAdjusting = false;
  bool _positionCapturePending = false;
  int? _bodyAnchor;
  Object? _positionLayout;

  /// Of the horizontal text, to measure it by.
  final _horizontalTextKey = GlobalKey();

  /// The horizontal text as it is on screen, or null before it is.
  ///
  /// Positions are asked of it rather than of a layout of our own: any
  /// difference in width, text scale or weight moves every line break, which
  /// adds up over an episode.
  RenderEditable? get _horizontalText {
    final state = _horizontalTextKey.currentState;
    if (state is! TextSelectionGestureDetectorBuilderDelegate) return null;
    return (state as TextSelectionGestureDetectorBuilderDelegate)
        .editableTextKey
        .currentState
        ?.renderEditable;
  }

  /// Set while a restoration the reader asked for is pending. Unlike the one
  /// that comes with opening a file, it outranks the sentence being read.
  bool _positionRequested = false;

  void _cancelPositionRestore() {
    _positionCancelled = true;
    _positionAdjusting = false;
  }

  void _saveBodyAnchor() {
    final record = _positionRecord;
    final anchor = _bodyAnchor;
    if (record == null || anchor == null || !_positionLoaded) return;
    if (ref.read(selectedFileProvider)?.path != _positionFile) return;
    ref
        .read(readingPositionWriterProvider)
        .observe(
          PositionSnapshot(
            record.novelId,
            record.fileName,
            anchor,
            _bodyMap!.hash,
          ),
        );
  }

  late final VisibleText _visibleText;

  /// The page the vertical viewer last laid out: its start, and the start of
  /// the next page unless it is the last.
  (int, int?)? _verticalPage;

  /// See [VisibleText.measure].
  TextRange? _measureVisibleText() {
    final body = _bodyMap;
    if (!mounted ||
        body == null ||
        !_positionLoaded ||
        ref.read(selectedFileProvider)?.path != _positionFile) {
      return null;
    }
    if (ref.read(displayModeProvider) == TextDisplayMode.vertical) {
      final page = _verticalPage;
      if (page == null) return null;
      final (start, next) = page;
      return TextRange(start: start, end: next ?? body.text.length);
    }
    if (_positionAdjusting || !_scrollController.hasClients) return null;
    final first = _bodyLineAt(0);
    final last = _bodyLineAt(_scrollController.position.viewportDimension);
    if (first == null || last == null) return null;
    return TextRange(start: first.start, end: last.end);
  }

  /// The line [fromTop] below the top of the horizontal viewport, in body
  /// coordinates. At 0 it is the first line shown, and at the height of the
  /// viewport the last.
  TextRange? _bodyLineAt(double fromTop) {
    final text = _horizontalText;
    if (text == null) return null;
    final half = text.preferredLineHeight / 2;
    final top = (_scrollController.offset - _scrollPadding).clamp(
      0.0,
      double.infinity,
    );
    final y = fromTop == 0
        ? top + half
        : _scrollController.offset - _scrollPadding + fromTop - half;
    final line = text.getLineAtOffset(
      text.getPositionForPoint(text.localToGlobal(Offset(0, y))),
    );
    return TextRange(
      start: _bodyMap!.fromDisplayOffset(line.start),
      end: _bodyMap!.fromDisplayOffset(line.end),
    );
  }

  void _captureBodyPosition() {
    // Runs from the _scrollController listener, which can fire after the
    // element is gone; every `ref.read` below would throw then.
    if (!mounted) return;
    if (ref.read(displayModeProvider) != TextDisplayMode.horizontal) return;
    if (!_positionLoaded ||
        _positionAdjusting ||
        !_scrollController.hasClients) {
      return;
    }
    if (_bodyMap == null) return;
    final line = _bodyLineAt(0);
    if (line == null) return;
    _bodyAnchor = line.start;
    _saveBodyAnchor();
  }

  final ScrollController _scrollController = ScrollController();
  // Focus for the horizontal viewer so the page-scroll arrow keys only act
  // while this viewer holds focus (scoped, not global).
  final FocusNode _horizontalFocusNode = FocusNode(
    debugLabel: 'horizontalViewer',
  );
  String? _lastScrollKey;
  bool _isTtsScrolling = false;
  int _lastReportedViewLine = 0;
  // Memoised hash of `widget.content`. Recomputed only when the content
  // identity changes — sha256 over a 100KB+ novel is expensive on each
  // build (font/theme/playback ticks all rebuild this widget).
  String? _contentHash;
  // Last TTS highlight range we already scrolled to. Guards against
  // re-firing the auto-scroll animation on unrelated rebuilds while TTS
  // is active.
  TextRange? _lastTtsScrolledRange;

  // Memoised TextSpan tree for the horizontal mode. buildRubyTextSpans is
  // O(text.length × marks) and runs on every rebuild (font/theme/playback
  // tick), so the cache key compares its inputs by identity / value and we
  // reuse the previous tree when nothing changed.
  TextSpan? _cachedTextSpan;
  String? _cachedTextSpanContent;
  TextStyle? _cachedTextSpanStyle;
  String? _cachedTextSpanQuery;
  TextRange? _cachedTextSpanTtsRange;
  Map<String, MarkStyle>? _cachedTextSpanMarkedWords;
  Brightness? _cachedTextSpanBrightness;

  // What a tap in horizontal mode needs to resolve a word, kept alongside the
  // span cache because it is derived from the same two inputs.
  List<MarkSpan> _marks = const [];
  List<TextSegment> _segments = const [];

  // The caret position SelectableText last reported for a tap, and the screen
  // position of the touch that is waiting to be resolved against it.
  //
  // The caret is remembered rather than acted on directly: on iOS a repeat
  // tap at the same spot leaves the selection unchanged, so no change is
  // reported, and resolving from the notification alone would make the second
  // tap on a word do nothing.
  late final HoverPopupNotifier _hoverPopup;

  TextPosition? _lastTapCaret;
  Offset? _pendingTouchTap;

  /// Where the touch was that the remembered caret belongs to. A later touch
  /// may reuse that caret only from the same place: a tap that reports no
  /// caret of its own did so either because nothing moved — the reader
  /// tapping the same word again — or because the platform read the gesture
  /// as something else, a double tap or a press inside an existing
  /// selection. Only the first deserves the old answer.
  Offset? _lastTapCaretPosition;

  /// Whether a caret has been reported for the touch now on the text.
  bool _tapReportedCaret = false;

  /// Where the touch now on the text first landed, or null when the pointer
  /// is not one that needs this path. A drag ends with a pointer-up over the
  /// text exactly as a tap does, so without the starting point there is
  /// nothing to tell the two apart, and the end of a scroll would reopen the
  /// word the reader last tapped.
  Offset? _touchDownPosition;

  // Cached TextPainter-space offsets of each line start, derived from the
  // parsed segments (so that ruby `WidgetSpan`s count as 1 caret unit each
  // rather than the raw markup length). Indexed by 0-based line number.
  // Invalidated when `widget.content` identity changes (see didUpdateWidget).
  List<int>? _lineStartOffsets;

  // Memoised bookmark icon Y positions. Keyed by (content, textStyle,
  // maxWidth) — the values that actually affect the rendered text layout.
  // We deliberately do NOT key on textSpan identity because the cached
  // span is rebuilt on every TTS tick, mark change, brightness flip, and
  // search-query change, none of which affect line wrapping; keying on
  // those would force a full TextPainter relayout per TTS tick on a
  // 100K+ character document.
  String? _cachedBookmarkLayoutContent;
  TextStyle? _cachedBookmarkLayoutStyle;
  double? _cachedBookmarkLayoutMaxWidth;
  Map<int, double>? _cachedBookmarkLineYs;

  // Bookmark jumps are one-shot (the provider is cleared in the post-frame
  // callback), so a normal "same-value" guard like _lastScrollKey would
  // prevent re-jumping to the same line. Instead, gate scheduling on a
  // pending flag that resets when the queued callback runs.
  bool _bookmarkScrollPending = false;

  // True when a `FileEntryStartIntent.fromEnd` was consumed and we still owe
  // a `jumpTo(maxScrollExtent)` once layout settles. Cleared after the jump.
  bool _jumpToEndPending = false;

  // True when a `FileEntryStartIntent.fromStart` was consumed and we still
  // owe a `jumpTo(0)` once the new content has settled. Cleared after the
  // jump. Without this, the ScrollController retains the previous file's
  // pixel offset across a content swap and the user lands mid-file instead
  // of at the top.
  bool _jumpToStartPending = false;

  // Two-step boundary confirmation, shared with the vertical viewer. A
  // key/wheel input at a scroll edge arms a hint; only a second, deliberate
  // input in the same direction switches the file.
  final EpisodeBoundaryPrompt _boundaryPrompt = EpisodeBoundaryPrompt();

  @override
  void initState() {
    super.initState();
    // Held rather than read on each use: a pointer leaving a marked word can
    // arrive while this widget is being taken out of the tree, and `ref` is
    // not usable then. The notifier outlives the widget, so the popup is
    // still put away properly.
    _hoverPopup = ref.read(hoverPopupProvider.notifier);
    _visibleText = ref.read(visibleTextProvider)..attach(_measureVisibleText);
    _scrollController.addListener(_updateCurrentViewLine);
    _boundaryPrompt.addListener(_onBoundaryPromptChanged);
    // One State serves both modes, so the prompt would otherwise survive a
    // switch: the vertical viewer has its own, and with single-screen content
    // re-attaching the horizontal scroll view emits no scroll notification to
    // clear this one incidentally.
    ref.listenManual(displayModeProvider, (prev, next) {
      if (prev != next) _boundaryPrompt.reset();
    });
    // Reset current view line when the user switches files.
    ref.listenManual(selectedFileProvider, (prev, next) {
      if (prev?.path != next?.path) {
        // A selection offset only addresses the content it was made in, and
        // neither viewer reports the selection going away when the content is
        // swapped: VerticalTextPage clears its internal state without firing
        // the callback, and SelectableText.rich stays silent. Left alone, the
        // stale offset would be handed to TTS for the new episode.
        ref.read(selectedTextProvider.notifier).setSelection(null);
        _lastScrollKey = null;
        _lastTtsScrolledRange = null;
        _boundaryPrompt.reset();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ref.read(currentViewLineProvider.notifier).set(1);
          _lastReportedViewLine = 1;
        });
      }
    });
    _consumeFileEntryIntent();
  }

  @override
  void didUpdateWidget(TextContentRenderer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.content, widget.content)) {
      // The caret belongs to the document it was taken in, and naming a
      // position in text that is no longer on screen.
      _lastTapCaret = null;
      _lastTapCaretPosition = null;
      _pendingTouchTap = null;
      _contentHash = null;
      _lastTtsScrolledRange = null;
      _cachedTextSpan = null;
      _lineStartOffsets = null;
      _cachedBookmarkLayoutContent = null;
      _cachedBookmarkLayoutStyle = null;
      _cachedBookmarkLineYs = null;
      _consumeFileEntryIntent();
    }
  }

  /// Reads the one-shot file-entry start intent on a content swap and queues
  /// the appropriate initial scroll. `fromEnd` triggers a jump to the bottom
  /// and `fromStart` (or a null intent on file switch) triggers a jump to
  /// the top once the new content has laid out. The non-`fromEnd` cases are
  /// not no-ops: the ScrollController carries the previous file's pixel
  /// offset across a content swap, which would land the user mid-file
  /// (often near the previous file's tail) instead of at the top of the new
  /// file — both for next-episode navigation (`fromStart`) and for plain
  /// file-browser clicks (null intent).
  ///
  /// Only the active display mode's renderer is allowed to consume the
  /// intent: in vertical mode the VerticalTextViewer owns it. Acting in
  /// vertical mode here would latch the pending flags, which are only
  /// drained inside the horizontal branch of build() — that would surface
  /// as a stray scroll on the next mode toggle.
  void _consumeFileEntryIntent() {
    if (ref.read(displayModeProvider) != TextDisplayMode.horizontal) return;
    final intent = ref.read(pendingFileEntryIntentProvider);
    if (intent != null) _positionCancelled = true;
    if (intent == FileEntryStartIntent.fromEnd) {
      _jumpToEndPending = true;
    } else {
      // fromStart OR null after a content swap: reset to top so the
      // persisted ScrollController does not carry the previous file's
      // offset into the new file's layout.
      _jumpToStartPending = true;
    }
    // Clear only when an intent was actually set — a null intent does not
    // need clearing. Riverpod 3.x forbids life-cycle mutations, so defer
    // the clear to a microtask that runs after the build settles.
    if (intent != null) {
      Future.microtask(() {
        if (!mounted) return;
        ref.read(pendingFileEntryIntentProvider.notifier).clear();
      });
    }
  }

  @override
  void dispose() {
    _visibleText.detach(_measureVisibleText);
    _boundaryPrompt.removeListener(_onBoundaryPromptChanged);
    _boundaryPrompt.dispose();
    _scrollController.dispose();
    _horizontalFocusNode.dispose();
    super.dispose();
  }

  /// Scrolls the horizontal viewer by roughly one viewport height. [direction]
  /// is +1 to page forward (down) and -1 to page back (up). When the content
  /// is already parked at the boundary in [direction] (cannot scroll further),
  /// the input is routed to boundary episode navigation instead.
  void _pageScroll(int direction) {
    _cancelPositionRestore();
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    final viewport = position.viewportDimension;
    final target = (position.pixels + direction * viewport).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (target == position.pixels) {
      // At the scroll boundary in this direction: hand off to episode
      // navigation (mirrors the vertical viewer's page-boundary handoff).
      _navigateEpisodeAtEdge(direction);
      return;
    }
    // The resulting scroll fires a ScrollUpdateNotification, which drops any
    // armed hint (see the NotificationListener in build).
    _scrollController.animateTo(
      target,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeInOut,
    );
  }

  /// Handles a mouse-wheel signal over the horizontal viewer. While the
  /// content can still scroll in the wheel direction this is a no-op and the
  /// underlying scroll view performs its normal scroll; only when the view is
  /// already at the matching boundary does the wheel cross into the next/prev
  /// episode. The edge test reads the live scroll position (not a cached flag)
  /// so the "land on the edge with one tick, cross with the next" flow is
  /// deterministic.
  void _handleViewerPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    final dy = event.scrollDelta.dy;
    if (dy > 0 && position.pixels >= position.maxScrollExtent) {
      _navigateEpisodeAtEdge(1);
    } else if (dy < 0 && position.pixels <= position.minScrollExtent) {
      _navigateEpisodeAtEdge(-1);
    }
  }

  /// Routes one scroll notification through [resolveScrollBoundary].
  void _handleScrollBoundary(ScrollNotification notification) {
    final overscroll = notification is OverscrollNotification
        ? notification.overscroll
        : null;
    final isDragging = switch (notification) {
      OverscrollNotification(:final dragDetails) => dragDetails != null,
      ScrollUpdateNotification(:final dragDetails) => dragDetails != null,
      _ => false,
    };
    final metrics = notification.metrics;
    // Unlike a hint, the end panel does not time out, so it has to go whenever
    // the text leaves the end. The outcomes below do not cover an update that
    // goes from one extent straight to the other. The tolerance is for a
    // bounce settling back onto the end.
    if (_boundaryPrompt.atEnd &&
        metrics.pixels < metrics.maxScrollExtent - 0.5) {
      _boundaryPrompt.reset();
    }
    switch (resolveScrollBoundary(
      pixels: metrics.pixels,
      minScrollExtent: metrics.minScrollExtent,
      maxScrollExtent: metrics.maxScrollExtent,
      isDragging: isDragging,
      overscroll: overscroll,
    )) {
      case ScrollBoundaryOutcome.crossToNext:
        _navigateEpisodeAtEdge(1);
      case ScrollBoundaryOutcome.crossToPrevious:
        _navigateEpisodeAtEdge(-1);
      case ScrollBoundaryOutcome.dropHint:
        _boundaryPrompt.reset();
      case ScrollBoundaryOutcome.ignore:
        break;
    }
  }

  bool _offersEpisodeEnd() => ref.read(episodeEndSourceProvider) != null;

  void _onBoundaryPromptChanged() {
    if (mounted) setState(() {});
  }

  /// The boundary hint, or null while the prompt is idle.
  ///
  /// Horizontal mode has no page-number area to borrow, so this is overlaid on
  /// the body instead of laid out beside it — putting it in the scroll view's
  /// column would change `maxScrollExtent` and shift the reader's position.
  /// [IgnorePointer] keeps it from stealing taps from the text or from the TTS
  /// controls that sit in the panel's own stack.
  Widget? _buildBoundaryHint(BuildContext context) {
    final pending = _boundaryPrompt.pending;
    if (pending == null) return null;

    final adjacent = ref.read(adjacentFilesProvider);
    final l10n = AppLocalizations.of(context)!;
    final label = switch (pending) {
      EpisodeBoundaryDirection.next =>
        adjacent.next?.name == null
            ? null
            : l10n.episodeBoundary_nextPrompt(adjacent.next!.name),
      EpisodeBoundaryDirection.previous =>
        adjacent.prev?.name == null
            ? null
            : l10n.episodeBoundary_prevPrompt(adjacent.prev!.name),
    };
    if (label == null) return null;

    final theme = Theme.of(context);
    return Positioned(
      left: 8,
      right: 8,
      // Clear of the home indicator, like the TTS controls bar.
      bottom: 8 + MediaQuery.paddingOf(context).bottom,
      child: IgnorePointer(
        child: Center(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.9,
              ),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              child: Text(
                label,
                style: theme.textTheme.bodySmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Routes a boundary input to the next ([direction] > 0) or previous
  /// ([direction] < 0) episode through the shared two-step confirmation: the
  /// first input arms a hint, a second one in the same direction confirms.
  /// The prompt also absorbs the no-adjacent-file no-op.
  ///
  /// Only user input (keys/wheel) reaches here — the TTS auto-scroll path never
  /// calls this, so playback cannot trigger an episode switch.
  void _navigateEpisodeAtEdge(int direction) {
    final adjacent = ref.read(adjacentFilesProvider);
    final forward = direction > 0;
    final confirmed = _boundaryPrompt.hitBoundary(
      forward
          ? EpisodeBoundaryDirection.next
          : EpisodeBoundaryDirection.previous,
      hasAdjacent: (forward ? adjacent.next : adjacent.prev) != null,
      offerEnd: _offersEpisodeEnd(),
    );
    if (!confirmed) return;

    final controller = ref.read(episodeNavigationControllerProvider);
    if (forward) {
      controller.navigateToNext();
    } else {
      controller.navigateToPrevious();
    }
  }

  void _showVerticalContextMenu(
    BuildContext context,
    Offset position,
    String selectedText,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final ttsSupported = ref.read(ttsSupportedProvider);
    final llmSupported = ref.read(llmSummarySupportedProvider);
    final renderObject = Overlay.maybeOf(context)?.context.findRenderObject();
    if (renderObject is! RenderBox) return;
    final overlay = renderObject;
    showMenu<VerticalContextAction>(
      context: context,
      position: RelativeRect.fromLTRB(
        position.dx,
        position.dy,
        overlay.size.width - position.dx,
        overlay.size.height - position.dy,
      ),
      items: buildVerticalContextMenuItems(
        copyLabel: l10n.contextMenu_copy,
        // The reading dictionary only instructs the speech engine, and
        // analysis needs an LLM server the platform may not be able to reach.
        addToDictionaryLabel: ttsSupported
            ? l10n.contextMenu_addToDictionary
            : null,
        analyzeSimpleLabel: llmSupported
            ? l10n.contextMenu_analyzeSimple
            : null,
        analyzeNoSpoilerLabel: llmSupported
            ? l10n.contextMenu_analyzeNoSpoiler
            : null,
        analyzeSpoilerLabel: llmSupported
            ? l10n.contextMenu_analyzeSpoiler
            : null,
      ),
    ).then((value) {
      if (value == null || !mounted) return;
      dispatchVerticalContextAction(
        value,
        selectedText: selectedText,
        onCopy: (t) => Clipboard.setData(ClipboardData(text: t)),
        onAddToDictionary: ttsSupported ? _openDictionaryDialog : null,
        onAnalyze: llmSupported ? _runAnalysis : null,
      );
    });
  }

  void _openDictionaryDialog(String selectedText) {
    final folderPath = ref.read(currentDirectoryProvider);
    if (folderPath == null) return;
    final dictDb = ref.read(
      ttsDictionaryDatabaseProvider(folderDbKey(folderPath)),
    );
    final dictRepo = TtsDictionaryRepository(dictDb);
    TtsDictionaryDialog.show(
      context,
      repository: dictRepo,
      initialSurface: selectedText,
    );
  }

  void _runAnalysis(String word, AnalysisScope scope) {
    ref
        .read(analysisRunnerProvider)
        .runWithScope(context: context, word: word, scope: scope);
  }

  void _onMarkEnter(String word, Offset position, HoverToken token) {
    _hoverPopup.show(word: word, position: position, token: token);
  }

  void _onMarkExit(HoverToken token) {
    _hoverPopup.hideIfShowing(token);
  }

  /// A finger landed on a marked word. There is no exit to pair with this,
  /// so the popup it opens is dismissed by a touch elsewhere instead — see
  /// `HoverPopupHost`.
  void _onMarkTap(String word, Offset position, HoverToken token) {
    _hoverPopup.show(word: word, position: position, token: token);
  }

  void _onTextPointerDown(PointerDownEvent event) {
    _touchDownPosition = kNoSecondaryButtonPointerKinds.contains(event.kind)
        ? event.position
        : null;
    _tapReportedCaret = false;
  }

  void _onTextPointerCancel(PointerCancelEvent event) {
    _touchDownPosition = null;
  }

  /// Records where a touch lifted off the horizontal text, and asks for the
  /// tap to be resolved once the text widget has had its say.
  ///
  /// Only a pointer that barely moved counts. Anything further was a scroll
  /// or a selection drag, and reading its end as a tap would put a summary
  /// on screen the reader never asked for.
  ///
  /// This is a `Listener`, so it never joins the gesture arena and cannot
  /// take the tap away from `SelectableText`: placing the caret, extending a
  /// selection and raising the toolbar all behave exactly as before.
  void _onTextPointerUp(PointerUpEvent event) {
    final down = _touchDownPosition;
    _touchDownPosition = null;
    if (down == null) return;
    if ((event.position - down).distance > kTouchSlop) return;
    _pendingTouchTap = event.position;
    // The tap recognizer resolves inside the synchronous dispatch of this
    // same event, so a microtask runs after `onSelectionChanged` has been
    // called for it — if it is going to be called at all.
    scheduleMicrotask(_resolveTouchTap);
  }

  /// Opens the popup for the word under the touch that just lifted, or
  /// dismisses it when the touch landed on unmarked text.
  ///
  /// The offset comes from the text widget's own hit test, by way of the
  /// selection it reported, so the character resolved here is the one the
  /// platform chose. On iOS that offset is snapped to a word edge, which can
  /// put it one position past the end of the mark it came from, so the
  /// position before it is tried as well.
  void _resolveTouchTap() {
    final position = _pendingTouchTap;
    _pendingTouchTap = null;
    if (!mounted || position == null) return;

    // The re-analysis dropdown is a MenuAnchor floating over the text, and a
    // press on one of its items reaches through to here. Read as a tap it
    // would dismiss the popup the menu belongs to.
    if (_hoverPopup.isChildMenuOpen) return;

    final caret = _stillApplicableCaret(position);
    // Where the caret now in hand was taken, for a later touch that reports
    // none of its own. Recorded here rather than where the caret arrives
    // because the platform may report it on the press or on the release, and
    // only this point sees the whole touch either way.
    if (_tapReportedCaret) _lastTapCaretPosition = position;
    final mark = caret == null ? null : _markAtCaret(caret);
    if (mark == null) {
      _hoverPopup.hide();
      return;
    }
    _onMarkTap(mark.word, position, mark.occurrence);
  }

  /// The caret to resolve the touch that lifted at [position] against, or
  /// null when there is none this touch may claim.
  ///
  /// A touch that reported its own caret uses that. One that reported none
  /// may fall back on the last, but only from the same place: that is the
  /// reader tapping a word again after dismissing its summary, which on iOS
  /// changes no selection and so goes unreported. A touch elsewhere that
  /// reported nothing was read as some other gesture, and has no caret of
  /// its own to speak for it.
  TextPosition? _stillApplicableCaret(Offset position) {
    final caret = _lastTapCaret;
    if (caret == null) return null;
    if (_tapReportedCaret) return caret;
    final previous = _lastTapCaretPosition;
    if (previous == null) return null;
    return (position - previous).distance <= kTouchSlop ? caret : null;
  }

  /// The mark covering the character [caret] was placed against.
  ///
  /// A caret sits between two characters, so its offset alone names a
  /// boundary rather than a glyph: the offset where a word ends is the same
  /// one where the next begins. The affinity says which side the touch was
  /// on, and is the only thing that separates the last character of a marked
  /// word from the first character after it. Without it a tap aimed at the
  /// end of one word opens the word beside it.
  MarkSpan? _markAtCaret(TextPosition caret) {
    // A tap reported against an invalid selection carries -1, which would
    // otherwise clamp to 0 and open whatever word starts the file.
    if (_marks.isEmpty || caret.offset < 0) return null;
    final boundary = plainTextOffsetFromDisplayOffset(caret.offset, _segments);
    final character = caret.affinity == TextAffinity.upstream
        ? boundary - 1
        : boundary;
    for (final mark in _marks) {
      if (character >= mark.start && character < mark.end) return mark;
    }
    return null;
  }

  void _onHoverHideRequest() {
    _hoverPopup.hide();
  }

  /// The scroll offset that puts the line holding [bodyOffset] at the top of
  /// the horizontal viewer, or null before the text is laid out.
  ///
  /// Capture clamps text-y at 0, so every scroll offset in the padding band
  /// reports the first line. Leading to the very top there (rather than
  /// y + padding = 16) picks the smallest offset that captures back to the
  /// same line and keeps the document's top padding visible.
  double? _scrollOffsetForBody(int bodyOffset) {
    final text = _horizontalText;
    if (text == null || !_scrollController.hasClients) return null;
    final position = _bodyMap!.toDisplayOffset(bodyOffset);
    final y =
        text
            .getEndpointsForSelection(TextSelection.collapsed(offset: position))
            .single
            .point
            .dy -
        text.preferredLineHeight;
    return (y <= 0 ? 0.0 : y + _scrollPadding).clamp(
      0.0,
      _scrollController.position.maxScrollExtent,
    );
  }

  void _scrollToTtsHighlight(String content, TextRange range) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !identical(widget.content, content)) return;
      final target = _scrollOffsetForBody(range.start);
      if (target == null) return;

      _isTtsScrolling = true;
      _scrollController
          .animateTo(
            target,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeInOut,
          )
          .then((_) {
            _isTtsScrolling = false;
          });
    });
  }

  void _updateCurrentViewLine() {
    _captureBodyPosition();
    if (!mounted || _bodyMap == null || !_scrollController.hasClients) return;
    final top = _bodyLineAt(0);
    if (top == null) return;
    final lineNumber = _bodyMap!.lineOf(top.start);
    if (lineNumber != _lastReportedViewLine) {
      _lastReportedViewLine = lineNumber;
      ref.read(currentViewLineProvider.notifier).set(lineNumber);
    }
  }

  /// Y of the start of [lineNumber] (1-based) within [textSpan] when laid
  /// out with [maxWidth]. Falls back to 0 if the cached line offset table
  /// has not been populated yet or the line is out of range.
  double _measureLineNumberOffset({
    required int lineNumber,
    required List<TextSegment> segments,
    required InlineSpan textSpan,
    required double maxWidth,
    required double fontSize,
  }) {
    final lineStarts = _lineStartOffsets ??= computeTextPainterLineStartOffsets(
      segments,
    );
    final idx = lineNumber - 1;
    if (idx < 0 || idx >= lineStarts.length) return 0.0;
    return measureCharOffsetY(
      textSpan: textSpan,
      globalCharOffset: lineStarts[idx],
      maxWidth: maxWidth,
      fontSize: fontSize,
    );
  }

  /// Measures (and memoises) the Y position of every line in [lines] using a
  /// single shared [TextPainter] layout — paying the layout cost once per
  /// (content, style, maxWidth) combination rather than once per bookmark
  /// per rebuild.
  ///
  /// Returns a fresh map containing exactly [lines]; callers must never see
  /// keys for bookmarks that were removed since the cache was populated.
  Map<int, double> _bookmarkLineYsFor({
    required List<int> lines,
    required List<TextSegment> segments,
    required InlineSpan textSpan,
    required TextStyle? textStyle,
    required double maxWidth,
    required double fontSize,
  }) {
    if (lines.isEmpty) return const {};

    final cached = _cachedBookmarkLineYs;
    if (cached != null &&
        identical(_cachedBookmarkLayoutContent, widget.content) &&
        _cachedBookmarkLayoutStyle == textStyle &&
        _cachedBookmarkLayoutMaxWidth == maxWidth &&
        lines.every(cached.containsKey)) {
      // Filter to just the requested lines so a shrunk bookmark list does
      // not leak ghost icons from a prior wider set.
      return {for (final l in lines) l: cached[l]!};
    }

    final lineStarts = _lineStartOffsets ??= computeTextPainterLineStartOffsets(
      segments,
    );
    final dims = _placeholderDimensionsFor(textSpan, fontSize);
    final painter = TextPainter(
      text: textSpan,
      textDirection: TextDirection.ltr,
      textWidthBasis: TextWidthBasis.parent,
    );
    if (dims.isNotEmpty) painter.setPlaceholderDimensions(dims);
    painter.layout(maxWidth: maxWidth);

    final result = <int, double>{};
    for (final line in lines) {
      final idx = line - 1;
      if (idx < 0 || idx >= lineStarts.length) continue;
      result[line] = painter
          .getOffsetForCaret(TextPosition(offset: lineStarts[idx]), Rect.zero)
          .dy;
    }
    painter.dispose();

    _cachedBookmarkLayoutContent = widget.content;
    _cachedBookmarkLayoutStyle = textStyle;
    _cachedBookmarkLayoutMaxWidth = maxWidth;
    _cachedBookmarkLineYs = result;
    return result;
  }

  void _scrollToLineNumber({
    required int lineNumber,
    required List<TextSegment> segments,
    required InlineSpan textSpan,
    required double maxWidth,
    required double fontSize,
  }) {
    if (!mounted || !_scrollController.hasClients) return;

    final maxOffset = _scrollController.position.maxScrollExtent;
    final clampedOffset = _measureLineNumberOffset(
      lineNumber: lineNumber,
      segments: segments,
      textSpan: textSpan,
      maxWidth: maxWidth,
      fontSize: fontSize,
    ).clamp(0.0, maxOffset);

    _scrollController.animateTo(
      clampedOffset,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final selectedFile = ref.watch(selectedFileProvider);
    final searchMatch = ref.watch(selectedSearchMatchProvider);
    final displayMode = ref.watch(displayModeProvider);
    final fontSize = ref.watch(fontSizeProvider);
    final fontFamily = ref.watch(fontFamilyProvider);

    final activeMatch =
        searchMatch != null && selectedFile?.path == searchMatch.filePath
        ? searchMatch
        : null;

    final playbackState = ref.watch(ttsPlaybackStateProvider);
    final ttsHighlightRange = ref.watch(ttsHighlightRangeProvider);

    final textStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
      fontSize: fontSize,
      fontFamily: fontFamily.effectiveFontFamilyName,
    );
    final hash = _contentHash ??= computeContentHash(widget.content);
    final segments = ref
        .watch(parsedSegmentsCacheProvider)
        .getOrParse(widget.content, hash, parseRubyText);

    final bookmarkJumpLine = ref.watch(bookmarkJumpLineProvider);
    final targetLineNumber = activeMatch?.lineNumber ?? bookmarkJumpLine;
    final bookmarkLines =
        ref.watch(bookmarkLineNumbersForFileProvider).value ?? [];
    final markedWords = ref.watch(markedWordsProvider);

    ref.listen<int>(readingPositionRestoreRequestProvider, (_, _) {
      final path = ref.read(selectedFileProvider)?.path;
      if (path == null) return;
      // Read the saved position afresh and restore it as if the file had
      // just been selected.
      ref.invalidate(readingPositionForFileProvider(path));
      setState(() {
        _positionFile = null;
        _positionRequested = true;
      });
    });
    if (_positionFile != selectedFile?.path ||
        _positionContent != widget.content) {
      _positionFile = selectedFile?.path;
      _positionContent = widget.content;
      _bodyMap = BodyPositionMap(segments);
      _positionRecord = null;
      _bodyAnchor = null;
      _positionLoaded = selectedFile == null;
      _positionCancelled =
          ref.read(pendingFileEntryIntentProvider) != null || _jumpToEndPending;
      _positionLayout = null;
      _verticalPage = null;
    }
    // The sentence being read outranks the saved position, which may load
    // only after the viewer has moved to the sentence.
    if (activeMatch != null ||
        bookmarkJumpLine != null ||
        (ttsHighlightRange != null && !_positionRequested)) {
      _positionCancelled = true;
    }
    if (selectedFile != null) {
      final position = ref.watch(
        readingPositionForFileProvider(selectedFile.path),
      );
      if (!_positionLoaded && !position.isLoading) {
        _positionLoaded = true;
        _positionRequested = false;
        _positionRecord = position.asData?.value;
        _positionCapturePending = _positionCancelled;
        if (!_positionCancelled && _positionRecord != null) {
          _bodyAnchor = _bodyMap!.restore(
            _positionRecord!.bodyOffset,
            _positionRecord!.bodyHash,
          );
          _positionLayout = null;
        }
      }
    }

    if (displayMode == TextDisplayMode.vertical) {
      _positionLayout = null;
      // Clear bookmark jump after consuming in vertical mode.
      if (bookmarkJumpLine != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) ref.read(bookmarkJumpLineProvider.notifier).clear();
        });
      }
      final columnSpacing = ref.watch(columnSpacingProvider);
      return VerticalTextViewer(
        segments: segments,
        bodyOffset: _bodyAnchor,
        bodyPositionReady: _positionLoaded,
        onReadingMovement: _cancelPositionRestore,
        onBodyPositionChanged: (offset) {
          if (!_positionLoaded ||
              ref.read(selectedFileProvider)?.path != _positionFile) {
            return;
          }
          // Kept exactly as reported: it is a page start in the vertical
          // layout's own rune-based coordinates, and snapping it to the
          // previous grapheme boundary would send the viewer back a page.
          _bodyAnchor = _bodyMap!.restore(offset, _bodyMap!.hash);
          _saveBodyAnchor();
        },
        baseStyle: textStyle,
        query: activeMatch?.query,
        targetLineNumber: targetLineNumber,
        ttsHighlightStart: ttsHighlightRange?.start,
        ttsHighlightEnd: ttsHighlightRange?.end,
        columnSpacing: columnSpacing,
        bookmarkLineNumbers: bookmarkLines,
        markedWords: markedWords,
        onMarkEnter: _onMarkEnter,
        onMarkExit: _onMarkExit,
        onMarkTap: _onMarkTap,
        onHoverHideRequest: _onHoverHideRequest,
        offersEpisodeEnd: _offersEpisodeEnd,
        onCenterDoubleTap: () {
          ref.read(fileBrowserOpenRequestProvider.notifier).request();
        },
        onPageLaidOut: (start, next) => _verticalPage = (start, next),
        onPageLineChanged: (lineNumber) {
          ref.read(currentViewLineProvider.notifier).set(lineNumber);
        },
        onSelectionChanged: (selection) {
          ref.read(selectedTextProvider.notifier).setSelection(selection);
        },
        onContextMenu: (position, selectedText) {
          _showVerticalContextMenu(context, position, selectedText);
        },
      );
    }

    // Horizontal mode
    final brightness = Theme.of(context).brightness;
    final query = activeMatch?.query;
    final cachedSpan = _cachedTextSpan;
    final TextSpan textSpan;
    if (cachedSpan != null &&
        identical(_cachedTextSpanContent, widget.content) &&
        _cachedTextSpanStyle == textStyle &&
        _cachedTextSpanQuery == query &&
        _cachedTextSpanTtsRange == ttsHighlightRange &&
        identical(_cachedTextSpanMarkedWords, markedWords) &&
        _cachedTextSpanBrightness == brightness) {
      textSpan = cachedSpan;
    } else {
      textSpan = buildRubyTextSpans(
        segments,
        textStyle,
        query,
        ttsHighlightRange: ttsHighlightRange,
        brightness: brightness,
        markedWords: markedWords,
        onMarkEnter: _onMarkEnter,
        onMarkExit: _onMarkExit,
      );
      _cachedTextSpan = textSpan;
      _cachedTextSpanContent = widget.content;
      _cachedTextSpanStyle = textStyle;
      _cachedTextSpanQuery = query;
      _cachedTextSpanTtsRange = ttsHighlightRange;
      _cachedTextSpanMarkedWords = markedWords;
      _cachedTextSpanBrightness = brightness;
      _marks = findMarksInSegments(segments, markedWords);
    }
    _segments = segments;

    if (ttsHighlightRange != null &&
        ttsHighlightRange != _lastTtsScrolledRange) {
      _cancelPositionRestore();
      _lastTtsScrolledRange = ttsHighlightRange;
      _scrollToTtsHighlight(widget.content, ttsHighlightRange);
    }

    final scrollView = NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification is ScrollStartNotification &&
            notification.dragDetails != null) {
          _cancelPositionRestore();
        }
        // A popup is anchored where it opened, so text moving out from under
        // it leaves it pointing at nothing. Every reader-driven scroll — drag,
        // fling, wheel, scrollbar — starts with one of these; the automatic
        // scroll that follows the speech highlight is the one the reader did
        // not ask for, and is excluded. Vertical mode drops the popup on a
        // page turn for the same reason.
        if (notification is ScrollStartNotification && !_isTtsScrolling) {
          _hoverPopup.hide();
        }
        if (!_isTtsScrolling &&
            notification is ScrollStartNotification &&
            notification.dragDetails != null &&
            playbackState == TtsPlaybackState.playing) {
          ref.read(ttsStopRequestProvider.notifier).request();
        }
        // Scroll notifications are where every input converges, so this is
        // both how drag-driven boundary input (trackpad, touch) is seen at all
        // — a swipe arrives as PointerPanZoomUpdateEvent, which never reaches
        // onPointerSignal — and how an armed hint is dropped when the reader
        // moves inside the file by any route (scrollbar, fling, search or
        // bookmark jump), none of which go through _pageScroll.
        if (notification is ScrollUpdateNotification ||
            notification is OverscrollNotification) {
          _handleScrollBoundary(notification);
        }
        return false;
      },
      child: SingleChildScrollView(
        controller: _scrollController,
        padding: const EdgeInsets.all(_scrollPadding),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final bookmarkGutter = bookmarkLines.isEmpty ? 0.0 : 20.0;
            final textMaxWidth = constraints.maxWidth - bookmarkGutter;
            final layoutKey = (
              textMaxWidth,
              textStyle,
              widget.content,
              displayMode,
              MediaQuery.textScalerOf(context),
              MediaQuery.boldTextOf(context),
            );
            final layoutChanged = _positionLayout != layoutKey;
            if (layoutChanged) {
              _positionLayout = layoutKey;
            }

            // Capture the content reference used to build textSpan/textMaxWidth
            // so the post-frame callback can detect a swap (file switch /
            // content reload) between scheduling and execution and skip
            // scrolling against a stale layout.
            final scheduledContent = widget.content;
            if (activeMatch != null) {
              final scrollKey =
                  '${activeMatch.filePath}:${activeMatch.lineNumber}:${activeMatch.query}';
              if (scrollKey != _lastScrollKey) {
                _lastScrollKey = scrollKey;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted) return;
                  if (!identical(widget.content, scheduledContent)) return;
                  _scrollToLineNumber(
                    lineNumber: activeMatch.lineNumber,
                    segments: segments,
                    textSpan: textSpan,
                    maxWidth: textMaxWidth,
                    fontSize: fontSize,
                  );
                });
              }
            } else if (bookmarkJumpLine != null && !_bookmarkScrollPending) {
              _bookmarkScrollPending = true;
              final targetLine = bookmarkJumpLine;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _bookmarkScrollPending = false;
                if (!mounted) return;
                if (!identical(widget.content, scheduledContent)) return;
                _scrollToLineNumber(
                  lineNumber: targetLine,
                  segments: segments,
                  textSpan: textSpan,
                  maxWidth: textMaxWidth,
                  fontSize: fontSize,
                );
                ref.read(bookmarkJumpLineProvider.notifier).clear();
              });
            }

            // An explicit FileEntryStartIntent outranks the saved reading
            // position, so record it before the blocks below clear the flags:
            // the anchor restore further down registers its post-frame callback
            // last and would otherwise silently overwrite the intent's jump.
            final explicitScrollPending =
                _jumpToEndPending || _jumpToStartPending;

            // `_jumpToEndPending` is consumed as its own block (not chained to
            // the if/else if above) so that, when a higher-priority scroll
            // target (search match / bookmark jump) is also pending, the flag
            // is still cleared in this build rather than leaking into a later
            // unrelated rebuild and surprising the user with a jump-to-bottom.
            if (_jumpToEndPending) {
              _jumpToEndPending = false;
              final hasHigherPriority =
                  activeMatch != null || bookmarkJumpLine != null;
              if (!hasHigherPriority) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted || !_scrollController.hasClients) return;
                  if (!identical(widget.content, scheduledContent)) return;
                  _scrollController.jumpTo(
                    _scrollController.position.maxScrollExtent,
                  );
                });
              }
            }

            // Mirror of the `_jumpToEndPending` block for the fromStart intent:
            // ensure the previous file's scroll offset does not leak into the
            // new file's layout when the user enters via the "Next →" button.
            if (_jumpToStartPending) {
              _jumpToStartPending = false;
              // A highlight has its own scroll queued, which this jump would
              // cut short.
              final hasHigherPriority =
                  activeMatch != null ||
                  bookmarkJumpLine != null ||
                  ttsHighlightRange != null;
              if (!hasHigherPriority) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted || !_scrollController.hasClients) return;
                  if (!identical(widget.content, scheduledContent)) return;
                  _scrollController.jumpTo(0);
                });
              }
            }

            if (layoutChanged &&
                _bodyAnchor != null &&
                !explicitScrollPending &&
                activeMatch == null &&
                bookmarkJumpLine == null) {
              final anchor = _bodyAnchor!;
              final file = _positionFile;
              _positionAdjusting = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!_positionAdjusting) return;
                // Anything else that invalidated this restore leaves capture
                // enabled: holding _positionAdjusting would silently stop the
                // reading position from ever being recorded again.
                if (!mounted ||
                    !_scrollController.hasClients ||
                    _positionFile != file ||
                    widget.content != scheduledContent ||
                    _positionLayout != layoutKey) {
                  _positionAdjusting = false;
                  return;
                }
                final target = _scrollOffsetForBody(anchor);
                if (target == null) {
                  _positionAdjusting = false;
                  return;
                }
                _scrollController.jumpTo(target);
                _positionAdjusting = false;
                _saveBodyAnchor();
              });
            }

            if (_positionCapturePending) {
              _positionCapturePending = false;
              final file = _positionFile;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted ||
                    _positionFile != file ||
                    widget.content != scheduledContent) {
                  return;
                }
                _captureBodyPosition();
              });
            }

            return Stack(
              children: [
                Padding(
                  padding: EdgeInsets.only(left: bookmarkGutter),
                  // A Listener rather than a GestureDetector: it observes the
                  // touch without entering the arena, so SelectableText keeps
                  // every gesture it already handles.
                  child: Listener(
                    onPointerDown: _onTextPointerDown,
                    onPointerUp: _onTextPointerUp,
                    onPointerCancel: _onTextPointerCancel,
                    child: SelectableText.rich(
                      textSpan,
                      key: _horizontalTextKey,
                      onSelectionChanged: (selection, cause) {
                        if (cause == SelectionChangedCause.tap) {
                          _lastTapCaret = selection.base;
                          _tapReportedCaret = true;
                        }
                        final selectedText = selectedTextFromSelection(
                          selection,
                          segments,
                        );
                        // `selection.start` is a display offset (each ruby
                        // WidgetSpan counts as one U+FFFC). Convert it to the
                        // plain-text space that TTS segment offsets live in, so
                        // playback can start here without guessing the position
                        // back out of the raw content.
                        ref
                            .read(selectedTextProvider.notifier)
                            .setSelection(
                              selectedText.isEmpty
                                  ? null
                                  : ViewerSelection(
                                      text: selectedText,
                                      plainTextOffset:
                                          plainTextOffsetFromDisplayOffset(
                                            selection.start,
                                            segments,
                                          ),
                                    ),
                            );
                      },
                      contextMenuBuilder: (menuContext, editableTextState) {
                        final selectedText = selectedTextFromSelection(
                          editableTextState.textEditingValue.selection,
                          segments,
                        );
                        return buildDictionaryContextMenu(
                          context,
                          editableTextState,
                          selectedText: selectedText,
                          onAddToDictionary: ref.read(ttsSupportedProvider)
                              ? _openDictionaryDialog
                              : null,
                          onAnalyze: ref.read(llmSummarySupportedProvider)
                              ? _runAnalysis
                              : null,
                        );
                      },
                    ),
                  ),
                ),
                ..._bookmarkLineYsFor(
                  lines: bookmarkLines,
                  segments: segments,
                  textSpan: textSpan,
                  textStyle: textStyle,
                  maxWidth: textMaxWidth,
                  fontSize: fontSize,
                ).entries.map(
                  (e) => Positioned(
                    left: 0,
                    top: e.value,
                    child: Icon(
                      Icons.bookmark,
                      size: 16,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );

    // Page navigation scoped to this viewer: arrow down/up page forward/back by
    // one viewport, and at a scroll boundary the same key crosses into the
    // next/prev episode (see _pageScroll). The shared NextPage/PrevPage intents
    // are translated to the horizontal mode's physical direction (down = next).
    // Scoping to the viewer keeps the file browser's standard arrow-key focus
    // traversal intact. The mouse wheel gets the equivalent boundary handoff via
    // the Listener below; mid-content it falls through to the native scroll.
    return Shortcuts(
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.arrowDown): NextPageIntent(),
        SingleActivator(LogicalKeyboardKey.arrowUp): PrevPageIntent(),
      },
      child: Actions(
        actions: <Type, Action<Intent>>{
          NextPageIntent: CallbackAction<NextPageIntent>(
            onInvoke: (_) {
              _pageScroll(1);
              return null;
            },
          ),
          PrevPageIntent: CallbackAction<PrevPageIntent>(
            onInvoke: (_) {
              _pageScroll(-1);
              return null;
            },
          ),
        },
        child: Focus(
          focusNode: _horizontalFocusNode,
          autofocus: true,
          child: Listener(
            onPointerSignal: (event) {
              _cancelPositionRestore();
              _handleViewerPointerSignal(event);
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                scrollView,
                ?_buildBoundaryHint(context),
                if (_boundaryPrompt.atEnd)
                  EpisodeEndPanel(onClose: _boundaryPrompt.reset),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
