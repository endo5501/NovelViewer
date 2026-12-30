import 'package:novel_viewer/features/novel_metadata_db/domain/novel_metadata.dart';
import 'package:novel_viewer/features/text_download/data/sites/generic_web_site.dart';

/// The web page [novel] was downloaded from, or null when there is no single
/// page to open.
///
/// A generic-web collection has none: its stored URL is only the article
/// added last, or empty. Anything but an http(s) URL with a host is refused
/// too, so that a stored string never reaches the operating system unchecked.
Uri? downloadSourceUri(NovelMetadata novel) {
  if (novel.siteType == GenericWebSite.siteTypeId) return null;
  final uri = Uri.tryParse(novel.url);
  if (uri == null || uri.host.isEmpty) return null;
  if (!uri.isScheme('https') && !uri.isScheme('http')) return null;
  return uri;
}
