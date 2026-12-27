import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/mp3_decoder.dart';
import 'package:novel_viewer/features/tts/data/speech_cpp_irodori_engine.dart';
import 'package:novel_viewer/features/tts/data/speech_cpp_native_bindings.dart';
import 'package:novel_viewer/features/tts/data/tts_synthesis_result.dart';

/// One synthesis request the fake model received.
class _Request {
  _Request(this.text, this.strings, this.ints, this.floats);

  final String text;
  final Map<String, String> strings;
  final Map<String, int> ints;
  final Map<String, double> floats;
}

/// Stands in for a speech.cpp model: records what it is asked and answers
/// each request with one second of sound, or with what [respond] says.
class _FakeModel implements SpeechCppIrodoriModel {
  _FakeModel({this.respond, this.onAddVoice});

  final SpeechCppSynthesis Function(_Request request, bool Function() stop)?
  respond;
  final void Function(String name, String path)? onAddVoice;

  final voices = <(String name, String path)>[];
  final requests = <_Request>[];
  bool disposed = false;

  @override
  int get sampleRate => 1000;

  @override
  void addVoice(String name, String path) {
    onAddVoice?.call(name, path);
    voices.add((name, path));
  }

  @override
  SpeechCppSynthesis synthesize(
    String text, {
    required Map<String, String> strings,
    required Map<String, int> ints,
    required Map<String, double> floats,
    required bool Function() shouldStop,
  }) {
    final request = _Request(text, strings, ints, floats);
    requests.add(request);
    final answer = respond;
    if (answer != null) return answer(request, shouldStop);
    return SpeechCppAudio(
      samples: Float32List(1000)..fillRange(0, 1000, 0.5),
      sampleRate: sampleRate,
    );
  }

  @override
  void dispose() => disposed = true;
}

SpeechCppException _outOfRange(String detail) => SpeechCppException(
  call: 'speech_synthesize',
  status: -3,
  statusName: 'out_of_range',
  detail: detail,
);

