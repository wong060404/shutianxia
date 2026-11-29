import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private static let backupChannelName = "app.shutianxia/ios_backup"

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    // Register iOS backup exclusion channel so re-downloadable public-domain books
    // and future TTS audio caches obey Apple's iOS Data Storage Guidelines.
    let backupChannel = FlutterMethodChannel(
      name: Self.backupChannelName,
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    backupChannel.setMethodCallHandler { call, result in
      guard call.method == "setExcludedFromBackup" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard
        let args = call.arguments as? [String: Any],
        let path = args["path"] as? String
      else {
        result(
          FlutterError(
            code: "INVALID_ARGS",
            message: "Expected 'path' String argument",
            details: nil
          )
        )
        return
      }
      let excluded = (args["excluded"] as? Bool) ?? true
      var url = URL(fileURLWithPath: path)
      do {
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = excluded
        try url.setResourceValues(resourceValues)
        result(true)
      } catch {
        result(
          FlutterError(
            code: "BACKUP_FLAG_ERROR",
            message: error.localizedDescription,
            details: path
          )
        )
      }
    }

    // Register native audiobook playback, AVSpeechSynthesizer, Lock Screen, and
    // AirPods remote command bridge.
    AudiobookBridge.register(
      with: engineBridge.applicationRegistrar.messenger()
    )
  }
}
