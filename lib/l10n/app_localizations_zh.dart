// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get common_closeButton => '关闭';

  @override
  String get common_cancelButton => '取消';

  @override
  String get common_changeButton => '更改';

  @override
  String get common_deleteButton => '删除';

  @override
  String common_errorPrefix(String message) {
    return '错误：$message';
  }

  @override
  String get common_fileDuplicateError => '已存在同名文件';

  @override
  String get common_fileNameLabel => '文件名';

  @override
  String get common_unknownError => '未知错误';

  @override
  String get failure_detailsAction => '详情';

  @override
  String get failure_detailTitle => '错误详情';

  @override
  String get failure_copyButton => '复制';

  @override
  String get settings_title => '设置';

  @override
  String get settings_generalTabLabel => '通用';

  @override
  String get settings_ttsTabLabel => '语音朗读';

  @override
  String get settings_verticalDisplayTitle => '竖排显示';

  @override
  String get settings_verticalDisplayVertical => '竖排';

  @override
  String get settings_verticalDisplayHorizontal => '横排';

  @override
  String get settings_darkModeTitle => '深色模式';

  @override
  String get settings_darkModeDark => '深色';

  @override
  String get settings_darkModeLight => '浅色';

  @override
  String get settings_fontSizeTitle => '字体大小';

  @override
  String get settings_fontFamilyTitle => '字体类型';

  @override
  String get settings_columnSpacingTitle => '列间距';

  @override
  String get settings_llmProviderTitle => 'LLM提供商';

  @override
  String get settings_llmProviderNone => '未设置';

  @override
  String get settings_llmProviderOpenai => 'OpenAI兼容API';

  @override
  String get settings_llmProviderOllama => 'Ollama';

  @override
  String get settings_llmProviderAppleOnDevice => '设备端 (Apple)';

  @override
  String get settings_llmOnDeviceUnavailableDeviceNotEligible =>
      '此设备无法运行设备端 AI 模型。';

  @override
  String get settings_llmOnDeviceUnavailableIntelligenceOff =>
      'Apple Intelligence 已关闭。请在系统设置中开启后再选择。';

  @override
  String get settings_llmOnDeviceUnavailableModelNotReady =>
      'AI 模型正在准备中，准备完成后即可选择。';

  @override
  String get settings_llmOnDeviceUnavailableUnknown => '设备端 AI 模型目前不可用。';

  @override
  String get settings_endpointUrlLabel => '端点URL';

  @override
  String get settings_apiKeyLabel => 'API密钥';

  @override
  String get settings_modelNameLabel => '模型名称';

  @override
  String get settings_modelDataDownload => '下载模型数据';

  @override
  String get settings_modelDownloadCompleted => '模型已下载';

  @override
  String get settings_retryButton => '重试';

  @override
  String get settings_ttsEngine => 'TTS 引擎';

  @override
  String get settings_modelLabel => '模型';

  @override
  String get settings_piperDownloaded => '已下载';

  @override
  String get settings_piperLengthScale => '速度 (lengthScale)';

  @override
  String get settings_piperNoiseScale => '抑扬 (noiseScale)';

  @override
  String get settings_piperNoiseW => '噪声 (noiseW)';

  @override
  String get settings_irodoriDownloaded => '已下载';

  @override
  String get settings_irodoriSpeakerGuidanceScale =>
      '说话人引导强度 (speaker_guidance_scale)';

  @override
  String get settings_irodoriCaptionGuidanceScale =>
      '字幕引导强度 (caption_guidance_scale)';

  @override
  String get settings_irodoriModelVariant => '模型版本';

  @override
  String get settings_irodoriVariantNoGuidance => '此模型自行处理引导和推理步数，因此没有需要调整的项目。';

  @override
  String get settings_irodoriVariantSlowOnDevice =>
      '在此设备上，v5 生成较慢，每句在播放前需要等待其音频长度的 2 到 3 倍时间。降低下方的推理步数可以加快速度。';

  @override
  String get settings_irodoriVariantNoCaption => '所选模型不支持字幕，因此片段备注不会应用于合成。';

  @override
  String get settings_irodoriLegacyAssetsFound => '仍存在旧格式的模型数据';

  @override
  String get settings_irodoriLegacyAssetsDelete => '删除以释放空间';

  @override
  String get settings_irodoriLegacyAssetsConfirm => '将删除旧格式的模型数据。此操作无法撤销。';

  @override
  String get settings_irodoriNumInferenceSteps => '推理步数 (num_inference_steps)';

  @override
  String get settings_voiceModelTitle => '语音模型';

  @override
  String get settings_voiceModelSmall => '快速 (0.6B)';

  @override
  String get settings_voiceModelLarge => '高精度 (1.7B)';

  @override
  String get settings_ttsLanguageLabel => '朗读语言';

  @override
  String get settings_referenceAudioLabel => '参考音频文件';

  @override
  String get settings_voicesPlacementHint => '请将音频文件放入voices文件夹';

  @override
  String get settings_referenceAudioNone => '无（默认语音）';

  @override
  String get settings_renameFileTooltip => '重命名文件';

  @override
  String get settings_addVoiceFilesTooltip => '添加音频文件';

  @override
  String get settings_recordVoiceTooltip => '录制语音';

  @override
  String get settings_refreshFileListTooltip => '刷新文件列表';

  @override
  String get settings_openVoicesFolderTooltip => '打开voices文件夹';

  @override
  String get settings_cleanVoiceTooltip => '整理参考音频';

  @override
  String voiceCleanup_title(String fileName) {
    return '整理参考音频: $fileName';
  }

  @override
  String get voiceCleanup_reduceNoise => '去除稳态噪声';

  @override
  String get voiceCleanup_strengthLabel => '强度';

  @override
  String get voiceCleanup_strengthWeak => '弱';

  @override
  String get voiceCleanup_strengthMedium => '中';

  @override
  String get voiceCleanup_strengthStrong => '强';

  @override
  String get voiceCleanup_removeClicks => '去除口腔杂音（咔嗒声）';

  @override
  String get voiceCleanup_trimSilence => '裁剪首尾静音';

  @override
  String get voiceCleanup_processButton => '开始整理';

  @override
  String get voiceCleanup_processing => '正在整理...';

  @override
  String voiceCleanup_pauseNoise(String before, String after) {
    return '停顿处噪声: $before dB → $after dB';
  }

  @override
  String get voiceCleanup_noiseNotEstimated => '停顿处噪声: 无法估计（未找到安静部分，因此未进行降噪）';

  @override
  String voiceCleanup_clicksRemoved(int count) {
    return '已去除的咔嗒声: $count 个';
  }

  @override
  String voiceCleanup_length(String before, String after) {
    return '长度: $before 秒 → $after 秒';
  }

  @override
  String get voiceCleanup_playOriginal => '原始音频';

  @override
  String get voiceCleanup_playProcessed => '整理后';

  @override
  String get voiceCleanup_stopPlayback => '停止';

  @override
  String get voiceCleanup_optionsChanged => '设置已更改。请再次点击“开始整理”。';

  @override
  String get voiceCleanup_saveNameLabel => '保存为';

  @override
  String voiceCleanup_errorUnsupported(String fileName, String reason) {
    return '无法整理 $fileName: $reason';
  }

  @override
  String voiceCleanup_errorMp3Unavailable(String fileName) {
    return '此版本无法解码 MP3，因此无法整理 $fileName';
  }

  @override
  String voiceCleanup_errorUnreadable(String fileName, String reason) {
    return '无法读取 $fileName: $reason';
  }

  @override
  String get settings_dragAudioFilesHere => '将音频文件拖放到此处';

  @override
  String get settings_selectLibraryFirst => '请先选择书库';

  @override
  String settings_fileOperationError(String message) {
    return '文件操作错误：$message';
  }

  @override
  String get settings_modelListFetching => '正在获取模型列表...';

  @override
  String settings_modelListFetchError(String message) {
    return '获取模型列表出错：$message';
  }

  @override
  String get settings_selectModelHint => '选择模型';

  @override
  String get settings_renameFileTitle => '重命名文件';

  @override
  String get settings_languageTitle => '语言';

  @override
  String get voiceRecording_title => '录音';

  @override
  String get voiceRecording_micAccessDenied => '未授权访问麦克风';

  @override
  String voiceRecording_startRecordingFailed(String message) {
    return '开始录音失败：$message';
  }

  @override
  String voiceRecording_stopRecordingFailed(String message) {
    return '停止录音失败：$message';
  }

  @override
  String voiceRecording_saveFailed(String message) {
    return '保存失败：$message';
  }

  @override
  String get voiceRecording_discardTitle => '丢弃录音';

  @override
  String get voiceRecording_discardConfirmation => '正在录音中。是否丢弃录音并关闭对话框？';

  @override
  String get voiceRecording_discardButton => '丢弃';

  @override
  String get voiceRecording_recording => '录音中...';

  @override
  String get voiceRecording_startInstructions => '请按录音按钮开始录音';

  @override
  String get voiceRecording_startButton => '开始录音';

  @override
  String get voiceRecording_stopButton => '停止';

  @override
  String get voiceRecording_invalidCharsError => '包含无效字符';

  @override
  String get voiceRecording_enterFileNameTitle => '输入文件名';

  @override
  String get voiceRecording_saveButton => '保存';

  @override
  String get fileBrowser_selectFolderPrompt => '请选择文件夹';

  @override
  String get fileBrowser_goToParentFolder => '返回上级文件夹';

  @override
  String get fileBrowser_noFilesFound => '未找到文本文件';

  @override
  String get fileBrowser_refreshMenuItem => '刷新';

  @override
  String get fileBrowser_renameMenuItem => '重命名';

  @override
  String get fileBrowser_deleteMenuItem => '删除';

  @override
  String get fileBrowser_moveMenuItem => '移动';

  @override
  String get fileBrowser_renameFolderMenuItem => '重命名文件夹';

  @override
  String get fileBrowser_newFolderTooltip => '新建文件夹';

  @override
  String get fileBrowser_downloadTooltip => '下载小说';

  @override
  String get fileBrowser_newFolderTitle => '新建文件夹';

  @override
  String get fileBrowser_folderNameLabel => '文件夹名称';

  @override
  String get fileBrowser_createButton => '创建';

  @override
  String get fileBrowser_renameFolderTitle => '重命名文件夹';

  @override
  String get fileBrowser_moveDialogTitle => '选择目标位置';

  @override
  String get fileBrowser_moveLibraryRoot => '书库（顶层）';

  @override
  String get fileBrowser_deleteFolderTitle => '删除文件夹';

  @override
  String fileBrowser_deleteFolderConfirmation(String name) {
    return '确定删除文件夹“$name”吗？';
  }

  @override
  String get fileBrowser_errorInvalidName => '文件夹名称包含无效字符';

  @override
  String get fileBrowser_errorNameCollision => '已存在同名文件夹';

  @override
  String get fileBrowser_errorFolderNotEmpty => '文件夹非空，无法删除';

  @override
  String get fileBrowser_errorMoveIntoSelf => '无法将文件夹移动到自身或其子文件夹中';

  @override
  String fileBrowser_createFolderFailed(String message) {
    return '创建文件夹失败：$message';
  }

  @override
  String fileBrowser_renameFolderFailed(String message) {
    return '重命名文件夹失败：$message';
  }

  @override
  String fileBrowser_moveFailed(String message) {
    return '移动失败：$message';
  }

  @override
  String get fileBrowser_downloadInProgressWarning => '正在下载中，请稍后再试';

  @override
  String fileBrowser_renameFailed(String message) {
    return '重命名失败：$message';
  }

  @override
  String get fileBrowser_deleteNovelTitle => '删除小说';

  @override
  String fileBrowser_deleteNovelConfirmation(String name) {
    return '确定删除“$name”吗？\n所有章节和数据将被永久删除。';
  }

  @override
  String fileBrowser_deleteFailed(String message) {
    return '删除失败：$message';
  }

  @override
  String fileBrowser_refreshProgressTitle(String title) {
    return '正在更新“$title”';
  }

  @override
  String fileBrowser_skippedEpisodesSuffix(int count) {
    return '（跳过$count章）';
  }

  @override
  String fileBrowser_episodeCountFormat(int total, String skipped) {
    return '$total 章节$skipped';
  }

  @override
  String fileBrowser_refreshCompleted(String summary) {
    return '更新完成。$summary';
  }

  @override
  String fileBrowser_refreshError(String message) {
    return '错误：$message';
  }

  @override
  String get ttsEdit_title => '朗读编辑';

  @override
  String get ttsEdit_dictionaryButton => '词典';

  @override
  String get ttsEdit_playButton => '播放';

  @override
  String get ttsEdit_stopButton => '停止';

  @override
  String get ttsEdit_cancelButton => '中断';

  @override
  String get ttsEdit_generateAllButton => '全部生成';

  @override
  String get ttsEdit_resetAllTitle => '全部清除';

  @override
  String get ttsEdit_resetAllConfirmation => '确定将所有片段恢复到初始状态吗？';

  @override
  String get ttsEdit_resetButton => '清除';

  @override
  String get ttsEdit_resetAllButton => '全部清除';

  @override
  String get ttsEdit_generatingStatus => '生成中';

  @override
  String get ttsEdit_playingStatus => '播放中';

  @override
  String get ttsEdit_generatedStatus => '已生成';

  @override
  String get ttsEdit_ungeneratedStatus => '未生成';

  @override
  String get ttsEdit_skippedStatus => '跳过（不生成语音）';

  @override
  String get ttsEdit_skipToggleHint => '点击以切换是否朗读该句';

  @override
  String get ttsEdit_referenceSettingValue => '设置值';

  @override
  String get ttsEdit_referenceNone => '无';

  @override
  String get ttsEdit_memoHint => '备注';

  @override
  String get ttsEdit_playTooltip => '播放';

  @override
  String get ttsEdit_regenerateTooltip => '重新生成';

  @override
  String get ttsEdit_resetTooltip => '重置';

  @override
  String get ttsEdit_synthesisFailed => '合成失败';

  @override
  String get textViewer_deleteAudioTitle => '删除音频数据';

  @override
  String get textViewer_deleteAudioConfirmation => '确定删除音频数据吗？';

  @override
  String get textViewer_exportCompleted => 'MP3导出完成';

  @override
  String get textViewer_ttsGenerationFailed => '语音生成失败';

  @override
  String get tts_modelNeedsRedownload => '需要重新下载 TTS 模型。请在设置中执行下载。';

  @override
  String textViewer_exportError(String message) {
    return '导出错误：$message';
  }

  @override
  String textViewer_generationProgressFormat(int current, int total) {
    return '$current/$total句';
  }

  @override
  String get textViewer_editTtsTooltip => '编辑朗读';

  @override
  String get textViewer_generateTtsTooltip => '生成朗读音频';

  @override
  String get textViewer_pauseTooltip => '暂停';

  @override
  String get textViewer_stopTooltip => '停止';

  @override
  String get textViewer_resumeTooltip => '继续';

  @override
  String get textViewer_playbackSpeedTooltip => '播放速度';

  @override
  String get textViewer_cancelTooltip => '取消';

  @override
  String get textViewer_playTooltip => '播放';

  @override
  String get textViewer_exportMp3Tooltip => '导出MP3';

  @override
  String get textViewer_deleteAudioTooltip => '删除音频数据';

  @override
  String get textViewer_selectFilePrompt => '请选择文件';

  @override
  String get download_title => '下载小说';

  @override
  String get download_invalidUrlError => '请输入有效的URL';

  @override
  String get download_unsupportedSiteError =>
      '不支持的网站（支持Narou、Narou18、Kakuyomu、青空文库和Hameln）';

  @override
  String download_skippedSuffix(int count) {
    return '（跳过：$count个）';
  }

  @override
  String download_failedSuffix(int count) {
    return '（失败：$count个）';
  }

  @override
  String download_progressFormat(int current, int total, String skipped) {
    return '下载中：$current/$total 章节$skipped';
  }

  @override
  String download_completedFormat(int total, String skipped) {
    return '下载完成：$total 章节$skipped';
  }

  @override
  String download_errorFormat(String message) {
    return '错误：$message';
  }

  @override
  String get download_downloadingButton => '下载中...';

  @override
  String get download_startButton => '开始下载';

  @override
  String get download_indexTruncatedWarning => '目录未能完整获取，部分章节可能缺失';

  @override
  String get download_cancelledMessage => '下载已取消';

  @override
  String get download_incomingRequestIgnored => '已收到共享的 URL，但未接收：请先完成当前下载';

  @override
  String get download_destinationLabel => '保存文件夹';

  @override
  String get download_destinationRoot => '库根目录（默认）';

  @override
  String get download_collectionTargetLabel => '导入目标';

  @override
  String get download_collectionNew => '新建合集';

  @override
  String get download_collectionExisting => '添加到现有合集';

  @override
  String get download_collectionNameLabel => '合集名称';

  @override
  String get download_collectionNameHint => '留空则使用文章标题';

  @override
  String get download_collectionSelectLabel => '选择合集';

  @override
  String get download_collectionNoneExisting => '没有现有合集';

  @override
  String get download_createCollectionTitle => '新建合集';

  @override
  String get download_createCollectionHint => '合集名称';

  @override
  String get download_createCollectionButton => '创建';

  @override
  String get download_remoteNovelsTitle => '在其他设备上阅读的小说';

  @override
  String download_remoteNovelsShowAll(int count) {
    return '显示全部（$count）';
  }

  @override
  String download_remoteNovelRow(String device, int episode, String readAt) {
    return '$device · 第 $episode 话 · $readAt';
  }

  @override
  String get fileBrowser_newCollection => '新建合集';

  @override
  String get ttsDictionary_title => '朗读词典';

  @override
  String get ttsDictionary_bothFieldsRequired => '请同时输入表记和读音';

  @override
  String get ttsDictionary_surfaceRequired => '请输入表记';

  @override
  String get ttsDictionary_noReadingLabel => '不朗读';

  @override
  String get ttsDictionary_noReadingDisplay => '（不朗读）';

  @override
  String get ttsDictionary_duplicateEntry => '已存在相同表记的条目';

  @override
  String get ttsDictionary_surfaceLabel => '表记';

  @override
  String get ttsDictionary_surfaceHint => '张三';

  @override
  String get ttsDictionary_readingLabel => '读音';

  @override
  String get ttsDictionary_readingHint => 'zhāngsān';

  @override
  String get ttsDictionary_addTooltip => '添加';

  @override
  String get ttsDictionary_emptyMessage => '词典中没有条目\n请使用上方的表单添加';

  @override
  String get ttsDictionary_deleteTooltip => '删除';

  @override
  String get contextMenu_addToDictionary => '添加到词典';

  @override
  String get contextMenu_copy => '复制';

  @override
  String get contextMenu_analyzeSimple => '开始分析（简易）';

  @override
  String get contextMenu_analyzeNoSpoiler => '开始分析（无剧透）';

  @override
  String get contextMenu_analyzeSpoiler => '开始分析（含剧透）';

  @override
  String get contextMenu_copySubmenu => '复制';

  @override
  String contextMenu_copySnapshotByEpisode(int episode) {
    return '复制第$episode文件时的摘要';
  }

  @override
  String get contextMenu_copiedToClipboard => '已复制到剪贴板';

  @override
  String get llmAnalysis_inProgress => '正在分析…';

  @override
  String llmAnalysis_extractingFacts(int current, int total) {
    return '正在提取信息 ($current / $total)';
  }

  @override
  String llmAnalysis_refiningRound(int round, int current, int total) {
    return '归纳第 $round 轮 ($current / $total)';
  }

  @override
  String get llmAnalysis_generatingFinal => '正在生成最终摘要…';

  @override
  String get llmAnalysis_noFolderOpen => '请先打开小说文件夹';

  @override
  String get llmAnalysis_noLlmConfigured => '请在设置中配置LLM';

  @override
  String get llmAnalysis_missingEndpoint => '请在设置中输入端点URL';

  @override
  String get llmAnalysis_missingModel => '请在设置中输入模型名称';

  @override
  String get llmAnalysis_missingApiKey => '请在设置中输入API密钥';

  @override
  String get llmAnalysis_failed => '分析失败';

  @override
  String llmAnalysis_savedSummary(String word) {
    return '已保存「$word」的摘要';
  }

  @override
  String llmAnalysis_partialFailure(int count) {
    return '分析已中止：有 $count 个文件无法分析，因此未保存摘要。重新运行将只重试失败的文件。';
  }

  @override
  String llmAnalysis_referenceSourcesMissing(String names) {
    return '分析已中止：找不到参考来源 $names。请在文件浏览器的“参考来源设置”中检查关系。';
  }

  @override
  String llmAnalysis_noFacts(String word) {
    return '分析已中止：未能提取关于「$word」的信息，因此未保存摘要。';
  }

  @override
  String llmAnalysis_unreadableSummary(String word) {
    return '分析已中止：无法读取「$word」的摘要，因此未保存摘要。重新运行即可再次尝试。';
  }

  @override
  String summaryCard_referenceSources(String names) {
    return '参考来源：$names';
  }

  @override
  String hoverPopup_snapshotLabel(int episode) {
    return '第$episode文件时的摘要';
  }

  @override
  String get hoverPopup_futureSnapshotWarning => '该摘要包含尚未阅读的内容';

  @override
  String get hoverPopup_reanalyzeButton => '重新分析';

  @override
  String get hoverPopup_reanalyzeSimple => '简易分析';

  @override
  String hoverPopup_reanalyzeUpToCurrent(int episode) {
    return '至当前页（第$episode文件）';
  }

  @override
  String hoverPopup_reanalyzeUpToAll(int episode) {
    return '至全部（第$episode文件）';
  }

  @override
  String get hoverPopup_reanalyzeOverwriteSuffix => '（覆盖）';

  @override
  String get hoverPopup_snapshotNavPrev => '上一个快照';

  @override
  String get hoverPopup_snapshotNavNext => '下一个快照';

  @override
  String get hoverPopup_detailsButton => '显示详情';

  @override
  String get hoverPopup_deleteButton => '删除';

  @override
  String hoverPopup_deleteConfirmTitle(String word) {
    return '删除「$word」的解析结果';
  }

  @override
  String get hoverPopup_deleteConfirmMessage => '该词的所有摘要及其依据的事实都将被删除。此操作无法撤销。';

  @override
  String get bookmark_selectNovelPrompt => '请选择作品文件夹';

  @override
  String get bookmark_noBookmarks => '没有书签';

  @override
  String get bookmark_deleteMenuItem => '删除';

  @override
  String get bookmark_fileNotFound => '未找到文件';

  @override
  String get textSearch_hintText => '搜索...';

  @override
  String get textSearch_enterQueryPrompt => '请输入搜索词';

  @override
  String get textSearch_noResults => '没有搜索结果';

  @override
  String get renameTitle_title => '更改标题';

  @override
  String get renameTitle_newTitleLabel => '新标题';

  @override
  String get renameTitle_changeButton => '更改';

  @override
  String get homeScreen_removeBookmarkTooltip => '取消书签';

  @override
  String get homeScreen_addBookmarkTooltip => '添加书签';

  @override
  String get homeScreen_hideRightColumnTooltip => '隐藏右栏';

  @override
  String get homeScreen_showRightColumnTooltip => '显示右栏';

  @override
  String get homeScreen_downloadTooltip => '下载小说';

  @override
  String get homeScreen_refreshNovelTooltip => '更新小说';

  @override
  String get homeScreen_searchTooltip => '搜索';

  @override
  String get leftColumn_filesTab => '文件';

  @override
  String get leftColumn_bookmarksTab => '书签';

  @override
  String get leftColumn_historyTab => '解析历史';

  @override
  String get llmHistory_noEntries => '没有解析历史';

  @override
  String llmHistory_snapshotsBadge(int count) {
    return '$count个快照';
  }

  @override
  String get llmHistory_untrackedBadge => '未跟踪';

  @override
  String get contextMenu_viewDetails => '显示详情';

  @override
  String historyDetail_dialogTitle(String word) {
    return '「$word」详情';
  }

  @override
  String get historyDetail_factsTab => '事实';

  @override
  String get historyDetail_resultTab => '解析结果';

  @override
  String get historyDetail_invalidBadge => '无效';

  @override
  String get historyDetail_noFacts => '没有事实';

  @override
  String get historyDetail_noResults => '没有解析结果';

  @override
  String episodeBoundary_nextPrompt(String name) {
    return '▶ 下一话「$name」（再操作一次）';
  }

  @override
  String episodeBoundary_prevPrompt(String name) {
    return '◀ 上一话「$name」（再操作一次）';
  }

  @override
  String get update_badgeTooltip => '有可用更新';

  @override
  String get update_dialogTitle => '有新版本可用';

  @override
  String update_versionTransition(String current, String newVersion) {
    return '$current → $newVersion';
  }

  @override
  String get update_releaseNotesLabel => '更新说明';

  @override
  String get update_noReleaseNotes => '没有更新说明';

  @override
  String get update_updateButton => '立即更新';

  @override
  String get update_openReleasePageButton => '打开发布页面';

  @override
  String get update_laterButton => '稍后';

  @override
  String get update_downloadingLabel => '正在下载...';

  @override
  String get update_failedMessage => '更新失败';

  @override
  String get update_failedChecksumMessage => '更新失败（校验和不匹配）';

  @override
  String get update_missingAssetMessage => '未找到安装程序';

  @override
  String get update_retryButton => '重试';

  @override
  String get settings_aboutUpdateTab => '关于 / 更新';

  @override
  String get settings_currentVersionLabel => '当前版本';

  @override
  String get settings_buildNumberLabel => '构建号';

  @override
  String get settings_distributionLabel => '分发形式';

  @override
  String get settings_distributionInstaller => '安装程序版';

  @override
  String get settings_distributionPortable => '便携版 (ZIP)';

  @override
  String get settings_lastCheckedLabel => '最后检查';

  @override
  String get settings_lastCheckedNever => '尚未检查';

  @override
  String get settings_checkForUpdatesButton => '检查更新';

  @override
  String get settings_autoCheckLabel => '自动检查';

  @override
  String get settings_checkingMessage => '正在检查...';

  @override
  String get settings_upToDateMessage => '已是最新版本';

  @override
  String settings_updateAvailableMessage(String version) {
    return '$version 可用';
  }

  @override
  String get settings_checkFailedMessage => '检查更新失败';

  @override
  String get settings_shortcutsSection => '键盘快捷键';

  @override
  String get settings_shortcutReassign => '更改';

  @override
  String get settings_shortcutResetDefaults => '恢复默认';

  @override
  String get settings_shortcutPressKeys => '请按下新的按键组合…';

  @override
  String get settings_shortcutDuplicate => '该按键已分配给其他操作';

  @override
  String get settings_shortcutNeedsModifier => '快捷键需要修饰键（Ctrl/Cmd/Alt）';

  @override
  String get shortcutAction_search => '搜索';

  @override
  String get shortcutAction_bookmark => '书签';

  @override
  String get shortcutAction_ttsToggle => '朗读 播放/暂停';

  @override
  String get shortcutAction_toggleFileBrowser => '切换文件列表';

  @override
  String get common_saveButton => '保存';

  @override
  String get fileBrowser_referenceSourcesMenuItem => '参考来源设置...';

  @override
  String referenceSources_dialogTitle(String title) {
    return '参考来源设置：『$title』';
  }

  @override
  String get referenceSources_directSection => '直接参考来源';

  @override
  String get referenceSources_inheritedSection => '通过祖先包含';

  @override
  String get referenceSources_childrenSection => '引用本作品的作品';

  @override
  String referenceSources_via(String title) {
    return '经由 $title';
  }

  @override
  String get referenceSources_addButton => '添加参考来源';

  @override
  String get referenceSources_removeTooltip => '移除';

  @override
  String get referenceSources_webCollection => '网页合集';

  @override
  String get referenceSources_none => '无';

  @override
  String get referenceSources_saveFailed => '无法保存参考来源。请确认关系没有形成循环。';

  @override
  String get referenceSources_pickerTitle => '选择参考来源';

  @override
  String get referenceSources_searchHint => '按标题搜索';

  @override
  String get referenceSources_noCandidates => '没有候选';

  @override
  String get referenceSources_loadFailed => '无法读取参考来源。';

  @override
  String referenceSources_quotedTitle(String title) {
    return '《$title》';
  }

  @override
  String get referenceSources_listSeparator => '、';

  @override
  String get syncPrompt_title => '其他设备上的阅读位置';

  @override
  String syncPrompt_message(String device, int episode, String readAt) {
    return '您在 $device 上读到第 $episode 话（$readAt）。要移动到该位置吗？';
  }

  @override
  String get syncPrompt_move => '移动';

  @override
  String get syncPrompt_stay => '保持不变';

  @override
  String get syncSettings_tab => '同步';

  @override
  String get syncSettings_title => '阅读进度同步';

  @override
  String get syncSettings_description => '通过 Google 云端硬盘与其他设备共享阅读位置。';

  @override
  String get syncSettings_signIn => '使用 Google 登录';

  @override
  String get syncSettings_signingIn => '请在浏览器中完成登录…';

  @override
  String syncSettings_signedInAs(String email) {
    return '已登录：$email';
  }

  @override
  String get syncSettings_syncNow => '立即同步';

  @override
  String get syncSettings_syncing => '同步中…';

  @override
  String syncSettings_lastSynced(String time) {
    return '上次同步：$time';
  }

  @override
  String get syncSettings_neverSynced => '尚未同步';

  @override
  String syncSettings_lastError(String message) {
    return '上次同步失败：$message';
  }

  @override
  String get syncSettings_signOut => '退出登录';

  @override
  String syncSettings_needsReauth(String email) {
    return '$email 的登录已失效，请重新登录。';
  }

  @override
  String get syncSettings_signInAgain => '重新登录';

  @override
  String get updateCheck_title => '检查新章节';

  @override
  String updateCheck_newWorks(int count) {
    return '有新章节的作品：$count部';
  }

  @override
  String updateCheck_failedWorks(int count) {
    return '无法检查的作品：$count部';
  }

  @override
  String get updateCheck_noNewEpisodes => '没有新章节';

  @override
  String get updateCheck_cancelledMessage => '已中断检查新章节';

  @override
  String get updateCheck_newBadge => '新';

  @override
  String get ttsDrive_menuItem => '朗读音频传输';

  @override
  String get ttsDrive_screenTitle => '朗读音频传输';

  @override
  String get ttsDrive_needsReauth => '需要重新登录 Google 账号。请在设置的同步标签页中重新登录。';

  @override
  String get ttsDrive_empty => '此小说在本设备和云端硬盘上都没有朗读音频。';

  @override
  String ttsDrive_loadFailed(String error) {
    return '无法加载：$error';
  }

  @override
  String get ttsDrive_retry => '重试';

  @override
  String get ttsDrive_close => '关闭';

  @override
  String ttsDrive_episode(int episode) {
    return '第$episode话';
  }

  @override
  String get ttsDrive_stateSame => '相同';

  @override
  String get ttsDrive_stateLocalChanged => '本设备已更改';

  @override
  String get ttsDrive_stateDriveChanged => '云端硬盘已更改';

  @override
  String get ttsDrive_stateBothChanged => '两边都已更改';

  @override
  String get ttsDrive_stateTextDiffers => '正文不同';

  @override
  String get ttsDrive_stateLocalOnly => '仅本设备';

  @override
  String get ttsDrive_stateDriveOnly => '仅云端硬盘';

  @override
  String ttsDrive_writtenBy(String device, String time) {
    return '云端硬盘：$device・$time';
  }

  @override
  String ttsDrive_missingVoices(String names) {
    return '本设备上没有参考音频 $names';
  }

  @override
  String get ttsDrive_noteInUse => '正在播放或生成，无法操作';

  @override
  String get ttsDrive_noteNoLocalText => '本设备上没有正文，无法读取。请更新小说以补齐该话';

  @override
  String get ttsDrive_noteTextDiffers => '本设备与云端硬盘的正文不同，无法读取';

  @override
  String get ttsDrive_noteStaleAudio => '音频与当前正文不符，无法写入';

  @override
  String get ttsDrive_noteNewerFormat => '由更新版本的应用写入，无法读取';

  @override
  String get ttsDrive_pushAll => '全部写入';

  @override
  String get ttsDrive_pullAll => '全部读取';

  @override
  String get ttsDrive_pushSelected => '写入所选';

  @override
  String get ttsDrive_pullSelected => '读取所选';

  @override
  String get ttsDrive_deleteSelected => '从云端硬盘删除所选';

  @override
  String get ttsDrive_confirmPushTitle => '要覆盖云端硬盘上的版本吗？';

  @override
  String get ttsDrive_confirmPullTitle => '要覆盖本设备上的版本吗？';

  @override
  String get ttsDrive_confirmPushBody => '以下各话在云端硬盘上的版本是在本设备上次交换之后写入的。';

  @override
  String get ttsDrive_confirmPullBody => '以下各话在本设备上次交换之后已在本设备上更改。';

  @override
  String ttsDrive_confirmEntry(int episode, String device, String time) {
    return '第$episode话（云端硬盘：$device・$time）';
  }

  @override
  String get ttsDrive_confirmOverwrite => '覆盖';

  @override
  String ttsDrive_confirmSkip(int count) {
    return '跳过这$count话并继续';
  }

  @override
  String get ttsDrive_abort => '取消';

  @override
  String get ttsDrive_deleteTitle => '要从云端硬盘删除吗？';

  @override
  String ttsDrive_deleteEpisodesBody(int count) {
    return '将从云端硬盘删除所选$count话的音频。本设备上的音频不会被删除。';
  }

  @override
  String ttsDrive_deleteNovelBody(String title) {
    return '将从云端硬盘删除「$title」的全部音频。本设备上的音频不会被删除。';
  }

  @override
  String get ttsDrive_delete => '删除';

  @override
  String ttsDrive_progressEpisodes(int done, int total) {
    return '$done / $total 话';
  }

  @override
  String ttsDrive_progressFiles(int done, int total) {
    return '文件 $done / $total';
  }

  @override
  String get ttsDrive_cancel => '取消';

  @override
  String ttsDrive_resultDone(int count) {
    return '已传输$count话';
  }

  @override
  String ttsDrive_resultSkippedInUse(int count) {
    return '$count话正在播放或生成，已跳过';
  }

  @override
  String ttsDrive_resultSkippedNotAllowed(int count) {
    return '$count话当前状态下无法操作，已跳过';
  }

  @override
  String get ttsDrive_resultCancelled => '已取消。进行中的那一话保持操作前的状态。';

  @override
  String ttsDrive_resultFailed(int episode, String reason) {
    return '第$episode话失败：$reason';
  }

  @override
  String get ttsDrive_resultDeleted => '已从云端硬盘删除';

  @override
  String get ttsDrive_errorIncomplete => '云端硬盘上的版本不完整。请从写入它的设备重新写入。';

  @override
  String get ttsDrive_errorReauth => '需要重新登录。请在设置的同步标签页中重新登录。';

  @override
  String get ttsDrive_errorAudio => '本设备无法将音频转换为 MP3（缺少 LAME 库）。';

  @override
  String get ttsDrive_manageAudio => '管理音频';

  @override
  String get ttsDrive_libraryTitle => '云端硬盘上的朗读音频';

  @override
  String ttsDrive_libraryTotal(String size) {
    return '合计 $size';
  }

  @override
  String ttsDrive_libraryNovel(int count, String size) {
    return '$count话・$size';
  }

  @override
  String get ttsDrive_libraryNotHere => '不在本设备上';

  @override
  String get ttsDrive_libraryEmpty => '云端硬盘上没有朗读音频。';

  @override
  String get ttsDrive_libraryOpen => '打开';

  @override
  String get ttsDrive_libraryDelete => '从云端硬盘删除';

  @override
  String get ttsBulk_menuItem => '批量生成朗读音频';

  @override
  String get ttsBulk_empty => '此小说没有章节。';

  @override
  String ttsBulk_loadFailed(String error) {
    return '无法加载：$error';
  }

  @override
  String get ttsBulk_stateNone => '未生成';

  @override
  String ttsBulk_statePartial(int done, int total) {
    return '部分生成 $done/$total';
  }

  @override
  String get ttsBulk_stateCompleted => '完成';

  @override
  String get ttsBulk_stateTextDiffers => '正文不同';

  @override
  String get ttsBulk_countLabel => '章节数';

  @override
  String get ttsBulk_selectFromCurrent => '从正在阅读的章节开始选择';

  @override
  String get ttsBulk_selectAllPending => '选择全部未生成';

  @override
  String get ttsBulk_clearSelection => '清除选择';

  @override
  String ttsBulk_start(int count) {
    return '生成 $count 章';
  }

  @override
  String ttsBulk_progressEpisode(int current, int total, String name) {
    return '第 $current / $total 章：$name';
  }

  @override
  String ttsBulk_progressSentence(int current, int total) {
    return '第 $current / $total 句';
  }

  @override
  String get ttsBulk_loadingModel => '正在加载模型…';

  @override
  String get ttsBulk_cancel => '中断';

  @override
  String get ttsBulk_cancelling => '正在中断…';

  @override
  String get ttsBulk_close => '关闭';

  @override
  String ttsBulk_resultDone(int count) {
    return '已完成 $count 章的生成。';
  }

  @override
  String get ttsBulk_resultCancelled => '已中断。已生成的句子会保留。';

  @override
  String ttsBulk_resultFailures(int count) {
    return '$count 章中途失败。再次选择即可继续生成。';
  }

  @override
  String get ttsBulk_resultStopped => '无法继续，已停止。';

  @override
  String ttsBulk_failureEntry(String name, String reason) {
    return '$name：$reason';
  }

  @override
  String get ttsBulk_reasonUnknown => '原因不明';

  @override
  String get ttsBulk_reasonTextChanged => '选择后正文发生了变化';

  @override
  String get ttsBulk_blockSpeaking => '请先停止朗读。';

  @override
  String get ttsBulk_rebuildTitle => '要重新生成正文已更改的章节吗？';

  @override
  String get ttsBulk_rebuildBody =>
      '以下章节的正文在生成音频后发生了变化。重新生成会丢失旧音频和逐句编辑内容（读音、跳过、备注和参考音频）。';

  @override
  String get ttsBulk_rebuildConfirm => '重新生成';

  @override
  String get ttsBulk_abort => '取消';

  @override
  String get ttsBulk_closeTitle => '要中断生成吗？';

  @override
  String get ttsBulk_closeBody => '已生成的句子会保留。';

  @override
  String get ttsBulk_closeConfirm => '中断并关闭';

  @override
  String get ttsBulk_keepGoing => '继续生成';

  @override
  String get settings_ttsContinuousPlayback => '连续播放下一话';

  @override
  String get settings_ttsContinuousPlaybackDescription =>
      '播放到一话结尾时，如果下一话的音频已全部生成，则继续播放。';

  @override
  String tts_nextEpisodeIncomplete(String episode) {
    return '由于“$episode”的音频不完整，朗读已结束。';
  }
}
