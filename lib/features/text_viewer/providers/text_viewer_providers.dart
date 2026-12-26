import 'package:flutter/painting.dart' show TextRange;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novel_viewer/features/file_browser/providers/file_browser_providers.dart';
import 'package:novel_viewer/features/text_viewer/data/text_file_reader.dart';
import 'package:novel_viewer/features/text_viewer/data/viewer_selection.dart';

// Re-exported so consumers of the provider get the state type with it.
export 'package:novel_viewer/features/text_viewer/data/viewer_selection.dart';

final textFileReaderProvider = Provider<TextFileReader>((ref) {
  return TextFileReader();
});

/// Holds the current viewer selection, or `null` when nothing is selected.
///
/// Consumers that only need the text read `ref.read(selectedTextProvider)?.text`.
class SelectedTextNotifier extends Notifier<ViewerSelection?> {
  @override
  ViewerSelection? build() => null;

  void setSelection(ViewerSelection? selection) => state = selection;
}

final selectedTextProvider =
    NotifierProvider<SelectedTextNotifier, ViewerSelection?>(
      SelectedTextNotifier.new,
    );

/// Asks the viewer which part of the open episode is on screen.
///
/// Measured when asked rather than kept as state: laying the text out again
/// on every scroll, for a value only the start of playback needs, would be
/// wasted, and it could be a frame behind.
class VisibleText {
  TextRange? Function()? _measure;

  void attach(TextRange? Function() measure) => _measure = measure;

  /// Withdraws [measure], unless another viewer has taken its place.
  void detach(TextRange? Function() measure) {
    if (_measure == measure) _measure = null;
  }

  /// The visible part in plain-text coordinates, the end excluded, or null
  /// while no viewer shows the episode at the place it is to be opened at.
  TextRange? measure() => _measure?.call();
}

final visibleTextProvider = Provider<VisibleText>((ref) => VisibleText());

final fileContentProvider = FutureProvider<String?>((ref) async {
  final selectedFile = ref.watch(selectedFileProvider);
  if (selectedFile == null) return null;

  final reader = ref.watch(textFileReaderProvider);
  return reader.readFile(selectedFile.path);
});
