import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:novel_viewer/features/progress_sync/data/drive_app_data_client.dart';
import 'package:novel_viewer/features/tts/data/wav_writer.dart';
import 'package:novel_viewer/features/tts_drive_transfer/data/segment_audio_worker.dart';
import 'package:novel_viewer/features/tts_drive_transfer/data/segment_mp3_codec.dart';
import 'package:crypto/crypto.dart' as crypto;

/// An in-memory appDataFolder. Understands the exact-match appProperties
/// queries the transfer sends; anything else matches nothing, so a test fails
/// rather than passing on a query real Drive would read differently.
class FakeDrive implements DriveFiles {
  final files =
      <String, ({String name, Uint8List bytes, Map<String, String> props})>{};
  final log = <String>[];
  var _nextId = 0;

  /// Thrown by the next download of a file whose name matches.
  bool Function(String name)? failDownload;

  /// Called before each upload; may throw or cancel.
  void Function(String name)? beforeCreate;

  /// Makes deleting a file of that name fail, as a 5xx after retries does.
  bool Function(String name)? failDelete;

  static final _clause = RegExp(
    r"appProperties has \{ key='([^']*)' and value='([^']*)' \}",
  );

  List<String> namesWhere(bool Function(String name) test) => [
    for (final f in files.values)
      if (test(f.name)) f.name,
  ]..sort();

  @override
  Future<List<DriveFile>> list(String query) async {
    log.add('list');
    final clauses = [
      for (final m in _clause.allMatches(query)) (m.group(1)!, m.group(2)!),
    ];
    if (clauses.isEmpty) return [];
    return [
      for (final MapEntry(key: id, :value) in files.entries)
        if (clauses.every((c) => value.props[c.$1] == c.$2))
          DriveFile(
            id: id,
            name: value.name,
            size: value.bytes.length,
            appProperties: Map.of(value.props),
          ),
    ];
  }

  @override
  Future<Uint8List> download(String id) async {
    final file = files[id];
    if (file == null) throw const DriveHttpException(404, 'not found');
    if (failDownload?.call(file.name) ?? false) {
      throw http.ClientException('connection reset');
    }
    log.add('download ${file.name}');
    return file.bytes;
  }

  @override
  Future<String> create(
    String name,
    Uint8List bytes, {
    required String mimeType,
    Map<String, String>? appProperties,
  }) async {
    beforeCreate?.call(name);
    final id = 'id${_nextId++}';
    files[id] = (name: name, bytes: bytes, props: appProperties ?? {});
    log.add('create $name');
    return id;
  }

  @override
  Future<void> update(
    String id,
    Uint8List bytes, {
    required String mimeType,
    Map<String, String>? appProperties,
  }) async {
    final file = files[id];
    if (file == null) throw const DriveHttpException(404, 'not found');
    files[id] = (
      name: file.name,
      bytes: bytes,
      props: appProperties ?? file.props,
    );
    log.add('update ${file.name}');
  }

  @override
  Future<void> delete(String id) async {
    final name = files[id]?.name;
    if (name != null && (failDelete?.call(name) ?? false)) {
      throw const DriveHttpException(500, 'backend error');
    }
    final file = files.remove(id);
    if (file != null) log.add('delete ${file.name}');
  }

  String manifestJson(String name) =>
      utf8.decode(files.values.firstWhere((f) => f.name == name).bytes);
}

/// A codec whose "MP3" is the WAV's PCM with a 2-byte tag in front, so a test
/// can see which segments were encoded and get exact audio back.
class FakeCodec implements SegmentAudioCodec {
  final encoded = <int>[];
  final encodedRates = <int>[];
  final decoded = <int>[];

  /// Called as each segment is decoded, so a test can act mid-read.
  void Function()? onDecode;

  @override
  Future<EncodedSegmentAudio> encode(
    Uint8List wav, {
    required int sampleRate,
  }) async {
    final pcm = wav.sublist(44);
    encoded.add(pcm.isEmpty ? -1 : pcm.first);
    encodedRates.add(sampleRate);
    final bytes = Uint8List.fromList([0x4D, 0x50, ...pcm]);
    return EncodedSegmentAudio(
      bytes: bytes,
      sha256: crypto.sha256.convert(bytes).toString(),
      sampleCount: pcm.length ~/ 2,
      encoderDelay: 0,
    );
  }

  @override
  Future<Uint8List> decodeToWav(
    Uint8List mp3, {
    required int sampleRate,
    required int sampleCount,
    required int encoderDelay,
  }) async {
    final pcm = Uint8List.fromList(mp3.sublist(2));
    decoded.add(pcm.isEmpty ? -1 : pcm.first);
    onDecode?.call();
    return WavWriter.pcm16ToBytes(
      samples: Int16List.fromList(pcm.buffer.asInt16List(0, sampleCount)),
      sampleRate: sampleRate,
      channels: 1,
    );
  }
}

/// A one-sample WAV whose sample is [value], so segments are told apart.
Uint8List wavOf(int value, {int sampleRate = 24000}) => WavWriter.pcm16ToBytes(
  samples: Int16List.fromList([value]),
  sampleRate: sampleRate,
  channels: 1,
);
