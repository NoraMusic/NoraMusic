import AVFAudio
import Flutter
import Foundation
import UIKit

/// Plays sandbox audio files through the same signal chain that receives equalizer changes.
final class NoraFilePlayer: NSObject, FlutterPlugin, FlutterStreamHandler {
  private enum SettingsError: Error { case invalidEqualizer }
  private final class Graph {
    let engine = AVAudioEngine()
    let route = AVAudioSession.sharedInstance().currentRoute
    let player = AVAudioPlayerNode()
    let converter = AVAudioMixerNode()
    let equalizer = AVAudioUnitEQ(numberOfBands: 10)
    let timePitch = AVAudioUnitTimePitch()

    init(file: AVAudioFile) {
      let source = file.processingFormat
      let format = AVAudioFormat(
        standardFormatWithSampleRate: max(source.sampleRate, 44_100), channels: 2
      )!
      for node in [player, converter, equalizer, timePitch] as [AVAudioNode] {
        engine.attach(node)
      }
      engine.connect(player, to: converter, format: source)
      engine.connect(converter, to: equalizer, format: format)
      engine.connect(equalizer, to: timePitch, format: format)
      engine.connect(timePitch, to: engine.mainMixerNode, format: format)
      for (band, frequency) in zip(equalizer.bands, NoraFilePlayer.frequencies) {
        band.filterType = .parametric
        band.frequency = frequency
        band.bandwidth = 1
      }
    }
  }

  private static let frequencies: [Float] = [31, 62, 125, 250, 500, 1_000, 2_000, 4_000, 8_000, 16_000]
  private var gains = Array(repeating: Float(0), count: frequencies.count)
  private var preamp: Float = 0
  private var balance: Float = 0
  private var speed: Float = 1
  private var volume: Float = 1
  private var file: AVAudioFile?
  private var graph: Graph?
  private var operation = -1
  private var scheduleId = 0
  private var revision = 0
  private var position: AVAudioFramePosition = 0
  private var startFrame: AVAudioFramePosition = 0
  private var playing = false
  private var completed = false
  private var timer: Timer?
  private var observer: NSObjectProtocol?
  private var sink: FlutterEventSink?
  private var secondary: NoraFilePlayer?
  private var foreground = UIApplication.shared.applicationState == .active

  override init() {
    super.init()
    NotificationCenter.default.addObserver(
      self, selector: #selector(leaveForeground),
      name: UIApplication.willResignActiveNotification, object: nil)
    NotificationCenter.default.addObserver(
      self, selector: #selector(enterForeground),
      name: UIApplication.didBecomeActiveNotification, object: nil)
  }

  deinit {
    timer?.invalidate()
    if let observer { NotificationCenter.default.removeObserver(observer) }
    NotificationCenter.default.removeObserver(self)
  }

