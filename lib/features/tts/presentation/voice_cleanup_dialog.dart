import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novel_viewer/features/tts/data/tts_playback_controller.dart';
import 'package:novel_viewer/features/tts/data/voice_cleanup/noise_reducer.dart';
import 'package:novel_viewer/features/tts/data/voice_cleanup/reference_audio.dart';
import 'package:novel_viewer/features/tts/data/voice_cleanup/voice_cleanup.dart';
import 'package:novel_viewer/features/tts/providers/tts_settings_providers.dart';
import 'package:novel_viewer/features/tts/providers/voice_cleanup_providers.dart';
import 'package:novel_viewer/l10n/app_localizations.dart';
import 'package:path/path.dart' as p;

/// Cleans up one reference voice and saves the result as a new reference
/// (spec `voice-reference-cleanup`, design D6).
///
/// The processed audio lives in a temporary WAVE until it is saved, which
/// moves it into the voices folder; closing the dialog deletes it. A result
/// that arrives after the dialog closed is dropped without writing anything.
class VoiceCleanupDialog extends ConsumerStatefulWidget {
  const VoiceCleanupDialog({
    super.key,
    required this.fileName,
    required this.existingFiles,
  });

  final String fileName;

  /// The files in the voices folder, to refuse a name already taken.
  final List<String> existingFiles;

  /// Shows the dialog for [fileName]; answers the name saved, or null.
  static Future<String?> show(
    BuildContext context, {
    required String fileName,
    required List<String> existingFiles,
  }) => showDialog<String>(
    context: context,
    builder: (_) =>
        VoiceCleanupDialog(fileName: fileName, existingFiles: existingFiles),
  );

  @override
  ConsumerState<VoiceCleanupDialog> createState() => _VoiceCleanupDialogState();
}

class _VoiceCleanupDialogState extends ConsumerState<VoiceCleanupDialog> {
  static const _extension = '.wav';

  var _options = const CleanupOptions();
  var _processing = false;
  var _saving = false;

  /// Counts the cleanups started, so that only the latest one's result is
  /// taken.
  var _run = 0;
  CleanupResult? _result;
  String? _processedPath;

