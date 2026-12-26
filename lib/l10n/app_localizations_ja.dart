// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Japanese (`ja`).
class AppLocalizationsJa extends AppLocalizations {
  AppLocalizationsJa([String locale = 'ja']) : super(locale);

  @override
  String get common_closeButton => '閉じる';

  @override
  String get common_cancelButton => 'キャンセル';

  @override
  String get common_changeButton => '変更';

  @override
  String get common_deleteButton => '削除';

  @override
  String common_errorPrefix(String message) {
    return 'エラー: $message';
  }

  @override
  String get common_fileDuplicateError => '同名のファイルが既に存在します';

  @override
  String get common_fileNameLabel => 'ファイル名';

  @override
  String get common_unknownError => '不明なエラー';

  @override
  String get failure_detailsAction => '詳細';

  @override
  String get failure_detailTitle => 'エラーの詳細';

  @override
  String get failure_copyButton => 'コピー';

  @override
  String get settings_title => '設定';

  @override
  String get settings_generalTabLabel => '一般';

  @override
  String get settings_ttsTabLabel => '読み上げ';

  @override
  String get settings_verticalDisplayTitle => '縦書き表示';

  @override
  String get settings_verticalDisplayVertical => '縦書き';

  @override
  String get settings_verticalDisplayHorizontal => '横書き';

  @override
  String get settings_darkModeTitle => 'ダークモード';

  @override
  String get settings_darkModeDark => 'ダーク';

  @override
  String get settings_darkModeLight => 'ライト';

  @override
  String get settings_fontSizeTitle => 'フォントサイズ';

  @override
  String get settings_fontFamilyTitle => 'フォント種別';

  @override
  String get settings_columnSpacingTitle => '列間隔';

  @override
  String get settings_llmProviderTitle => 'LLMプロバイダ';

  @override
  String get settings_llmProviderNone => '未設定';

  @override
  String get settings_llmProviderOpenai => 'OpenAI互換API';

  @override
  String get settings_llmProviderOllama => 'Ollama';

  @override
  String get settings_llmProviderAppleOnDevice => 'オンデバイス (Apple)';

  @override
  String get settings_llmOnDeviceUnavailableDeviceNotEligible =>
      'この端末はオンデバイスのAIモデルに対応していません。';

  @override
  String get settings_llmOnDeviceUnavailableIntelligenceOff =>
      'Apple Intelligence が無効です。システム設定で有効にすると選べるようになります。';

  @override
  String get settings_llmOnDeviceUnavailableModelNotReady =>
      'AIモデルの準備中です。しばらく待つと選べるようになります。';

  @override
  String get settings_llmOnDeviceUnavailableUnknown =>
      'オンデバイスのAIモデルは現在利用できません。';

  @override
  String get settings_endpointUrlLabel => 'エンドポイントURL';

  @override
  String get settings_apiKeyLabel => 'APIキー';

  @override
  String get settings_modelNameLabel => 'モデル名';

  @override
  String get settings_modelDataDownload => 'モデルデータダウンロード';

  @override
  String get settings_modelDownloadCompleted => 'モデルダウンロード済み';

  @override
  String get settings_retryButton => '再試行';

  @override
  String get settings_ttsEngine => 'TTSエンジン';

  @override
  String get settings_modelLabel => 'モデル';

  @override
  String get settings_piperDownloaded => 'ダウンロード済み';

  @override
  String get settings_piperLengthScale => '速度 (lengthScale)';

  @override
  String get settings_piperNoiseScale => '抑揚 (noiseScale)';

  @override
  String get settings_piperNoiseW => 'ノイズ (noiseW)';

  @override
  String get settings_irodoriDownloaded => 'ダウンロード済み';

  @override
  String get settings_irodoriSpeakerGuidanceScale =>
      '話者ガイダンス強度 (speaker_guidance_scale)';

  @override
  String get settings_irodoriCaptionGuidanceScale =>
      'キャプションガイダンス強度 (caption_guidance_scale)';

  @override
  String get settings_irodoriModelVariant => 'モデルバージョン';

  @override
  String get settings_irodoriVariantNoGuidance =>
      'このモデルはガイダンスと推論ステップ数を自身で扱うため、調整する項目はありません。';

  @override
  String get settings_irodoriVariantSlowOnDevice =>
      'この端末では v5 の生成に時間がかかり、文ごとの待ち時間が音声の長さの2〜3倍になります。下の推論ステップ数を減らすと速くなります。';

  @override
  String get settings_irodoriVariantNoCaption =>
      '選択中のモデルはキャプション非対応です。セグメントのメモは合成に反映されません。';

  @override
  String get settings_irodoriLegacyAssetsFound => '旧形式のモデルデータが残っています';

  @override
  String get settings_irodoriLegacyAssetsDelete => '削除して容量を解放';

  @override
  String get settings_irodoriLegacyAssetsConfirm =>
      '旧形式のモデルデータを削除します。この操作は取り消せません。';

  @override
  String get settings_irodoriNumInferenceSteps =>
      '推論ステップ数 (num_inference_steps)';

  @override
  String get settings_voiceModelTitle => '音声モデル';

  @override
  String get settings_voiceModelSmall => '高速 (0.6B)';

  @override
  String get settings_voiceModelLarge => '高精度 (1.7B)';

  @override
  String get settings_ttsLanguageLabel => '読み上げ言語';

