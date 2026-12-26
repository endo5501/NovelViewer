import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    registerSleepChannel(messenger: flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()

    DispatchQueue.main.async { [weak self] in
      guard let self, !self.isZoomed else { return }
      self.zoom(nil)
    }
  }

  private var sleepActivity: NSObjectProtocol?

  /// Holds off idle sleep, and App Nap for a hidden window, while Dart asks
  /// for it (lib/features/tts_bulk_generation/data/sleep_inhibitor.dart). The
  /// display may still turn off.
  private func registerSleepChannel(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "novel_viewer/sleep", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "acquire":
        if let self, self.sleepActivity == nil {
          self.sleepActivity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiated,
            reason: "Generating read-aloud audio"
          )
        }
        result(nil)
      case "release":
        if let activity = self?.sleepActivity {
          ProcessInfo.processInfo.endActivity(activity)
          self?.sleepActivity = nil
        }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
