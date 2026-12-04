import AppIntents
import Flutter
import UIKit

struct ResumeNoraMusicIntent: AudioPlaybackIntent {
  static let title: LocalizedStringResource = "继续播放 NoraMusic"
  static let description = IntentDescription("恢复上次在 NoraMusic 播放的歌曲。")
  static let openAppWhenRun = false
  static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

  @MainActor
  func perform() async throws -> some IntentResult {
    guard let app = UIApplication.shared.delegate as? AppDelegate,
          app.playbackEngine() != nil,
          let requests = app.playbackRequests,
          await requests.resume()
    else {
      throw ResumeError.unavailable
    }
    return .result()
  }

  private enum ResumeError: LocalizedError {
    case unavailable

    var errorDescription: String? { "当前无法恢复播放，请在 NoraMusic 检查播放状态。" }
  }
}

struct NoraMusicShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: ResumeNoraMusicIntent(),
      phrases: ["继续播放 \(.applicationName)", "用 \(.applicationName) 接着播放"],
      shortTitle: "继续播放 NoraMusic",
      systemImageName: "play.fill"
    )
  }
}

/// Holds the system action open until the shared Dart player has responded.
@MainActor
final class NoraPlaybackRequests {
  private let channel: FlutterMethodChannel
  private var ready = false
  private var nextRequest = 0
  private var requests: [Int: CheckedContinuation<Bool, Never>] = [:]

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "noramusic/playback_requests", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterMethodNotImplemented)
        return
      }
      switch call.method {
      case "ready":
        if !ready {
          ready = true
          for request in Array(requests.keys) { send(request) }
        }
        result(nil)
      case "canResume":
        result((call.arguments as? Int).map { self.requests[$0] != nil } ?? false)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  func resume() async -> Bool {
    nextRequest += 1
    let request = nextRequest
    return await withTaskCancellationHandler {
      await withCheckedContinuation { continuation in
        guard !Task.isCancelled else {
          continuation.resume(returning: false)
          return
        }
        requests[request] = continuation
        if ready { send(request) }
        Task { [weak self] in
          try? await Task.sleep(for: .seconds(35))
          self?.finish(request, succeeded: false)
        }
      }
    } onCancel: { [weak self] in
      Task { @MainActor in self?.finish(request, succeeded: false) }
    }
  }

  private func send(_ request: Int) {
    channel.invokeMethod("resume", arguments: request) { [weak self] result in
      self?.finish(request, succeeded: result as? Bool == true)
    }
  }

  private func finish(_ request: Int, succeeded: Bool) {
    requests.removeValue(forKey: request)?.resume(returning: succeeded)
  }
}