  @override
  String get settings_referenceAudioLabel => 'リファレンス音声ファイル';

  @override
  String get settings_voicesPlacementHint => 'voicesフォルダに音声ファイルを配置してください';

  @override
  String get settings_referenceAudioNone => 'なし（デフォルト音声）';

  @override
  String get settings_renameFileTooltip => 'ファイル名を変更';

  @override
  String get settings_addVoiceFilesTooltip => '音声ファイルを追加';

  @override
  String get settings_recordVoiceTooltip => '音声を録音';

  @override
  String get settings_refreshFileListTooltip => 'ファイル一覧を更新';

  @override
  String get settings_openVoicesFolderTooltip => 'voicesフォルダを開く';

  @override
  String get settings_cleanVoiceTooltip => '参照音声を整音';

  @override
  String voiceCleanup_title(String fileName) {
    return '参照音声の整音: $fileName';
  }

  @override
  String get voiceCleanup_reduceNoise => '定常ノイズを除去';

  @override
  String get voiceCleanup_strengthLabel => '強さ';

  @override
  String get voiceCleanup_strengthWeak => '弱';

  @override
  String get voiceCleanup_strengthMedium => '中';

  @override
  String get voiceCleanup_strengthStrong => '強';

  @override
  String get voiceCleanup_removeClicks => '口の音（クリック）を除去';

  @override
  String get voiceCleanup_trimSilence => '前後の無音をトリム';

  @override
  String get voiceCleanup_processButton => '整音する';

  @override
  String get voiceCleanup_processing => '整音中...';

  @override
  String voiceCleanup_pauseNoise(String before, String after) {
    return '間のノイズ: $before dB → $after dB';
  }

  @override
  String get voiceCleanup_noiseNotEstimated =>
      '間のノイズ: 推定できませんでした（静かな部分が見つからないため、ノイズ除去は行っていません）';

  @override
  String voiceCleanup_clicksRemoved(int count) {
    return '除去したクリック: $count 個';
  }

  @override
  String voiceCleanup_length(String before, String after) {
    return '長さ: $before 秒 → $after 秒';
  }

  @override
  String get voiceCleanup_playOriginal => '元の音声';

  @override
  String get voiceCleanup_playProcessed => '整音後';

  @override
  String get voiceCleanup_stopPlayback => '停止';

  @override
  String get voiceCleanup_optionsChanged => '設定が変わりました。もう一度「整音する」を押してください';

  @override
  String get voiceCleanup_saveNameLabel => '保存名';

  @override
  String voiceCleanup_errorUnsupported(String fileName, String reason) {
    return '$fileName は整音できません: $reason';
  }

  @override
  String voiceCleanup_errorMp3Unavailable(String fileName) {
    return 'このビルドでは MP3 をデコードできないため、$fileName は整音できません';
  }

  @override
  String voiceCleanup_errorUnreadable(String fileName, String reason) {
    return '$fileName を読み込めませんでした: $reason';
  }

  @override
  String get settings_dragAudioFilesHere => '音声ファイルをここにドロップ';

  @override
  String get settings_selectLibraryFirst => '先にライブラリを選択してください';

  @override
  String settings_fileOperationError(String message) {
    return 'ファイル操作エラー: $message';
  }

  @override
  String get settings_modelListFetching => 'モデル一覧を取得中...';

  @override
  String settings_modelListFetchError(String message) {
    return 'モデル一覧の取得エラー: $message';
  }

  @override
  String get settings_selectModelHint => 'モデルを選択';

  @override
  String get settings_renameFileTitle => 'ファイル名の変更';

  @override
  String get settings_languageTitle => '言語';

  @override
  String get voiceRecording_title => '音声録音';

  @override
  String get voiceRecording_micAccessDenied => 'マイクへのアクセスが許可されていません';

  @override
  String voiceRecording_startRecordingFailed(String message) {
    return '録音の開始に失敗しました: $message';
  }

  @override
  String voiceRecording_stopRecordingFailed(String message) {
    return '録音の停止に失敗しました: $message';
  }

  @override
  String voiceRecording_saveFailed(String message) {
    return '保存に失敗しました: $message';
  }

  @override
  String get voiceRecording_discardTitle => '録音の破棄';

  @override
  String get voiceRecording_discardConfirmation => '録音中です。録音を破棄してダイアログを閉じますか？';

  @override
  String get voiceRecording_discardButton => '破棄';

  @override
  String get voiceRecording_recording => '録音中...';

  @override
  String get voiceRecording_startInstructions => '録音ボタンを押して録音を開始してください';

  @override
  String get voiceRecording_startButton => '録音開始';

  @override
  String get voiceRecording_stopButton => '停止';

  @override
  String get voiceRecording_invalidCharsError => '使用できない文字が含まれています';

  @override
  String get voiceRecording_enterFileNameTitle => 'ファイル名の入力';

  @override
  String get voiceRecording_saveButton => '保存';

  @override
  String get fileBrowser_selectFolderPrompt => 'フォルダを選択してください';

  @override
  String get fileBrowser_goToParentFolder => '親フォルダへ';

  @override
  String get fileBrowser_noFilesFound => 'テキストファイルが見つかりません';

  @override
  String get fileBrowser_refreshMenuItem => '更新';

  @override
  String get fileBrowser_renameMenuItem => 'タイトル変更';

  @override
  String get fileBrowser_deleteMenuItem => '削除';

