import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';

final _log = Logger('drive_app_data');

/// Supplies the OAuth access token for Drive requests.
abstract class AccessTokenSource {
  /// The current access token; [forceRefresh] trades it for a new one after
  /// Drive rejected it.
  Future<String> accessToken({bool forceRefresh = false});
}

/// Drive answered with a status other than 2xx.
class DriveHttpException implements Exception {
  final int statusCode;
  final String message;

  const DriveHttpException(this.statusCode, this.message);

  @override
  String toString() => 'DriveHttpException($statusCode): $message';
}

/// The name progress sync has always thrown under.
typedef ProgressSyncHttpException = DriveHttpException;

/// A file in appDataFolder, as a listing returns it.
class DriveFile {
  final String id;
  final String name;

  /// Bytes, or null when Drive did not report it.
  final int? size;
  final Map<String, String> appProperties;

  const DriveFile({
    required this.id,
    required this.name,
    this.size,
    this.appProperties = const {},
  });
}

/// How [DriveAppDataClient] retries a request Drive could not take just then:
/// 429, 5xx, a rate-limit 403, or a dropped connection. Waits [baseDelay]
/// doubled per retry, plus up to a quarter of that as jitter, at most
/// [maxRetries] times.
class DriveRetryPolicy {
  final int maxRetries;
  final Duration baseDelay;
  final Future<void> Function(Duration) sleep;

  /// A number in [0, 1] for the jitter.
  final double Function() random;

  DriveRetryPolicy({
    this.maxRetries = 5,
    this.baseDelay = const Duration(seconds: 1),
    Future<void> Function(Duration)? sleep,
    double Function()? random,
  }) : sleep = sleep ?? Future<void>.delayed,
       random = random ?? math.Random().nextDouble;

  /// Fails on the first error: progress sync tries again at its next sync.
  static final none = DriveRetryPolicy(maxRetries: 0);

  Duration delayBefore(int retry) {
    final base = baseDelay * (1 << retry);
    return base + base * (random() / 4);
  }
}

/// The appDataFolder operations the TTS audio transfer needs, so tests can
/// stand in an in-memory Drive.
abstract interface class DriveFiles {
  Future<List<DriveFile>> list(String query);
  Future<Uint8List> download(String id);
  Future<String> create(
    String name,
    Uint8List bytes, {
    required String mimeType,
    Map<String, String>? appProperties,
  });
  Future<void> update(
    String id,
    Uint8List bytes, {
    required String mimeType,
    Map<String, String>? appProperties,
  });
  Future<void> delete(String id);
}

/// appDataFolder over the Drive v3 REST API: the space only this app's Cloud
/// project can see, reached with the `drive.appdata` scope. Shared by progress
/// sync and the TTS audio transfer (design D7 of tts-audio-drive-transfer).
class DriveAppDataClient implements DriveFiles {
  static final _api = Uri.parse('https://www.googleapis.com/drive/v3/files');
  static final _upload = Uri.parse(
    'https://www.googleapis.com/upload/drive/v3/files',
  );
  static const _boundary = 'novel_viewer_drive_boundary';
  static const _rateLimitReasons = {
    'rateLimitExceeded',
    'userRateLimitExceeded',
  };

  final http.Client _client;
  final AccessTokenSource _tokens;
  final DriveRetryPolicy _retry;

  DriveAppDataClient({
    required http.Client client,
    required AccessTokenSource tokens,
    DriveRetryPolicy? retry,
  }) : _client = client,
       _tokens = tokens,
       _retry = retry ?? DriveRetryPolicy();

  /// Every file in appDataFolder matching [query] (a Drive `q` expression;
  /// trashed files are left out).
  @override
  Future<List<DriveFile>> list(String query) async {
    final files = <DriveFile>[];
    String? pageToken;
    do {
      final response = await _send(
        () => http.Request(
          'GET',
          _api.replace(
            queryParameters: {
              'spaces': 'appDataFolder',
              'q': '$query and trashed = false',
              'fields': 'nextPageToken, files(id, name, size, appProperties)',
              'pageSize': '1000',
              'pageToken': ?pageToken,
            },
          ),
        ),
      );
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      for (final file in json['files'] as List<dynamic>) {
        final map = file as Map<String, dynamic>;
        final size = map['size'] as String?;
        final properties = map['appProperties'] as Map<String, dynamic>?;
        files.add(
          DriveFile(
            id: map['id'] as String,
            name: map['name'] as String,
            size: size == null ? null : int.parse(size),
            appProperties: {
              for (final entry in (properties ?? const {}).entries)
                entry.key: entry.value as String,
            },
          ),
        );
      }
      pageToken = json['nextPageToken'] as String?;
    } while (pageToken != null);
    return files;
  }

