import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens a page in the system's default browser. Answers false, or throws,
/// when it could not be opened.
typedef OpenInBrowser = Future<bool> Function(Uri uri);

/// Behind a provider so a test can see what would be opened.
final openInBrowserProvider = Provider<OpenInBrowser>(
  (ref) =>
      (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);