  @override
  String get fileBrowser_moveMenuItem => '移動';

  @override
  String get fileBrowser_renameFolderMenuItem => 'フォルダ名変更';

  @override
  String get fileBrowser_newFolderTooltip => '新規フォルダ';

  @override
  String get fileBrowser_downloadTooltip => '小説ダウンロード';

  @override
  String get fileBrowser_newFolderTitle => '新規フォルダ';

  @override
  String get fileBrowser_folderNameLabel => 'フォルダ名';

  @override
  String get fileBrowser_createButton => '作成';

  @override
  String get fileBrowser_renameFolderTitle => 'フォルダ名を変更';

  @override
  String get fileBrowser_moveDialogTitle => '移動先を選択';

  @override
  String get fileBrowser_moveLibraryRoot => 'ライブラリ（最上位）';

  @override
  String get fileBrowser_deleteFolderTitle => 'フォルダを削除';

  @override
  String fileBrowser_deleteFolderConfirmation(String name) {
    return 'フォルダ「$name」を削除しますか？';
  }

  @override
  String get fileBrowser_errorInvalidName => 'フォルダ名に使用できない文字が含まれています';

  @override
  String get fileBrowser_errorNameCollision => '同名のフォルダが既に存在します';

  @override
  String get fileBrowser_errorFolderNotEmpty => 'フォルダが空ではないため削除できません';

  @override
  String get fileBrowser_errorMoveIntoSelf => 'フォルダを自分自身またはその中へは移動できません';

  @override
  String fileBrowser_createFolderFailed(String message) {
    return 'フォルダの作成に失敗しました: $message';
  }

  @override
  String fileBrowser_renameFolderFailed(String message) {
    return 'フォルダ名の変更に失敗しました: $message';
  }

  @override
  String fileBrowser_moveFailed(String message) {
    return '移動に失敗しました: $message';
  }

  @override
  String get fileBrowser_downloadInProgressWarning => 'ダウンロード中です。完了後に再度お試しください';

  @override
  String fileBrowser_renameFailed(String message) {
    return 'タイトル変更に失敗しました: $message';
  }

  @override
  String get fileBrowser_deleteNovelTitle => '小説を削除';

  @override
  String fileBrowser_deleteNovelConfirmation(String name) {
    return '「$name」を削除しますか？\nすべてのエピソードとデータが完全に削除されます。';
  }

  @override
  String fileBrowser_deleteFailed(String message) {
    return '削除に失敗しました: $message';
  }

  @override
  String fileBrowser_refreshProgressTitle(String title) {
    return '「$title」を更新中';
  }

  @override
  String fileBrowser_skippedEpisodesSuffix(int count) {
    return '（$count スキップ）';
  }

  @override
  String fileBrowser_episodeCountFormat(int total, String skipped) {
    return '$total エピソード$skipped';
  }

  @override
  String fileBrowser_refreshCompleted(String summary) {
    return '更新が完了しました。$summary';
  }

  @override
  String fileBrowser_refreshError(String message) {
    return 'エラー: $message';
  }

  @override
  String get ttsEdit_title => '読み上げ編集';

  @override
  String get ttsEdit_dictionaryButton => '辞書';

  @override
  String get ttsEdit_playButton => '再生';

  @override
  String get ttsEdit_stopButton => '停止';

  @override
  String get ttsEdit_cancelButton => '中断';

  @override
  String get ttsEdit_generateAllButton => '全生成';

  @override
  String get ttsEdit_resetAllTitle => '全消去';

  @override
  String get ttsEdit_resetAllConfirmation => 'すべてのセグメントを初期状態に戻しますか？';

  @override
  String get ttsEdit_resetButton => '消去';

  @override
  String get ttsEdit_resetAllButton => '全消去';

  @override
  String get ttsEdit_generatingStatus => '生成中';

  @override
  String get ttsEdit_playingStatus => '再生中';

  @override
  String get ttsEdit_generatedStatus => '生成済み';

  @override
  String get ttsEdit_ungeneratedStatus => '未生成';

  @override
  String get ttsEdit_skippedStatus => 'スキップ（音声生成なし）';

  @override
  String get ttsEdit_skipToggleHint => 'クリックで読み上げの対象/対象外を切り替え';

  @override
  String get ttsEdit_referenceSettingValue => '設定値';

  @override
  String get ttsEdit_referenceNone => 'なし';

  @override
  String get ttsEdit_memoHint => 'メモ';

  @override
  String get ttsEdit_playTooltip => '再生';

  @override
  String get ttsEdit_regenerateTooltip => '再生成';

  @override
  String get ttsEdit_resetTooltip => 'リセット';

  @override
  String get ttsEdit_synthesisFailed => '合成に失敗しました';

  @override
  String get textViewer_deleteAudioTitle => '音声データの削除';

  @override
  String get textViewer_deleteAudioConfirmation => '音声データを削除しますか？';

  @override
  String get textViewer_exportCompleted => 'MP3ファイルのエクスポートが完了しました';

  @override
  String get textViewer_ttsGenerationFailed => '音声の生成に失敗しました';

  @override
  String get tts_modelNeedsRedownload => 'TTSモデルの再ダウンロードが必要です。設定画面から実行してください';

  @override
  String textViewer_exportError(String message) {
    return 'エクスポートエラー: $message';
  }