  static func register(with registrar: FlutterPluginRegistrar) {
    let player = NoraFilePlayer()
    let secondary = NoraFilePlayer()
    player.secondary = secondary
    let messenger = registrar.messenger()
    for name in ["noramusic/ios_file_player", "noramusic/audio_effects", "noramusic/audio_routes"] {
      let channel = FlutterMethodChannel(name: name, binaryMessenger: messenger)
      registrar.addMethodCallDelegate(player, channel: channel)
    }
    FlutterEventChannel(name: "noramusic/ios_file_player_events", binaryMessenger: messenger)
      .setStreamHandler(player)
    let secondaryChannel = FlutterMethodChannel(
      name: "noramusic/ios_file_player_secondary", binaryMessenger: messenger)
    registrar.addMethodCallDelegate(secondary, channel: secondaryChannel)
    FlutterEventChannel(
      name: "noramusic/ios_file_player_secondary_events", binaryMessenger: messenger
    ).setStreamHandler(secondary)
    FlutterEventChannel(name: "noramusic/audio_route_events", binaryMessenger: messenger)
      .setStreamHandler(NoraAudioRouteEvents())
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let arguments = call.arguments as? [String: Any] ?? [:]
    do {
      switch call.method {
      case "apply":
        try apply(arguments)
        try secondary?.apply(arguments)
        result(["equalizer": true, "balance": true])
        return
      case "current":
        result(NoraAudioRouteEvents.current())
        return
      case "speed":
        updatePosition()
        speed = (arguments["value"] as? NSNumber)?.floatValue ?? 1
        if let graph { configureSpeed(graph) }
      case "volume":
        volume = (arguments["value"] as? NSNumber)?.floatValue ?? 1
        graph?.converter.outputVolume = volume
        result(nil)
        return
      case "position":
        guard (arguments["operation"] as? Int) == operation else {
          result(nil)
          return
        }
        updatePosition()
        result(positionMicroseconds)
        return
      default:
        guard let requested = arguments["operation"] as? Int, requested >= operation else {
          result(snapshot())
          return
        }
        switch call.method {
        case "load":
          stopGraph()
          file = nil
          position = 0
          completed = false
          operation = requested
          guard let path = arguments["path"] as? String else {
            throw CocoaError(.fileReadInvalidFileName)
          }
          file = try openFile(path)
        case "stop":
          stopGraph()
          file = nil
          position = 0
          completed = false
          operation = requested
        case "play" where requested == operation:
          if !playing {
            if completed { position = 0 }
            try start()
          }
        case "pause" where requested == operation:
          updatePosition()
          stopGraph()
        case "seek" where requested == operation:
          if let file, let micros = arguments["position"] as? Int {
            let resume = playing
            stopGraph()
            let target = Double(micros) * file.processingFormat.sampleRate / 1_000_000
            position = AVAudioFramePosition(min(max(0, target), Double(file.length)))
            completed = position == file.length
            if resume && !completed { try start() }
          }
        default:
          result(FlutterMethodNotImplemented)
          return
        }
      }
      publish()
      result(snapshot())
    } catch {
      publish()
      result(FlutterError(code: "IOS_AUDIO", message: error.localizedDescription, details: nil))
    }
  }

  private func openFile(_ path: String) throws -> AVAudioFile {
    let url = URL(fileURLWithPath: path).resolvingSymlinksInPath()
    let home = URL(fileURLWithPath: NSHomeDirectory()).resolvingSymlinksInPath()
    guard url.path.hasPrefix(home.path + "/") else {
      throw CocoaError(.fileReadNoPermission)
    }
    let file = try AVAudioFile(forReading: url)
    guard file.length > 0, file.length <= AVAudioFramePosition(AVAudioFrameCount.max),
          (1...2).contains(file.processingFormat.channelCount),
          (8_000...192_000).contains(file.processingFormat.sampleRate)
    else { throw CocoaError(.fileReadUnsupportedScheme) }
    return file
  }

  private func start() throws {
    guard let file, position < file.length else { return }
    let graph = Graph(file: file)
    configure(graph)
    configureSpeed(graph)
    graph.converter.outputVolume = volume
    try graph.engine.start()
    self.graph = graph
    completed = false
    playing = true
    startFrame = position
    scheduleId += 1
    let currentSchedule = scheduleId
    graph.player.scheduleSegment(
      file, startingFrame: position, frameCount: AVAudioFrameCount(file.length - position),
      at: nil, completionCallbackType: .dataPlayedBack
    ) { [weak self, weak graph] _ in
      DispatchQueue.main.async { [weak self, weak graph] in
        guard let self, let graph, self.scheduleId == currentSchedule,
              graph.engine.isRunning else { return }
        self.position = self.file?.length ?? 0
        self.completed = true
        self.stopGraph()
        self.publish()
      }
    }
    graph.player.play()
    observer = NotificationCenter.default.addObserver(
      forName: .AVAudioEngineConfigurationChange, object: graph.engine, queue: nil
    ) { [weak self, weak graph] _ in
      // Tear down the old graph outside AVAudioEngine's notification callback.
      DispatchQueue.main.async { [weak self, weak graph] in
        guard let self, let graph, graph === self.graph, let file = self.file else { return }
        self.updatePosition()
        self.position = min(self.position, file.length - 1)
        let routeLost = NoraAudioSessionEvents.didLosePrivateOutput(from: graph.route)
        self.stopGraph()
        self.publish(event: routeLost ? "routeLost" : "configurationChanged")
      }
    }
    startPositionTimer()
  }

  private func startPositionTimer() {
    guard playing, foreground, sink != nil, timer == nil else { return }
    let timer = Timer(timeInterval: 0.35, repeats: true) { [weak self] _ in
      self?.updatePosition()
      self?.publish()
    }
    timer.tolerance = 0.05
    self.timer = timer
    RunLoop.main.add(timer, forMode: .common)
  }

