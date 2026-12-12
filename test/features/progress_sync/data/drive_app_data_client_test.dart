import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:novel_viewer/features/progress_sync/data/drive_app_data_client.dart';

class _Tokens implements AccessTokenSource {
  int refreshes = 0;
  String current = 'token-1';

  @override
  Future<String> accessToken({bool forceRefresh = false}) async {
    if (forceRefresh) {
      refreshes++;
      current = 'token-${refreshes + 1}';
    }
    return current;
  }
}

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

/// The JSON part and the binary part of a multipart/related upload.
({Map<String, dynamic> metadata, List<int> media}) _multipart(
  http.Request request,
) {
  final boundary = RegExp(
    r'boundary=(\S+)',
  ).firstMatch(request.headers['content-type']!)!.group(1)!;
  final body = request.bodyBytes;
  final text = latin1.decode(body);
  final parts = text.split('--$boundary');
  final metadataPart = parts[1];
  final metadataJson = metadataPart
      .substring(metadataPart.indexOf('\r\n\r\n') + 4)
      .trimRight();
  final mediaPart = parts[2];
  final mediaText = mediaPart.substring(mediaPart.indexOf('\r\n\r\n') + 4);
  final media = latin1.encode(
    mediaText.substring(0, mediaText.length - 2),
  ); // drop the trailing \r\n
  return (
    metadata:
        jsonDecode(utf8.decode(latin1.encode(metadataJson)))
            as Map<String, dynamic>,
    media: media,
  );
}