  @override
  String textViewer_generationProgressFormat(int current, int total) {
    return '$current/$total文';
  }

  @override
  String get textViewer_editTtsTooltip => '読み上げ編集';

  @override
  String get textViewer_generateTtsTooltip => '読み上げ音声生成';

  @override
  String get textViewer_pauseTooltip => '一時停止';

  @override
  String get textViewer_stopTooltip => '停止';

  @override
  String get textViewer_resumeTooltip => '再開';

  @override
  String get textViewer_playbackSpeedTooltip => '再生速度';

  @override
  String get textViewer_cancelTooltip => 'キャンセル';

  @override
  String get textViewer_playTooltip => '再生';

  @override
  String get textViewer_exportMp3Tooltip => 'MP3エクスポート';

  @override
  String get textViewer_deleteAudioTooltip => '音声データ削除';

  @override
  String get textViewer_selectFilePrompt => 'ファイルを選択してください';

  @override
  String get download_title => '小説ダウンロード';

  @override
  String get download_invalidUrlError => '有効なURLを入力してください';

  @override
  String get download_unsupportedSiteError =>
      'サポートされていないサイトです（なろう・なろう18・カクヨム・青空文庫・ハーメルンに対応）';

  @override
  String download_skippedSuffix(int count) {
    return '(スキップ: $count件)';
  }

  @override
  String download_failedSuffix(int count) {
    return '(失敗: $count件)';
  }

  @override
  String download_progressFormat(int current, int total, String skipped) {
    return 'ダウンロード中: $current/$total エピソード$skipped';
  }

  @override
  String download_completedFormat(int total, String skipped) {
    return 'ダウンロード完了: $total エピソード$skipped';
  }

  @override
  String download_errorFormat(String message) {
    return 'エラー: $message';
  }

  @override
  String get download_downloadingButton => 'ダウンロード中...';

  @override
  String get download_startButton => 'ダウンロード開始';

  @override
  String get download_indexTruncatedWarning =>
      '目次の取得が途中で失敗しました（一部のエピソードが取得できていない可能性があります）';

  @override
  String get download_cancelledMessage => 'ダウンロードを中断しました';

  @override
  String get download_incomingRequestIgnored =>
      'URL を受け取りましたが、取り込みませんでした。先に今のダウンロードを終えてください';

  @override
  String get download_destinationLabel => '保存先フォルダ';

  @override
  String get download_destinationRoot => 'ライブラリルート（既定）';

  @override
  String get download_collectionTargetLabel => '取り込み先';

  @override
  String get download_collectionNew => '新規コレクション';

  @override
  String get download_collectionExisting => '既存コレクションに追加';

  @override
  String get download_collectionNameLabel => 'コレクション名';

  @override
  String get download_collectionNameHint => '空欄なら記事タイトルを使用';

  @override
  String get download_collectionSelectLabel => 'コレクションを選択';

  @override
  String get download_collectionNoneExisting => '既存のコレクションがありません';

  @override
  String get download_createCollectionTitle => '新規コレクションを作成';

  @override
  String get download_createCollectionHint => 'コレクション名';

  @override
  String get download_createCollectionButton => '作成';

  @override
  String get download_remoteNovelsTitle => '他の端末で読んでいる小説';

  @override
  String download_remoteNovelsShowAll(int count) {
    return 'すべて表示（$count）';
  }

  @override
  String download_remoteNovelRow(String device, int episode, String readAt) {
    return '$device ・ $episode 話 ・ $readAt';
  }

  @override
  String get fileBrowser_newCollection => '新規コレクション';

  @override
  String get ttsDictionary_title => '読み上げ辞書';

  @override
  String get ttsDictionary_bothFieldsRequired => '表記と読みの両方を入力してください';

  @override
  String get ttsDictionary_surfaceRequired => '表記を入力してください';

  @override
  String get ttsDictionary_noReadingLabel => '読み上げしない';

  @override
  String get ttsDictionary_noReadingDisplay => '（読み上げなし）';

  @override
  String get ttsDictionary_duplicateEntry => '同じ表記が既に登録されています';

  @override
  String get ttsDictionary_surfaceLabel => '表記';

  @override
  String get ttsDictionary_surfaceHint => '山田太郎';

  @override
  String get ttsDictionary_readingLabel => '読み';

  @override
  String get ttsDictionary_readingHint => 'やまだたろう';

  @override
  String get ttsDictionary_addTooltip => '追加';

  @override
  String get ttsDictionary_emptyMessage => '辞書にエントリがありません\n上のフォームから追加してください';

  @override
  String get ttsDictionary_deleteTooltip => '削除';

  @override
  String get contextMenu_addToDictionary => '辞書追加';

  @override
  String get contextMenu_copy => 'コピー';

  @override
  String get contextMenu_analyzeSimple => '解析開始(簡易)';

  @override
  String get contextMenu_analyzeNoSpoiler => '解析開始(ネタバレなし)';

  @override
  String get contextMenu_analyzeSpoiler => '解析開始(ネタバレあり)';

  @override
  String get contextMenu_copySubmenu => 'コピー';

  @override
  String contextMenu_copySnapshotByEpisode(int episode) {
    return '$episodeファイル時点の要約をコピー';
  }

  @override
  String get contextMenu_copiedToClipboard => 'クリップボードにコピーしました';

  @override
  String get llmAnalysis_inProgress => '解析中…';