  private func stopPositionTimer() {
    timer?.invalidate()
    timer = nil
  }

  @objc private func leaveForeground() {
    foreground = false
    stopPositionTimer()
    if playing {
      updatePosition()
      publish()
    }
  }

  @objc private func enterForeground() {
    foreground = true
    if playing {
      updatePosition()
      publish()
      startPositionTimer()
    }
  }

  private func updatePosition() {
    guard playing, let file, let node = graph?.player,
          let rendered = node.lastRenderTime, let time = node.playerTime(forNodeTime: rendered)
    else { return }
    position = max(position, min(file.length, startFrame + time.sampleTime))
  }

  private func stopGraph() {
    scheduleId += 1
    playing = false
    stopPositionTimer()
    if let observer { NotificationCenter.default.removeObserver(observer) }
    observer = nil
    graph?.player.stop()
    graph?.engine.stop()
    graph = nil
  }

  private func apply(_ arguments: [String: Any]) throws {
    guard let values = arguments["bands"] as? [NSNumber], values.count == Self.frequencies.count,
          values.allSatisfy({ $0.floatValue.isFinite && (-12...12).contains($0.floatValue) })
    else { throw SettingsError.invalidEqualizer }
    gains = values.map(\.floatValue)
    if arguments["bass"] as? Bool == true {
      for index in 0..<3 { gains[index] = min(12, gains[index] + 3) }
    }
    preamp = (arguments["preampDb"] as? NSNumber)?.floatValue ?? 0
    balance = arguments["balanceEnabled"] as? Bool == true
      ? (arguments["balance"] as? NSNumber)?.floatValue ?? 0 : 0
    if let graph { configure(graph) }
  }

  private func configure(_ graph: Graph) {
    for (band, gain) in zip(graph.equalizer.bands, gains) {
      band.gain = gain
      band.bypass = gain == 0
    }
    graph.equalizer.globalGain = preamp
    graph.equalizer.bypass = preamp == 0 && gains.allSatisfy { $0 == 0 }
    graph.converter.pan = balance
  }

  private func configureSpeed(_ graph: Graph) {
    graph.timePitch.rate = speed
    graph.timePitch.bypass = speed == 1
  }

  private var positionMicroseconds: Int {
    let rate = file?.processingFormat.sampleRate ?? 1
    return Int((Double(position) * 1_000_000 / rate).rounded())
  }

  private func snapshot() -> [String: Any] {
    let rate = file?.processingFormat.sampleRate ?? 1
    return [
      "operation": operation, "revision": revision,
      "state": file == nil ? "idle" : (completed ? "completed" : "ready"),
      "playing": playing,
      "position": positionMicroseconds,
      "duration": Int((Double(file?.length ?? 0) * 1_000_000 / rate).rounded()),
    ]
  }

  private func publish(event: String? = nil) {
    revision += 1
    var state = snapshot()
    state["event"] = event
    sink?(state)
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  {
    sink = events
    updatePosition()
    publish()
    startPositionTimer()
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    stopPositionTimer()
    return nil
  }
}

private final class NoraAudioRouteEvents: NSObject, FlutterStreamHandler {
  private var observer: NSObjectProtocol?

  static func current() -> [String: Any]? {
    guard let output = AVAudioSession.sharedInstance().currentRoute.outputs.first else { return nil }
    let kind: String
    switch output.portType {
    case .builtInSpeaker, .builtInReceiver: kind = "builtinSpeaker"
    case .headphones, .lineOut: kind = "wiredHeadphone"
    case .bluetoothA2DP, .bluetoothLE, .bluetoothHFP: kind = "bluetooth"
    case .carAudio: kind = "car"
    case .usbAudio: kind = "usb"
    case .airPlay: kind = "remote"
    default: kind = "unknown"
    }
    return ["kind": kind, "key": output.uid, "name": output.portName, "remote": kind == "remote"]
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  {
    _ = onCancel(withArguments: nil)
    events(Self.current())
    observer = NotificationCenter.default.addObserver(
      forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main
    ) { _ in events(Self.current()) }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    if let observer { NotificationCenter.default.removeObserver(observer) }
    observer = nil
    return nil
  }
}