void main() {
  late _Tokens tokens;
  late List<http.Request> requests;
  late List<Duration> sleeps;

  setUp(() {
    tokens = _Tokens();
    requests = [];
    sleeps = [];
  });

  DriveAppDataClient clientWith(
    Future<http.Response> Function(http.Request request) handler, {
    DriveRetryPolicy? retry,
  }) {
    return DriveAppDataClient(
      client: MockClient((request) {
        requests.add(request);
        return handler(request);
      }),
      tokens: tokens,
      retry:
          retry ??
          DriveRetryPolicy(sleep: (d) async => sleeps.add(d), random: () => 0),
    );
  }

  group('list', () {
    test('queries appDataFolder and follows every page', () async {
      final client = clientWith((request) async {
        final token = request.url.queryParameters['pageToken'];
        return token == null
            ? _json({
                'nextPageToken': 'p2',
                'files': [
                  {'id': '1', 'name': 'a', 'size': '10'},
                ],
              })
            : _json({
                'files': [
                  {
                    'id': '2',
                    'name': 'b',
                    'appProperties': {'k': 'v'},
                  },
                ],
              });
      });

      final files = await client.list("name contains 'tts-'");

      expect([for (final f in files) f.id], ['1', '2']);
      expect(files[0].size, 10);
      expect(files[1].size, isNull);
      expect(files[1].appProperties, {'k': 'v'});
      final query = requests.first.url.queryParameters;
      expect(query['spaces'], 'appDataFolder');
      expect(query['q'], "name contains 'tts-' and trashed = false");
      expect(query['fields'], contains('appProperties'));
      expect(query['fields'], contains('size'));
      expect(requests.last.url.queryParameters['pageToken'], 'p2');
    });
  });

  group('download', () {
    test('fetches the media of the file as bytes', () async {
      final client = clientWith(
        (_) async => http.Response.bytes([0, 255, 7], 200),
      );

      expect(await client.download('f1'), [0, 255, 7]);
      expect(requests.single.method, 'GET');
      expect(requests.single.url.path, '/drive/v3/files/f1');
      expect(requests.single.url.queryParameters['alt'], 'media');
    });
  });

  group('create', () {
    test('uploads metadata and bytes into appDataFolder', () async {
      final client = clientWith((_) async => _json({'id': 'new-id'}));

      final id = await client.create(
        'tts-audio-x.mp3',
        Uint8List.fromList([0, 1, 254, 255]),
        mimeType: 'audio/mpeg',
        appProperties: {'episode': '12'},
      );

      expect(id, 'new-id');
      final request = requests.single;
      expect(request.method, 'POST');
      expect(request.url.path, '/upload/drive/v3/files');
      expect(request.url.queryParameters['uploadType'], 'multipart');
      final parts = _multipart(request);
      expect(parts.metadata['name'], 'tts-audio-x.mp3');
      expect(parts.metadata['parents'], ['appDataFolder']);
      expect(parts.metadata['mimeType'], 'audio/mpeg');
      expect(parts.metadata['appProperties'], {'episode': '12'});
      expect(parts.media, [0, 1, 254, 255]);
    });
  });

  group('update', () {
    test('replaces the media only when no properties are given', () async {
      final client = clientWith((_) async => _json({'id': 'f1'}));

      await client.update(
        'f1',
        Uint8List.fromList(utf8.encode('{}')),
        mimeType: 'application/json',
      );

      final request = requests.single;
      expect(request.method, 'PATCH');
      expect(request.url.path, '/upload/drive/v3/files/f1');
      expect(request.url.queryParameters['uploadType'], 'media');
      expect(request.body, '{}');
    });

    test('sends the properties with the media when given', () async {
      final client = clientWith((_) async => _json({'id': 'f1'}));

      await client.update(
        'f1',
        Uint8List.fromList([9]),
        mimeType: 'application/json',
        appProperties: {'versionId': 'v2'},
      );

      final request = requests.single;
      expect(request.url.queryParameters['uploadType'], 'multipart');
      final parts = _multipart(request);
      expect(parts.metadata['appProperties'], {'versionId': 'v2'});
      expect(parts.media, [9]);
    });

    test('reports a missing file as a 404', () async {
      final client = clientWith((_) async => http.Response('', 404));

      await expectLater(
        client.update('gone', Uint8List(0), mimeType: 'application/json'),
        throwsA(
          isA<DriveHttpException>().having((e) => e.statusCode, 'status', 404),
        ),
      );
    });
  });

  group('delete', () {
    test('deletes the file', () async {
      final client = clientWith((_) async => http.Response('', 204));

      await client.delete('f1');

      expect(requests.single.method, 'DELETE');
      expect(requests.single.url.path, '/drive/v3/files/f1');
    });

    test('treats a file already gone as deleted', () async {
      final client = clientWith((_) async => http.Response('', 404));

      await client.delete('gone');
    });
  });

  group('authorization', () {
    test('refreshes the token once on 401 and retries', () async {
      final client = clientWith((request) async {
        if (request.headers['authorization'] == 'Bearer token-1') {
          return http.Response('', 401);
        }
        return _json({'files': []});
      });

      expect(await client.list("name = 'x'"), isEmpty);
      expect(tokens.refreshes, 1);
      expect(requests, hasLength(2));
    });

    test('gives up after a second 401', () async {
      final client = clientWith((_) async => http.Response('', 401));

      await expectLater(
        client.list("name = 'x'"),
        throwsA(
          isA<DriveHttpException>().having((e) => e.statusCode, 'status', 401),
        ),
      );
      expect(tokens.refreshes, 1);
    });
  });

  group('retry', () {
    test('backs off exponentially on 429 and then succeeds', () async {
      var calls = 0;
      final client = clientWith((_) async {
        calls++;
        return calls <= 3 ? http.Response('', 429) : _json({'files': []});
      });

      expect(await client.list("name = 'x'"), isEmpty);
      expect(sleeps, [
        const Duration(seconds: 1),
        const Duration(seconds: 2),
        const Duration(seconds: 4),
      ]);
    });

    test('retries server errors', () async {
      for (final status in [500, 502, 503, 504]) {
        var calls = 0;
        final client = clientWith((_) async {
          calls++;
          return calls == 1 ? http.Response('', status) : _json({'files': []});
        });

        expect(await client.list("name = 'x'"), isEmpty, reason: '$status');
      }
    });

    test('retries a 403 that is a rate limit', () async {
      for (final reason in ['rateLimitExceeded', 'userRateLimitExceeded']) {
        var calls = 0;
        final client = clientWith((_) async {
          calls++;
          return calls == 1
              ? _json({
                  'error': {
                    'code': 403,
                    'errors': [
                      {'reason': reason},
                    ],
                  },
                }, 403)
              : _json({'files': []});
        });

        expect(await client.list("name = 'x'"), isEmpty, reason: reason);
      }
    });

    test('does not retry any other 403', () async {
      final client = clientWith(
        (_) async => _json({
          'error': {
            'code': 403,
            'errors': [
              {'reason': 'storageQuotaExceeded'},
            ],
          },
        }, 403),
      );

      await expectLater(
        client.list("name = 'x'"),
        throwsA(
          isA<DriveHttpException>().having((e) => e.statusCode, 'status', 403),
        ),
      );
      expect(requests, hasLength(1));
    });

    test('retries a dropped connection', () async {
      var calls = 0;
      final client = clientWith((_) async {
        calls++;
        if (calls == 1) throw http.ClientException('connection reset');
        return _json({'files': []});
      });

      expect(await client.list("name = 'x'"), isEmpty);
      expect(sleeps, hasLength(1));
    });

    test('gives up after five retries', () async {
      final client = clientWith((_) async => http.Response('busy', 503));

      await expectLater(
        client.list("name = 'x'"),
        throwsA(
          isA<DriveHttpException>().having((e) => e.statusCode, 'status', 503),
        ),
      );
      expect(requests, hasLength(6));
      expect(sleeps, hasLength(5));
    });

    test('adds up to a quarter of the delay as jitter', () async {
      var calls = 0;
      final client = clientWith(
        (_) async {
          calls++;
          return calls == 1 ? http.Response('', 429) : _json({'files': []});
        },
        retry: DriveRetryPolicy(
          sleep: (d) async => sleeps.add(d),
          random: () => 1,
        ),
      );

      await client.list("name = 'x'");

      expect(sleeps, [const Duration(milliseconds: 1250)]);
    });

    test('the no-retry policy fails on the first server error', () async {
      final client = clientWith(
        (_) async => http.Response('boom', 500),
        retry: DriveRetryPolicy.none,
      );

      await expectLater(
        client.list("name = 'x'"),
        throwsA(isA<DriveHttpException>()),
      );
      expect(requests, hasLength(1));
    });
  });
}