  @override
  String llmAnalysis_extractingFacts(int current, int total) {
    return '情報を抽出中 ($current / $total)';
  }

  @override
  String llmAnalysis_refiningRound(int round, int current, int total) {
    return '絞り込み $round 周目 ($current / $total)';
  }

  @override
  String get llmAnalysis_generatingFinal => '最終要約を生成中…';

  @override
  String get llmAnalysis_noFolderOpen => '小説フォルダを開いてください';

  @override
  String get llmAnalysis_noLlmConfigured => '設定画面でLLMを設定してください';

  @override
  String get llmAnalysis_missingEndpoint => '設定画面でエンドポイントURLを入力してください';

  @override
  String get llmAnalysis_missingModel => '設定画面でモデル名を入力してください';

  @override
  String get llmAnalysis_missingApiKey => '設定画面でAPIキーを入力してください';

  @override
  String get llmAnalysis_failed => '解析失敗';

  @override
  String llmAnalysis_savedSummary(String word) {
    return '「$word」の要約を保存しました';
  }

  @override
  String llmAnalysis_partialFailure(int count) {
    return '解析を中止しました: $count件のファイルを解析できなかったため、要約は保存されていません。再実行すると失敗した分だけ再試行します。';
  }

  @override
  String llmAnalysis_referenceSourcesMissing(String names) {
    return '解析を中止しました: 参照元 $names が見つかりません。ファイルブラウザの「参照元の設定」で関係を確認してください。';
  }

  @override
  String llmAnalysis_noFacts(String word) {
    return '解析を中止しました: 「$word」に関する情報を抽出できなかったため、要約は保存されていません。';
  }

  @override
  String llmAnalysis_unreadableSummary(String word) {
    return '解析を中止しました: 「$word」の要約を読み取れなかったため、要約は保存されていません。再実行すると、もう一度要約を試みます。';
  }

  @override
  String summaryCard_referenceSources(String names) {
    return '参照元: $names';
  }

  @override
  String hoverPopup_snapshotLabel(int episode) {
    return '$episodeファイル時点の要約';
  }

  @override
  String get hoverPopup_futureSnapshotWarning => '現在より先の解析です';

  @override
  String get hoverPopup_reanalyzeButton => '再解析';

  @override
  String get hoverPopup_reanalyzeSimple => '簡易解析';

  @override
  String hoverPopup_reanalyzeUpToCurrent(int episode) {
    return '現在ページまで ($episodeファイル時点)';
  }

  @override
  String hoverPopup_reanalyzeUpToAll(int episode) {
    return '全話まで ($episodeファイル時点)';
  }

  @override
  String get hoverPopup_reanalyzeOverwriteSuffix => ' (上書き)';

  @override
  String get hoverPopup_snapshotNavPrev => '前のスナップショット';

  @override
  String get hoverPopup_snapshotNavNext => '次のスナップショット';

  @override
  String get hoverPopup_detailsButton => '詳細を表示';

  @override
  String get hoverPopup_deleteButton => '削除';

  @override
  String hoverPopup_deleteConfirmTitle(String word) {
    return '「$word」の解析結果を削除';
  }

  @override
  String get hoverPopup_deleteConfirmMessage =>
      'この単語の要約と、その元になった事実がすべて削除されます。この操作は取り消せません。';

  @override
  String get bookmark_selectNovelPrompt => '作品フォルダを選択してください';

  @override
  String get bookmark_noBookmarks => 'ブックマークがありません';

  @override
  String get bookmark_deleteMenuItem => '削除';

  @override
  String get bookmark_fileNotFound => 'ファイルが見つかりません';

  @override
  String get textSearch_hintText => '検索...';

  @override
  String get textSearch_enterQueryPrompt => '検索語を入力してください';

  @override
  String get textSearch_noResults => '検索結果がありません';

  @override
  String get renameTitle_title => 'タイトル変更';

  @override
  String get renameTitle_newTitleLabel => '新しいタイトル';

  @override
  String get renameTitle_changeButton => '変更';

  @override
  String get homeScreen_removeBookmarkTooltip => 'ブックマーク解除';

  @override
  String get homeScreen_addBookmarkTooltip => 'ブックマーク登録';

  @override
  String get homeScreen_hideRightColumnTooltip => '右カラムを非表示';

  @override
  String get homeScreen_showRightColumnTooltip => '右カラムを表示';

  @override
  String get homeScreen_downloadTooltip => '小説ダウンロード';

  @override
  String get homeScreen_refreshNovelTooltip => '小説を更新';

  @override
  String get homeScreen_searchTooltip => '検索';

  @override
  String get leftColumn_filesTab => 'ファイル';

  @override
  String get leftColumn_bookmarksTab => 'ブックマーク';

  @override
  String get leftColumn_historyTab => '解析履歴';

  @override
  String get llmHistory_noEntries => '解析履歴がありません';

  @override
  String llmHistory_snapshotsBadge(int count) {
    return '$countスナップショット';
  }

  @override
  String get llmHistory_untrackedBadge => '未追跡';

  @override
  String get contextMenu_viewDetails => '詳細を表示';

  @override
  String historyDetail_dialogTitle(String word) {
    return '「$word」の詳細';
  }

  @override
  String get historyDetail_factsTab => '事実';

  @override
  String get historyDetail_resultTab => '解析結果';

  @override
  String get historyDetail_invalidBadge => '無効';