  /// The contents of file [id].
  @override
  Future<Uint8List> download(String id) async {
    final response = await _send(
      () => http.Request(
        'GET',
        _api.replace(
          path: '${_api.path}/$id',
          queryParameters: {'alt': 'media'},
        ),
      ),
    );
    return response.bodyBytes;
  }

  /// Creates [name] in appDataFolder holding [bytes]; returns its id.
  @override
  Future<String> create(
    String name,
    Uint8List bytes, {
    required String mimeType,
    Map<String, String>? appProperties,
  }) async {
    final response = await _send(
      () => _multipartRequest(
        'POST',
        _upload,
        metadata: {
          'name': name,
          'parents': ['appDataFolder'],
          'mimeType': mimeType,
          'appProperties': ?appProperties,
        },
        bytes: bytes,
        mimeType: mimeType,
      ),
    );
    return (jsonDecode(response.body) as Map<String, dynamic>)['id'] as String;
  }

  /// Replaces the contents of file [id] with [bytes], and its properties with
  /// [appProperties] when given. A file that no longer exists throws
  /// [DriveHttpException] with status 404.
  @override
  Future<void> update(
    String id,
    Uint8List bytes, {
    required String mimeType,
    Map<String, String>? appProperties,
  }) async {
    final url = _upload.replace(path: '${_upload.path}/$id');
    await _send(() {
      if (appProperties == null) {
        return http.Request(
            'PATCH',
            url.replace(queryParameters: {'uploadType': 'media'}),
          )
          ..headers['content-type'] = mimeType.startsWith('application/json')
              ? 'application/json; charset=utf-8'
              : mimeType
          ..bodyBytes = bytes;
      }
      return _multipartRequest(
        'PATCH',
        url,
        metadata: {'appProperties': appProperties},
        bytes: bytes,
        mimeType: mimeType,
      );
    });
  }

  /// Deletes file [id]; one already gone counts as deleted.
  @override
  Future<void> delete(String id) async {
    try {
      await _send(
        () => http.Request('DELETE', _api.replace(path: '${_api.path}/$id')),
      );
    } on DriveHttpException catch (e) {
      if (e.statusCode != 404) rethrow;
    }
  }

  http.Request _multipartRequest(
    String method,
    Uri url, {
    required Map<String, Object?> metadata,
    required Uint8List bytes,
    required String mimeType,
  }) {
    final body = BytesBuilder(copy: false)
      ..add(
        utf8.encode(
          '--$_boundary\r\n'
          'Content-Type: application/json; charset=UTF-8\r\n\r\n'
          '${jsonEncode(metadata)}\r\n'
          '--$_boundary\r\n'
          'Content-Type: $mimeType\r\n\r\n',
        ),
      )
      ..add(bytes)
      ..add(utf8.encode('\r\n--$_boundary--'));
    return http.Request(
        method,
        url.replace(queryParameters: {'uploadType': 'multipart'}),
      )
      ..headers['content-type'] = 'multipart/related; boundary=$_boundary'
      ..bodyBytes = body.takeBytes();
  }

  /// Sends the request [build] makes: once more with a fresh token after a
  /// 401, and again after a backoff while Drive cannot take it just then.
  /// Throws [DriveHttpException] for any other non-2xx answer.
  Future<http.Response> _send(http.Request Function() build) async {
    for (var attempt = 0; ; attempt++) {
      final http.Response response;
      try {
        response = await _sendAuthorized(build);
      } on http.ClientException catch (e) {
        if (attempt >= _retry.maxRetries) rethrow;
        _log.info('Drive request dropped ($e); retrying');
        await _retry.sleep(_retry.delayBefore(attempt));
        continue;
      }
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return response;
      }
      if (_retryable(response) && attempt < _retry.maxRetries) {
        _log.info('Drive answered ${response.statusCode}; retrying');
        await _retry.sleep(_retry.delayBefore(attempt));
        continue;
      }
      throw DriveHttpException(response.statusCode, response.body);
    }
  }

  Future<http.Response> _sendAuthorized(http.Request Function() build) async {
    var response = await _sendWith(build(), await _tokens.accessToken());
    if (response.statusCode == 401) {
      response = await _sendWith(
        build(),
        await _tokens.accessToken(forceRefresh: true),
      );
    }
    return response;
  }

  Future<http.Response> _sendWith(http.Request request, String token) async {
    request.headers['authorization'] = 'Bearer $token';
    return http.Response.fromStream(await _client.send(request));
  }

  static bool _retryable(http.Response response) {
    final status = response.statusCode;
    if (status == 429 || status >= 500) return true;
    if (status != 403) return false;
    try {
      final error =
          (jsonDecode(response.body) as Map<String, dynamic>)['error']
              as Map<String, dynamic>;
      return (error['errors'] as List<dynamic>).any(
        (e) =>
            _rateLimitReasons.contains((e as Map<String, dynamic>)['reason']),
      );
    } on Object {
      return false;
    }
  }
}