void main() {
  late Pointer<Int32> stopFlag;
  late List<_FakeModel> models;
  late List<String> loadedPaths;

  setUp(() {
    stopFlag = calloc<Int32>();
    models = [];
    loadedPaths = [];
  });

  tearDown(() => calloc.free(stopFlag));

  SpeechCppIrodoriEngine engineWith(
    _FakeModel Function() model, {
    int maxPieceLength = 80,
    String Function(String mp3Path)? convertMp3,
    bool acceptsGuidance = false,
    String? codecDecoder,
  }) {
    final engine = SpeechCppIrodoriEngine(
      convertMp3: convertMp3,
      loadModelAt: (path) {
        loadedPaths.add(path);
        final next = model();
        models.add(next);
        return next;
      },
      maxPieceLength: maxPieceLength,
      minPauseSeconds: 0.3,
    );
    engine.loadModel(
      '/models/mf.gguf',
      abortHandleAddress: stopFlag.address,
      acceptsGuidance: acceptsGuidance,
      codecDecoder: codecDecoder,
    );
    return engine;
  }

  TtsSynthesisResult speak(
    SpeechCppIrodoriEngine engine,
    String text, {
    String? refWavPath,
    String? caption,
    double speakerGuidanceScale = 5.0,
    double captionGuidanceScale = 3.0,
    int numInferenceSteps = 40,
  }) => engine.synthesize(
    text,
    refWavPath: refWavPath,
    caption: caption,
    speakerGuidanceScale: speakerGuidanceScale,
    captionGuidanceScale: captionGuidanceScale,
    numInferenceSteps: numInferenceSteps,
  );

  group('loading', () {
    test('loads the GGUF it is given and reports itself loaded', () {
      final engine = engineWith(_FakeModel.new);

      expect(loadedPaths, ['/models/mf.gguf']);
      expect(engine.isLoaded, isTrue);
    });

    test('is not loaded before a model is, nor after dispose', () {
      final engine = SpeechCppIrodoriEngine(loadModelAt: (_) => _FakeModel());
      expect(engine.isLoaded, isFalse);

      engine.loadModel(
        '/m.gguf',
        abortHandleAddress: stopFlag.address,
        acceptsGuidance: false,
      );
      engine.dispose();

      expect(engine.isLoaded, isFalse);
    });

    test('synthesizing before a model is loaded fails', () {
      final engine = SpeechCppIrodoriEngine(loadModelAt: (_) => _FakeModel());

      expect(() => speak(engine, '文。'), throwsA(isA<TtsEngineException>()));
    });

    test('a reload frees the previous model', () {
      final engine = engineWith(_FakeModel.new);
      engine.loadModel(
        '/models/mf.gguf',
        abortHandleAddress: stopFlag.address,
        acceptsGuidance: false,
      );

      expect(models.first.disposed, isTrue);
      expect(models.last.disposed, isFalse);
    });
  });

  group('reference voices', () {
    test('a reference voice is added once and reused', () {
      final engine = engineWith(_FakeModel.new);

      speak(engine, '一つ目。', refWavPath: '/voices/a.wav');
      speak(engine, '二つ目。', refWavPath: '/voices/a.wav');

      final model = models.single;
      expect(model.voices, hasLength(1));
      expect(model.voices.single.$2, '/voices/a.wav');
      final name = model.voices.single.$1;
      expect(model.requests.map((r) => r.strings['voice']), [name, name]);
    });

    test('different reference voices get different names', () {
      final engine = engineWith(_FakeModel.new);

      speak(engine, '一つ目。', refWavPath: '/voices/a.wav');
      speak(engine, '二つ目。', refWavPath: '/voices/b.wav');

      final names = models.single.voices.map((v) => v.$1).toSet();
      expect(names, hasLength(2));
    });

    test('a reload forgets the voices of the previous model', () {
      final engine = engineWith(_FakeModel.new);
      speak(engine, '一つ目。', refWavPath: '/voices/a.wav');

      engine.loadModel(
        '/models/mf.gguf',
        abortHandleAddress: stopFlag.address,
        acceptsGuidance: false,
      );
      speak(engine, '二つ目。', refWavPath: '/voices/a.wav');

      expect(models.last.voices, hasLength(1));
    });

    test('without a reference the model chooses the voice', () {
      final engine = engineWith(_FakeModel.new);

      speak(engine, '文。');

      expect(models.single.voices, isEmpty);
      expect(models.single.requests.single.strings['voice'], 'none');
    });

    test('a reference speech.cpp cannot read fails with its detail', () {
      final engine = engineWith(
        () => _FakeModel(
          onAddVoice: (name, path) => throw const SpeechCppException(
            call: 'speech_voice_add',
            status: -5,
            statusName: 'audio_file',
            detail: 'not a WAVE file',
          ),
        ),
      );

      expect(
        () => speak(engine, '文。', refWavPath: '/voices/broken.wav'),
        throwsA(
          isA<TtsEngineException>().having(
            (e) => e.message,
            'message',
            contains('not a WAVE file'),
          ),
        ),
      );
      expect(models.single.requests, isEmpty, reason: 'no fallback to none');
    });
  });

  group('MP3 reference voices', () {
    late Directory tempDir;
    late List<String> converted;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('speech_cpp_mp3');
      converted = [];
    });

    tearDown(() => tempDir.deleteSync(recursive: true));

    /// Stands in for the MP3 converter: writes a placeholder WAVE under
    /// [tempDir] for each call, as the real one does.
    String fakeConvert(String mp3Path) {
      converted.add(mp3Path);
      final path = '${tempDir.path}/irodori-ref-${converted.length}.wav';
      File(path).writeAsStringSync('RIFF');
      return path;
    }

    test('an MP3 is converted and the WAVE is added as the voice', () {
      final engine = engineWith(_FakeModel.new, convertMp3: fakeConvert);

      speak(engine, '文。', refWavPath: '/voices/narrator.mp3');

      final model = models.single;
      expect(converted, ['/voices/narrator.mp3']);
      expect(model.voices.single.$2, startsWith(tempDir.path));
      expect(model.requests.single.strings['voice'], model.voices.single.$1);
    });

    test('the converted WAVE is deleted once the voice is added', () {
      final engine = engineWith(_FakeModel.new, convertMp3: fakeConvert);

      speak(engine, '文。', refWavPath: '/voices/narrator.mp3');

      expect(tempDir.listSync(), isEmpty);
    });

    test('the same MP3 is converted and added once', () {
      final engine = engineWith(_FakeModel.new, convertMp3: fakeConvert);

      speak(engine, '一つ目。', refWavPath: '/voices/narrator.mp3');
      speak(engine, '二つ目。', refWavPath: '/voices/narrator.mp3');

      expect(converted, hasLength(1));
      expect(models.single.voices, hasLength(1));
    });

    test('a WAVE reference is not converted', () {
      final engine = engineWith(_FakeModel.new, convertMp3: fakeConvert);

      speak(engine, '文。', refWavPath: '/voices/a.wav');

      expect(converted, isEmpty);
      expect(models.single.voices.single.$2, '/voices/a.wav');
    });

    test('a refused voice leaves no WAVE behind', () {
      final engine = engineWith(
        () => _FakeModel(
          onAddVoice: (name, path) => throw const SpeechCppException(
            call: 'speech_voice_add',
            status: -3,
            statusName: 'out_of_range',
            detail: 'the reference is longer than 120 s',
          ),
        ),
        convertMp3: fakeConvert,
      );

      expect(
        () => speak(engine, '文。', refWavPath: '/voices/long.mp3'),
        throwsA(
          isA<TtsEngineException>().having(
            (e) => e.message,
            'message',
            contains('longer than 120 s'),
          ),
        ),
      );
      expect(tempDir.listSync(), isEmpty);
    });

    test('an MP3 that cannot be decoded fails without falling back', () {
      final engine = engineWith(
        _FakeModel.new,
        convertMp3: (path) =>
            throw Mp3DecodeException(path, 'no MP3 frame was found'),
      );

      expect(
        () => speak(engine, '文。', refWavPath: '/voices/broken.mp3'),
        throwsA(
          isA<TtsEngineException>().having(
            (e) => e.message,
            'message',
            allOf(contains('broken.mp3'), contains('no MP3 frame')),
          ),
        ),
      );
      expect(models.single.voices, isEmpty);
      expect(models.single.requests, isEmpty, reason: 'no fallback to none');
    });

    test('without a converter an MP3 fails instead of being added', () {
      final engine = engineWith(_FakeModel.new);

      expect(
        () => speak(engine, '文。', refWavPath: '/voices/narrator.mp3'),
        throwsA(isA<TtsEngineException>()),
      );
      expect(models.single.voices, isEmpty);
    });

    test('a WAVE that cannot be written fails with the reference named', () {
      final engine = engineWith(
        _FakeModel.new,
        convertMp3: (_) =>
            throw const FileSystemException('Cannot open file', '/tmp/x.wav'),
      );

      expect(
        () => speak(engine, '文。', refWavPath: '/voices/narrator.mp3'),
        throwsA(
          isA<TtsEngineException>().having(
            (e) => e.message,
            'message',
            contains('narrator.mp3'),
          ),
        ),
      );
      expect(models.single.requests, isEmpty);
    });

    test('a missing decoder names the script that builds it', () {
      final engine = engineWith(
        _FakeModel.new,
        convertMp3: (_) => throw const Mp3DecoderUnavailableException(
          'lame_enc_ffi.framework/lame_enc_ffi',
          'scripts/build_lame_ios.sh',
        ),
      );

      expect(
        () => speak(engine, '文。', refWavPath: '/voices/narrator.mp3'),
        throwsA(
          isA<TtsEngineException>().having(
            (e) => e.message,
            'message',
            contains('scripts/build_lame_ios.sh'),
          ),
        ),
      );
      expect(models.single.requests, isEmpty);
    });
  });

  group('captions', () {
    test('a caption is sent as instructions', () {
      final engine = engineWith(_FakeModel.new);

      speak(engine, '文。', caption: '落ち着いた声で');

      expect(models.single.requests.single.strings['instructions'], '落ち着いた声で');
    });

    test('no caption sends no instructions', () {
      final engine = engineWith(_FakeModel.new);

      speak(engine, '文。');
      speak(engine, '文。', caption: '');

      for (final request in models.single.requests) {
        expect(request.strings.containsKey('instructions'), isFalse);
      }
    });

    test('a caption speech.cpp refuses is an error, not cut short', () {
      final engine = engineWith(
        () => _FakeModel(
          respond: (request, _) => throw _outOfRange('instructions too long'),
        ),
      );

      expect(
        () => speak(engine, '文。', caption: 'とても長い説明'),
        throwsA(isA<TtsEngineException>()),
      );
      expect(models.single.requests, hasLength(1));
      expect(models.single.requests.single.strings['instructions'], 'とても長い説明');
    });
  });

  group('guidance', () {
    test('the guidance values never reach speech.cpp on MF', () {
      final engine = engineWith(_FakeModel.new);

      speak(engine, '文。', refWavPath: '/voices/a.wav', caption: '静かに');

      final request = models.single.requests.single;
      expect(request.strings.keys, unorderedEquals(['voice', 'instructions']));
      expect(request.ints.keys, unorderedEquals(['seed']));
      expect(request.floats, isEmpty);
    });

    test('v5 with a reference and a caption gets every guidance option', () {
      final engine = engineWith(_FakeModel.new, acceptsGuidance: true);

      speak(
        engine,
        '文。',
        refWavPath: '/voices/a.wav',
        caption: '静かに',
        speakerGuidanceScale: 6.0,
        captionGuidanceScale: 4.0,
        numInferenceSteps: 32,
      );

      final request = models.single.requests.single;
      expect(request.ints['steps'], 32);
      expect(request.floats, {
        'cfg_scale_speaker': 6.0,
        'cfg_scale_instructions': 4.0,
      });
    });

    test('v5 without a reference or caption gets the steps only', () {
      // speech.cpp refuses a scale that has nothing to guide.
      final engine = engineWith(_FakeModel.new, acceptsGuidance: true);

      speak(engine, '文。', speakerGuidanceScale: 6.0, numInferenceSteps: 32);

      final request = models.single.requests.single;
      expect(request.ints['steps'], 32);
      expect(request.floats, isEmpty);
    });

    test('v5 with a reference only gets the speaker scale', () {
      final engine = engineWith(_FakeModel.new, acceptsGuidance: true);

      speak(engine, '文。', refWavPath: '/voices/a.wav');

      expect(models.single.requests.single.floats, {'cfg_scale_speaker': 5.0});
    });

    test('v5 with a caption only gets the caption scale', () {
      final engine = engineWith(_FakeModel.new, acceptsGuidance: true);

      speak(engine, '文。', caption: '静かに');

      expect(models.single.requests.single.floats, {
        'cfg_scale_instructions': 3.0,
      });
    });

    test('a caption of only spaces is no caption on v5', () {
      // speech.cpp strips the instructions and then refuses a caption scale
      // with nothing to guide, so the memo's blank caption must not reach it.
      final engine = engineWith(_FakeModel.new, acceptsGuidance: true);

      speak(engine, '文。', caption: ' 　\n');

      final request = models.single.requests.single;
      expect(request.strings.keys, ['voice']);
      expect(request.floats, isEmpty);
    });

    test('every piece of a long sentence gets the same guidance', () {
      final engine = engineWith(
        _FakeModel.new,
        maxPieceLength: 5,
        acceptsGuidance: true,
      );

      speak(engine, 'あいうえお、かきくけこ。', refWavPath: '/voices/a.wav');

      final requests = models.single.requests;
      expect(requests, hasLength(2));
      for (final request in requests) {
        expect(request.ints['steps'], 40);
        expect(request.floats, {'cfg_scale_speaker': 5.0});
      }
    });
  });

  group('codec decoder', () {
    test('a decoder given at load is sent as codec_decoder', () {
      final engine = engineWith(_FakeModel.new, codecDecoder: 'w768-48k');

      speak(engine, '文。');

      expect(
        models.single.requests.single.strings['codec_decoder'],
        'w768-48k',
      );
    });

    test('every piece of a long sentence gets the decoder', () {
      final engine = engineWith(
        _FakeModel.new,
        maxPieceLength: 5,
        codecDecoder: 'w768-48k',
      );

      speak(engine, 'あいうえお、かきくけこ。');

      final requests = models.single.requests;
      expect(requests, hasLength(2));
      for (final request in requests) {
        expect(request.strings['codec_decoder'], 'w768-48k');
      }
    });

    test('without a decoder no codec_decoder is sent', () {
      final engine = engineWith(_FakeModel.new, acceptsGuidance: true);

      speak(engine, '文。', refWavPath: '/voices/a.wav', caption: '静かに');

      expect(
        models.single.requests.single.strings.keys,
        isNot(contains('codec_decoder')),
      );
    });

    test('a reload without a decoder stops sending the previous one', () {
      final engine = engineWith(_FakeModel.new, codecDecoder: 'w768-48k');
      engine.loadModel(
        '/models/v5.gguf',
        abortHandleAddress: stopFlag.address,
        acceptsGuidance: true,
      );

      speak(engine, '文。');

      expect(
        models.last.requests.single.strings.keys,
        isNot(contains('codec_decoder')),
      );
    });

    test('v5 PDD 4step gets the decoder and no guidance or steps', () {
      // PDD distilled the steps and the guidance into the model, and
      // speech.cpp refuses those options for it.
      final engine = engineWith(_FakeModel.new, codecDecoder: 'w768-48k');

      speak(
        engine,
        '文。',
        refWavPath: '/voices/a.wav',
        caption: '静かに',
        speakerGuidanceScale: 6.0,
        captionGuidanceScale: 4.0,
        numInferenceSteps: 32,
      );

      final request = models.single.requests.single;
      expect(
        request.strings.keys,
        unorderedEquals(['voice', 'instructions', 'codec_decoder']),
      );
      expect(request.ints.keys, unorderedEquals(['seed']));
      expect(request.floats, isEmpty);
    });
  });

  group('text tags', () {
    // v5 reads [...] and <...> in the text as tags. They reach speech.cpp as
    // written, so a tag typed into the text directs the speech.
    test('tags in the text reach speech.cpp as written on v5', () {
      final engine = engineWith(_FakeModel.new, acceptsGuidance: true);

      speak(engine, '[pause]今日は<whisper>いい天気</whisper>です。');

      expect(
        models.single.requests.single.text,
        '[pause]今日は<whisper>いい天気</whisper>です。',
      );
    });

    test('full-width brackets reach speech.cpp as written on v5', () {
      final engine = engineWith(_FakeModel.new, acceptsGuidance: true);

      speak(engine, '［注］＜重要＞');

      expect(models.single.requests.single.text, '［注］＜重要＞');
    });
  });

  group('long sentences', () {
    test('a short sentence is one request', () {
      final engine = engineWith(_FakeModel.new, maxPieceLength: 10);

      final result = speak(engine, '短い文です。');

      expect(models.single.requests, hasLength(1));
      expect(result.audio.length, 1000);
      expect(result.sampleRate, 1000);
    });

    test('a long sentence is spoken in pieces cut at its commas', () {
      final engine = engineWith(_FakeModel.new, maxPieceLength: 6);

      final result = speak(engine, 'あいうえ、かきくけ、さしす。');

      expect(models.single.requests.map((r) => r.text), [
        'あいうえ、',
        'かきくけ、',
        'さしす。',
      ]);
      // Three seconds of sound and two 0.3 s pauses.
      expect(result.audio.length, 3000 + 2 * 300);
    });

    test('the pieces share one seed', () {
      final engine = engineWith(_FakeModel.new, maxPieceLength: 6);

      speak(engine, 'あいうえ、かきくけ、さしす。');

      final seeds = models.single.requests.map((r) => r.ints['seed']).toSet();
      expect(seeds, hasLength(1));
    });

    test('the pieces share the voice and the caption', () {
      final engine = engineWith(_FakeModel.new, maxPieceLength: 6);

      speak(engine, 'あいうえ、かきくけ。', refWavPath: '/voices/a.wav', caption: '静かに');

      final requests = models.single.requests;
      expect(requests, hasLength(2));
      expect(requests.map((r) => r.strings['voice']).toSet(), hasLength(1));
      expect(requests.map((r) => r.strings['instructions']).toSet(), {'静かに'});
      expect(models.single.voices, hasLength(1));
    });

    test('a piece speech.cpp refuses as too long names the piece', () {
      final engine = engineWith(
        () => _FakeModel(
          respond: (request, _) =>
              throw _outOfRange('predicted 33.0 s, more than 30 s'),
        ),
      );

      expect(
        () => speak(engine, 'あいうえおかきくけこ。'),
        throwsA(
          isA<TtsEngineException>()
              .having((e) => e.message, 'piece', contains('あいうえおかきくけこ。'))
              .having((e) => e.message, 'reason', contains('33.0 s')),
        ),
      );
      expect(models.single.requests, hasLength(1), reason: 'no further cut');
    });
  });

  group('aborting', () {
    test('a stop asked for during a synthesis ends it as cancelled', () {
      final engine = engineWith(
        () => _FakeModel(
          respond: (request, stop) {
            // The main isolate writes the flag while the request runs.
            stopFlag.value = 1;
            return stop()
                ? const SpeechCppCancelled()
                : SpeechCppAudio(samples: Float32List(1), sampleRate: 1000);
          },
        ),
      );

      expect(
        () => speak(engine, '文。'),
        throwsA(isA<TtsSynthesisCancelledException>()),
      );
    });

    test('no further piece is spoken once a stop is asked for', () {
      var spoken = 0;
      final engine = engineWith(
        () => _FakeModel(
          respond: (request, stop) {
            spoken++;
            stopFlag.value = 1;
            return SpeechCppAudio(samples: Float32List(10), sampleRate: 1000);
          },
        ),
        maxPieceLength: 6,
      );

      expect(
        () => speak(engine, 'あいうえ、かきくけ、さしす。'),
        throwsA(isA<TtsSynthesisCancelledException>()),
      );
      expect(spoken, 1);
    });

    test('resetAbort clears the flag so the next synthesis completes', () {
      final engine = engineWith(_FakeModel.new);
      engine.abort();
      expect(stopFlag.value, 1);

      engine.resetAbort();
      final result = speak(engine, '文。');

      expect(stopFlag.value, 0);
      expect(result.audio, isNotEmpty);
    });

    test('abort and resetAbort are safe after dispose', () {
      final engine = engineWith(_FakeModel.new);
      engine.dispose();

      engine.abort();
      engine.resetAbort();
    });
  });
}