  @override
  String get historyDetail_noFacts => '事実がありません';

  @override
  String get historyDetail_noResults => '解析結果がありません';

  @override
  String episodeBoundary_nextPrompt(String name) {
    return '▶ 次話「$name」へ（もう一度）';
  }

  @override
  String episodeBoundary_prevPrompt(String name) {
    return '◀ 前話「$name」へ（もう一度）';
  }

  @override
  String get update_badgeTooltip => '更新があります';

  @override
  String get update_dialogTitle => '新しいバージョンが利用可能です';

  @override
  String update_versionTransition(String current, String newVersion) {
    return '$current → $newVersion';
  }

  @override
  String get update_releaseNotesLabel => 'リリースノート';

  @override
  String get update_noReleaseNotes => 'リリースノートはありません';

  @override
  String get update_updateButton => '更新する';

  @override
  String get update_openReleasePageButton => 'リリースページを開く';

  @override
  String get update_laterButton => '後で';

  @override
  String get update_downloadingLabel => 'ダウンロード中...';

  @override
  String get update_failedMessage => 'アップデートに失敗しました';

  @override
  String get update_failedChecksumMessage => 'アップデートに失敗しました（チェックサム不一致）';

  @override
  String get update_missingAssetMessage => 'インストーラが見つかりませんでした';

  @override
  String get update_retryButton => '再試行';

  @override
  String get settings_aboutUpdateTab => 'アプリ情報 / 更新';

  @override
  String get settings_currentVersionLabel => '現在のバージョン';

  @override
  String get settings_buildNumberLabel => 'ビルド番号';

  @override
  String get settings_distributionLabel => '配布形態';

  @override
  String get settings_distributionInstaller => 'インストーラ版';

  @override
  String get settings_distributionPortable => 'ポータブル版 (ZIP)';

  @override
  String get settings_lastCheckedLabel => '最終確認';

  @override
  String get settings_lastCheckedNever => '未確認';

  @override
  String get settings_checkForUpdatesButton => '更新を確認';

  @override
  String get settings_autoCheckLabel => '自動チェック';

  @override
  String get settings_checkingMessage => '確認中...';

  @override
  String get settings_upToDateMessage => '最新です';

  @override
  String settings_updateAvailableMessage(String version) {
    return '$version が利用可能';
  }

  @override
  String get settings_checkFailedMessage => '更新の確認に失敗しました';

  @override
  String get settings_shortcutsSection => 'キーボードショートカット';

  @override
  String get settings_shortcutReassign => '変更';

  @override
  String get settings_shortcutResetDefaults => '既定に戻す';

  @override
  String get settings_shortcutPressKeys => '新しいキーの組み合わせを押してください…';

  @override
  String get settings_shortcutDuplicate => 'そのキーは既に他の操作に割り当てられています';

  @override
  String get settings_shortcutNeedsModifier =>
      'ショートカットには修飾キー（Ctrl/Cmd/Alt）が必要です';

  @override
  String get shortcutAction_search => '検索';

  @override
  String get shortcutAction_bookmark => 'しおり';

  @override
  String get shortcutAction_ttsToggle => '読み上げ 再生/一時停止';

  @override
  String get shortcutAction_toggleFileBrowser => 'ファイル一覧の表示切替';

  @override
  String get common_saveButton => '保存';

  @override
  String get fileBrowser_referenceSourcesMenuItem => '参照元の設定...';

  @override
  String referenceSources_dialogTitle(String title) {
    return '参照元の設定: 『$title』';
  }

  @override
  String get referenceSources_directSection => '直接の参照元';

  @override
  String get referenceSources_inheritedSection => '祖先から含まれるもの';

  @override
  String get referenceSources_childrenSection => 'この作品を参照している作品';

  @override
  String referenceSources_via(String title) {
    return '$title 経由';
  }

  @override
  String get referenceSources_addButton => '参照元を追加';

  @override
  String get referenceSources_removeTooltip => '外す';

  @override
  String get referenceSources_webCollection => 'Webコレクション';

  @override
  String get referenceSources_none => 'なし';

  @override
  String get referenceSources_saveFailed =>
      '参照元を保存できませんでした。関係が循環していないか確認してください。';

  @override
  String get referenceSources_pickerTitle => '参照元を選択';

  @override
  String get referenceSources_searchHint => 'タイトルで検索';

  @override
  String get referenceSources_noCandidates => '候補がありません';

  @override
  String get referenceSources_loadFailed => '参照元を読み込めませんでした。';

  @override
  String referenceSources_quotedTitle(String title) {
    return '『$title』';
  }

  @override
  String get referenceSources_listSeparator => '、';

  @override
  String get syncPrompt_title => '他の端末で読んだ位置があります';

  @override
  String syncPrompt_message(String device, int episode, String readAt) {
    return '$device で $episode 話を読んでいました（$readAt）。その位置に移動しますか？';
  }

  @override
  String get syncPrompt_move => '移動する';

  @override
  String get syncPrompt_stay => 'このまま';

  @override
  String get syncSettings_tab => '同期';

  @override
  String get syncSettings_title => '読書進捗の同期';

  @override
  String get syncSettings_description => 'Google ドライブを使って、読んでいる位置を他の端末と共有します。';

  @override
  String get syncSettings_signIn => 'Google でログイン';

  @override
  String get syncSettings_signingIn => 'ブラウザでログインを完了してください…';

