import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ja.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ja'),
    Locale('zh'),
  ];

  /// No description provided for @common_closeButton.
  ///
  /// In ja, this message translates to:
  /// **'閉じる'**
  String get common_closeButton;

  /// No description provided for @common_cancelButton.
  ///
  /// In ja, this message translates to:
  /// **'キャンセル'**
  String get common_cancelButton;

  /// No description provided for @common_changeButton.
  ///
  /// In ja, this message translates to:
  /// **'変更'**
  String get common_changeButton;

  /// No description provided for @common_deleteButton.
  ///
  /// In ja, this message translates to:
  /// **'削除'**
  String get common_deleteButton;

  /// No description provided for @common_errorPrefix.
  ///
  /// In ja, this message translates to:
  /// **'エラー: {message}'**
  String common_errorPrefix(String message);

  /// No description provided for @common_fileDuplicateError.
  ///
  /// In ja, this message translates to:
  /// **'同名のファイルが既に存在します'**
  String get common_fileDuplicateError;

  /// No description provided for @common_fileNameLabel.
  ///
  /// In ja, this message translates to:
  /// **'ファイル名'**
  String get common_fileNameLabel;

  /// No description provided for @common_unknownError.
  ///
  /// In ja, this message translates to:
  /// **'不明なエラー'**
  String get common_unknownError;

  /// Snackbar action that opens the failure detail dialog
  ///
  /// In ja, this message translates to:
  /// **'詳細'**
  String get failure_detailsAction;

  /// Title of the failure detail dialog
  ///
  /// In ja, this message translates to:
  /// **'エラーの詳細'**
  String get failure_detailTitle;

  /// Button that copies the whole failure report to the clipboard
  ///
  /// In ja, this message translates to:
  /// **'コピー'**
  String get failure_copyButton;

  /// No description provided for @settings_title.
  ///
  /// In ja, this message translates to:
  /// **'設定'**
  String get settings_title;

  /// No description provided for @settings_generalTabLabel.
  ///
  /// In ja, this message translates to:
  /// **'一般'**
  String get settings_generalTabLabel;

  /// No description provided for @settings_ttsTabLabel.
  ///
  /// In ja, this message translates to:
  /// **'読み上げ'**
  String get settings_ttsTabLabel;

  /// No description provided for @settings_verticalDisplayTitle.
  ///
  /// In ja, this message translates to:
  /// **'縦書き表示'**
  String get settings_verticalDisplayTitle;

  /// No description provided for @settings_verticalDisplayVertical.
  ///
  /// In ja, this message translates to:
  /// **'縦書き'**
  String get settings_verticalDisplayVertical;

  /// No description provided for @settings_verticalDisplayHorizontal.
  ///
  /// In ja, this message translates to:
  /// **'横書き'**
  String get settings_verticalDisplayHorizontal;

  /// No description provided for @settings_darkModeTitle.
  ///
  /// In ja, this message translates to:
  /// **'ダークモード'**
  String get settings_darkModeTitle;

  /// No description provided for @settings_darkModeDark.
  ///
  /// In ja, this message translates to:
  /// **'ダーク'**
  String get settings_darkModeDark;

  /// No description provided for @settings_darkModeLight.
  ///
  /// In ja, this message translates to:
  /// **'ライト'**
  String get settings_darkModeLight;

  /// No description provided for @settings_fontSizeTitle.
  ///
  /// In ja, this message translates to:
  /// **'フォントサイズ'**
  String get settings_fontSizeTitle;

  /// No description provided for @settings_fontFamilyTitle.
  ///
  /// In ja, this message translates to:
  /// **'フォント種別'**
  String get settings_fontFamilyTitle;

  /// No description provided for @settings_columnSpacingTitle.
  ///
  /// In ja, this message translates to:
  /// **'列間隔'**
  String get settings_columnSpacingTitle;

  /// No description provided for @settings_llmProviderTitle.
  ///
  /// In ja, this message translates to:
  /// **'LLMプロバイダ'**
  String get settings_llmProviderTitle;

  /// No description provided for @settings_llmProviderNone.
  ///
  /// In ja, this message translates to:
  /// **'未設定'**
  String get settings_llmProviderNone;

  /// No description provided for @settings_llmProviderOpenai.
  ///
  /// In ja, this message translates to:
  /// **'OpenAI互換API'**
  String get settings_llmProviderOpenai;

  /// No description provided for @settings_llmProviderOllama.
  ///
  /// In ja, this message translates to:
  /// **'Ollama'**
  String get settings_llmProviderOllama;

  /// No description provided for @settings_llmProviderAppleOnDevice.
  ///
  /// In ja, this message translates to:
  /// **'オンデバイス (Apple)'**
  String get settings_llmProviderAppleOnDevice;

  /// No description provided for @settings_llmOnDeviceUnavailableDeviceNotEligible.
  ///
  /// In ja, this message translates to:
  /// **'この端末はオンデバイスのAIモデルに対応していません。'**
  String get settings_llmOnDeviceUnavailableDeviceNotEligible;

  /// No description provided for @settings_llmOnDeviceUnavailableIntelligenceOff.
  ///
  /// In ja, this message translates to:
  /// **'Apple Intelligence が無効です。システム設定で有効にすると選べるようになります。'**
  String get settings_llmOnDeviceUnavailableIntelligenceOff;

  /// No description provided for @settings_llmOnDeviceUnavailableModelNotReady.
  ///
  /// In ja, this message translates to:
  /// **'AIモデルの準備中です。しばらく待つと選べるようになります。'**
  String get settings_llmOnDeviceUnavailableModelNotReady;

  /// No description provided for @settings_llmOnDeviceUnavailableUnknown.
  ///
  /// In ja, this message translates to:
  /// **'オンデバイスのAIモデルは現在利用できません。'**
  String get settings_llmOnDeviceUnavailableUnknown;

  /// No description provided for @settings_endpointUrlLabel.
  ///
  /// In ja, this message translates to:
  /// **'エンドポイントURL'**
  String get settings_endpointUrlLabel;

  /// No description provided for @settings_apiKeyLabel.
  ///
  /// In ja, this message translates to:
  /// **'APIキー'**
  String get settings_apiKeyLabel;

  /// No description provided for @settings_modelNameLabel.
  ///
  /// In ja, this message translates to:
  /// **'モデル名'**
  String get settings_modelNameLabel;

  /// No description provided for @settings_modelDataDownload.
  ///
  /// In ja, this message translates to:
  /// **'モデルデータダウンロード'**
  String get settings_modelDataDownload;

  /// No description provided for @settings_modelDownloadCompleted.
  ///
  /// In ja, this message translates to:
  /// **'モデルダウンロード済み'**
  String get settings_modelDownloadCompleted;

  /// No description provided for @settings_retryButton.
  ///
  /// In ja, this message translates to:
  /// **'再試行'**
  String get settings_retryButton;

  /// No description provided for @settings_ttsEngine.
  ///
  /// In ja, this message translates to:
  /// **'TTSエンジン'**
  String get settings_ttsEngine;

  /// No description provided for @settings_modelLabel.
  ///
  /// In ja, this message translates to:
  /// **'モデル'**
  String get settings_modelLabel;

  /// No description provided for @settings_piperDownloaded.
  ///
  /// In ja, this message translates to:
  /// **'ダウンロード済み'**
  String get settings_piperDownloaded;

  /// No description provided for @settings_piperLengthScale.
  ///
  /// In ja, this message translates to:
  /// **'速度 (lengthScale)'**
  String get settings_piperLengthScale;

  /// No description provided for @settings_piperNoiseScale.
  ///
  /// In ja, this message translates to:
  /// **'抑揚 (noiseScale)'**
  String get settings_piperNoiseScale;

  /// No description provided for @settings_piperNoiseW.
  ///
  /// In ja, this message translates to:
  /// **'ノイズ (noiseW)'**
  String get settings_piperNoiseW;

  /// No description provided for @settings_irodoriDownloaded.
  ///
  /// In ja, this message translates to:
  /// **'ダウンロード済み'**
  String get settings_irodoriDownloaded;

  /// No description provided for @settings_irodoriSpeakerGuidanceScale.
  ///
  /// In ja, this message translates to:
  /// **'話者ガイダンス強度 (speaker_guidance_scale)'**
  String get settings_irodoriSpeakerGuidanceScale;

  /// No description provided for @settings_irodoriCaptionGuidanceScale.
  ///
  /// In ja, this message translates to:
  /// **'キャプションガイダンス強度 (caption_guidance_scale)'**
  String get settings_irodoriCaptionGuidanceScale;

  /// No description provided for @settings_irodoriModelVariant.
  ///
  /// In ja, this message translates to:
  /// **'モデルバージョン'**
  String get settings_irodoriModelVariant;

  /// No description provided for @settings_irodoriVariantNoGuidance.
  ///
  /// In ja, this message translates to:
  /// **'このモデルはガイダンスと推論ステップ数を自身で扱うため、調整する項目はありません。'**
  String get settings_irodoriVariantNoGuidance;

  /// No description provided for @settings_irodoriVariantSlowOnDevice.
  ///
  /// In ja, this message translates to:
  /// **'この端末では v5 の生成に時間がかかり、文ごとの待ち時間が音声の長さの2〜3倍になります。下の推論ステップ数を減らすと速くなります。'**
  String get settings_irodoriVariantSlowOnDevice;

  /// No description provided for @settings_irodoriVariantNoCaption.
  ///
  /// In ja, this message translates to:
  /// **'選択中のモデルはキャプション非対応です。セグメントのメモは合成に反映されません。'**
  String get settings_irodoriVariantNoCaption;

  /// No description provided for @settings_irodoriLegacyAssetsFound.
  ///
  /// In ja, this message translates to:
  /// **'旧形式のモデルデータが残っています'**
  String get settings_irodoriLegacyAssetsFound;

  /// No description provided for @settings_irodoriLegacyAssetsDelete.
  ///
  /// In ja, this message translates to:
  /// **'削除して容量を解放'**
  String get settings_irodoriLegacyAssetsDelete;

  /// No description provided for @settings_irodoriLegacyAssetsConfirm.
  ///
  /// In ja, this message translates to:
  /// **'旧形式のモデルデータを削除します。この操作は取り消せません。'**
  String get settings_irodoriLegacyAssetsConfirm;

  /// No description provided for @settings_irodoriNumInferenceSteps.
  ///
  /// In ja, this message translates to:
  /// **'推論ステップ数 (num_inference_steps)'**
  String get settings_irodoriNumInferenceSteps;

  /// No description provided for @settings_voiceModelTitle.
  ///
  /// In ja, this message translates to:
  /// **'音声モデル'**
  String get settings_voiceModelTitle;

  /// No description provided for @settings_voiceModelSmall.
  ///
  /// In ja, this message translates to:
  /// **'高速 (0.6B)'**
  String get settings_voiceModelSmall;

  /// No description provided for @settings_voiceModelLarge.
  ///
  /// In ja, this message translates to:
  /// **'高精度 (1.7B)'**
  String get settings_voiceModelLarge;

  /// No description provided for @settings_ttsLanguageLabel.
  ///
  /// In ja, this message translates to:
  /// **'読み上げ言語'**
  String get settings_ttsLanguageLabel;

  /// No description provided for @settings_referenceAudioLabel.
  ///
  /// In ja, this message translates to:
  /// **'リファレンス音声ファイル'**
  String get settings_referenceAudioLabel;

  /// No description provided for @settings_voicesPlacementHint.
  ///
  /// In ja, this message translates to:
  /// **'voicesフォルダに音声ファイルを配置してください'**
  String get settings_voicesPlacementHint;

  /// No description provided for @settings_referenceAudioNone.
  ///
  /// In ja, this message translates to:
  /// **'なし（デフォルト音声）'**
  String get settings_referenceAudioNone;

  /// No description provided for @settings_renameFileTooltip.
  ///
  /// In ja, this message translates to:
  /// **'ファイル名を変更'**
  String get settings_renameFileTooltip;

  /// No description provided for @settings_addVoiceFilesTooltip.
  ///
  /// In ja, this message translates to:
  /// **'音声ファイルを追加'**
  String get settings_addVoiceFilesTooltip;

  /// No description provided for @settings_recordVoiceTooltip.
  ///
  /// In ja, this message translates to:
  /// **'音声を録音'**
  String get settings_recordVoiceTooltip;

  /// No description provided for @settings_refreshFileListTooltip.
  ///
  /// In ja, this message translates to:
  /// **'ファイル一覧を更新'**
  String get settings_refreshFileListTooltip;

  /// No description provided for @settings_openVoicesFolderTooltip.
  ///
  /// In ja, this message translates to:
  /// **'voicesフォルダを開く'**
  String get settings_openVoicesFolderTooltip;

  /// No description provided for @settings_cleanVoiceTooltip.
  ///
  /// In ja, this message translates to:
  /// **'参照音声を整音'**
  String get settings_cleanVoiceTooltip;

  /// No description provided for @voiceCleanup_title.
  ///
  /// In ja, this message translates to:
  /// **'参照音声の整音: {fileName}'**
  String voiceCleanup_title(String fileName);

  /// No description provided for @voiceCleanup_reduceNoise.
  ///
  /// In ja, this message translates to:
  /// **'定常ノイズを除去'**
  String get voiceCleanup_reduceNoise;

  /// No description provided for @voiceCleanup_strengthLabel.
  ///
  /// In ja, this message translates to:
  /// **'強さ'**
  String get voiceCleanup_strengthLabel;

  /// No description provided for @voiceCleanup_strengthWeak.
  ///
  /// In ja, this message translates to:
  /// **'弱'**
  String get voiceCleanup_strengthWeak;

  /// No description provided for @voiceCleanup_strengthMedium.
  ///
  /// In ja, this message translates to:
  /// **'中'**
  String get voiceCleanup_strengthMedium;

  /// No description provided for @voiceCleanup_strengthStrong.
  ///
  /// In ja, this message translates to:
  /// **'強'**
  String get voiceCleanup_strengthStrong;

  /// No description provided for @voiceCleanup_removeClicks.
  ///
  /// In ja, this message translates to:
  /// **'口の音（クリック）を除去'**
  String get voiceCleanup_removeClicks;

  /// No description provided for @voiceCleanup_trimSilence.
  ///
  /// In ja, this message translates to:
  /// **'前後の無音をトリム'**
  String get voiceCleanup_trimSilence;

  /// No description provided for @voiceCleanup_processButton.
  ///
  /// In ja, this message translates to:
  /// **'整音する'**
  String get voiceCleanup_processButton;

  /// No description provided for @voiceCleanup_processing.
  ///
  /// In ja, this message translates to:
  /// **'整音中...'**
  String get voiceCleanup_processing;

  /// No description provided for @voiceCleanup_pauseNoise.
  ///
  /// In ja, this message translates to:
  /// **'間のノイズ: {before} dB → {after} dB'**
  String voiceCleanup_pauseNoise(String before, String after);

  /// No description provided for @voiceCleanup_noiseNotEstimated.
  ///
  /// In ja, this message translates to:
  /// **'間のノイズ: 推定できませんでした（静かな部分が見つからないため、ノイズ除去は行っていません）'**
  String get voiceCleanup_noiseNotEstimated;

  /// No description provided for @voiceCleanup_clicksRemoved.
  ///
  /// In ja, this message translates to:
  /// **'除去したクリック: {count} 個'**
  String voiceCleanup_clicksRemoved(int count);

  /// No description provided for @voiceCleanup_length.
  ///
  /// In ja, this message translates to:
  /// **'長さ: {before} 秒 → {after} 秒'**
  String voiceCleanup_length(String before, String after);

  /// No description provided for @voiceCleanup_playOriginal.
  ///
  /// In ja, this message translates to:
  /// **'元の音声'**
  String get voiceCleanup_playOriginal;

  /// No description provided for @voiceCleanup_playProcessed.
  ///
  /// In ja, this message translates to:
  /// **'整音後'**
  String get voiceCleanup_playProcessed;

  /// No description provided for @voiceCleanup_stopPlayback.
  ///
  /// In ja, this message translates to:
  /// **'停止'**
  String get voiceCleanup_stopPlayback;

  /// No description provided for @voiceCleanup_optionsChanged.
  ///
  /// In ja, this message translates to:
  /// **'設定が変わりました。もう一度「整音する」を押してください'**
  String get voiceCleanup_optionsChanged;

  /// No description provided for @voiceCleanup_saveNameLabel.
  ///
  /// In ja, this message translates to:
  /// **'保存名'**
  String get voiceCleanup_saveNameLabel;

  /// No description provided for @voiceCleanup_errorUnsupported.
  ///
  /// In ja, this message translates to:
  /// **'{fileName} は整音できません: {reason}'**
  String voiceCleanup_errorUnsupported(String fileName, String reason);

  /// No description provided for @voiceCleanup_errorMp3Unavailable.
  ///
  /// In ja, this message translates to:
  /// **'このビルドでは MP3 をデコードできないため、{fileName} は整音できません'**
  String voiceCleanup_errorMp3Unavailable(String fileName);

  /// No description provided for @voiceCleanup_errorUnreadable.
  ///
  /// In ja, this message translates to:
  /// **'{fileName} を読み込めませんでした: {reason}'**
  String voiceCleanup_errorUnreadable(String fileName, String reason);

  /// No description provided for @settings_dragAudioFilesHere.
  ///
  /// In ja, this message translates to:
  /// **'音声ファイルをここにドロップ'**
  String get settings_dragAudioFilesHere;

  /// No description provided for @settings_selectLibraryFirst.
  ///
  /// In ja, this message translates to:
  /// **'先にライブラリを選択してください'**
  String get settings_selectLibraryFirst;

  /// No description provided for @settings_fileOperationError.
  ///
  /// In ja, this message translates to:
  /// **'ファイル操作エラー: {message}'**
  String settings_fileOperationError(String message);

  /// No description provided for @settings_modelListFetching.
  ///
  /// In ja, this message translates to:
  /// **'モデル一覧を取得中...'**
  String get settings_modelListFetching;

  /// No description provided for @settings_modelListFetchError.
  ///
  /// In ja, this message translates to:
  /// **'モデル一覧の取得エラー: {message}'**
  String settings_modelListFetchError(String message);

  /// No description provided for @settings_selectModelHint.
  ///
  /// In ja, this message translates to:
  /// **'モデルを選択'**
  String get settings_selectModelHint;

  /// No description provided for @settings_renameFileTitle.
  ///
  /// In ja, this message translates to:
  /// **'ファイル名の変更'**
  String get settings_renameFileTitle;

  /// No description provided for @settings_languageTitle.
  ///
  /// In ja, this message translates to:
  /// **'言語'**
  String get settings_languageTitle;

  /// No description provided for @voiceRecording_title.
  ///
  /// In ja, this message translates to:
  /// **'音声録音'**
  String get voiceRecording_title;

  /// No description provided for @voiceRecording_micAccessDenied.
  ///
  /// In ja, this message translates to:
  /// **'マイクへのアクセスが許可されていません'**
  String get voiceRecording_micAccessDenied;

  /// No description provided for @voiceRecording_startRecordingFailed.
  ///
  /// In ja, this message translates to:
  /// **'録音の開始に失敗しました: {message}'**
  String voiceRecording_startRecordingFailed(String message);

  /// No description provided for @voiceRecording_stopRecordingFailed.
  ///
  /// In ja, this message translates to:
  /// **'録音の停止に失敗しました: {message}'**
  String voiceRecording_stopRecordingFailed(String message);

  /// No description provided for @voiceRecording_saveFailed.
  ///
  /// In ja, this message translates to:
  /// **'保存に失敗しました: {message}'**
  String voiceRecording_saveFailed(String message);

  /// No description provided for @voiceRecording_discardTitle.
  ///
  /// In ja, this message translates to:
  /// **'録音の破棄'**
  String get voiceRecording_discardTitle;

  /// No description provided for @voiceRecording_discardConfirmation.
  ///
  /// In ja, this message translates to:
  /// **'録音中です。録音を破棄してダイアログを閉じますか？'**
  String get voiceRecording_discardConfirmation;

  /// No description provided for @voiceRecording_discardButton.
  ///
  /// In ja, this message translates to:
  /// **'破棄'**
  String get voiceRecording_discardButton;

  /// No description provided for @voiceRecording_recording.
  ///
  /// In ja, this message translates to:
  /// **'録音中...'**
  String get voiceRecording_recording;

  /// No description provided for @voiceRecording_startInstructions.
  ///
  /// In ja, this message translates to:
  /// **'録音ボタンを押して録音を開始してください'**
  String get voiceRecording_startInstructions;

  /// No description provided for @voiceRecording_startButton.
  ///
  /// In ja, this message translates to:
  /// **'録音開始'**
  String get voiceRecording_startButton;

  /// No description provided for @voiceRecording_stopButton.
  ///
  /// In ja, this message translates to:
  /// **'停止'**
  String get voiceRecording_stopButton;

  /// No description provided for @voiceRecording_invalidCharsError.
  ///
  /// In ja, this message translates to:
  /// **'使用できない文字が含まれています'**
  String get voiceRecording_invalidCharsError;

  /// No description provided for @voiceRecording_enterFileNameTitle.
  ///
  /// In ja, this message translates to:
  /// **'ファイル名の入力'**
  String get voiceRecording_enterFileNameTitle;

  /// No description provided for @voiceRecording_saveButton.
  ///
  /// In ja, this message translates to:
  /// **'保存'**
  String get voiceRecording_saveButton;

  /// No description provided for @fileBrowser_selectFolderPrompt.
  ///
  /// In ja, this message translates to:
  /// **'フォルダを選択してください'**
  String get fileBrowser_selectFolderPrompt;

  /// No description provided for @fileBrowser_goToParentFolder.
  ///
  /// In ja, this message translates to:
  /// **'親フォルダへ'**
  String get fileBrowser_goToParentFolder;

  /// No description provided for @fileBrowser_noFilesFound.
  ///
  /// In ja, this message translates to:
  /// **'テキストファイルが見つかりません'**
  String get fileBrowser_noFilesFound;

  /// No description provided for @fileBrowser_refreshMenuItem.
  ///
  /// In ja, this message translates to:
  /// **'更新'**
  String get fileBrowser_refreshMenuItem;

  /// No description provided for @fileBrowser_renameMenuItem.
  ///
  /// In ja, this message translates to:
  /// **'タイトル変更'**
  String get fileBrowser_renameMenuItem;

  /// No description provided for @fileBrowser_deleteMenuItem.
  ///
  /// In ja, this message translates to:
  /// **'削除'**
  String get fileBrowser_deleteMenuItem;

  /// No description provided for @fileBrowser_moveMenuItem.
  ///
  /// In ja, this message translates to:
  /// **'移動'**
  String get fileBrowser_moveMenuItem;

  /// No description provided for @fileBrowser_renameFolderMenuItem.
  ///
  /// In ja, this message translates to:
  /// **'フォルダ名変更'**
  String get fileBrowser_renameFolderMenuItem;

  /// No description provided for @fileBrowser_newFolderTooltip.
  ///
  /// In ja, this message translates to:
  /// **'新規フォルダ'**
  String get fileBrowser_newFolderTooltip;

  /// No description provided for @fileBrowser_downloadTooltip.
  ///
  /// In ja, this message translates to:
  /// **'小説ダウンロード'**
  String get fileBrowser_downloadTooltip;

  /// No description provided for @fileBrowser_newFolderTitle.
  ///
  /// In ja, this message translates to:
  /// **'新規フォルダ'**
  String get fileBrowser_newFolderTitle;

  /// No description provided for @fileBrowser_folderNameLabel.
  ///
  /// In ja, this message translates to:
  /// **'フォルダ名'**
  String get fileBrowser_folderNameLabel;

  /// No description provided for @fileBrowser_createButton.
  ///
  /// In ja, this message translates to:
  /// **'作成'**
  String get fileBrowser_createButton;

  /// No description provided for @fileBrowser_renameFolderTitle.
  ///
  /// In ja, this message translates to:
  /// **'フォルダ名を変更'**
  String get fileBrowser_renameFolderTitle;

  /// No description provided for @fileBrowser_moveDialogTitle.
  ///
  /// In ja, this message translates to:
  /// **'移動先を選択'**
  String get fileBrowser_moveDialogTitle;

  /// No description provided for @fileBrowser_moveLibraryRoot.
  ///
  /// In ja, this message translates to:
  /// **'ライブラリ（最上位）'**
  String get fileBrowser_moveLibraryRoot;

  /// No description provided for @fileBrowser_deleteFolderTitle.
  ///
  /// In ja, this message translates to:
  /// **'フォルダを削除'**
  String get fileBrowser_deleteFolderTitle;

  /// No description provided for @fileBrowser_deleteFolderConfirmation.
  ///
  /// In ja, this message translates to:
  /// **'フォルダ「{name}」を削除しますか？'**
  String fileBrowser_deleteFolderConfirmation(String name);

  /// No description provided for @fileBrowser_errorInvalidName.
  ///
  /// In ja, this message translates to:
  /// **'フォルダ名に使用できない文字が含まれています'**
  String get fileBrowser_errorInvalidName;

  /// No description provided for @fileBrowser_errorNameCollision.
  ///
  /// In ja, this message translates to:
  /// **'同名のフォルダが既に存在します'**
  String get fileBrowser_errorNameCollision;

  /// No description provided for @fileBrowser_errorFolderNotEmpty.
  ///
  /// In ja, this message translates to:
  /// **'フォルダが空ではないため削除できません'**
  String get fileBrowser_errorFolderNotEmpty;

  /// No description provided for @fileBrowser_errorMoveIntoSelf.
  ///
  /// In ja, this message translates to:
  /// **'フォルダを自分自身またはその中へは移動できません'**
  String get fileBrowser_errorMoveIntoSelf;

  /// No description provided for @fileBrowser_createFolderFailed.
  ///
  /// In ja, this message translates to:
  /// **'フォルダの作成に失敗しました: {message}'**
  String fileBrowser_createFolderFailed(String message);

  /// No description provided for @fileBrowser_renameFolderFailed.
  ///
  /// In ja, this message translates to:
  /// **'フォルダ名の変更に失敗しました: {message}'**
  String fileBrowser_renameFolderFailed(String message);

  /// No description provided for @fileBrowser_moveFailed.
  ///
  /// In ja, this message translates to:
  /// **'移動に失敗しました: {message}'**
  String fileBrowser_moveFailed(String message);

  /// No description provided for @fileBrowser_downloadInProgressWarning.
  ///
  /// In ja, this message translates to:
  /// **'ダウンロード中です。完了後に再度お試しください'**
  String get fileBrowser_downloadInProgressWarning;

  /// No description provided for @fileBrowser_renameFailed.
  ///
  /// In ja, this message translates to:
  /// **'タイトル変更に失敗しました: {message}'**
  String fileBrowser_renameFailed(String message);

  /// No description provided for @fileBrowser_deleteNovelTitle.
  ///
  /// In ja, this message translates to:
  /// **'小説を削除'**
  String get fileBrowser_deleteNovelTitle;

  /// No description provided for @fileBrowser_deleteNovelConfirmation.
  ///
  /// In ja, this message translates to:
  /// **'「{name}」を削除しますか？\nすべてのエピソードとデータが完全に削除されます。'**
  String fileBrowser_deleteNovelConfirmation(String name);

  /// No description provided for @fileBrowser_deleteFailed.
  ///
  /// In ja, this message translates to:
  /// **'削除に失敗しました: {message}'**
  String fileBrowser_deleteFailed(String message);

  /// No description provided for @fileBrowser_refreshProgressTitle.
  ///
  /// In ja, this message translates to:
  /// **'「{title}」を更新中'**
  String fileBrowser_refreshProgressTitle(String title);

  /// No description provided for @fileBrowser_skippedEpisodesSuffix.
  ///
  /// In ja, this message translates to:
  /// **'（{count} スキップ）'**
  String fileBrowser_skippedEpisodesSuffix(int count);

  /// No description provided for @fileBrowser_episodeCountFormat.
  ///
  /// In ja, this message translates to:
  /// **'{total} エピソード{skipped}'**
  String fileBrowser_episodeCountFormat(int total, String skipped);

  /// No description provided for @fileBrowser_refreshCompleted.
  ///
  /// In ja, this message translates to:
  /// **'更新が完了しました。{summary}'**
  String fileBrowser_refreshCompleted(String summary);

  /// No description provided for @fileBrowser_refreshError.
  ///
  /// In ja, this message translates to:
  /// **'エラー: {message}'**
  String fileBrowser_refreshError(String message);

  /// No description provided for @ttsEdit_title.
  ///
  /// In ja, this message translates to:
  /// **'読み上げ編集'**
  String get ttsEdit_title;

  /// No description provided for @ttsEdit_dictionaryButton.
  ///
  /// In ja, this message translates to:
  /// **'辞書'**
  String get ttsEdit_dictionaryButton;

  /// No description provided for @ttsEdit_playButton.
  ///
  /// In ja, this message translates to:
  /// **'再生'**
  String get ttsEdit_playButton;

  /// No description provided for @ttsEdit_stopButton.
  ///
  /// In ja, this message translates to:
  /// **'停止'**
  String get ttsEdit_stopButton;

  /// No description provided for @ttsEdit_cancelButton.
  ///
  /// In ja, this message translates to:
  /// **'中断'**
  String get ttsEdit_cancelButton;

  /// No description provided for @ttsEdit_generateAllButton.
  ///
  /// In ja, this message translates to:
  /// **'全生成'**
  String get ttsEdit_generateAllButton;

  /// No description provided for @ttsEdit_resetAllTitle.
  ///
  /// In ja, this message translates to:
  /// **'全消去'**
  String get ttsEdit_resetAllTitle;

  /// No description provided for @ttsEdit_resetAllConfirmation.
  ///
  /// In ja, this message translates to:
  /// **'すべてのセグメントを初期状態に戻しますか？'**
  String get ttsEdit_resetAllConfirmation;

  /// No description provided for @ttsEdit_resetButton.
  ///
  /// In ja, this message translates to:
  /// **'消去'**
  String get ttsEdit_resetButton;

  /// No description provided for @ttsEdit_resetAllButton.
  ///
  /// In ja, this message translates to:
  /// **'全消去'**
  String get ttsEdit_resetAllButton;

  /// No description provided for @ttsEdit_generatingStatus.
  ///
  /// In ja, this message translates to:
  /// **'生成中'**
  String get ttsEdit_generatingStatus;

  /// No description provided for @ttsEdit_playingStatus.
  ///
  /// In ja, this message translates to:
  /// **'再生中'**
  String get ttsEdit_playingStatus;

  /// No description provided for @ttsEdit_generatedStatus.
  ///
  /// In ja, this message translates to:
  /// **'生成済み'**
  String get ttsEdit_generatedStatus;

  /// No description provided for @ttsEdit_ungeneratedStatus.
  ///
  /// In ja, this message translates to:
  /// **'未生成'**
  String get ttsEdit_ungeneratedStatus;

  /// No description provided for @ttsEdit_skippedStatus.
  ///
  /// In ja, this message translates to:
  /// **'スキップ（音声生成なし）'**
  String get ttsEdit_skippedStatus;

  /// No description provided for @ttsEdit_skipToggleHint.
  ///
  /// In ja, this message translates to:
  /// **'クリックで読み上げの対象/対象外を切り替え'**
  String get ttsEdit_skipToggleHint;

  /// No description provided for @ttsEdit_referenceSettingValue.
  ///
  /// In ja, this message translates to:
  /// **'設定値'**
  String get ttsEdit_referenceSettingValue;

  /// No description provided for @ttsEdit_referenceNone.
  ///
  /// In ja, this message translates to:
  /// **'なし'**
  String get ttsEdit_referenceNone;

  /// No description provided for @ttsEdit_memoHint.
  ///
  /// In ja, this message translates to:
  /// **'メモ'**
  String get ttsEdit_memoHint;

  /// No description provided for @ttsEdit_playTooltip.
  ///
  /// In ja, this message translates to:
  /// **'再生'**
  String get ttsEdit_playTooltip;

  /// No description provided for @ttsEdit_regenerateTooltip.
  ///
  /// In ja, this message translates to:
  /// **'再生成'**
  String get ttsEdit_regenerateTooltip;

  /// No description provided for @ttsEdit_resetTooltip.
  ///
  /// In ja, this message translates to:
  /// **'リセット'**
  String get ttsEdit_resetTooltip;

  /// No description provided for @ttsEdit_synthesisFailed.
  ///
  /// In ja, this message translates to:
  /// **'合成に失敗しました'**
  String get ttsEdit_synthesisFailed;

  /// No description provided for @textViewer_deleteAudioTitle.
  ///
  /// In ja, this message translates to:
  /// **'音声データの削除'**
  String get textViewer_deleteAudioTitle;

  /// No description provided for @textViewer_deleteAudioConfirmation.
  ///
  /// In ja, this message translates to:
  /// **'音声データを削除しますか？'**
  String get textViewer_deleteAudioConfirmation;

  /// No description provided for @textViewer_exportCompleted.
  ///
  /// In ja, this message translates to:
  /// **'MP3ファイルのエクスポートが完了しました'**
  String get textViewer_exportCompleted;

  /// No description provided for @textViewer_ttsGenerationFailed.
  ///
  /// In ja, this message translates to:
  /// **'音声の生成に失敗しました'**
  String get textViewer_ttsGenerationFailed;

  /// No description provided for @tts_modelNeedsRedownload.
  ///
  /// In ja, this message translates to:
  /// **'TTSモデルの再ダウンロードが必要です。設定画面から実行してください'**
  String get tts_modelNeedsRedownload;

  /// No description provided for @textViewer_exportError.
  ///
  /// In ja, this message translates to:
  /// **'エクスポートエラー: {message}'**
  String textViewer_exportError(String message);

  /// No description provided for @textViewer_generationProgressFormat.
  ///
  /// In ja, this message translates to:
  /// **'{current}/{total}文'**
  String textViewer_generationProgressFormat(int current, int total);

  /// No description provided for @textViewer_editTtsTooltip.
  ///
  /// In ja, this message translates to:
  /// **'読み上げ編集'**
  String get textViewer_editTtsTooltip;

  /// No description provided for @textViewer_generateTtsTooltip.
  ///
  /// In ja, this message translates to:
  /// **'読み上げ音声生成'**
  String get textViewer_generateTtsTooltip;

  /// No description provided for @textViewer_pauseTooltip.
  ///
  /// In ja, this message translates to:
  /// **'一時停止'**
  String get textViewer_pauseTooltip;

  /// No description provided for @textViewer_stopTooltip.
  ///
  /// In ja, this message translates to:
  /// **'停止'**
  String get textViewer_stopTooltip;

  /// No description provided for @textViewer_resumeTooltip.
  ///
  /// In ja, this message translates to:
  /// **'再開'**
  String get textViewer_resumeTooltip;

  /// No description provided for @textViewer_playbackSpeedTooltip.
  ///
  /// In ja, this message translates to:
  /// **'再生速度'**
  String get textViewer_playbackSpeedTooltip;

  /// No description provided for @textViewer_cancelTooltip.
  ///
  /// In ja, this message translates to:
  /// **'キャンセル'**
  String get textViewer_cancelTooltip;

  /// No description provided for @textViewer_playTooltip.
  ///
  /// In ja, this message translates to:
  /// **'再生'**
  String get textViewer_playTooltip;

  /// No description provided for @textViewer_exportMp3Tooltip.
  ///
  /// In ja, this message translates to:
  /// **'MP3エクスポート'**
  String get textViewer_exportMp3Tooltip;

  /// No description provided for @textViewer_deleteAudioTooltip.
  ///
  /// In ja, this message translates to:
  /// **'音声データ削除'**
  String get textViewer_deleteAudioTooltip;

  /// No description provided for @textViewer_selectFilePrompt.
  ///
  /// In ja, this message translates to:
  /// **'ファイルを選択してください'**
  String get textViewer_selectFilePrompt;

  /// No description provided for @download_title.
  ///
  /// In ja, this message translates to:
  /// **'小説ダウンロード'**
  String get download_title;

  /// No description provided for @download_invalidUrlError.
  ///
  /// In ja, this message translates to:
  /// **'有効なURLを入力してください'**
  String get download_invalidUrlError;

  /// No description provided for @download_unsupportedSiteError.
  ///
  /// In ja, this message translates to:
  /// **'サポートされていないサイトです（なろう・なろう18・カクヨム・青空文庫・ハーメルンに対応）'**
  String get download_unsupportedSiteError;

  /// No description provided for @download_skippedSuffix.
  ///
  /// In ja, this message translates to:
  /// **'(スキップ: {count}件)'**
  String download_skippedSuffix(int count);

  /// No description provided for @download_failedSuffix.
  ///
  /// In ja, this message translates to:
  /// **'(失敗: {count}件)'**
  String download_failedSuffix(int count);

  /// No description provided for @download_progressFormat.
  ///
  /// In ja, this message translates to:
  /// **'ダウンロード中: {current}/{total} エピソード{skipped}'**
  String download_progressFormat(int current, int total, String skipped);

  /// No description provided for @download_completedFormat.
  ///
  /// In ja, this message translates to:
  /// **'ダウンロード完了: {total} エピソード{skipped}'**
  String download_completedFormat(int total, String skipped);

  /// No description provided for @download_errorFormat.
  ///
  /// In ja, this message translates to:
  /// **'エラー: {message}'**
  String download_errorFormat(String message);

  /// No description provided for @download_downloadingButton.
  ///
  /// In ja, this message translates to:
  /// **'ダウンロード中...'**
  String get download_downloadingButton;

  /// No description provided for @download_startButton.
  ///
  /// In ja, this message translates to:
  /// **'ダウンロード開始'**
  String get download_startButton;

  /// No description provided for @download_indexTruncatedWarning.
  ///
  /// In ja, this message translates to:
  /// **'目次の取得が途中で失敗しました（一部のエピソードが取得できていない可能性があります）'**
  String get download_indexTruncatedWarning;

  /// No description provided for @download_cancelledMessage.
  ///
  /// In ja, this message translates to:
  /// **'ダウンロードを中断しました'**
  String get download_cancelledMessage;

  /// No description provided for @download_incomingRequestIgnored.
  ///
  /// In ja, this message translates to:
  /// **'URL を受け取りましたが、取り込みませんでした。先に今のダウンロードを終えてください'**
  String get download_incomingRequestIgnored;

  /// No description provided for @download_destinationLabel.
  ///
  /// In ja, this message translates to:
  /// **'保存先フォルダ'**
  String get download_destinationLabel;

  /// No description provided for @download_destinationRoot.
  ///
  /// In ja, this message translates to:
  /// **'ライブラリルート（既定）'**
  String get download_destinationRoot;

  /// No description provided for @download_collectionTargetLabel.
  ///
  /// In ja, this message translates to:
  /// **'取り込み先'**
  String get download_collectionTargetLabel;

  /// No description provided for @download_collectionNew.
  ///
  /// In ja, this message translates to:
  /// **'新規コレクション'**
  String get download_collectionNew;

  /// No description provided for @download_collectionExisting.
  ///
  /// In ja, this message translates to:
  /// **'既存コレクションに追加'**
  String get download_collectionExisting;

  /// No description provided for @download_collectionNameLabel.
  ///
  /// In ja, this message translates to:
  /// **'コレクション名'**
  String get download_collectionNameLabel;

  /// No description provided for @download_collectionNameHint.
  ///
  /// In ja, this message translates to:
  /// **'空欄なら記事タイトルを使用'**
  String get download_collectionNameHint;

  /// No description provided for @download_collectionSelectLabel.
  ///
  /// In ja, this message translates to:
  /// **'コレクションを選択'**
  String get download_collectionSelectLabel;

  /// No description provided for @download_collectionNoneExisting.
  ///
  /// In ja, this message translates to:
  /// **'既存のコレクションがありません'**
  String get download_collectionNoneExisting;

  /// No description provided for @download_createCollectionTitle.
  ///
  /// In ja, this message translates to:
  /// **'新規コレクションを作成'**
  String get download_createCollectionTitle;

  /// No description provided for @download_createCollectionHint.
  ///
  /// In ja, this message translates to:
  /// **'コレクション名'**
  String get download_createCollectionHint;

  /// No description provided for @download_createCollectionButton.
  ///
  /// In ja, this message translates to:
  /// **'作成'**
  String get download_createCollectionButton;

  /// No description provided for @download_remoteNovelsTitle.
  ///
  /// In ja, this message translates to:
  /// **'他の端末で読んでいる小説'**
  String get download_remoteNovelsTitle;

  /// No description provided for @download_remoteNovelsShowAll.
  ///
  /// In ja, this message translates to:
  /// **'すべて表示（{count}）'**
  String download_remoteNovelsShowAll(int count);

  /// No description provided for @download_remoteNovelRow.
  ///
  /// In ja, this message translates to:
  /// **'{device} ・ {episode} 話 ・ {readAt}'**
  String download_remoteNovelRow(String device, int episode, String readAt);

  /// No description provided for @fileBrowser_newCollection.
  ///
  /// In ja, this message translates to:
  /// **'新規コレクション'**
  String get fileBrowser_newCollection;

  /// No description provided for @ttsDictionary_title.
  ///
  /// In ja, this message translates to:
  /// **'読み上げ辞書'**
  String get ttsDictionary_title;

  /// No description provided for @ttsDictionary_bothFieldsRequired.
  ///
  /// In ja, this message translates to:
  /// **'表記と読みの両方を入力してください'**
  String get ttsDictionary_bothFieldsRequired;

  /// No description provided for @ttsDictionary_surfaceRequired.
  ///
  /// In ja, this message translates to:
  /// **'表記を入力してください'**
  String get ttsDictionary_surfaceRequired;

  /// No description provided for @ttsDictionary_noReadingLabel.
  ///
  /// In ja, this message translates to:
  /// **'読み上げしない'**
  String get ttsDictionary_noReadingLabel;

  /// No description provided for @ttsDictionary_noReadingDisplay.
  ///
  /// In ja, this message translates to:
  /// **'（読み上げなし）'**
  String get ttsDictionary_noReadingDisplay;

  /// No description provided for @ttsDictionary_duplicateEntry.
  ///
  /// In ja, this message translates to:
  /// **'同じ表記が既に登録されています'**
  String get ttsDictionary_duplicateEntry;

  /// No description provided for @ttsDictionary_surfaceLabel.
  ///
  /// In ja, this message translates to:
  /// **'表記'**
  String get ttsDictionary_surfaceLabel;

  /// No description provided for @ttsDictionary_surfaceHint.
  ///
  /// In ja, this message translates to:
  /// **'山田太郎'**
  String get ttsDictionary_surfaceHint;

  /// No description provided for @ttsDictionary_readingLabel.
  ///
  /// In ja, this message translates to:
  /// **'読み'**
  String get ttsDictionary_readingLabel;

  /// No description provided for @ttsDictionary_readingHint.
  ///
  /// In ja, this message translates to:
  /// **'やまだたろう'**
  String get ttsDictionary_readingHint;

  /// No description provided for @ttsDictionary_addTooltip.
  ///
  /// In ja, this message translates to:
  /// **'追加'**
  String get ttsDictionary_addTooltip;

  /// No description provided for @ttsDictionary_emptyMessage.
  ///
  /// In ja, this message translates to:
  /// **'辞書にエントリがありません\n上のフォームから追加してください'**
  String get ttsDictionary_emptyMessage;

  /// No description provided for @ttsDictionary_deleteTooltip.
  ///
  /// In ja, this message translates to:
  /// **'削除'**
  String get ttsDictionary_deleteTooltip;

  /// No description provided for @contextMenu_addToDictionary.
  ///
  /// In ja, this message translates to:
  /// **'辞書追加'**
  String get contextMenu_addToDictionary;

  /// No description provided for @contextMenu_copy.
  ///
  /// In ja, this message translates to:
  /// **'コピー'**
  String get contextMenu_copy;

  /// No description provided for @contextMenu_analyzeSimple.
  ///
  /// In ja, this message translates to:
  /// **'解析開始(簡易)'**
  String get contextMenu_analyzeSimple;

  /// No description provided for @contextMenu_analyzeNoSpoiler.
  ///
  /// In ja, this message translates to:
  /// **'解析開始(ネタバレなし)'**
  String get contextMenu_analyzeNoSpoiler;

  /// No description provided for @contextMenu_analyzeSpoiler.
  ///
  /// In ja, this message translates to:
  /// **'解析開始(ネタバレあり)'**
  String get contextMenu_analyzeSpoiler;

  /// No description provided for @contextMenu_copySubmenu.
  ///
  /// In ja, this message translates to:
  /// **'コピー'**
  String get contextMenu_copySubmenu;

  /// No description provided for @contextMenu_copySnapshotByEpisode.
  ///
  /// In ja, this message translates to:
  /// **'{episode}ファイル時点の要約をコピー'**
  String contextMenu_copySnapshotByEpisode(int episode);

  /// No description provided for @contextMenu_copiedToClipboard.
  ///
  /// In ja, this message translates to:
  /// **'クリップボードにコピーしました'**
  String get contextMenu_copiedToClipboard;

  /// No description provided for @llmAnalysis_inProgress.
  ///
  /// In ja, this message translates to:
  /// **'解析中…'**
  String get llmAnalysis_inProgress;

  /// No description provided for @llmAnalysis_extractingFacts.
  ///
  /// In ja, this message translates to:
  /// **'情報を抽出中 ({current} / {total})'**
  String llmAnalysis_extractingFacts(int current, int total);

  /// No description provided for @llmAnalysis_refiningRound.
  ///
  /// In ja, this message translates to:
  /// **'絞り込み {round} 周目 ({current} / {total})'**
  String llmAnalysis_refiningRound(int round, int current, int total);

  /// No description provided for @llmAnalysis_generatingFinal.
  ///
  /// In ja, this message translates to:
  /// **'最終要約を生成中…'**
  String get llmAnalysis_generatingFinal;

  /// No description provided for @llmAnalysis_noFolderOpen.
  ///
  /// In ja, this message translates to:
  /// **'小説フォルダを開いてください'**
  String get llmAnalysis_noFolderOpen;

  /// No description provided for @llmAnalysis_noLlmConfigured.
  ///
  /// In ja, this message translates to:
  /// **'設定画面でLLMを設定してください'**
  String get llmAnalysis_noLlmConfigured;

  /// No description provided for @llmAnalysis_missingEndpoint.
  ///
  /// In ja, this message translates to:
  /// **'設定画面でエンドポイントURLを入力してください'**
  String get llmAnalysis_missingEndpoint;

  /// No description provided for @llmAnalysis_missingModel.
  ///
  /// In ja, this message translates to:
  /// **'設定画面でモデル名を入力してください'**
  String get llmAnalysis_missingModel;

  /// No description provided for @llmAnalysis_missingApiKey.
  ///
  /// In ja, this message translates to:
  /// **'設定画面でAPIキーを入力してください'**
  String get llmAnalysis_missingApiKey;

  /// No description provided for @llmAnalysis_failed.
  ///
  /// In ja, this message translates to:
  /// **'解析失敗'**
  String get llmAnalysis_failed;

  /// No description provided for @llmAnalysis_savedSummary.
  ///
  /// In ja, this message translates to:
  /// **'「{word}」の要約を保存しました'**
  String llmAnalysis_savedSummary(String word);

  /// No description provided for @llmAnalysis_partialFailure.
  ///
  /// In ja, this message translates to:
  /// **'解析を中止しました: {count}件のファイルを解析できなかったため、要約は保存されていません。再実行すると失敗した分だけ再試行します。'**
  String llmAnalysis_partialFailure(int count);

  /// No description provided for @llmAnalysis_referenceSourcesMissing.
  ///
  /// In ja, this message translates to:
  /// **'解析を中止しました: 参照元 {names} が見つかりません。ファイルブラウザの「参照元の設定」で関係を確認してください。'**
  String llmAnalysis_referenceSourcesMissing(String names);

  /// No description provided for @llmAnalysis_noFacts.
  ///
  /// In ja, this message translates to:
  /// **'解析を中止しました: 「{word}」に関する情報を抽出できなかったため、要約は保存されていません。'**
  String llmAnalysis_noFacts(String word);

  /// No description provided for @llmAnalysis_unreadableSummary.
  ///
  /// In ja, this message translates to:
  /// **'解析を中止しました: 「{word}」の要約を読み取れなかったため、要約は保存されていません。再実行すると、もう一度要約を試みます。'**
  String llmAnalysis_unreadableSummary(String word);

  /// No description provided for @summaryCard_referenceSources.
  ///
  /// In ja, this message translates to:
  /// **'参照元: {names}'**
  String summaryCard_referenceSources(String names);

  /// No description provided for @hoverPopup_snapshotLabel.
  ///
  /// In ja, this message translates to:
  /// **'{episode}ファイル時点の要約'**
  String hoverPopup_snapshotLabel(int episode);

  /// No description provided for @hoverPopup_futureSnapshotWarning.
  ///
  /// In ja, this message translates to:
  /// **'現在より先の解析です'**
  String get hoverPopup_futureSnapshotWarning;

  /// No description provided for @hoverPopup_reanalyzeButton.
  ///
  /// In ja, this message translates to:
  /// **'再解析'**
  String get hoverPopup_reanalyzeButton;

  /// No description provided for @hoverPopup_reanalyzeSimple.
  ///
  /// In ja, this message translates to:
  /// **'簡易解析'**
  String get hoverPopup_reanalyzeSimple;

  /// No description provided for @hoverPopup_reanalyzeUpToCurrent.
  ///
  /// In ja, this message translates to:
  /// **'現在ページまで ({episode}ファイル時点)'**
  String hoverPopup_reanalyzeUpToCurrent(int episode);

  /// No description provided for @hoverPopup_reanalyzeUpToAll.
  ///
  /// In ja, this message translates to:
  /// **'全話まで ({episode}ファイル時点)'**
  String hoverPopup_reanalyzeUpToAll(int episode);

  /// No description provided for @hoverPopup_reanalyzeOverwriteSuffix.
  ///
  /// In ja, this message translates to:
  /// **' (上書き)'**
  String get hoverPopup_reanalyzeOverwriteSuffix;

  /// No description provided for @hoverPopup_snapshotNavPrev.
  ///
  /// In ja, this message translates to:
  /// **'前のスナップショット'**
  String get hoverPopup_snapshotNavPrev;

  /// No description provided for @hoverPopup_snapshotNavNext.
  ///
  /// In ja, this message translates to:
  /// **'次のスナップショット'**
  String get hoverPopup_snapshotNavNext;

  /// No description provided for @hoverPopup_detailsButton.
  ///
  /// In ja, this message translates to:
  /// **'詳細を表示'**
  String get hoverPopup_detailsButton;

  /// No description provided for @hoverPopup_deleteButton.
  ///
  /// In ja, this message translates to:
  /// **'削除'**
  String get hoverPopup_deleteButton;

  /// No description provided for @hoverPopup_deleteConfirmTitle.
  ///
  /// In ja, this message translates to:
  /// **'「{word}」の解析結果を削除'**
  String hoverPopup_deleteConfirmTitle(String word);

  /// No description provided for @hoverPopup_deleteConfirmMessage.
  ///
  /// In ja, this message translates to:
  /// **'この単語の要約と、その元になった事実がすべて削除されます。この操作は取り消せません。'**
  String get hoverPopup_deleteConfirmMessage;

  /// No description provided for @bookmark_selectNovelPrompt.
  ///
  /// In ja, this message translates to:
  /// **'作品フォルダを選択してください'**
  String get bookmark_selectNovelPrompt;

  /// No description provided for @bookmark_noBookmarks.
  ///
  /// In ja, this message translates to:
  /// **'ブックマークがありません'**
  String get bookmark_noBookmarks;

  /// No description provided for @bookmark_deleteMenuItem.
  ///
  /// In ja, this message translates to:
  /// **'削除'**
  String get bookmark_deleteMenuItem;

  /// No description provided for @bookmark_fileNotFound.
  ///
  /// In ja, this message translates to:
  /// **'ファイルが見つかりません'**
  String get bookmark_fileNotFound;

  /// No description provided for @textSearch_hintText.
  ///
  /// In ja, this message translates to:
  /// **'検索...'**
  String get textSearch_hintText;

  /// No description provided for @textSearch_enterQueryPrompt.
  ///
  /// In ja, this message translates to:
  /// **'検索語を入力してください'**
  String get textSearch_enterQueryPrompt;

  /// No description provided for @textSearch_noResults.
  ///
  /// In ja, this message translates to:
  /// **'検索結果がありません'**
  String get textSearch_noResults;

  /// No description provided for @renameTitle_title.
  ///
  /// In ja, this message translates to:
  /// **'タイトル変更'**
  String get renameTitle_title;

  /// No description provided for @renameTitle_newTitleLabel.
  ///
  /// In ja, this message translates to:
  /// **'新しいタイトル'**
  String get renameTitle_newTitleLabel;

  /// No description provided for @renameTitle_changeButton.
  ///
  /// In ja, this message translates to:
  /// **'変更'**
  String get renameTitle_changeButton;

  /// No description provided for @homeScreen_removeBookmarkTooltip.
  ///
  /// In ja, this message translates to:
  /// **'ブックマーク解除'**
  String get homeScreen_removeBookmarkTooltip;

  /// No description provided for @homeScreen_addBookmarkTooltip.
  ///
  /// In ja, this message translates to:
  /// **'ブックマーク登録'**
  String get homeScreen_addBookmarkTooltip;

  /// No description provided for @homeScreen_hideRightColumnTooltip.
  ///
  /// In ja, this message translates to:
  /// **'右カラムを非表示'**
  String get homeScreen_hideRightColumnTooltip;

  /// No description provided for @homeScreen_showRightColumnTooltip.
  ///
  /// In ja, this message translates to:
  /// **'右カラムを表示'**
  String get homeScreen_showRightColumnTooltip;

  /// No description provided for @homeScreen_downloadTooltip.
  ///
  /// In ja, this message translates to:
  /// **'小説ダウンロード'**
  String get homeScreen_downloadTooltip;

  /// No description provided for @homeScreen_refreshNovelTooltip.
  ///
  /// In ja, this message translates to:
  /// **'小説を更新'**
  String get homeScreen_refreshNovelTooltip;

  /// No description provided for @homeScreen_searchTooltip.
  ///
  /// In ja, this message translates to:
  /// **'検索'**
  String get homeScreen_searchTooltip;

  /// No description provided for @leftColumn_filesTab.
  ///
  /// In ja, this message translates to:
  /// **'ファイル'**
  String get leftColumn_filesTab;

  /// No description provided for @leftColumn_bookmarksTab.
  ///
  /// In ja, this message translates to:
  /// **'ブックマーク'**
  String get leftColumn_bookmarksTab;

  /// No description provided for @leftColumn_historyTab.
  ///
  /// In ja, this message translates to:
  /// **'解析履歴'**
  String get leftColumn_historyTab;

  /// No description provided for @llmHistory_noEntries.
  ///
  /// In ja, this message translates to:
  /// **'解析履歴がありません'**
  String get llmHistory_noEntries;

  /// No description provided for @llmHistory_snapshotsBadge.
  ///
  /// In ja, this message translates to:
  /// **'{count}スナップショット'**
  String llmHistory_snapshotsBadge(int count);

  /// No description provided for @llmHistory_untrackedBadge.
  ///
  /// In ja, this message translates to:
  /// **'未追跡'**
  String get llmHistory_untrackedBadge;

  /// No description provided for @contextMenu_viewDetails.
  ///
  /// In ja, this message translates to:
  /// **'詳細を表示'**
  String get contextMenu_viewDetails;

  /// No description provided for @historyDetail_dialogTitle.
  ///
  /// In ja, this message translates to:
  /// **'「{word}」の詳細'**
  String historyDetail_dialogTitle(String word);

  /// No description provided for @historyDetail_factsTab.
  ///
  /// In ja, this message translates to:
  /// **'事実'**
  String get historyDetail_factsTab;

  /// No description provided for @historyDetail_resultTab.
  ///
  /// In ja, this message translates to:
  /// **'解析結果'**
  String get historyDetail_resultTab;

  /// No description provided for @historyDetail_invalidBadge.
  ///
  /// In ja, this message translates to:
  /// **'無効'**
  String get historyDetail_invalidBadge;

  /// No description provided for @historyDetail_noFacts.
  ///
  /// In ja, this message translates to:
  /// **'事実がありません'**
  String get historyDetail_noFacts;

  /// No description provided for @historyDetail_noResults.
  ///
  /// In ja, this message translates to:
  /// **'解析結果がありません'**
  String get historyDetail_noResults;

  /// No description provided for @episodeBoundary_nextPrompt.
  ///
  /// In ja, this message translates to:
  /// **'▶ 次話「{name}」へ（もう一度）'**
  String episodeBoundary_nextPrompt(String name);

  /// No description provided for @episodeBoundary_prevPrompt.
  ///
  /// In ja, this message translates to:
  /// **'◀ 前話「{name}」へ（もう一度）'**
  String episodeBoundary_prevPrompt(String name);

  /// No description provided for @update_badgeTooltip.
  ///
  /// In ja, this message translates to:
  /// **'更新があります'**
  String get update_badgeTooltip;

  /// No description provided for @update_dialogTitle.
  ///
  /// In ja, this message translates to:
  /// **'新しいバージョンが利用可能です'**
  String get update_dialogTitle;

  /// No description provided for @update_versionTransition.
  ///
  /// In ja, this message translates to:
  /// **'{current} → {newVersion}'**
  String update_versionTransition(String current, String newVersion);

  /// No description provided for @update_releaseNotesLabel.
  ///
  /// In ja, this message translates to:
  /// **'リリースノート'**
  String get update_releaseNotesLabel;

  /// No description provided for @update_noReleaseNotes.
  ///
  /// In ja, this message translates to:
  /// **'リリースノートはありません'**
  String get update_noReleaseNotes;

  /// No description provided for @update_updateButton.
  ///
  /// In ja, this message translates to:
  /// **'更新する'**
  String get update_updateButton;

  /// No description provided for @update_openReleasePageButton.
  ///
  /// In ja, this message translates to:
  /// **'リリースページを開く'**
  String get update_openReleasePageButton;

  /// No description provided for @update_laterButton.
  ///
  /// In ja, this message translates to:
  /// **'後で'**
  String get update_laterButton;

  /// No description provided for @update_downloadingLabel.
  ///
  /// In ja, this message translates to:
  /// **'ダウンロード中...'**
  String get update_downloadingLabel;

  /// No description provided for @update_failedMessage.
  ///
  /// In ja, this message translates to:
  /// **'アップデートに失敗しました'**
  String get update_failedMessage;

  /// No description provided for @update_failedChecksumMessage.
  ///
  /// In ja, this message translates to:
  /// **'アップデートに失敗しました（チェックサム不一致）'**
  String get update_failedChecksumMessage;

  /// No description provided for @update_missingAssetMessage.
  ///
  /// In ja, this message translates to:
  /// **'インストーラが見つかりませんでした'**
  String get update_missingAssetMessage;

  /// No description provided for @update_retryButton.
  ///
  /// In ja, this message translates to:
  /// **'再試行'**
  String get update_retryButton;

  /// No description provided for @settings_aboutUpdateTab.
  ///
  /// In ja, this message translates to:
  /// **'アプリ情報 / 更新'**
  String get settings_aboutUpdateTab;

  /// No description provided for @settings_currentVersionLabel.
  ///
  /// In ja, this message translates to:
  /// **'現在のバージョン'**
  String get settings_currentVersionLabel;

  /// No description provided for @settings_buildNumberLabel.
  ///
  /// In ja, this message translates to:
  /// **'ビルド番号'**
  String get settings_buildNumberLabel;

  /// No description provided for @settings_distributionLabel.
  ///
  /// In ja, this message translates to:
  /// **'配布形態'**
  String get settings_distributionLabel;

  /// No description provided for @settings_distributionInstaller.
  ///
  /// In ja, this message translates to:
  /// **'インストーラ版'**
  String get settings_distributionInstaller;

  /// No description provided for @settings_distributionPortable.
  ///
  /// In ja, this message translates to:
  /// **'ポータブル版 (ZIP)'**
  String get settings_distributionPortable;

  /// No description provided for @settings_lastCheckedLabel.
  ///
  /// In ja, this message translates to:
  /// **'最終確認'**
  String get settings_lastCheckedLabel;

  /// No description provided for @settings_lastCheckedNever.
  ///
  /// In ja, this message translates to:
  /// **'未確認'**
  String get settings_lastCheckedNever;

  /// No description provided for @settings_checkForUpdatesButton.
  ///
  /// In ja, this message translates to:
  /// **'更新を確認'**
  String get settings_checkForUpdatesButton;

  /// No description provided for @settings_autoCheckLabel.
  ///
  /// In ja, this message translates to:
  /// **'自動チェック'**
  String get settings_autoCheckLabel;

  /// No description provided for @settings_checkingMessage.
  ///
  /// In ja, this message translates to:
  /// **'確認中...'**
  String get settings_checkingMessage;

  /// No description provided for @settings_upToDateMessage.
  ///
  /// In ja, this message translates to:
  /// **'最新です'**
  String get settings_upToDateMessage;

  /// No description provided for @settings_updateAvailableMessage.
  ///
  /// In ja, this message translates to:
  /// **'{version} が利用可能'**
  String settings_updateAvailableMessage(String version);

  /// No description provided for @settings_checkFailedMessage.
  ///
  /// In ja, this message translates to:
  /// **'更新の確認に失敗しました'**
  String get settings_checkFailedMessage;

  /// No description provided for @settings_shortcutsSection.
  ///
  /// In ja, this message translates to:
  /// **'キーボードショートカット'**
  String get settings_shortcutsSection;

  /// No description provided for @settings_shortcutReassign.
  ///
  /// In ja, this message translates to:
  /// **'変更'**
  String get settings_shortcutReassign;

  /// No description provided for @settings_shortcutResetDefaults.
  ///
  /// In ja, this message translates to:
  /// **'既定に戻す'**
  String get settings_shortcutResetDefaults;

  /// No description provided for @settings_shortcutPressKeys.
  ///
  /// In ja, this message translates to:
  /// **'新しいキーの組み合わせを押してください…'**
  String get settings_shortcutPressKeys;

  /// No description provided for @settings_shortcutDuplicate.
  ///
  /// In ja, this message translates to:
  /// **'そのキーは既に他の操作に割り当てられています'**
  String get settings_shortcutDuplicate;

  /// No description provided for @settings_shortcutNeedsModifier.
  ///
  /// In ja, this message translates to:
  /// **'ショートカットには修飾キー（Ctrl/Cmd/Alt）が必要です'**
  String get settings_shortcutNeedsModifier;

  /// No description provided for @shortcutAction_search.
  ///
  /// In ja, this message translates to:
  /// **'検索'**
  String get shortcutAction_search;

  /// No description provided for @shortcutAction_bookmark.
  ///
  /// In ja, this message translates to:
  /// **'しおり'**
  String get shortcutAction_bookmark;

  /// No description provided for @shortcutAction_ttsToggle.
  ///
  /// In ja, this message translates to:
  /// **'読み上げ 再生/一時停止'**
  String get shortcutAction_ttsToggle;

  /// No description provided for @shortcutAction_toggleFileBrowser.
  ///
  /// In ja, this message translates to:
  /// **'ファイル一覧の表示切替'**
  String get shortcutAction_toggleFileBrowser;

  /// No description provided for @common_saveButton.
  ///
  /// In ja, this message translates to:
  /// **'保存'**
  String get common_saveButton;

  /// No description provided for @fileBrowser_referenceSourcesMenuItem.
  ///
  /// In ja, this message translates to:
  /// **'参照元の設定...'**
  String get fileBrowser_referenceSourcesMenuItem;

  /// No description provided for @referenceSources_dialogTitle.
  ///
  /// In ja, this message translates to:
  /// **'参照元の設定: 『{title}』'**
  String referenceSources_dialogTitle(String title);

  /// No description provided for @referenceSources_directSection.
  ///
  /// In ja, this message translates to:
  /// **'直接の参照元'**
  String get referenceSources_directSection;

  /// No description provided for @referenceSources_inheritedSection.
  ///
  /// In ja, this message translates to:
  /// **'祖先から含まれるもの'**
  String get referenceSources_inheritedSection;

  /// No description provided for @referenceSources_childrenSection.
  ///
  /// In ja, this message translates to:
  /// **'この作品を参照している作品'**
  String get referenceSources_childrenSection;

  /// No description provided for @referenceSources_via.
  ///
  /// In ja, this message translates to:
  /// **'{title} 経由'**
  String referenceSources_via(String title);

  /// No description provided for @referenceSources_addButton.
  ///
  /// In ja, this message translates to:
  /// **'参照元を追加'**
  String get referenceSources_addButton;

  /// No description provided for @referenceSources_removeTooltip.
  ///
  /// In ja, this message translates to:
  /// **'外す'**
  String get referenceSources_removeTooltip;

  /// No description provided for @referenceSources_webCollection.
  ///
  /// In ja, this message translates to:
  /// **'Webコレクション'**
  String get referenceSources_webCollection;

  /// No description provided for @referenceSources_none.
  ///
  /// In ja, this message translates to:
  /// **'なし'**
  String get referenceSources_none;

  /// No description provided for @referenceSources_saveFailed.
  ///
  /// In ja, this message translates to:
  /// **'参照元を保存できませんでした。関係が循環していないか確認してください。'**
  String get referenceSources_saveFailed;

  /// No description provided for @referenceSources_pickerTitle.
  ///
  /// In ja, this message translates to:
  /// **'参照元を選択'**
  String get referenceSources_pickerTitle;

  /// No description provided for @referenceSources_searchHint.
  ///
  /// In ja, this message translates to:
  /// **'タイトルで検索'**
  String get referenceSources_searchHint;

  /// No description provided for @referenceSources_noCandidates.
  ///
  /// In ja, this message translates to:
  /// **'候補がありません'**
  String get referenceSources_noCandidates;

  /// No description provided for @referenceSources_loadFailed.
  ///
  /// In ja, this message translates to:
  /// **'参照元を読み込めませんでした。'**
  String get referenceSources_loadFailed;

  /// No description provided for @referenceSources_quotedTitle.
  ///
  /// In ja, this message translates to:
  /// **'『{title}』'**
  String referenceSources_quotedTitle(String title);

  /// No description provided for @referenceSources_listSeparator.
  ///
  /// In ja, this message translates to:
  /// **'、'**
  String get referenceSources_listSeparator;

  /// No description provided for @syncPrompt_title.
  ///
  /// In ja, this message translates to:
  /// **'他の端末で読んだ位置があります'**
  String get syncPrompt_title;

  /// No description provided for @syncPrompt_message.
  ///
  /// In ja, this message translates to:
  /// **'{device} で {episode} 話を読んでいました（{readAt}）。その位置に移動しますか？'**
  String syncPrompt_message(String device, int episode, String readAt);

  /// No description provided for @syncPrompt_move.
  ///
  /// In ja, this message translates to:
  /// **'移動する'**
  String get syncPrompt_move;

  /// No description provided for @syncPrompt_stay.
  ///
  /// In ja, this message translates to:
  /// **'このまま'**
  String get syncPrompt_stay;

  /// No description provided for @syncSettings_tab.
  ///
  /// In ja, this message translates to:
  /// **'同期'**
  String get syncSettings_tab;

  /// No description provided for @syncSettings_title.
  ///
  /// In ja, this message translates to:
  /// **'読書進捗の同期'**
  String get syncSettings_title;

  /// No description provided for @syncSettings_description.
  ///
  /// In ja, this message translates to:
  /// **'Google ドライブを使って、読んでいる位置を他の端末と共有します。'**
  String get syncSettings_description;

  /// No description provided for @syncSettings_signIn.
  ///
  /// In ja, this message translates to:
  /// **'Google でログイン'**
  String get syncSettings_signIn;

  /// No description provided for @syncSettings_signingIn.
  ///
  /// In ja, this message translates to:
  /// **'ブラウザでログインを完了してください…'**
  String get syncSettings_signingIn;

  /// No description provided for @syncSettings_signedInAs.
  ///
  /// In ja, this message translates to:
  /// **'{email} でログイン中'**
  String syncSettings_signedInAs(String email);

  /// No description provided for @syncSettings_syncNow.
  ///
  /// In ja, this message translates to:
  /// **'今すぐ同期'**
  String get syncSettings_syncNow;

  /// No description provided for @syncSettings_syncing.
  ///
  /// In ja, this message translates to:
  /// **'同期中…'**
  String get syncSettings_syncing;

  /// No description provided for @syncSettings_lastSynced.
  ///
  /// In ja, this message translates to:
  /// **'最後の同期: {time}'**
  String syncSettings_lastSynced(String time);

  /// No description provided for @syncSettings_neverSynced.
  ///
  /// In ja, this message translates to:
  /// **'まだ同期していません'**
  String get syncSettings_neverSynced;

  /// No description provided for @syncSettings_lastError.
  ///
  /// In ja, this message translates to:
  /// **'前回の同期に失敗しました: {message}'**
  String syncSettings_lastError(String message);

  /// No description provided for @syncSettings_signOut.
  ///
  /// In ja, this message translates to:
  /// **'ログアウト'**
  String get syncSettings_signOut;

  /// No description provided for @syncSettings_needsReauth.
  ///
  /// In ja, this message translates to:
  /// **'{email} のログインの有効期限が切れました。もう一度ログインしてください。'**
  String syncSettings_needsReauth(String email);

  /// No description provided for @syncSettings_signInAgain.
  ///
  /// In ja, this message translates to:
  /// **'もう一度ログイン'**
  String get syncSettings_signInAgain;

  /// No description provided for @updateCheck_title.
  ///
  /// In ja, this message translates to:
  /// **'新着チェック'**
  String get updateCheck_title;

  /// No description provided for @updateCheck_newWorks.
  ///
  /// In ja, this message translates to:
  /// **'新着のある作品: {count}作'**
  String updateCheck_newWorks(int count);

  /// No description provided for @updateCheck_failedWorks.
  ///
  /// In ja, this message translates to:
  /// **'確認できなかった作品: {count}作'**
  String updateCheck_failedWorks(int count);

  /// No description provided for @updateCheck_noNewEpisodes.
  ///
  /// In ja, this message translates to:
  /// **'新着はありません'**
  String get updateCheck_noNewEpisodes;

  /// No description provided for @updateCheck_cancelledMessage.
  ///
  /// In ja, this message translates to:
  /// **'新着チェックを中断しました'**
  String get updateCheck_cancelledMessage;

  /// No description provided for @updateCheck_newBadge.
  ///
  /// In ja, this message translates to:
  /// **'新着'**
  String get updateCheck_newBadge;

  /// No description provided for @ttsDrive_menuItem.
  ///
  /// In ja, this message translates to:
  /// **'読み上げ音声の受け渡し'**
  String get ttsDrive_menuItem;

  /// No description provided for @ttsDrive_screenTitle.
  ///
  /// In ja, this message translates to:
  /// **'読み上げ音声の受け渡し'**
  String get ttsDrive_screenTitle;

  /// No description provided for @ttsDrive_needsReauth.
  ///
  /// In ja, this message translates to:
  /// **'Google アカウントへの再ログインが必要です。設定の同期タブからログインし直してください。'**
  String get ttsDrive_needsReauth;

  /// No description provided for @ttsDrive_empty.
  ///
  /// In ja, this message translates to:
  /// **'この小説の読み上げ音声は、この端末にもドライブにもありません。'**
  String get ttsDrive_empty;

  /// No description provided for @ttsDrive_loadFailed.
  ///
  /// In ja, this message translates to:
  /// **'読み込めませんでした: {error}'**
  String ttsDrive_loadFailed(String error);

  /// No description provided for @ttsDrive_retry.
  ///
  /// In ja, this message translates to:
  /// **'再試行'**
  String get ttsDrive_retry;

  /// No description provided for @ttsDrive_close.
  ///
  /// In ja, this message translates to:
  /// **'閉じる'**
  String get ttsDrive_close;

  /// No description provided for @ttsDrive_episode.
  ///
  /// In ja, this message translates to:
  /// **'第{episode}話'**
  String ttsDrive_episode(int episode);

  /// No description provided for @ttsDrive_stateSame.
  ///
  /// In ja, this message translates to:
  /// **'同じ'**
  String get ttsDrive_stateSame;

  /// No description provided for @ttsDrive_stateLocalChanged.
  ///
  /// In ja, this message translates to:
  /// **'この端末で変更'**
  String get ttsDrive_stateLocalChanged;

  /// No description provided for @ttsDrive_stateDriveChanged.
  ///
  /// In ja, this message translates to:
  /// **'ドライブで変更'**
  String get ttsDrive_stateDriveChanged;

  /// No description provided for @ttsDrive_stateBothChanged.
  ///
  /// In ja, this message translates to:
  /// **'両方で変更'**
  String get ttsDrive_stateBothChanged;

  /// No description provided for @ttsDrive_stateTextDiffers.
  ///
  /// In ja, this message translates to:
  /// **'本文が違う'**
  String get ttsDrive_stateTextDiffers;

  /// No description provided for @ttsDrive_stateLocalOnly.
  ///
  /// In ja, this message translates to:
  /// **'この端末のみ'**
  String get ttsDrive_stateLocalOnly;

  /// No description provided for @ttsDrive_stateDriveOnly.
  ///
  /// In ja, this message translates to:
  /// **'ドライブのみ'**
  String get ttsDrive_stateDriveOnly;

  /// No description provided for @ttsDrive_writtenBy.
  ///
  /// In ja, this message translates to:
  /// **'ドライブ: {device}・{time}'**
  String ttsDrive_writtenBy(String device, String time);

  /// No description provided for @ttsDrive_missingVoices.
  ///
  /// In ja, this message translates to:
  /// **'参照音声 {names} がこの端末にありません'**
  String ttsDrive_missingVoices(String names);

  /// No description provided for @ttsDrive_noteInUse.
  ///
  /// In ja, this message translates to:
  /// **'再生中・生成中のため操作できません'**
  String get ttsDrive_noteInUse;

  /// No description provided for @ttsDrive_noteNoLocalText.
  ///
  /// In ja, this message translates to:
  /// **'この端末に本文がないため読み出せません。小説を更新して話を揃えてください'**
  String get ttsDrive_noteNoLocalText;

  /// No description provided for @ttsDrive_noteTextDiffers.
  ///
  /// In ja, this message translates to:
  /// **'この端末とドライブで本文が違うため読み出せません'**
  String get ttsDrive_noteTextDiffers;

  /// No description provided for @ttsDrive_noteStaleAudio.
  ///
  /// In ja, this message translates to:
  /// **'音声が今の本文と合っていないため書き込めません'**
  String get ttsDrive_noteStaleAudio;

  /// No description provided for @ttsDrive_noteNewerFormat.
  ///
  /// In ja, this message translates to:
  /// **'新しい版のアプリで書き込まれているため読み出せません'**
  String get ttsDrive_noteNewerFormat;

  /// No description provided for @ttsDrive_pushAll.
  ///
  /// In ja, this message translates to:
  /// **'すべて書き込む'**
  String get ttsDrive_pushAll;

  /// No description provided for @ttsDrive_pullAll.
  ///
  /// In ja, this message translates to:
  /// **'すべて読み出す'**
  String get ttsDrive_pullAll;

  /// No description provided for @ttsDrive_pushSelected.
  ///
  /// In ja, this message translates to:
  /// **'選んだ話を書き込む'**
  String get ttsDrive_pushSelected;

  /// No description provided for @ttsDrive_pullSelected.
  ///
  /// In ja, this message translates to:
  /// **'選んだ話を読み出す'**
  String get ttsDrive_pullSelected;

  /// No description provided for @ttsDrive_deleteSelected.
  ///
  /// In ja, this message translates to:
  /// **'選んだ話をドライブから削除'**
  String get ttsDrive_deleteSelected;

  /// No description provided for @ttsDrive_confirmPushTitle.
  ///
  /// In ja, this message translates to:
  /// **'ドライブの版を上書きしますか？'**
  String get ttsDrive_confirmPushTitle;

  /// No description provided for @ttsDrive_confirmPullTitle.
  ///
  /// In ja, this message translates to:
  /// **'この端末の版を上書きしますか？'**
  String get ttsDrive_confirmPullTitle;

  /// No description provided for @ttsDrive_confirmPushBody.
  ///
  /// In ja, this message translates to:
  /// **'次の話のドライブの版は、この端末が前回やりとりした後に書き込まれています。'**
  String get ttsDrive_confirmPushBody;

  /// No description provided for @ttsDrive_confirmPullBody.
  ///
  /// In ja, this message translates to:
  /// **'次の話は、この端末が前回やりとりした後にこの端末で変更されています。'**
  String get ttsDrive_confirmPullBody;

  /// No description provided for @ttsDrive_confirmEntry.
  ///
  /// In ja, this message translates to:
  /// **'第{episode}話（ドライブ: {device}・{time}）'**
  String ttsDrive_confirmEntry(int episode, String device, String time);

  /// No description provided for @ttsDrive_confirmOverwrite.
  ///
  /// In ja, this message translates to:
  /// **'上書きする'**
  String get ttsDrive_confirmOverwrite;

  /// No description provided for @ttsDrive_confirmSkip.
  ///
  /// In ja, this message translates to:
  /// **'この{count}話を除いて続ける'**
  String ttsDrive_confirmSkip(int count);

  /// No description provided for @ttsDrive_abort.
  ///
  /// In ja, this message translates to:
  /// **'取りやめる'**
  String get ttsDrive_abort;

  /// No description provided for @ttsDrive_deleteTitle.
  ///
  /// In ja, this message translates to:
  /// **'ドライブから削除しますか？'**
  String get ttsDrive_deleteTitle;

  /// No description provided for @ttsDrive_deleteEpisodesBody.
  ///
  /// In ja, this message translates to:
  /// **'選んだ{count}話の音声をドライブから削除します。この端末の音声は消えません。'**
  String ttsDrive_deleteEpisodesBody(int count);

  /// No description provided for @ttsDrive_deleteNovelBody.
  ///
  /// In ja, this message translates to:
  /// **'「{title}」の音声をすべてドライブから削除します。この端末の音声は消えません。'**
  String ttsDrive_deleteNovelBody(String title);

  /// No description provided for @ttsDrive_delete.
  ///
  /// In ja, this message translates to:
  /// **'削除'**
  String get ttsDrive_delete;

  /// No description provided for @ttsDrive_progressEpisodes.
  ///
  /// In ja, this message translates to:
  /// **'{done} / {total} 話'**
  String ttsDrive_progressEpisodes(int done, int total);

  /// No description provided for @ttsDrive_progressFiles.
  ///
  /// In ja, this message translates to:
  /// **'ファイル {done} / {total}'**
  String ttsDrive_progressFiles(int done, int total);

  /// No description provided for @ttsDrive_cancel.
  ///
  /// In ja, this message translates to:
  /// **'キャンセル'**
  String get ttsDrive_cancel;

  /// No description provided for @ttsDrive_resultDone.
  ///
  /// In ja, this message translates to:
  /// **'{count}話を転送しました'**
  String ttsDrive_resultDone(int count);

  /// No description provided for @ttsDrive_resultSkippedInUse.
  ///
  /// In ja, this message translates to:
  /// **'{count}話は再生中・生成中のため飛ばしました'**
  String ttsDrive_resultSkippedInUse(int count);

  /// No description provided for @ttsDrive_resultSkippedNotAllowed.
  ///
  /// In ja, this message translates to:
  /// **'{count}話は今の状態では操作できないため飛ばしました'**
  String ttsDrive_resultSkippedNotAllowed(int count);

  /// No description provided for @ttsDrive_resultCancelled.
  ///
  /// In ja, this message translates to:
  /// **'キャンセルしました。途中の話は操作前のままです。'**
  String get ttsDrive_resultCancelled;

  /// No description provided for @ttsDrive_resultFailed.
  ///
  /// In ja, this message translates to:
  /// **'第{episode}話で失敗しました: {reason}'**
  String ttsDrive_resultFailed(int episode, String reason);

  /// No description provided for @ttsDrive_resultDeleted.
  ///
  /// In ja, this message translates to:
  /// **'ドライブから削除しました'**
  String get ttsDrive_resultDeleted;

  /// No description provided for @ttsDrive_errorIncomplete.
  ///
  /// In ja, this message translates to:
  /// **'ドライブの版が不完全です。書き込んだ端末から書き込み直してください。'**
  String get ttsDrive_errorIncomplete;

  /// No description provided for @ttsDrive_errorReauth.
  ///
  /// In ja, this message translates to:
  /// **'再ログインが必要です。設定の同期タブからログインし直してください。'**
  String get ttsDrive_errorReauth;

  /// No description provided for @ttsDrive_errorAudio.
  ///
  /// In ja, this message translates to:
  /// **'この端末では音声を MP3 に変換できません（LAME ライブラリがありません）。'**
  String get ttsDrive_errorAudio;

  /// No description provided for @ttsDrive_manageAudio.
  ///
  /// In ja, this message translates to:
  /// **'音声の管理'**
  String get ttsDrive_manageAudio;

  /// No description provided for @ttsDrive_libraryTitle.
  ///
  /// In ja, this message translates to:
  /// **'ドライブの読み上げ音声'**
  String get ttsDrive_libraryTitle;

  /// No description provided for @ttsDrive_libraryTotal.
  ///
  /// In ja, this message translates to:
  /// **'合計 {size}'**
  String ttsDrive_libraryTotal(String size);

  /// No description provided for @ttsDrive_libraryNovel.
  ///
  /// In ja, this message translates to:
  /// **'{count}話・{size}'**
  String ttsDrive_libraryNovel(int count, String size);

  /// No description provided for @ttsDrive_libraryNotHere.
  ///
  /// In ja, this message translates to:
  /// **'この端末にありません'**
  String get ttsDrive_libraryNotHere;

  /// No description provided for @ttsDrive_libraryEmpty.
  ///
  /// In ja, this message translates to:
  /// **'ドライブに読み上げ音声はありません。'**
  String get ttsDrive_libraryEmpty;

  /// No description provided for @ttsDrive_libraryOpen.
  ///
  /// In ja, this message translates to:
  /// **'開く'**
  String get ttsDrive_libraryOpen;

  /// No description provided for @ttsDrive_libraryDelete.
  ///
  /// In ja, this message translates to:
  /// **'ドライブから削除'**
  String get ttsDrive_libraryDelete;

  /// No description provided for @ttsBulk_menuItem.
  ///
  /// In ja, this message translates to:
  /// **'読み上げ音声の一括生成'**
  String get ttsBulk_menuItem;

  /// No description provided for @ttsBulk_empty.
  ///
  /// In ja, this message translates to:
  /// **'この小説には話がありません。'**
  String get ttsBulk_empty;

  /// No description provided for @ttsBulk_loadFailed.
  ///
  /// In ja, this message translates to:
  /// **'読み込めませんでした: {error}'**
  String ttsBulk_loadFailed(String error);

  /// No description provided for @ttsBulk_stateNone.
  ///
  /// In ja, this message translates to:
  /// **'未生成'**
  String get ttsBulk_stateNone;

  /// No description provided for @ttsBulk_statePartial.
  ///
  /// In ja, this message translates to:
  /// **'一部のみ {done}/{total}'**
  String ttsBulk_statePartial(int done, int total);

  /// No description provided for @ttsBulk_stateCompleted.
  ///
  /// In ja, this message translates to:
  /// **'完了'**
  String get ttsBulk_stateCompleted;

  /// No description provided for @ttsBulk_stateTextDiffers.
  ///
  /// In ja, this message translates to:
  /// **'本文が違う'**
  String get ttsBulk_stateTextDiffers;

  /// No description provided for @ttsBulk_countLabel.
  ///
  /// In ja, this message translates to:
  /// **'話数'**
  String get ttsBulk_countLabel;

  /// No description provided for @ttsBulk_selectFromCurrent.
  ///
  /// In ja, this message translates to:
  /// **'今読んでいる話から選ぶ'**
  String get ttsBulk_selectFromCurrent;

  /// No description provided for @ttsBulk_selectAllPending.
  ///
  /// In ja, this message translates to:
  /// **'未生成をすべて選ぶ'**
  String get ttsBulk_selectAllPending;

  /// No description provided for @ttsBulk_clearSelection.
  ///
  /// In ja, this message translates to:
  /// **'選択を解除'**
  String get ttsBulk_clearSelection;

  /// No description provided for @ttsBulk_start.
  ///
  /// In ja, this message translates to:
  /// **'{count} 話を生成'**
  String ttsBulk_start(int count);

  /// No description provided for @ttsBulk_progressEpisode.
  ///
  /// In ja, this message translates to:
  /// **'{current} / {total} 話: {name}'**
  String ttsBulk_progressEpisode(int current, int total, String name);

  /// No description provided for @ttsBulk_progressSentence.
  ///
  /// In ja, this message translates to:
  /// **'{current} / {total} 文'**
  String ttsBulk_progressSentence(int current, int total);

  /// No description provided for @ttsBulk_loadingModel.
  ///
  /// In ja, this message translates to:
  /// **'モデルを読み込み中…'**
  String get ttsBulk_loadingModel;

  /// No description provided for @ttsBulk_cancel.
  ///
  /// In ja, this message translates to:
  /// **'中断'**
  String get ttsBulk_cancel;

  /// No description provided for @ttsBulk_cancelling.
  ///
  /// In ja, this message translates to:
  /// **'中断しています…'**
  String get ttsBulk_cancelling;

  /// No description provided for @ttsBulk_close.
  ///
  /// In ja, this message translates to:
  /// **'閉じる'**
  String get ttsBulk_close;

  /// No description provided for @ttsBulk_resultDone.
  ///
  /// In ja, this message translates to:
  /// **'{count} 話の生成が終わりました。'**
  String ttsBulk_resultDone(int count);

  /// No description provided for @ttsBulk_resultCancelled.
  ///
  /// In ja, this message translates to:
  /// **'中断しました。生成済みの文は残っています。'**
  String get ttsBulk_resultCancelled;

  /// No description provided for @ttsBulk_resultFailures.
  ///
  /// In ja, this message translates to:
  /// **'{count} 話は途中で失敗しました。もう一度選ぶと続きから生成します。'**
  String ttsBulk_resultFailures(int count);

  /// No description provided for @ttsBulk_resultStopped.
  ///
  /// In ja, this message translates to:
  /// **'続けられないため停止しました。'**
  String get ttsBulk_resultStopped;

  /// No description provided for @ttsBulk_failureEntry.
  ///
  /// In ja, this message translates to:
  /// **'{name}: {reason}'**
  String ttsBulk_failureEntry(String name, String reason);

  /// No description provided for @ttsBulk_reasonUnknown.
  ///
  /// In ja, this message translates to:
  /// **'理由は不明です'**
  String get ttsBulk_reasonUnknown;

  /// No description provided for @ttsBulk_reasonTextChanged.
  ///
  /// In ja, this message translates to:
  /// **'選んだ後に本文が変わりました'**
  String get ttsBulk_reasonTextChanged;

  /// No description provided for @ttsBulk_blockSpeaking.
  ///
  /// In ja, this message translates to:
  /// **'読み上げを停止してから開始してください。'**
  String get ttsBulk_blockSpeaking;

  /// No description provided for @ttsBulk_rebuildTitle.
  ///
  /// In ja, this message translates to:
  /// **'本文が変わった話を作り直しますか？'**
  String get ttsBulk_rebuildTitle;

  /// No description provided for @ttsBulk_rebuildBody.
  ///
  /// In ja, this message translates to:
  /// **'次の話は、音声を作った後に本文が変わっています。作り直すと、古い音声と文ごとの編集内容（読み・スキップ・メモ・参照音声）は失われます。'**
  String get ttsBulk_rebuildBody;

  /// No description provided for @ttsBulk_rebuildConfirm.
  ///
  /// In ja, this message translates to:
  /// **'作り直す'**
  String get ttsBulk_rebuildConfirm;

  /// No description provided for @ttsBulk_abort.
  ///
  /// In ja, this message translates to:
  /// **'取りやめる'**
  String get ttsBulk_abort;

  /// No description provided for @ttsBulk_closeTitle.
  ///
  /// In ja, this message translates to:
  /// **'生成を中断しますか？'**
  String get ttsBulk_closeTitle;

  /// No description provided for @ttsBulk_closeBody.
  ///
  /// In ja, this message translates to:
  /// **'生成済みの文は残ります。'**
  String get ttsBulk_closeBody;

  /// No description provided for @ttsBulk_closeConfirm.
  ///
  /// In ja, this message translates to:
  /// **'中断して閉じる'**
  String get ttsBulk_closeConfirm;

  /// No description provided for @ttsBulk_keepGoing.
  ///
  /// In ja, this message translates to:
  /// **'生成を続ける'**
  String get ttsBulk_keepGoing;

  /// No description provided for @settings_ttsContinuousPlayback.
  ///
  /// In ja, this message translates to:
  /// **'次の話を続けて再生'**
  String get settings_ttsContinuousPlayback;

  /// No description provided for @settings_ttsContinuousPlaybackDescription.
  ///
  /// In ja, this message translates to:
  /// **'話の終わりまで再生したら、音声がすべて揃っている次の話へ進みます。'**
  String get settings_ttsContinuousPlaybackDescription;

  /// No description provided for @tts_nextEpisodeIncomplete.
  ///
  /// In ja, this message translates to:
  /// **'「{episode}」の音声が揃っていないため、読み上げを終了しました。'**
  String tts_nextEpisodeIncomplete(String episode);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'ja', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'ja':
      return AppLocalizationsJa();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
