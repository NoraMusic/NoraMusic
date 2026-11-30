import AVFAudio
import Flutter
import Foundation

final class NoraAudioSessionEvents: NSObject, FlutterStreamHandler {
  private var observers: [NSObjectProtocol] = []
  private var sink: FlutterEventSink?

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  {
    stop()
    sink = events
    if #available(iOS 27.0, *) {
      observe(AVAudioSession.didBecomeInactiveNotification) { notice in
        guard let context = notice.userInfo?[AVAudioSession.deactivationContextKey]
            as? AVAudioSession.DeactivationContext, context.source == .system
        else { return nil }
        return context.interruptionContext?.reason == .routeDisconnected
          ? "routeLost" : "interrupted"
      }
      observe(AVAudioSession.resumptionRecommendationNotification) { notice in
        let context = notice.userInfo?[AVAudioSession.resumptionContextKey]
          as? AVAudioSession.ResumptionContext
        return context?.recommendation == .shouldResume ? "resume" : "stayPaused"
      }
    } else {
      observe(AVAudioSession.interruptionNotification) { notice in
        guard let raw = notice.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
          let type = AVAudioSession.InterruptionType(rawValue: raw)
        else { return nil }
        if type == .began {
          let reason = notice.userInfo?[AVAudioSessionInterruptionReasonKey] as? UInt
          return reason == AVAudioSession.InterruptionReason.routeDisconnected.rawValue
            ? "routeLost" : "interrupted"
        }
        let rawOptions = notice.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
        return AVAudioSession.InterruptionOptions(rawValue: rawOptions).contains(.shouldResume)
          ? "resume" : "stayPaused"
      }
    }
    observe(AVAudioSession.routeChangeNotification) { notice in
      guard let raw = notice.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
        AVAudioSession.RouteChangeReason(rawValue: raw) == .oldDeviceUnavailable,
        let previous = notice.userInfo?[AVAudioSessionRouteChangePreviousRouteKey]
          as? AVAudioSessionRouteDescription
      else { return nil }
      return Self.didLosePrivateOutput(from: previous) ? "routeLost" : nil
    }
    observe(AVAudioSession.mediaServicesWereResetNotification) { _ in "reset" }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    stop()
    return nil
  }

  static func didLosePrivateOutput(from previous: AVAudioSessionRouteDescription) -> Bool {
    let privatePorts: Set<AVAudioSession.Port> = [
      .headphones, .bluetoothA2DP, .bluetoothHFP, .bluetoothLE, .airPlay,
    ]
    let current = AVAudioSession.sharedInstance().currentRoute.outputs
    return previous.outputs.contains { port in
      privatePorts.contains(port.portType) && !current.contains { $0.uid == port.uid }
    }
  }

  private func observe(
    _ name: Notification.Name,
    map: @escaping @Sendable (Notification) -> String?
  ) {
    let observer = NotificationCenter.default.addObserver(
      forName: name, object: nil, queue: .main
    ) { [weak self] notice in
      if let event = map(notice) { self?.sink?(event) }
    }
    observers.append(observer)
  }

  private func stop() {
    for observer in observers { NotificationCenter.default.removeObserver(observer) }
    observers.removeAll()
    sink = nil
  }

  deinit { stop() }
}
