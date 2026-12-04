import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  private(set) var playbackRequests: NoraPlaybackRequests?
  private var sharedEngine: FlutterEngine?

  func playbackEngine() -> FlutterEngine? {
    if let sharedEngine { return sharedEngine }
    let engine = FlutterEngine(name: "NoraMusic", project: nil, allowHeadlessExecution: true)
    guard engine.run() else { return nil }
    GeneratedPluginRegistrant.register(with: engine)
    if let registrar = engine.registrar(forPlugin: "NoraPlatform") {
      NoraPlatform.register(with: registrar)
    }
    playbackRequests = NoraPlaybackRequests(messenger: engine.binaryMessenger)
    sharedEngine = engine
    return engine
  }
}
