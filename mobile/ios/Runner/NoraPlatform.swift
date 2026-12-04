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
    for name in ["noramusic/download_tags", "noramusic/system", "noramusic/audio_cache"] {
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
    case "analyzeEdge":
      guard let path = args?["path"] as? String,
        let window = args?["windowMs"] as? Int,
        let frame = args?["frameMs"] as? Int
      else { result(nil); return }
      let tail = args?["tail"] as? Bool == true
      Task { @MainActor in
        result(await Task.detached(priority: .utility) {
          Self.analyzeEdge(path: path, tail: tail, windowMs: window, frameMs: frame)
        }.value)
      }
    case "availableBytes":
      Task { @MainActor in
        let bytes = await Task.detached(priority: .utility) {
          let root = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
          guard let root else { return nil as Int64? }
          let capacity = try? root.resourceValues(forKeys: [.volumeAvailableCapacityForOpportunisticUsageKey])
          return capacity?.volumeAvailableCapacityForOpportunisticUsage
        }.value
        result(bytes.map { NSNumber(value: $0) })
      }
    case "validate":
      guard let path = args?["path"] as? String,
        let deadline = (args?["deadline"] as? NSNumber)?.doubleValue
      else {
        result(FlutterError(code: "CACHE_INVALID", message: nil, details: nil))
        return
      }
      let expected = (args?["expectedDurationMs"] as? NSNumber)?.doubleValue ?? 0
      Task { @MainActor in
        let valid = await Task.detached(priority: .utility) {
          Self.validateCachedAudio(path: path, expected: expected, deadline: deadline)
        }.value
        result(valid ? nil : FlutterError(code: "CACHE_INVALID", message: nil, details: nil))
      }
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

  private static func analyzeEdge(
    path: String, tail: Bool, windowMs: Int, frameMs: Int
  ) -> [Double]? {
    let url = URL(fileURLWithPath: path).resolvingSymlinksInPath()
    let home = URL(fileURLWithPath: NSHomeDirectory()).resolvingSymlinksInPath()
    guard url.path.hasPrefix(home.path + "/"),
      let file = try? AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
    else { return nil }
    let rate = file.processingFormat.sampleRate
    guard rate.isFinite, rate > 0, file.length > 0 else { return nil }
    let frame = AVAudioFrameCount(rate * Double(min(max(frameMs, 50), 500)) / 1_000)
    let count = min(AVAudioFramePosition(rate * Double(min(max(windowMs, 100), 12_000)) / 1_000), file.length)
    guard frame > 0,
      let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frame)
    else { return nil }
    file.framePosition = tail ? file.length - count : 0
    let channels = Int(file.processingFormat.channelCount)
    let limit = file.framePosition + count
    let deadline = ProcessInfo.processInfo.systemUptime + 4
    var levels: [Double] = []
    while file.framePosition < limit {
      guard ProcessInfo.processInfo.systemUptime < deadline else { return nil }
      let frames = AVAudioFrameCount(min(AVAudioFramePosition(frame), limit - file.framePosition))
      do { try file.read(into: buffer, frameCount: frames) } catch { return nil }
      guard let samples = buffer.floatChannelData, buffer.frameLength > 0 else { break }
      var power = 0.0
      for channel in 0..<channels {
        for index in 0..<Int(buffer.frameLength) {
          let sample = Double(samples[channel][index])
          power += sample * sample
        }
      }
      levels.append(min(1, sqrt(power / Double(Int(buffer.frameLength) * channels))))
    }
    return levels.isEmpty ? nil : levels
  }

  private static func validateCachedAudio(path: String, expected: Double, deadline: Double) -> Bool {
    guard let cache = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
    else { return false }
    let root = cache.appendingPathComponent("NoraMusic/audio-cache", isDirectory: true)
      .resolvingSymlinksInPath()
    let url = URL(fileURLWithPath: path).resolvingSymlinksInPath()
    guard url.deletingLastPathComponent().path == root.path,
      (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
    else { return false }

    do {
      let file = try AVAudioFile(forReading: url)
      let declaredFrames = file.length
      let rate = file.processingFormat.sampleRate
      guard rate.isFinite, rate > 0,
        let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 8_192)
      else { return false }
      var decodedFrames: AVAudioFramePosition = 0
      let chunk = AVAudioFramePosition(buffer.frameCapacity)
      // Streaming FLAC can leave the total sample count unset in STREAMINFO.
      while declaredFrames <= 0 || decodedFrames < declaredFrames {
        guard Date().timeIntervalSince1970 * 1_000 < deadline else { return false }
        let frames = declaredFrames > 0 ? min(chunk, declaredFrames - decodedFrames) : chunk
        do {
          try file.read(into: buffer, frameCount: AVAudioFrameCount(frames))
        } catch let error as NSError
          where error.domain == NSOSStatusErrorDomain && error.code == Int(kAudioFileEndOfFileError) {
          break
        }
        if buffer.frameLength == 0 { break }
        decodedFrames += AVAudioFramePosition(buffer.frameLength)
      }
      let requiredMs = max(expected, Double(max(0, declaredFrames)) * 1_000 / rate)
      let decodedMs = Double(decodedFrames) * 1_000 / rate
      return decodedFrames > 0 && decodedMs >= requiredMs - max(2_000, requiredMs / 100)
    } catch {
      return false
    }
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
