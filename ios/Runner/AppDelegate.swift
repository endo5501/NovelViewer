import Flutter
import MediaPlayer
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    registerDeviceKindChannel(with: engineBridge.pluginRegistry)
    registerNowPlayingChannel(with: engineBridge.pluginRegistry)
    registerSleepChannel(with: engineBridge.pluginRegistry)
  }

  /// Kept for the app's lifetime: the remote command targets call back into it.
  private var nowPlaying: NowPlayingBridge?

  /// Shows read-aloud playback on the lock screen and in Control Center, and
  /// passes their play, pause and track commands, and those of headphone
  /// buttons and cars, to Dart (lib/features/tts/data/now_playing_center.dart).
  private func registerNowPlayingChannel(with registry: FlutterPluginRegistry) {
    guard let registrar = registry.registrar(forPlugin: "NovelViewerNowPlaying") else {
      return
    }
    let channel = FlutterMethodChannel(
      name: "novel_viewer/now_playing",
      binaryMessenger: registrar.messenger()
    )
    let bridge = NowPlayingBridge(channel: channel)
    nowPlaying = bridge
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "update":
        guard let args = call.arguments as? [String: Any],
          let title = args["title"] as? String,
          let episode = args["episode"] as? String,
          let playing = args["playing"] as? Bool,
          let speed = args["speed"] as? Double
        else {
          result(FlutterError(code: "bad_args", message: "update needs title, episode, playing and speed", details: nil))
          return
        }
        bridge.update(title: title, episode: episode, playing: playing, speed: speed)
        result(nil)
      case "clear":
        bridge.clear()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  /// Holds off the automatic lock while Dart asks for it
  /// (lib/features/tts_bulk_generation/data/sleep_inhibitor.dart): a locked
  /// device may not use the GPU, which generation needs.
  private func registerSleepChannel(with registry: FlutterPluginRegistry) {
    guard let registrar = registry.registrar(forPlugin: "NovelViewerSleep") else {
      return
    }
    let channel = FlutterMethodChannel(
      name: "novel_viewer/sleep",
      binaryMessenger: registrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "acquire":
        UIApplication.shared.isIdleTimerDisabled = true
        result(nil)
      case "release":
        UIApplication.shared.isIdleTimerDisabled = false
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  /// Answers which kind of device this is. `dart:io` reports `ios` for an
  /// iPhone and an iPad alike, and the reader's other devices need to tell
  /// the two apart (lib/shared/platform/ios_device_kind.dart).
  private func registerDeviceKindChannel(with registry: FlutterPluginRegistry) {
    guard let registrar = registry.registrar(forPlugin: "NovelViewerDeviceKind") else {
      return
    }
    let channel = FlutterMethodChannel(
      name: "novel_viewer/device_kind",
      binaryMessenger: registrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      guard call.method == "idiom" else {
        result(FlutterMethodNotImplemented)
        return
      }
      switch UIDevice.current.userInterfaceIdiom {
      case .phone: result("phone")
      case .pad: result("pad")
      default: result("unknown")
      }
    }
  }
}

/// The now playing display and the remote commands for read-aloud playback.
///
/// Play, pause, their toggle, and next and previous track are offered. The
/// track commands stay enabled where they would lead nowhere: Dart decides
/// that when one arrives. The player knows
/// the length of the current sentence alone, so neither a position nor a
/// duration is published: shown as the episode's progress, it would be wrong.
final class NowPlayingBridge {
  private let channel: FlutterMethodChannel
  private let center = MPRemoteCommandCenter.shared()

  init(channel: FlutterMethodChannel) {
    self.channel = channel
    center.playCommand.addTarget { [weak self] _ in self?.send("play") ?? .commandFailed }
    center.pauseCommand.addTarget { [weak self] _ in self?.send("pause") ?? .commandFailed }
    center.togglePlayPauseCommand.addTarget { [weak self] _ in
      self?.send("toggle") ?? .commandFailed
    }
    center.nextTrackCommand.addTarget { [weak self] _ in self?.send("next") ?? .commandFailed }
    center.previousTrackCommand.addTarget { [weak self] _ in
      self?.send("previous") ?? .commandFailed
    }
    for command in [
      center.skipForwardCommand,
      center.skipBackwardCommand,
      center.seekForwardCommand,
      center.seekBackwardCommand,
      center.changePlaybackPositionCommand,
      center.changePlaybackRateCommand,
      center.stopCommand,
    ] {
      command.isEnabled = false
    }
    setCommandsEnabled(false)
  }

  func update(title: String, episode: String, playing: Bool, speed: Double) {
    MPNowPlayingInfoCenter.default().nowPlayingInfo = [
      MPMediaItemPropertyTitle: episode,
      MPMediaItemPropertyArtist: title,
      MPNowPlayingInfoPropertyPlaybackRate: playing ? speed : 0.0,
      MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
    ]
    setCommandsEnabled(true)
  }

  func clear() {
    MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    setCommandsEnabled(false)
  }

  private func setCommandsEnabled(_ enabled: Bool) {
    center.playCommand.isEnabled = enabled
    center.pauseCommand.isEnabled = enabled
    center.togglePlayPauseCommand.isEnabled = enabled
    center.nextTrackCommand.isEnabled = enabled
    center.previousTrackCommand.isEnabled = enabled
  }

  private func send(_ method: String) -> MPRemoteCommandHandlerStatus {
    if MPNowPlayingInfoCenter.default().nowPlayingInfo == nil {
      return .noActionableNowPlayingItem
    }
    // A platform channel must be used from the main thread. Remote command
    // handlers are not promised to run there.
    if Thread.isMainThread {
      channel.invokeMethod(method, arguments: nil)
    } else {
      DispatchQueue.main.async { [channel] in channel.invokeMethod(method, arguments: nil) }
    }
    return .success
  }
}