  @override
  String syncSettings_signedInAs(String email) {
    return '$email でログイン中';
  }

  @override
  String get syncSettings_syncNow => '今すぐ同期';

  @override
  String get syncSettings_syncing => '同期中…';

  @override
  String syncSettings_lastSynced(String time) {
    return '最後の同期: $time';
  }

  @override
  String get syncSettings_neverSynced => 'まだ同期していません';

  @override
  String syncSettings_lastError(String message) {
    return '前回の同期に失敗しました: $message';
  }

  @override
  String get syncSettings_signOut => 'ログアウト';

  @override
  String syncSettings_needsReauth(String email) {
    return '$email のログインの有効期限が切れました。もう一度ログインしてください。';
  }

  @override
  String get syncSettings_signInAgain => 'もう一度ログイン';

  @override
  String get updateCheck_title => '新着チェック';

  @override
  String updateCheck_newWorks(int count) {
    return '新着のある作品: $count作';
  }

  @override
  String updateCheck_failedWorks(int count) {
    return '確認できなかった作品: $count作';
  }

  @override
  String get updateCheck_noNewEpisodes => '新着はありません';

  @override
  String get updateCheck_cancelledMessage => '新着チェックを中断しました';

  @override
  String get updateCheck_newBadge => '新着';

  @override
  String get ttsDrive_menuItem => '読み上げ音声の受け渡し';

  @override
  String get ttsDrive_screenTitle => '読み上げ音声の受け渡し';

  @override
  String get ttsDrive_needsReauth =>
      'Google アカウントへの再ログインが必要です。設定の同期タブからログインし直してください。';

  @override
  String get ttsDrive_empty => 'この小説の読み上げ音声は、この端末にもドライブにもありません。';

  @override
  String ttsDrive_loadFailed(String error) {
    return '読み込めませんでした: $error';
  }

  @override
  String get ttsDrive_retry => '再試行';

  @override
  String get ttsDrive_close => '閉じる';

  @override
  String ttsDrive_episode(int episode) {
    return '第$episode話';
  }

  @override
  String get ttsDrive_stateSame => '同じ';

  @override
  String get ttsDrive_stateLocalChanged => 'この端末で変更';

  @override
  String get ttsDrive_stateDriveChanged => 'ドライブで変更';

  @override
  String get ttsDrive_stateBothChanged => '両方で変更';

  @override
  String get ttsDrive_stateTextDiffers => '本文が違う';

  @override
  String get ttsDrive_stateLocalOnly => 'この端末のみ';

  @override
  String get ttsDrive_stateDriveOnly => 'ドライブのみ';

  @override
  String ttsDrive_writtenBy(String device, String time) {
    return 'ドライブ: $device・$time';
  }

  @override
  String ttsDrive_missingVoices(String names) {
    return '参照音声 $names がこの端末にありません';
  }

  @override
  String get ttsDrive_noteInUse => '再生中・生成中のため操作できません';

  @override
  String get ttsDrive_noteNoLocalText => 'この端末に本文がないため読み出せません。小説を更新して話を揃えてください';

  @override
  String get ttsDrive_noteTextDiffers => 'この端末とドライブで本文が違うため読み出せません';

  @override
  String get ttsDrive_noteStaleAudio => '音声が今の本文と合っていないため書き込めません';

  @override
  String get ttsDrive_noteNewerFormat => '新しい版のアプリで書き込まれているため読み出せません';

  @override
  String get ttsDrive_pushAll => 'すべて書き込む';

  @override
  String get ttsDrive_pullAll => 'すべて読み出す';

  @override
  String get ttsDrive_pushSelected => '選んだ話を書き込む';

  @override
  String get ttsDrive_pullSelected => '選んだ話を読み出す';

  @override
  String get ttsDrive_deleteSelected => '選んだ話をドライブから削除';

  @override
  String get ttsDrive_confirmPushTitle => 'ドライブの版を上書きしますか？';

  @override
  String get ttsDrive_confirmPullTitle => 'この端末の版を上書きしますか？';

  @override
  String get ttsDrive_confirmPushBody =>
      '次の話のドライブの版は、この端末が前回やりとりした後に書き込まれています。';

  @override
  String get ttsDrive_confirmPullBody => '次の話は、この端末が前回やりとりした後にこの端末で変更されています。';

  @override
  String ttsDrive_confirmEntry(int episode, String device, String time) {
    return '第$episode話（ドライブ: $device・$time）';
  }

  @override
  String get ttsDrive_confirmOverwrite => '上書きする';

  @override
  String ttsDrive_confirmSkip(int count) {
    return 'この$count話を除いて続ける';
  }

  @override
  String get ttsDrive_abort => '取りやめる';

  @override
  String get ttsDrive_deleteTitle => 'ドライブから削除しますか？';

  @override
  String ttsDrive_deleteEpisodesBody(int count) {
    return '選んだ$count話の音声をドライブから削除します。この端末の音声は消えません。';
  }

  @override
  String ttsDrive_deleteNovelBody(String title) {
    return '「$title」の音声をすべてドライブから削除します。この端末の音声は消えません。';
  }

  @override
  String get ttsDrive_delete => '削除';

  @override
  String ttsDrive_progressEpisodes(int done, int total) {
    return '$done / $total 話';
  }

  @override
  String ttsDrive_progressFiles(int done, int total) {
    return 'ファイル $done / $total';
  }

