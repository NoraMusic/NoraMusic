import AVFoundation
import AVKit
import Flutter
import UIKit

final class NoraPlatform: NSObject, FlutterPlugin {
  static func register(with registrar: FlutterPluginRegistrar) {
    NoraFilePlayer.register(with: registrar)
    NoraLxRuntime.register(with: registrar)
    let platform = NoraPlatform()
    let messenger = registrar.messenger()
    for name in ["noramusic/download_tags", "noramusic/system"] {
      let channel = FlutterMethodChannel(name: name, binaryMessenger: messenger)
      registrar.addMethodCallDelegate(platform, channel: channel)
    }
    FlutterEventChannel(
      name: "noramusic/ios_audio_session", binaryMessenger: messenger
    ).setStreamHandler(NoraAudioSessionEvents())
    registrar.register(NoraChromeFactory(messenger: messenger), withId: "noramusic/ios_chrome")
    registrar.register(NoraAirPlayFactory(), withId: "noramusic/ios_airplay")
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any]
    switch call.method {
    case "read":
      guard let path = args?["path"] as? String else {
        result(nil)
        return
      }
      let includeArtwork = args?["includeArtwork"] as? Bool ?? true
      Task { @MainActor in
        result(await Self.metadata(path: path, includeArtwork: includeArtwork))
      }
    case "appInfo":
      let info = Bundle.main.infoDictionary
      result([
        "version": info?["CFBundleShortVersionString"] as? String ?? "0.0.0",
        "buildNumber": info?["CFBundleVersion"] as? String ?? "0",
        "target": "ios",
      ])
    case "shareText":
      guard let text = args?["text"] as? String, !text.isEmpty,
        let presenter = Self.presenter()
      else {
        result(FlutterError(code: "SHARE_UNAVAILABLE", message: nil, details: nil))
        return
      }
      let share = UIActivityViewController(activityItems: [text], applicationActivities: nil)
      share.popoverPresentationController?.sourceView = presenter.view
      share.popoverPresentationController?.sourceRect = CGRect(
        x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 1, height: 1)
      presenter.present(share, animated: true)
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private static func presenter() -> UIViewController? {
    let scene = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .first { $0.activationState == .foregroundActive }
    var presenter = scene?.keyWindow?.rootViewController
    while let next = presenter?.presentedViewController { presenter = next }
    return presenter
  }

  private static func libraryRoot() throws -> URL {
    try FileManager.default.url(
      for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
    ).appending(path: "NoraMusic", directoryHint: .isDirectory)
  }

  private static func metadata(path: String, includeArtwork: Bool) async -> [String: Any]? {
    guard let root = try? libraryRoot().resolvingSymlinksInPath() else {
      return nil
    }
    let file = URL(fileURLWithPath: path).resolvingSymlinksInPath()
    guard ["Imports", "Downloads"].contains(where: {
      file.path.hasPrefix(root.appending(path: $0).path + "/")
    }) else { return nil }

    let asset = AVURLAsset(url: file)
    guard let common = try? await asset.load(.commonMetadata) else { return nil }
    var output: [String: Any] = [:]
    for (identifier, key) in [
      (AVMetadataIdentifier.commonIdentifierTitle, "title"),
      (.commonIdentifierArtist, "artist"),
      (.commonIdentifierAlbumName, "album"),
    ] {
      if let item = AVMetadataItem.metadataItems(from: common, filteredByIdentifier: identifier).first,
        let value = try? await item.load(.stringValue), !value.isEmpty
      {
        output[key] = value
      }
    }
    if includeArtwork {
      let id3 = (try? await asset.loadMetadata(for: .id3Metadata)) ?? []
      var pictures = AVMetadataItem.metadataItems(
        from: common, filteredByIdentifier: .commonIdentifierArtwork
      ) + AVMetadataItem.metadataItems(from: id3, filteredByIdentifier: .id3MetadataAttachedPicture)
      if pictures.isEmpty, let items = try? await asset.loadMetadata(for: .iTunesMetadata) {
        pictures = AVMetadataItem.metadataItems(from: items, filteredByIdentifier: .iTunesMetadataCoverArt)
      }
      for picture in pictures {
        if let data = try? await picture.load(.dataValue), !data.isEmpty, data.count <= 8 * 1024 * 1024 {
          output["artwork"] = FlutterStandardTypedData(bytes: data)
          break
        }
      }
      if let item = AVMetadataItem.metadataItems(
        from: id3, filteredByIdentifier: .id3MetadataUnsynchronizedLyric
      ).first,
        let lyrics = try? await item.load(.stringValue), lyrics.utf8.count <= 2 * 1024 * 1024
      {
        output["lyrics"] = lyrics
      }
    }
    if let duration = try? await asset.load(.duration), duration.seconds.isFinite {
      output["trackLength"] = String(duration.seconds)
    }
    return output
  }
}

private final class NoraAirPlayFactory: NSObject, FlutterPlatformViewFactory {
  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?)
    -> FlutterPlatformView
  {
    NoraAirPlayView(frame: frame)
  }
}

private final class NoraAirPlayView: NSObject, FlutterPlatformView {
  private let picker: AVRoutePickerView

  init(frame: CGRect) {
    picker = AVRoutePickerView(frame: frame)
    picker.prioritizesVideoDevices = false
    picker.tintColor = .label
    picker.accessibilityLabel = "AirPlay"
  }

  func view() -> UIView { picker }
}
