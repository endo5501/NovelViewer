import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novel_viewer/features/file_browser/providers/file_browser_providers.dart';
import 'package:path/path.dart' as p;

/// The `models` directory beside the library, under which each TTS engine
/// keeps its models. Null while the library location is unknown.
final modelsDirectoryPathProvider = Provider<String?>((ref) {
  final libraryPath = ref.watch(libraryPathProvider);
  if (libraryPath == null) return null;
  return p.join(p.dirname(libraryPath), 'models');
});