  @override
  String get ttsDrive_cancel => 'キャンセル';

  @override
  String ttsDrive_resultDone(int count) {
    return '$count話を転送しました';
  }

  @override
  String ttsDrive_resultSkippedInUse(int count) {
    return '$count話は再生中・生成中のため飛ばしました';
  }

  @override
  String ttsDrive_resultSkippedNotAllowed(int count) {
    return '$count話は今の状態では操作できないため飛ばしました';
  }

  @override
  String get ttsDrive_resultCancelled => 'キャンセルしました。途中の話は操作前のままです。';

  @override
  String ttsDrive_resultFailed(int episode, String reason) {
    return '第$episode話で失敗しました: $reason';
  }

  @override
  String get ttsDrive_resultDeleted => 'ドライブから削除しました';

  @override
  String get ttsDrive_errorIncomplete => 'ドライブの版が不完全です。書き込んだ端末から書き込み直してください。';

  @override
  String get ttsDrive_errorReauth => '再ログインが必要です。設定の同期タブからログインし直してください。';

  @override
  String get ttsDrive_errorAudio => 'この端末では音声を MP3 に変換できません（LAME ライブラリがありません）。';

  @override
  String get ttsDrive_manageAudio => '音声の管理';

  @override
  String get ttsDrive_libraryTitle => 'ドライブの読み上げ音声';

  @override
  String ttsDrive_libraryTotal(String size) {
    return '合計 $size';
  }

  @override
  String ttsDrive_libraryNovel(int count, String size) {
    return '$count話・$size';
  }

  @override
  String get ttsDrive_libraryNotHere => 'この端末にありません';

  @override
  String get ttsDrive_libraryEmpty => 'ドライブに読み上げ音声はありません。';

  @override
  String get ttsDrive_libraryOpen => '開く';

  @override
  String get ttsDrive_libraryDelete => 'ドライブから削除';

  @override
  String get ttsBulk_menuItem => '読み上げ音声の一括生成';

  @override
  String get ttsBulk_empty => 'この小説には話がありません。';

  @override
  String ttsBulk_loadFailed(String error) {
    return '読み込めませんでした: $error';
  }

  @override
  String get ttsBulk_stateNone => '未生成';

  @override
  String ttsBulk_statePartial(int done, int total) {
    return '一部のみ $done/$total';
  }

  @override
  String get ttsBulk_stateCompleted => '完了';

  @override
  String get ttsBulk_stateTextDiffers => '本文が違う';

  @override
  String get ttsBulk_countLabel => '話数';

  @override
  String get ttsBulk_selectFromCurrent => '今読んでいる話から選ぶ';

  @override
  String get ttsBulk_selectAllPending => '未生成をすべて選ぶ';

  @override
  String get ttsBulk_clearSelection => '選択を解除';

  @override
  String ttsBulk_start(int count) {
    return '$count 話を生成';
  }

  @override
  String ttsBulk_progressEpisode(int current, int total, String name) {
    return '$current / $total 話: $name';
  }

  @override
  String ttsBulk_progressSentence(int current, int total) {
    return '$current / $total 文';
  }

  @override
  String get ttsBulk_loadingModel => 'モデルを読み込み中…';

  @override
  String get ttsBulk_cancel => '中断';

  @override
  String get ttsBulk_cancelling => '中断しています…';

  @override
  String get ttsBulk_close => '閉じる';

  @override
  String ttsBulk_resultDone(int count) {
    return '$count 話の生成が終わりました。';
  }

  @override
  String get ttsBulk_resultCancelled => '中断しました。生成済みの文は残っています。';

  @override
  String ttsBulk_resultFailures(int count) {
    return '$count 話は途中で失敗しました。もう一度選ぶと続きから生成します。';
  }

  @override
  String get ttsBulk_resultStopped => '続けられないため停止しました。';

  @override
  String ttsBulk_failureEntry(String name, String reason) {
    return '$name: $reason';
  }

  @override
  String get ttsBulk_reasonUnknown => '理由は不明です';

  @override
  String get ttsBulk_reasonTextChanged => '選んだ後に本文が変わりました';

  @override
  String get ttsBulk_blockSpeaking => '読み上げを停止してから開始してください。';

  @override
  String get ttsBulk_rebuildTitle => '本文が変わった話を作り直しますか？';

  @override
  String get ttsBulk_rebuildBody =>
      '次の話は、音声を作った後に本文が変わっています。作り直すと、古い音声と文ごとの編集内容（読み・スキップ・メモ・参照音声）は失われます。';

  @override
  String get ttsBulk_rebuildConfirm => '作り直す';

  @override
  String get ttsBulk_abort => '取りやめる';

  @override
  String get ttsBulk_closeTitle => '生成を中断しますか？';

  @override
  String get ttsBulk_closeBody => '生成済みの文は残ります。';

  @override
  String get ttsBulk_closeConfirm => '中断して閉じる';

  @override
  String get ttsBulk_keepGoing => '生成を続ける';

  @override
  String get settings_ttsContinuousPlayback => '次の話を続けて再生';

  @override
  String get settings_ttsContinuousPlaybackDescription =>
      '話の終わりまで再生したら、音声がすべて揃っている次の話へ進みます。';

  @override
  String tts_nextEpisodeIncomplete(String episode) {
    return '「$episode」の音声が揃っていないため、読み上げを終了しました。';
  }
}
