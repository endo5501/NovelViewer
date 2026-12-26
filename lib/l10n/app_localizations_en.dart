// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get common_closeButton => 'Close';

  @override
  String get common_cancelButton => 'Cancel';

  @override
  String get common_changeButton => 'Change';

  @override
  String get common_deleteButton => 'Delete';

  @override
  String common_errorPrefix(String message) {
    return 'Error: $message';
  }

  @override
  String get common_fileDuplicateError =>
      'A file with the same name already exists';

  @override
  String get common_fileNameLabel => 'File name';

  @override
  String get common_unknownError => 'Unknown error';

  @override
  String get failure_detailsAction => 'Details';

  @override
  String get failure_detailTitle => 'Error details';

  @override
  String get failure_copyButton => 'Copy';

  @override
  String get settings_title => 'Settings';

  @override
  String get settings_generalTabLabel => 'General';

  @override
  String get settings_ttsTabLabel => 'Text-to-Speech';

  @override
  String get settings_verticalDisplayTitle => 'Vertical writing';

  @override
  String get settings_verticalDisplayVertical => 'Vertical';

  @override
  String get settings_verticalDisplayHorizontal => 'Horizontal';

  @override
  String get settings_darkModeTitle => 'Dark mode';

  @override
  String get settings_darkModeDark => 'Dark';

  @override
  String get settings_darkModeLight => 'Light';

  @override
  String get settings_fontSizeTitle => 'Font size';

  @override
  String get settings_fontFamilyTitle => 'Font family';

  @override
  String get settings_columnSpacingTitle => 'Column spacing';

  @override
  String get settings_llmProviderTitle => 'LLM Provider';

  @override
  String get settings_llmProviderNone => 'Not configured';

  @override
  String get settings_llmProviderOpenai => 'OpenAI-compatible API';

  @override
  String get settings_llmProviderOllama => 'Ollama';

  @override
  String get settings_llmProviderAppleOnDevice => 'On-device (Apple)';

  @override
  String get settings_llmOnDeviceUnavailableDeviceNotEligible =>
      'This device cannot run the on-device AI model.';

  @override
  String get settings_llmOnDeviceUnavailableIntelligenceOff =>
      'Apple Intelligence is off. Turn it on in system settings to select this.';

  @override
  String get settings_llmOnDeviceUnavailableModelNotReady =>
      'The AI model is still being prepared. It becomes selectable once it is ready.';

  @override
  String get settings_llmOnDeviceUnavailableUnknown =>
      'The on-device AI model is not available right now.';

  @override
  String get settings_endpointUrlLabel => 'Endpoint URL';

  @override
  String get settings_apiKeyLabel => 'API Key';

  @override
  String get settings_modelNameLabel => 'Model name';

  @override
  String get settings_modelDataDownload => 'Download model data';

  @override
  String get settings_modelDownloadCompleted => 'Model downloaded';

  @override
  String get settings_retryButton => 'Retry';

  @override
  String get settings_ttsEngine => 'TTS Engine';

  @override
  String get settings_modelLabel => 'Model';

  @override
  String get settings_piperDownloaded => 'Downloaded';

  @override
  String get settings_piperLengthScale => 'Speed (lengthScale)';

  @override
  String get settings_piperNoiseScale => 'Intonation (noiseScale)';

  @override
  String get settings_piperNoiseW => 'Noise (noiseW)';

  @override
  String get settings_irodoriDownloaded => 'Downloaded';

  @override
  String get settings_irodoriSpeakerGuidanceScale =>
      'Speaker guidance strength (speaker_guidance_scale)';

  @override
  String get settings_irodoriCaptionGuidanceScale =>
      'Caption guidance strength (caption_guidance_scale)';

  @override
  String get settings_irodoriModelVariant => 'Model version';

  @override
  String get settings_irodoriVariantNoGuidance =>
      'This model handles guidance and the inference steps itself, so there is nothing to adjust.';

  @override
  String get settings_irodoriVariantSlowOnDevice =>
      'On this device, v5 takes a long time to generate, so each sentence waits two to three times its own length before it plays. Lowering the inference steps below makes it faster.';

  @override
  String get settings_irodoriVariantNoCaption =>
      'The selected model does not support captions, so segment memos are not applied during synthesis.';

  @override
  String get settings_irodoriLegacyAssetsFound =>
      'Old-format model data is still present';

  @override
  String get settings_irodoriLegacyAssetsDelete => 'Delete to reclaim space';

  @override
  String get settings_irodoriLegacyAssetsConfirm =>
      'Delete the old-format model data. This cannot be undone.';

  @override
  String get settings_irodoriNumInferenceSteps =>
      'Inference steps (num_inference_steps)';

  @override
  String get settings_voiceModelTitle => 'Voice model';

  @override
  String get settings_voiceModelSmall => 'Fast (0.6B)';

  @override
  String get settings_voiceModelLarge => 'High quality (1.7B)';

  @override
  String get settings_ttsLanguageLabel => 'TTS language';

  @override
  String get settings_referenceAudioLabel => 'Reference audio file';

  @override
  String get settings_voicesPlacementHint =>
      'Place audio files in the voices folder';

  @override
  String get settings_referenceAudioNone => 'None (default voice)';

  @override
  String get settings_renameFileTooltip => 'Rename file';

  @override
  String get settings_addVoiceFilesTooltip => 'Add audio files';

  @override
  String get settings_recordVoiceTooltip => 'Record voice';

  @override
  String get settings_refreshFileListTooltip => 'Refresh file list';

  @override
  String get settings_openVoicesFolderTooltip => 'Open voices folder';

  @override
  String get settings_cleanVoiceTooltip => 'Clean up the reference voice';

  @override
  String voiceCleanup_title(String fileName) {
    return 'Clean up reference voice: $fileName';
  }

  @override
  String get voiceCleanup_reduceNoise => 'Reduce steady noise';

  @override
  String get voiceCleanup_strengthLabel => 'Strength';

  @override
  String get voiceCleanup_strengthWeak => 'Weak';

  @override
  String get voiceCleanup_strengthMedium => 'Medium';

  @override
  String get voiceCleanup_strengthStrong => 'Strong';

  @override
  String get voiceCleanup_removeClicks => 'Remove mouth clicks';

  @override
  String get voiceCleanup_trimSilence => 'Trim leading and trailing silence';

  @override
  String get voiceCleanup_processButton => 'Clean up';

  @override
  String get voiceCleanup_processing => 'Cleaning up...';

  @override
  String voiceCleanup_pauseNoise(String before, String after) {
    return 'Noise in pauses: $before dB → $after dB';
  }

  @override
  String get voiceCleanup_noiseNotEstimated =>
      'Noise in pauses: could not be estimated (no quiet part was found, so noise was not reduced)';

  @override
  String voiceCleanup_clicksRemoved(int count) {
    return 'Clicks removed: $count';
  }

  @override
  String voiceCleanup_length(String before, String after) {
    return 'Length: $before s → $after s';
  }

  @override
  String get voiceCleanup_playOriginal => 'Original';

  @override
  String get voiceCleanup_playProcessed => 'Cleaned';

  @override
  String get voiceCleanup_stopPlayback => 'Stop';

  @override
  String get voiceCleanup_optionsChanged =>
      'The settings changed. Press \"Clean up\" again.';

  @override
  String get voiceCleanup_saveNameLabel => 'Save as';

  @override
  String voiceCleanup_errorUnsupported(String fileName, String reason) {
    return '$fileName cannot be cleaned up: $reason';
  }

  @override
  String voiceCleanup_errorMp3Unavailable(String fileName) {
    return '$fileName cannot be cleaned up: this build cannot decode MP3';
  }

  @override
  String voiceCleanup_errorUnreadable(String fileName, String reason) {
    return '$fileName could not be read: $reason';
  }

  @override
  String get settings_dragAudioFilesHere => 'Drop audio files here';

  @override
  String get settings_selectLibraryFirst => 'Please select a library first';

  @override
  String settings_fileOperationError(String message) {
    return 'File operation error: $message';
  }

  @override
  String get settings_modelListFetching => 'Fetching model list...';

  @override
  String settings_modelListFetchError(String message) {
    return 'Error fetching model list: $message';
  }

  @override
  String get settings_selectModelHint => 'Select a model';

  @override
  String get settings_renameFileTitle => 'Rename file';

  @override
  String get settings_languageTitle => 'Language';

  @override
  String get voiceRecording_title => 'Voice recording';

  @override
  String get voiceRecording_micAccessDenied =>
      'Microphone access is not permitted';

  @override
  String voiceRecording_startRecordingFailed(String message) {
    return 'Failed to start recording: $message';
  }

  @override
  String voiceRecording_stopRecordingFailed(String message) {
    return 'Failed to stop recording: $message';
  }

  @override
  String voiceRecording_saveFailed(String message) {
    return 'Failed to save: $message';
  }

  @override
  String get voiceRecording_discardTitle => 'Discard recording';

  @override
  String get voiceRecording_discardConfirmation =>
      'Recording is in progress. Discard the recording and close the dialog?';

  @override
  String get voiceRecording_discardButton => 'Discard';

  @override
  String get voiceRecording_recording => 'Recording...';

  @override
  String get voiceRecording_startInstructions =>
      'Press the record button to start recording';

  @override
  String get voiceRecording_startButton => 'Start recording';

  @override
  String get voiceRecording_stopButton => 'Stop';

  @override
  String get voiceRecording_invalidCharsError => 'Contains invalid characters';

  @override
  String get voiceRecording_enterFileNameTitle => 'Enter file name';

  @override
  String get voiceRecording_saveButton => 'Save';

  @override
  String get fileBrowser_selectFolderPrompt => 'Please select a folder';

  @override
  String get fileBrowser_goToParentFolder => 'Go to parent folder';

  @override
  String get fileBrowser_noFilesFound => 'No text files found';

  @override
  String get fileBrowser_refreshMenuItem => 'Refresh';

  @override
  String get fileBrowser_renameMenuItem => 'Rename';

  @override
  String get fileBrowser_deleteMenuItem => 'Delete';

  @override
  String get fileBrowser_moveMenuItem => 'Move';

  @override
  String get fileBrowser_renameFolderMenuItem => 'Rename folder';

  @override
  String get fileBrowser_newFolderTooltip => 'New folder';

  @override
  String get fileBrowser_downloadTooltip => 'Download novel';

  @override
  String get fileBrowser_newFolderTitle => 'New folder';

  @override
  String get fileBrowser_folderNameLabel => 'Folder name';

  @override
  String get fileBrowser_createButton => 'Create';

  @override
  String get fileBrowser_renameFolderTitle => 'Rename folder';

  @override
  String get fileBrowser_moveDialogTitle => 'Select destination';

  @override
  String get fileBrowser_moveLibraryRoot => 'Library (top level)';

  @override
  String get fileBrowser_deleteFolderTitle => 'Delete folder';

  @override
  String fileBrowser_deleteFolderConfirmation(String name) {
    return 'Delete the folder “$name”?';
  }

  @override
  String get fileBrowser_errorInvalidName =>
      'The folder name contains invalid characters';

  @override
  String get fileBrowser_errorNameCollision =>
      'A folder with the same name already exists';

  @override
  String get fileBrowser_errorFolderNotEmpty =>
      'The folder is not empty and cannot be deleted';

  @override
  String get fileBrowser_errorMoveIntoSelf =>
      'A folder cannot be moved into itself or its descendants';

  @override
  String fileBrowser_createFolderFailed(String message) {
    return 'Failed to create folder: $message';
  }

  @override
  String fileBrowser_renameFolderFailed(String message) {
    return 'Failed to rename folder: $message';
  }

  @override
  String fileBrowser_moveFailed(String message) {
    return 'Failed to move: $message';
  }

  @override
  String get fileBrowser_downloadInProgressWarning =>
      'Download in progress. Please try again later';

  @override
  String fileBrowser_renameFailed(String message) {
    return 'Failed to rename: $message';
  }

  @override
  String get fileBrowser_deleteNovelTitle => 'Delete novel';

  @override
  String fileBrowser_deleteNovelConfirmation(String name) {
    return 'Delete “$name”?\nAll episodes and data will be permanently deleted.';
  }

  @override
  String fileBrowser_deleteFailed(String message) {
    return 'Failed to delete: $message';
  }

  @override
  String fileBrowser_refreshProgressTitle(String title) {
    return 'Updating “$title”';
  }

  @override
  String fileBrowser_skippedEpisodesSuffix(int count) {
    return '($count skipped)';
  }

  @override
  String fileBrowser_episodeCountFormat(int total, String skipped) {
    return '$total episodes$skipped';
  }

  @override
  String fileBrowser_refreshCompleted(String summary) {
    return 'Update completed.$summary';
  }

  @override
  String fileBrowser_refreshError(String message) {
    return 'Error: $message';
  }

  @override
  String get ttsEdit_title => 'TTS Editor';

  @override
  String get ttsEdit_dictionaryButton => 'Dictionary';

  @override
  String get ttsEdit_playButton => 'Play';

  @override
  String get ttsEdit_stopButton => 'Stop';

  @override
  String get ttsEdit_cancelButton => 'Cancel';

  @override
  String get ttsEdit_generateAllButton => 'Generate all';

  @override
  String get ttsEdit_resetAllTitle => 'Reset all';

  @override
  String get ttsEdit_resetAllConfirmation =>
      'Reset all segments to their initial state?';

  @override
  String get ttsEdit_resetButton => 'Reset';

  @override
  String get ttsEdit_resetAllButton => 'Reset all';

  @override
  String get ttsEdit_generatingStatus => 'Generating';

  @override
  String get ttsEdit_playingStatus => 'Playing';

  @override
  String get ttsEdit_generatedStatus => 'Generated';

  @override
  String get ttsEdit_ungeneratedStatus => 'Not generated';

  @override
  String get ttsEdit_skippedStatus => 'Skipped (no audio generated)';

  @override
  String get ttsEdit_skipToggleHint =>
      'Click to include or exclude this line from reading';

  @override
  String get ttsEdit_referenceSettingValue => 'Setting value';

  @override
  String get ttsEdit_referenceNone => 'None';

  @override
  String get ttsEdit_memoHint => 'Memo';

  @override
  String get ttsEdit_playTooltip => 'Play';

  @override
  String get ttsEdit_regenerateTooltip => 'Regenerate';

  @override
  String get ttsEdit_resetTooltip => 'Reset';

  @override
  String get ttsEdit_synthesisFailed => 'Synthesis failed';

  @override
  String get textViewer_deleteAudioTitle => 'Delete audio data';

  @override
  String get textViewer_deleteAudioConfirmation => 'Delete audio data?';

  @override
  String get textViewer_exportCompleted => 'MP3 export completed';

  @override
  String get textViewer_ttsGenerationFailed => 'Audio generation failed';

  @override
  String get tts_modelNeedsRedownload =>
      'The TTS model needs to be downloaded again. Run the download from Settings.';

  @override
  String textViewer_exportError(String message) {
    return 'Export error: $message';
  }

  @override
  String textViewer_generationProgressFormat(int current, int total) {
    return '$current/$total sentences';
  }

  @override
  String get textViewer_editTtsTooltip => 'Edit TTS';

  @override
  String get textViewer_generateTtsTooltip => 'Generate TTS audio';

  @override
  String get textViewer_pauseTooltip => 'Pause';

  @override
  String get textViewer_stopTooltip => 'Stop';

  @override
  String get textViewer_resumeTooltip => 'Resume';

  @override
  String get textViewer_playbackSpeedTooltip => 'Playback speed';

  @override
  String get textViewer_cancelTooltip => 'Cancel';

  @override
  String get textViewer_playTooltip => 'Play';

  @override
  String get textViewer_exportMp3Tooltip => 'Export MP3';

  @override
  String get textViewer_deleteAudioTooltip => 'Delete audio data';

  @override
  String get textViewer_selectFilePrompt => 'Please select a file';

  @override
  String get download_title => 'Download novel';

  @override
  String get download_invalidUrlError => 'Please enter a valid URL';

  @override
  String get download_unsupportedSiteError =>
      'Unsupported site (supports Narou, Narou18, Kakuyomu, Aozora Bunko, and Hameln)';

  @override
  String download_skippedSuffix(int count) {
    return '(skipped: $count)';
  }

  @override
  String download_failedSuffix(int count) {
    return '(failed: $count)';
  }

  @override
  String download_progressFormat(int current, int total, String skipped) {
    return 'Downloading: $current/$total episodes$skipped';
  }

  @override
  String download_completedFormat(int total, String skipped) {
    return 'Download complete: $total episodes$skipped';
  }

  @override
  String download_errorFormat(String message) {
    return 'Error: $message';
  }

  @override
  String get download_downloadingButton => 'Downloading...';

  @override
  String get download_startButton => 'Start download';

  @override
  String get download_indexTruncatedWarning =>
      'Failed to fetch the full table of contents; some episodes may be missing';

  @override
  String get download_cancelledMessage => 'Download cancelled';

  @override
  String get download_incomingRequestIgnored =>
      'A shared URL was received, but not taken: finish the current download first';

  @override
  String get download_destinationLabel => 'Destination folder';

  @override
  String get download_destinationRoot => 'Library root (default)';

  @override
  String get download_collectionTargetLabel => 'Import target';

  @override
  String get download_collectionNew => 'New collection';

  @override
  String get download_collectionExisting => 'Add to existing collection';

  @override
  String get download_collectionNameLabel => 'Collection name';

  @override
  String get download_collectionNameHint => 'Blank uses the article title';

  @override
  String get download_collectionSelectLabel => 'Select a collection';

  @override
  String get download_collectionNoneExisting => 'No existing collections';

  @override
  String get download_createCollectionTitle => 'Create new collection';

  @override
  String get download_createCollectionHint => 'Collection name';

  @override
  String get download_createCollectionButton => 'Create';

  @override
  String get download_remoteNovelsTitle => 'Novels read on other devices';

  @override
  String download_remoteNovelsShowAll(int count) {
    return 'Show all ($count)';
  }

  @override
  String download_remoteNovelRow(String device, int episode, String readAt) {
    return '$device · Episode $episode · $readAt';
  }

  @override
  String get fileBrowser_newCollection => 'New collection';

  @override
  String get ttsDictionary_title => 'TTS Dictionary';

  @override
  String get ttsDictionary_bothFieldsRequired =>
      'Both surface form and reading are required';

  @override
  String get ttsDictionary_surfaceRequired => 'A surface form is required';

  @override
  String get ttsDictionary_noReadingLabel => 'Do not read aloud';

  @override
  String get ttsDictionary_noReadingDisplay => '(not read aloud)';

  @override
  String get ttsDictionary_duplicateEntry =>
      'An entry with the same surface form already exists';

  @override
  String get ttsDictionary_surfaceLabel => 'Surface form';

  @override
  String get ttsDictionary_surfaceHint => 'Yamada Taro';

  @override
  String get ttsDictionary_readingLabel => 'Reading';

  @override
  String get ttsDictionary_readingHint => 'yamada taro';

  @override
  String get ttsDictionary_addTooltip => 'Add';

  @override
  String get ttsDictionary_emptyMessage =>
      'No dictionary entries\nAdd entries using the form above';

  @override
  String get ttsDictionary_deleteTooltip => 'Delete';

  @override
  String get contextMenu_addToDictionary => 'Add to Dictionary';

  @override
  String get contextMenu_copy => 'Copy';

  @override
  String get contextMenu_analyzeSimple => 'Analyze (quick)';

  @override
  String get contextMenu_analyzeNoSpoiler => 'Analyze (no spoilers)';

  @override
  String get contextMenu_analyzeSpoiler => 'Analyze (with spoilers)';

  @override
  String get contextMenu_copySubmenu => 'Copy';

  @override
  String contextMenu_copySnapshotByEpisode(int episode) {
    return 'Copy summary at file $episode';
  }

  @override
  String get contextMenu_copiedToClipboard => 'Copied to clipboard';

  @override
  String get llmAnalysis_inProgress => 'Analyzing...';

  @override
  String llmAnalysis_extractingFacts(int current, int total) {
    return 'Extracting facts ($current / $total)';
  }

  @override
  String llmAnalysis_refiningRound(int round, int current, int total) {
    return 'Refining round $round ($current / $total)';
  }

  @override
  String get llmAnalysis_generatingFinal => 'Generating final summary...';

  @override
  String get llmAnalysis_noFolderOpen => 'Please open a novel folder first';

  @override
  String get llmAnalysis_noLlmConfigured => 'Please configure LLM in Settings';

  @override
  String get llmAnalysis_missingEndpoint =>
      'Please enter the endpoint URL in Settings';

  @override
  String get llmAnalysis_missingModel =>
      'Please enter the model name in Settings';

  @override
  String get llmAnalysis_missingApiKey =>
      'Please enter the API key in Settings';

  @override
  String get llmAnalysis_failed => 'Analysis failed';

  @override
  String llmAnalysis_savedSummary(String word) {
    return 'Saved summary for \"$word\"';
  }

  @override
  String llmAnalysis_partialFailure(int count) {
    return 'Analysis stopped: $count file(s) could not be analyzed, so no summary was saved. Run it again to retry just those files.';
  }

  @override
  String llmAnalysis_referenceSourcesMissing(String names) {
    return 'Analysis stopped: reference source $names could not be found. Check the relations in \"Reference sources...\" in the file browser.';
  }

  @override
  String llmAnalysis_noFacts(String word) {
    return 'Analysis stopped: no information about \"$word\" could be extracted, so no summary was saved.';
  }

  @override
  String llmAnalysis_unreadableSummary(String word) {
    return 'Analysis stopped: the summary for \"$word\" could not be read, so no summary was saved. Run it again to try once more.';
  }

  @override
  String summaryCard_referenceSources(String names) {
    return 'Reference sources: $names';
  }

  @override
  String hoverPopup_snapshotLabel(int episode) {
    return 'Summary at file $episode';
  }

  @override
  String get hoverPopup_futureSnapshotWarning =>
      'Snapshot is ahead of the current page';

  @override
  String get hoverPopup_reanalyzeButton => 'Re-analyze';

  @override
  String get hoverPopup_reanalyzeSimple => 'Quick analysis';

  @override
  String hoverPopup_reanalyzeUpToCurrent(int episode) {
    return 'Up to current page (file $episode)';
  }

  @override
  String hoverPopup_reanalyzeUpToAll(int episode) {
    return 'All chapters (file $episode)';
  }

  @override
  String get hoverPopup_reanalyzeOverwriteSuffix => ' (overwrite)';

  @override
  String get hoverPopup_snapshotNavPrev => 'Previous snapshot';

  @override
  String get hoverPopup_snapshotNavNext => 'Next snapshot';

  @override
  String get hoverPopup_detailsButton => 'Show details';

  @override
  String get hoverPopup_deleteButton => 'Delete';

  @override
  String hoverPopup_deleteConfirmTitle(String word) {
    return 'Delete analysis for \"$word\"';
  }

  @override
  String get hoverPopup_deleteConfirmMessage =>
      'All summaries for this word and the facts they were built from will be deleted. This cannot be undone.';

  @override
  String get bookmark_selectNovelPrompt => 'Please select a novel folder';

  @override
  String get bookmark_noBookmarks => 'No bookmarks';

  @override
  String get bookmark_deleteMenuItem => 'Delete';

  @override
  String get bookmark_fileNotFound => 'File not found';

  @override
  String get textSearch_hintText => 'Search...';

  @override
  String get textSearch_enterQueryPrompt => 'Please enter a search term';

  @override
  String get textSearch_noResults => 'No search results';

  @override
  String get renameTitle_title => 'Rename';

  @override
  String get renameTitle_newTitleLabel => 'New title';

  @override
  String get renameTitle_changeButton => 'Change';

  @override
  String get homeScreen_removeBookmarkTooltip => 'Remove bookmark';

  @override
  String get homeScreen_addBookmarkTooltip => 'Add bookmark';

  @override
  String get homeScreen_hideRightColumnTooltip => 'Hide right column';

  @override
  String get homeScreen_showRightColumnTooltip => 'Show right column';

  @override
  String get homeScreen_downloadTooltip => 'Download novel';

  @override
  String get homeScreen_refreshNovelTooltip => 'Update novel';

  @override
  String get homeScreen_searchTooltip => 'Search';

  @override
  String get leftColumn_filesTab => 'Files';

  @override
  String get leftColumn_bookmarksTab => 'Bookmarks';

  @override
  String get leftColumn_historyTab => 'History';

  @override
  String get llmHistory_noEntries => 'No analysis history';

  @override
  String llmHistory_snapshotsBadge(int count) {
    return '$count snapshot(s)';
  }

  @override
  String get llmHistory_untrackedBadge => 'Untracked';

  @override
  String get contextMenu_viewDetails => 'Show details';

  @override
  String historyDetail_dialogTitle(String word) {
    return 'Details: $word';
  }

  @override
  String get historyDetail_factsTab => 'Facts';

  @override
  String get historyDetail_resultTab => 'Analysis';

  @override
  String get historyDetail_invalidBadge => 'Invalid';

  @override
  String get historyDetail_noFacts => 'No facts';

  @override
  String get historyDetail_noResults => 'No analysis results';

  @override
  String episodeBoundary_nextPrompt(String name) {
    return '▶ Next: \"$name\" (again to confirm)';
  }

  @override
  String episodeBoundary_prevPrompt(String name) {
    return '◀ Previous: \"$name\" (again to confirm)';
  }

  @override
  String get update_badgeTooltip => 'Update available';

  @override
  String get update_dialogTitle => 'A new version is available';

  @override
  String update_versionTransition(String current, String newVersion) {
    return '$current → $newVersion';
  }

  @override
  String get update_releaseNotesLabel => 'Release notes';

  @override
  String get update_noReleaseNotes => 'No release notes';

  @override
  String get update_updateButton => 'Update now';

  @override
  String get update_openReleasePageButton => 'Open release page';

  @override
  String get update_laterButton => 'Later';

  @override
  String get update_downloadingLabel => 'Downloading...';

  @override
  String get update_failedMessage => 'Update failed';

  @override
  String get update_failedChecksumMessage =>
      'Update failed (checksum mismatch)';

  @override
  String get update_missingAssetMessage => 'Installer not found';

  @override
  String get update_retryButton => 'Retry';

  @override
  String get settings_aboutUpdateTab => 'About / Update';

  @override
  String get settings_currentVersionLabel => 'Current version';

  @override
  String get settings_buildNumberLabel => 'Build number';

  @override
  String get settings_distributionLabel => 'Distribution';

  @override
  String get settings_distributionInstaller => 'Installer';

  @override
  String get settings_distributionPortable => 'Portable (ZIP)';

  @override
  String get settings_lastCheckedLabel => 'Last checked';

  @override
  String get settings_lastCheckedNever => 'Never';

  @override
  String get settings_checkForUpdatesButton => 'Check for updates';

  @override
  String get settings_autoCheckLabel => 'Auto-check';

  @override
  String get settings_checkingMessage => 'Checking...';

  @override
  String get settings_upToDateMessage => 'You\'re up to date';

  @override
  String settings_updateAvailableMessage(String version) {
    return '$version available';
  }

  @override
  String get settings_checkFailedMessage => 'Update check failed';

  @override
  String get settings_shortcutsSection => 'Keyboard Shortcuts';

  @override
  String get settings_shortcutReassign => 'Change';

  @override
  String get settings_shortcutResetDefaults => 'Reset to defaults';

  @override
  String get settings_shortcutPressKeys => 'Press the new key combination…';

  @override
  String get settings_shortcutDuplicate =>
      'That key is already assigned to another action';

  @override
  String get settings_shortcutNeedsModifier =>
      'Shortcuts need a modifier key (Ctrl/Cmd/Alt)';

  @override
  String get shortcutAction_search => 'Search';

  @override
  String get shortcutAction_bookmark => 'Bookmark';

  @override
  String get shortcutAction_ttsToggle => 'Play/Pause speech';

  @override
  String get shortcutAction_toggleFileBrowser => 'Toggle file browser';

  @override
  String get common_saveButton => 'Save';

  @override
  String get fileBrowser_referenceSourcesMenuItem => 'Reference sources...';

  @override
  String referenceSources_dialogTitle(String title) {
    return 'Reference sources: $title';
  }

  @override
  String get referenceSources_directSection => 'Direct reference sources';

  @override
  String get referenceSources_inheritedSection => 'Included through ancestors';

  @override
  String get referenceSources_childrenSection => 'Works that draw on this one';

  @override
  String referenceSources_via(String title) {
    return 'via $title';
  }

  @override
  String get referenceSources_addButton => 'Add reference source';

  @override
  String get referenceSources_removeTooltip => 'Remove';

  @override
  String get referenceSources_webCollection => 'Web collection';

  @override
  String get referenceSources_none => 'None';

  @override
  String get referenceSources_saveFailed =>
      'Could not save the reference sources. Check that they do not form a loop.';

  @override
  String get referenceSources_pickerTitle => 'Choose a reference source';

  @override
  String get referenceSources_searchHint => 'Search by title';

  @override
  String get referenceSources_noCandidates => 'No candidates';

  @override
  String get referenceSources_loadFailed =>
      'Could not load the reference sources.';

  @override
  String referenceSources_quotedTitle(String title) {
    return '“$title”';
  }

  @override
  String get referenceSources_listSeparator => ', ';

  @override
  String get syncPrompt_title => 'Reading position on another device';

  @override
  String syncPrompt_message(String device, int episode, String readAt) {
    return 'You were reading episode $episode on $device ($readAt). Move there?';
  }

  @override
  String get syncPrompt_move => 'Move';

  @override
  String get syncPrompt_stay => 'Stay here';

  @override
  String get syncSettings_tab => 'Sync';

  @override
  String get syncSettings_title => 'Reading progress sync';

  @override
  String get syncSettings_description =>
      'Shares where you are reading with your other devices through Google Drive.';

  @override
  String get syncSettings_signIn => 'Sign in with Google';

  @override
  String get syncSettings_signingIn => 'Finish signing in in the browser…';

  @override
  String syncSettings_signedInAs(String email) {
    return 'Signed in as $email';
  }

  @override
  String get syncSettings_syncNow => 'Sync now';

  @override
  String get syncSettings_syncing => 'Syncing…';

  @override
  String syncSettings_lastSynced(String time) {
    return 'Last synced: $time';
  }

  @override
  String get syncSettings_neverSynced => 'Not synced yet';

  @override
  String syncSettings_lastError(String message) {
    return 'The last sync failed: $message';
  }

  @override
  String get syncSettings_signOut => 'Sign out';

  @override
  String syncSettings_needsReauth(String email) {
    return 'The sign-in for $email has expired. Please sign in again.';
  }

  @override
  String get syncSettings_signInAgain => 'Sign in again';

  @override
  String get updateCheck_title => 'Check for new episodes';

  @override
  String updateCheck_newWorks(int count) {
    return 'Works with new episodes: $count';
  }

  @override
  String updateCheck_failedWorks(int count) {
    return 'Could not check: $count';
  }

  @override
  String get updateCheck_noNewEpisodes => 'No new episodes';

  @override
  String get updateCheck_cancelledMessage =>
      'Checking for new episodes was stopped';

  @override
  String get updateCheck_newBadge => 'New';

  @override
  String get ttsDrive_menuItem => 'Transfer TTS audio';

  @override
  String get ttsDrive_screenTitle => 'Transfer TTS audio';

  @override
  String get ttsDrive_needsReauth =>
      'You need to sign in to your Google account again. Sign in from the Sync tab in Settings.';

  @override
  String get ttsDrive_empty =>
      'This novel has no TTS audio on this device or on Drive.';

  @override
  String ttsDrive_loadFailed(String error) {
    return 'Could not load: $error';
  }

  @override
  String get ttsDrive_retry => 'Retry';

  @override
  String get ttsDrive_close => 'Close';

  @override
  String ttsDrive_episode(int episode) {
    return 'Episode $episode';
  }

  @override
  String get ttsDrive_stateSame => 'Same';

  @override
  String get ttsDrive_stateLocalChanged => 'Changed here';

  @override
  String get ttsDrive_stateDriveChanged => 'Changed on Drive';

  @override
  String get ttsDrive_stateBothChanged => 'Changed on both';

  @override
  String get ttsDrive_stateTextDiffers => 'Text differs';

  @override
  String get ttsDrive_stateLocalOnly => 'This device only';

  @override
  String get ttsDrive_stateDriveOnly => 'Drive only';

  @override
  String ttsDrive_writtenBy(String device, String time) {
    return 'Drive: $device, $time';
  }

  @override
  String ttsDrive_missingVoices(String names) {
    return 'Reference voice $names is not on this device';
  }

  @override
  String get ttsDrive_noteInUse => 'In use for playback or generation';

  @override
  String get ttsDrive_noteNoLocalText =>
      'Cannot read: the episode is not downloaded here. Update the novel to get it';

  @override
  String get ttsDrive_noteTextDiffers =>
      'Cannot read: the text here differs from Drive';

  @override
  String get ttsDrive_noteStaleAudio =>
      'Cannot write: the audio does not match the current text';

  @override
  String get ttsDrive_noteNewerFormat =>
      'Cannot read: written by a newer version of the app';

  @override
  String get ttsDrive_pushAll => 'Write all';

  @override
  String get ttsDrive_pullAll => 'Read all';

  @override
  String get ttsDrive_pushSelected => 'Write selected';

  @override
  String get ttsDrive_pullSelected => 'Read selected';

  @override
  String get ttsDrive_deleteSelected => 'Delete selected from Drive';

  @override
  String get ttsDrive_confirmPushTitle => 'Overwrite the versions on Drive?';

  @override
  String get ttsDrive_confirmPullTitle =>
      'Overwrite the versions on this device?';

  @override
  String get ttsDrive_confirmPushBody =>
      'On Drive, these episodes were written after this device last exchanged them.';

  @override
  String get ttsDrive_confirmPullBody =>
      'These episodes were changed on this device after it last exchanged them.';

  @override
  String ttsDrive_confirmEntry(int episode, String device, String time) {
    return 'Episode $episode (Drive: $device, $time)';
  }

  @override
  String get ttsDrive_confirmOverwrite => 'Overwrite';

  @override
  String ttsDrive_confirmSkip(int count) {
    return 'Continue without these $count';
  }

  @override
  String get ttsDrive_abort => 'Cancel';

  @override
  String get ttsDrive_deleteTitle => 'Delete from Drive?';

  @override
  String ttsDrive_deleteEpisodesBody(int count) {
    return 'Deletes the audio of the $count selected episodes from Drive. The audio on this device stays.';
  }

  @override
  String ttsDrive_deleteNovelBody(String title) {
    return 'Deletes all audio of \"$title\" from Drive. The audio on this device stays.';
  }

  @override
  String get ttsDrive_delete => 'Delete';

  @override
  String ttsDrive_progressEpisodes(int done, int total) {
    return '$done / $total episodes';
  }

  @override
  String ttsDrive_progressFiles(int done, int total) {
    return 'Files $done / $total';
  }

  @override
  String get ttsDrive_cancel => 'Cancel';

  @override
  String ttsDrive_resultDone(int count) {
    return 'Transferred $count episodes';
  }

  @override
  String ttsDrive_resultSkippedInUse(int count) {
    return 'Skipped $count episodes in use for playback or generation';
  }

  @override
  String ttsDrive_resultSkippedNotAllowed(int count) {
    return 'Skipped $count episodes that cannot be transferred now';
  }

  @override
  String get ttsDrive_resultCancelled =>
      'Cancelled. The episode under way was left as it was.';

  @override
  String ttsDrive_resultFailed(int episode, String reason) {
    return 'Failed at episode $episode: $reason';
  }

  @override
  String get ttsDrive_resultDeleted => 'Deleted from Drive';

  @override
  String get ttsDrive_errorIncomplete =>
      'The version on Drive is incomplete. Write it again from the device that wrote it.';

  @override
  String get ttsDrive_errorReauth =>
      'You need to sign in again. Sign in from the Sync tab in Settings.';

  @override
  String get ttsDrive_errorAudio =>
      'This device cannot convert audio to MP3 (the LAME library is missing).';

  @override
  String get ttsDrive_manageAudio => 'Manage audio';

  @override
  String get ttsDrive_libraryTitle => 'TTS audio on Drive';

  @override
  String ttsDrive_libraryTotal(String size) {
    return 'Total $size';
  }

  @override
  String ttsDrive_libraryNovel(int count, String size) {
    return '$count episodes, $size';
  }

  @override
  String get ttsDrive_libraryNotHere => 'Not on this device';

  @override
  String get ttsDrive_libraryEmpty => 'There is no TTS audio on Drive.';

  @override
  String get ttsDrive_libraryOpen => 'Open';

  @override
  String get ttsDrive_libraryDelete => 'Delete from Drive';

  @override
  String get ttsBulk_menuItem => 'Generate TTS audio in bulk';

  @override
  String get ttsBulk_empty => 'This novel has no episodes.';

  @override
  String ttsBulk_loadFailed(String error) {
    return 'Could not load: $error';
  }

  @override
  String get ttsBulk_stateNone => 'Not generated';

  @override
  String ttsBulk_statePartial(int done, int total) {
    return 'Partial $done/$total';
  }

  @override
  String get ttsBulk_stateCompleted => 'Done';

  @override
  String get ttsBulk_stateTextDiffers => 'Text differs';

  @override
  String get ttsBulk_countLabel => 'Episodes';

  @override
  String get ttsBulk_selectFromCurrent => 'Select from the current episode';

  @override
  String get ttsBulk_selectAllPending => 'Select all not generated';

  @override
  String get ttsBulk_clearSelection => 'Clear selection';

  @override
  String ttsBulk_start(int count) {
    return 'Generate $count episodes';
  }

  @override
  String ttsBulk_progressEpisode(int current, int total, String name) {
    return 'Episode $current / $total: $name';
  }

  @override
  String ttsBulk_progressSentence(int current, int total) {
    return 'Sentence $current / $total';
  }

  @override
  String get ttsBulk_loadingModel => 'Loading the model…';

  @override
  String get ttsBulk_cancel => 'Stop';

  @override
  String get ttsBulk_cancelling => 'Stopping…';

  @override
  String get ttsBulk_close => 'Close';

  @override
  String ttsBulk_resultDone(int count) {
    return '$count episodes are done.';
  }

  @override
  String get ttsBulk_resultCancelled =>
      'Stopped. The sentences already generated are kept.';

  @override
  String ttsBulk_resultFailures(int count) {
    return '$count episodes failed partway. Select them again to continue.';
  }

  @override
  String get ttsBulk_resultStopped =>
      'Stopped because generation could not go on.';

  @override
  String ttsBulk_failureEntry(String name, String reason) {
    return '$name: $reason';
  }

  @override
  String get ttsBulk_reasonUnknown => 'unknown reason';

  @override
  String get ttsBulk_reasonTextChanged =>
      'the text changed after it was selected';

  @override
  String get ttsBulk_blockSpeaking => 'Stop the read-aloud playback first.';

  @override
  String get ttsBulk_rebuildTitle => 'Rebuild the revised episodes?';

  @override
  String get ttsBulk_rebuildBody =>
      'The text of these episodes changed after their audio was made. Rebuilding discards the old audio and the edits to its sentences (readings, skips, memos and reference voices).';

  @override
  String get ttsBulk_rebuildConfirm => 'Rebuild';

  @override
  String get ttsBulk_abort => 'Cancel';

  @override
  String get ttsBulk_closeTitle => 'Stop generating?';

  @override
  String get ttsBulk_closeBody => 'The sentences already generated are kept.';

  @override
  String get ttsBulk_closeConfirm => 'Stop and close';

  @override
  String get ttsBulk_keepGoing => 'Keep generating';

  @override
  String get settings_ttsContinuousPlayback => 'Continue into the next episode';

  @override
  String get settings_ttsContinuousPlaybackDescription =>
      'At the end of an episode, moves on to the next one if all of its audio has been generated.';

  @override
  String tts_nextEpisodeIncomplete(String episode) {
    return 'Read-aloud ended because the audio of \"$episode\" is not complete.';
  }
}