  /// The options changed after a cleanup, which took its result away.
  var _stale = false;
  String? _error;
  late final TextEditingController _name;
  late final TtsAudioPlayer _player;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(
      text: '${p.basenameWithoutExtension(widget.fileName)}_clean',
    )..addListener(() => setState(() {}));
    _player = ref.read(voiceCleanupPlayerFactoryProvider)();
  }

  @override
  void dispose() {
    _deleteProcessed();
    unawaited(_player.dispose());
    _name.dispose();
    super.dispose();
  }

  void _deleteProcessed() {
    final path = _processedPath;
    _processedPath = null;
    _result = null;
    if (path == null) return;
    try {
      File(path).deleteSync();
    } on FileSystemException {
      // Already gone.
    }
  }

  void _setOptions(CleanupOptions options) {
    setState(() {
      _options = options;
      if (_result != null) {
        unawaited(_player.stop());
        _deleteProcessed();
        _stale = true;
      }
    });
  }

  Future<void> _process(AppLocalizations l10n) async {
    final service = ref.read(voiceReferenceServiceProvider);
    if (service == null) return;
    final source = service.resolveVoiceFilePath(widget.fileName);
    final run = ++_run;
    await _player.stop();
    setState(() {
      _deleteProcessed();
      _processing = true;
      _stale = false;
      _error = null;
    });
    try {
      final result = await ref.read(voiceCleanupRunnerProvider)(
        source,
        _options,
      );
      if (!mounted || run != _run) return;
      final dir = await ref.read(voiceCleanupTempDirProvider)();
      if (!mounted || run != _run) return;
      final id = Random().nextInt(1 << 32).toRadixString(16);
      final file = File(p.join(dir.path, 'voice-cleanup-$id$_extension'))
        ..writeAsBytesSync(result.wavBytes);
      setState(() {
        _result = result;
        _processedPath = file.path;
        _processing = false;
      });
    } on UnsupportedReferenceAudioException catch (e) {
      _fail(run, switch (e.problem) {
        ReferenceAudioProblem.mp3DecoderUnavailable =>
          l10n.voiceCleanup_errorMp3Unavailable(e.fileName),
        ReferenceAudioProblem.unreadable => l10n.voiceCleanup_errorUnreadable(
          e.fileName,
          e.reason,
        ),
        ReferenceAudioProblem.unsupportedFormat =>
          l10n.voiceCleanup_errorUnsupported(e.fileName, e.reason),
      });
    } on FileSystemException catch (e) {
      _fail(
        run,
        l10n.settings_fileOperationError(e.osError?.message ?? e.message),
      );
    } catch (e) {
      _fail(run, l10n.common_errorPrefix('$e'));
    }
  }

  void _fail(int run, String message) {
    if (!mounted || run != _run) return;
    setState(() {
      _processing = false;
      _error = message;
    });
  }

  Future<void> _play(String path) async {
    await _player.stop();
    await _player.setFilePath(path);
    // play() completes when playback ends, so it is not awaited.
    unawaited(_player.play());
  }

  String get _fileName => '${_name.text}$_extension';

  String? _nameError(AppLocalizations l10n) {
    if (_name.text.isEmpty) return null;
    if (widget.existingFiles.contains(_fileName)) {
      return l10n.common_fileDuplicateError;
    }
    return null;
  }

  bool get _nameUsable =>
      _name.text.trim().isNotEmpty &&
      !_name.text.contains('/') &&
      !_name.text.contains(r'\') &&
      !widget.existingFiles.contains(_fileName);

  Future<void> _save(AppLocalizations l10n) async {
    final service = ref.read(voiceReferenceServiceProvider);
    final path = _processedPath;
    if (service == null || path == null) return;
    setState(() => _saving = true);
    await _player.stop();
    try {
      await service.moveVoiceFile(path, _fileName);
      _processedPath = null;
      if (mounted) Navigator.of(context).pop(_fileName);
    } on StateError catch (e) {
      _saveFailed(e.message);
    } on ArgumentError catch (e) {
      _saveFailed('${e.message}');
    } on FileSystemException catch (e) {
      _saveFailed(
        l10n.settings_fileOperationError(e.osError?.message ?? e.message),
      );
    }
  }

  void _saveFailed(String message) {
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final result = _result;
    final busy = _processing || _saving;
    final service = ref.watch(voiceReferenceServiceProvider);

    return AlertDialog(
      title: Text(l10n.voiceCleanup_title(widget.fileName)),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CheckboxListTile(
                value: _options.reduceNoise,
                title: Text(l10n.voiceCleanup_reduceNoise),
                onChanged: busy
                    ? null
                    : (v) => _setOptions(_options.copyWith(reduceNoise: v)),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 16, bottom: 8),
                child: Row(
                  children: [
                    Text(l10n.voiceCleanup_strengthLabel),
                    const SizedBox(width: 16),
                    SegmentedButton<NoiseReductionStrength>(
                      segments: [
                        ButtonSegment(
                          value: NoiseReductionStrength.weak,
                          label: Text(l10n.voiceCleanup_strengthWeak),
                        ),
                        ButtonSegment(
                          value: NoiseReductionStrength.medium,
                          label: Text(l10n.voiceCleanup_strengthMedium),
                        ),
                        ButtonSegment(
                          value: NoiseReductionStrength.strong,
                          label: Text(l10n.voiceCleanup_strengthStrong),
                        ),
                      ],
                      selected: {_options.strength},
                      onSelectionChanged: busy || !_options.reduceNoise
                          ? null
                          : (s) => _setOptions(
                              _options.copyWith(strength: s.first),
                            ),
                    ),
                  ],
                ),
              ),
              CheckboxListTile(
                value: _options.removeClicks,
                title: Text(l10n.voiceCleanup_removeClicks),
                onChanged: busy
                    ? null
                    : (v) => _setOptions(_options.copyWith(removeClicks: v)),
              ),
              CheckboxListTile(
                value: _options.trimSilence,
                title: Text(l10n.voiceCleanup_trimSilence),
                onChanged: busy
                    ? null
                    : (v) => _setOptions(_options.copyWith(trimSilence: v)),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.tonal(
                  onPressed: busy || service == null
                      ? null
                      : () => _process(l10n),
                  child: Text(l10n.voiceCleanup_processButton),
                ),
              ),
              const SizedBox(height: 8),
              if (_processing)
                Row(
                  children: [
                    const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 12),
                    Text(l10n.voiceCleanup_processing),
                  ],
                ),
              if (_stale) Text(l10n.voiceCleanup_optionsChanged),
              if (_error != null)
                Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              if (result != null) ..._summary(l10n, result.summary),
              const Divider(),
              Wrap(
                spacing: 8,
                children: [
                  TextButton.icon(
                    icon: const Icon(Icons.play_arrow),
                    label: Text(l10n.voiceCleanup_playOriginal),
                    onPressed: busy || service == null
                        ? null
                        : () => _play(
                            service.resolveVoiceFilePath(widget.fileName),
                          ),
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.play_arrow),
                    label: Text(l10n.voiceCleanup_playProcessed),
                    onPressed: busy || _processedPath == null
                        ? null
                        : () => _play(_processedPath!),
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.stop),
                    label: Text(l10n.voiceCleanup_stopPlayback),
                    onPressed: () => _player.stop(),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _name,
                      decoration: InputDecoration(
                        labelText: l10n.voiceCleanup_saveNameLabel,
                        errorText: _nameError(l10n),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 8, top: 16),
                    child: Text(_extension, style: theme.textTheme.bodyLarge),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.common_cancelButton),
        ),
        FilledButton(
          onPressed: busy || _processedPath == null || !_nameUsable
              ? null
              : () => _save(l10n),
          child: Text(l10n.common_saveButton),
        ),
      ],
    );
  }

  List<Widget> _summary(AppLocalizations l10n, CleanupSummary s) => [
    if (s.noiseEstimated == true)
      Text(
        l10n.voiceCleanup_pauseNoise(
          s.pauseNoiseDbBefore!.toStringAsFixed(1),
          s.pauseNoiseDbAfter!.toStringAsFixed(1),
        ),
      ),
    if (s.noiseEstimated == false) Text(l10n.voiceCleanup_noiseNotEstimated),
    Text(l10n.voiceCleanup_clicksRemoved(s.clicksRemoved)),
    Text(
      l10n.voiceCleanup_length(
        s.secondsBefore.toStringAsFixed(2),
        s.secondsAfter.toStringAsFixed(2),
      ),
    ),
  ];
}
