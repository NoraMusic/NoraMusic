import CryptoKit
import Flutter
import Foundation
import NoraQuickJS

/// The engine and all callbacks are confined to this serial queue.
final class NoraLxRuntime {
  private struct Failure: Error {
    let code: String
    let message: String
    let retryable: Bool

    var wire: LxErrorInfo {
      LxErrorInfo(code: code, message: message, retryable: retryable)
    }

    static let stale = Failure(
      code: "StaleGeneration", message: "音源已切换，请重试", retryable: true)
    static let cancelled = Failure(
      code: "Cancelled", message: "音源请求已取消", retryable: true)
    static let timeout = Failure(
      code: "SourceTimeout", message: "脚本执行超时", retryable: true)
    static let invalidScript = Failure(
      code: "ScriptLoadFailed", message: "无法读取或校验已导入的脚本", retryable: false)
  }

  private typealias Reply = Result<String, Failure>

  private struct Operation {
    let id = UUID()
    let requestId: String?
    let deadline: DispatchTime
    let reply: (Reply) -> Void
  }

  private let queue = DispatchQueue(label: "noramusic.lx", qos: .userInitiated)
  private let preload: URL
  private let events: LxRuntimeEventApi
  private lazy var http = NoraLxHTTP(queue: queue)
  private var vm: OpaquePointer?
  private var generation: Int64 = 0
  private var scriptId: String?
  private var operation: Operation?
  private var timeout: DispatchWorkItem?
  private var pendingReply: Reply?
  private var timers: [String: DispatchWorkItem] = [:]
  private var operationHttpIds: Set<String> = []
  private var operationTimerIds: Set<String> = []

  private init(messenger: FlutterBinaryMessenger, preload: URL) {
    self.preload = preload
    events = LxRuntimeEventApi(binaryMessenger: messenger)
  }

  static func register(with registrar: FlutterPluginRegistrar) {
    let asset = registrar.lookupKey(forAsset: "assets/lx/runtime.js")
    let messenger = registrar.messenger()
    let preload =
      Bundle.main.url(forResource: asset, withExtension: nil)
      ?? Bundle.main.bundleURL.appendingPathComponent(asset)
    let runtime = NoraLxRuntime(messenger: messenger, preload: preload)
    runtime.bind("loadScript", messenger, runtime.load)
    runtime.bind("requestMusicUrl", messenger, runtime.resolve)
    runtime.bind("cancelRequest", messenger, runtime.cancel)
    runtime.bind("disposeRuntime", messenger, runtime.dispose)
    runtime.channel("status", messenger).setMessageHandler { _, reply in
      runtime.queue.async {
        let phase =
          runtime.vm == nil
          ? "idle"
          : runtime.operation?.requestId == nil && runtime.operation != nil
            ? "initializing" : "ready"
        let value = LxRuntimeStatus(
          phase: phase, runtimeGeneration: runtime.generation, scriptId: runtime.scriptId)
        DispatchQueue.main.async { reply([value]) }
      }
    }
  }

  private func channel(_ method: String, _ messenger: FlutterBinaryMessenger)
    -> FlutterBasicMessageChannel
  {
    FlutterBasicMessageChannel(
      name: "dev.flutter.pigeon.noramusic.LxRuntimeHostApi.\(method)",
      binaryMessenger: messenger, codec: LxRuntimeHostApiSetup.codec)
  }

  // Pigeon supplies the codec and DTOs. Departing from its synchronous setup
  // lets requests settle after JS timers and URLSession callbacks.
  private func bind<Input, Output>(
    _ method: String, _ messenger: FlutterBinaryMessenger,
    _ handle: @escaping (Input, @escaping (Output) -> Void) -> Void
  ) {
    channel(method, messenger).setMessageHandler { [self] message, reply in
      guard let input = (message as? [Any?])?.first as? Input else {
        reply(["InvalidArgument", "音源请求格式无效", nil])
        return
      }
      queue.async {
        handle(input) { result in DispatchQueue.main.async { reply([result]) } }
      }
    }
  }

  private func load(_ request: LxLoadRequest, _ complete: @escaping (LxLoadResult) -> Void) {
    let respond: (Reply) -> Void = { result in
      var response = LxLoadResult(runtimeGeneration: request.runtimeGeneration)
      switch result {
      case .success(let sources): response.sourcesJson = sources
      case .failure(let error): response.error = error.wire
      }
      complete(response)
    }
    guard request.runtimeGeneration >= generation else {
      respond(.failure(.stale))
      return
    }
    reset()
    generation = request.runtimeGeneration
    guard request.protocolVersion == "2.0.0",
      let source = try? readScript(request),
      let scriptInfo = Self.json([
        "scriptId": request.scriptId, "env": "mobile",
        "name": Self.header("name", source) ?? "",
        "description": Self.header("description", source) ?? "",
      ]),
      let prelude = try? String(contentsOf: preload, encoding: .utf8),
      let interpreter = nora_qjs_create(Unmanaged.passUnretained(self).toOpaque(), Self.callHost)
    else {
      respond(.failure(.invalidScript))
      return
    }
    vm = interpreter
    scriptId = request.scriptId
    begin(requestId: nil, budget: min(request.budgetMs, 10_000), respond: respond)
    run("\(Self.bindings)\nglobalThis.__nm_script_info = \(scriptInfo);\n\(prelude)\n")
    if operation != nil { run(source) }
  }

  private func resolve(
    _ request: LxMusicUrlRequest, _ complete: @escaping (LxMusicUrlResult) -> Void
  ) {
    let respond: (Reply) -> Void = { result in
      var response = LxMusicUrlResult(
        requestId: request.requestId, runtimeGeneration: request.runtimeGeneration)
      switch result {
      case .success(let envelope): response.envelopeJson = envelope
      case .failure(let error): response.error = error.wire
      }
      complete(response)
    }
    guard request.runtimeGeneration == generation, vm != nil else {
      respond(.failure(.stale))
      return
    }
    guard operation == nil, request.musicInfoJson.utf8.count <= 64 * 1024 else {
      respond(
        .failure(
          Failure(
            code: "ResourceUnavailable", message: "音源正在处理请求或曲目信息过长", retryable: true)))
      return
    }
    begin(
      requestId: request.requestId, budget: min(request.remainingBudgetMs, 20_000), respond: respond
    )
    invoke(
      "__nm_dispatch",
      [
        request.requestId, request.platform, "musicUrl", request.musicInfoJson, request.quality,
      ])
  }

  private func cancel(_ request: LxCancelRequest, _ complete: @escaping (LxAckResult) -> Void) {
    if request.runtimeGeneration == generation, request.requestId == operation?.requestId {
      finish(.failure(.cancelled))
    }
    complete(LxAckResult(runtimeGeneration: request.runtimeGeneration))
  }

  private func dispose(_ request: LxDisposeRequest, _ complete: @escaping (LxAckResult) -> Void) {
    if request.runtimeGeneration >= generation {
      reset()
      generation = request.runtimeGeneration
    }
    complete(LxAckResult(runtimeGeneration: request.runtimeGeneration))
  }

  private func begin(requestId: String?, budget: Int64, respond: @escaping (Reply) -> Void) {
    let deadline = DispatchTime.now() + .milliseconds(Int(max(1, budget)))
    let pending = Operation(requestId: requestId, deadline: deadline, reply: respond)
    operation = pending
    let work = DispatchWorkItem { [weak self] in
      guard let self, self.operation?.id == pending.id else { return }
      self.finish(.failure(.timeout))
    }
    timeout = work
    queue.asyncAfter(deadline: deadline, execute: work)
  }

  private func finish(_ result: Reply) {
    guard let operation else { return }
    self.operation = nil
    pendingReply = nil
    timeout?.cancel()
    timeout = nil
    if operation.requestId == nil {
      if case .failure = result {
        cancelAllPending()
        destroyInterpreter()
      }
    } else {
      for id in operationTimerIds {
        timers.removeValue(forKey: id)?.cancel()
      }
      operationTimerIds.removeAll()
      for id in operationHttpIds {
        http.cancel(id: id)
      }
      operationHttpIds.removeAll()
    }
    operation.reply(result)
  }

  private func cancelAllPending() {
    for timer in timers.values { timer.cancel() }
    timers.removeAll()
    operationTimerIds.removeAll()
    operationHttpIds.removeAll()
    http.cancelAll()
    if let vm {
      _ = evaluate(vm, "__nm_clear_pending()", milliseconds: 50)
    }
  }

  private func reset() {
    cancelAllPending()
    destroyInterpreter()
    finish(.failure(.cancelled))
  }

  private func destroyInterpreter() {
    if let vm { nora_qjs_destroy(vm) }
    vm = nil
    scriptId = nil
  }

  private var remainingMillis: UInt64 {
    guard let deadline = operation?.deadline.uptimeNanoseconds else { return 0 }
    let now = DispatchTime.now().uptimeNanoseconds
    return deadline > now ? (deadline - now) / 1_000_000 : 0
  }

  private func evaluate(_ vm: OpaquePointer, _ source: String, milliseconds: UInt32) -> Int32 {
    let length = source.utf8.count
    return source.withCString { nora_qjs_evaluate(vm, $0, length, milliseconds) }
  }

  private func run(_ source: String) {
    guard let vm, let operation else { return }
    let remaining = remainingMillis
    guard remaining > 0 else {
      finish(.failure(.timeout))
      return
    }
    let evaluated = evaluate(vm, source, milliseconds: UInt32(min(remaining, 1_000)))
    if evaluated == 2 {
      let failedScript = scriptId
      destroyInterpreter()
      finish(.failure(.timeout))
      if operation.requestId != nil, let failedScript {
        let event = LxRuntimeEventDto(
          scriptId: failedScript, runtimeGeneration: generation, eventType: "crash",
          payloadJson: "脚本执行超时")
        Task { @MainActor [events] in try? await events.runtimeEvent(event: event) }
      }
    } else if evaluated != 0 {
      let isLoading = operation.requestId == nil
      finish(
        .failure(
          Failure(
            code: isLoading ? "InitFailed" : "ResourceUnavailable",
            message: isLoading ? "脚本启动失败，请检查语法或依赖的 LX 接口" : "脚本执行失败",
            retryable: false)))
    } else if let pendingReply {
      finish(pendingReply)
    }
  }

  private func invoke(_ name: String, _ arguments: [Any]) {
    if let json = Self.json(arguments) { run("\(name)(...\(json))") }
  }

  private func invokeBackground(_ name: String, _ arguments: [Any]) {
    guard let vm, let json = Self.json(arguments) else { return }
    if operation != nil {
      run("\(name)(...\(json))")
    } else {
      _ = evaluate(vm, "\(name)(...\(json))", milliseconds: 1_000)
    }
  }

  private static let callHost: NoraQJSHostCall = { host, method, args, failed in
    guard let host, let method, let args, let failed else { return nil }
    let runtime = Unmanaged<NoraLxRuntime>.fromOpaque(host).takeUnretainedValue()
    do {
      let args = try JSONSerialization.jsonObject(with: Data(String(cString: args).utf8))
      guard let values = args as? [Any] else { throw Failure.invalidScript }
      return try runtime.handle(String(cString: method), values).flatMap { value in
        guard !value.utf8.contains(0) else { throw Failure.invalidScript }
        return strdup(value)
      }
    } catch {
      failed.pointee = true
      return nil
    }
  }

  private func handle(_ method: String, _ values: [Any]) throws -> String? {
    func string(_ index: Int) throws -> String {
      guard values.indices.contains(index), let value = values[index] as? String else {
        throw Failure.invalidScript
      }
      return value
    }
    if method == "update_alert" {
      guard let activeScriptId = scriptId else { return nil }
      let payload = try string(0)
      guard payload.utf8.count <= 64 * 1024 else { return nil }
      let event = LxRuntimeEventDto(
        scriptId: activeScriptId, runtimeGeneration: generation, eventType: "updateAlert",
        payloadJson: payload)
      Task { @MainActor [events] in try? await events.runtimeEvent(event: event) }
      return nil
    }
    if method == "console" {
      // Script messages can contain credentials from its endpoints.
      return nil
    }
    if method == "http_cancel" {
      let id = try string(0)
      operationHttpIds.remove(id)
      http.cancel(id: id)
      return nil
    }
    if method == "timer_cancel" {
      let id = try string(0)
      operationTimerIds.remove(id)
      timers.removeValue(forKey: id)?.cancel()
      return nil
    }
    switch method {
    case "send_inited":
      guard let operation else { return nil }
      let result = try string(0)
      if operation.requestId == nil, pendingReply == nil, result.utf8.count <= 256 * 1024 {
        pendingReply = .success(result)
      }
    case "dispatch_done", "dispatch_failed":
      guard let operation else { return nil }
      guard try string(0) == operation.requestId, pendingReply == nil else { return nil }
      let envelope = try string(1)
      if method == "dispatch_done", envelope.utf8.count <= 256 * 1024 {
        pendingReply = .success(envelope)
      } else {
        pendingReply = .failure(
          Failure(
            code: "ResourceUnavailable", message: "脚本未返回可播放地址", retryable: true))
      }
    case "timer_schedule":
      let id = try string(0)
      guard timers.count < 64, timers[id] == nil, values.count == 2,
        let delay = values[1] as? Double, delay.isFinite
      else { throw Failure.invalidScript }
      let capturedGen = generation
      let scopedOperationId = operation?.requestId != nil ? operation?.id : nil
      if scopedOperationId != nil { operationTimerIds.insert(id) }
      let fire = DispatchWorkItem { [weak self] in
        guard let self, self.vm != nil, self.generation == capturedGen,
          self.timers.removeValue(forKey: id) != nil
        else { return }
        self.operationTimerIds.remove(id)
        if let scopedOperationId {
          guard self.operation?.id == scopedOperationId else { return }
          self.invoke("__nm_timer_fire", [id])
        } else {
          self.invokeBackground("__nm_timer_fire", [id])
        }
      }
      timers[id] = fire
      let maxWait = scopedOperationId != nil ? Double(remainingMillis) : 15_000
      let wait = min(max(0, delay), maxWait)
      queue.asyncAfter(deadline: .now() + .milliseconds(Int(wait)), execute: fire)
    case "http_request":
      let id = try string(0)
      let capturedGen = generation
      let scopedOperationId = operation?.requestId != nil ? operation?.id : nil
      if scopedOperationId != nil { operationHttpIds.insert(id) }
      let budget = scopedOperationId != nil ? remainingMillis : 15_000
      http.request(id: id, url: try string(1), options: try string(2), remaining: budget) {
        [weak self] arguments in
        guard let self, self.vm != nil, self.generation == capturedGen else { return }
        self.operationHttpIds.remove(id)
        if let scopedOperationId {
          guard self.operation?.id == scopedOperationId else { return }
          self.invoke("__nm_http_done", [id] + arguments)
        } else {
          self.invokeBackground("__nm_http_done", [id] + arguments)
        }
      }
    default:
      return try NoraLxCrypto.call(method, values: values)
    }
    return nil
  }

  private func readScript(_ request: LxLoadRequest) throws -> String {
    let hash = request.scriptSha256.lowercased()
    guard hash.count == 64,
      hash.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) })
    else { throw Failure.invalidScript }
    let root = try FileManager.default.url(
      for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: false
    )
    .appendingPathComponent("sources", isDirectory: true).resolvingSymlinksInPath()
    let expected = root.appendingPathComponent("\(hash).js")
    let actual = URL(fileURLWithPath: request.scriptFileReference).resolvingSymlinksInPath()
    guard actual.path == expected.path else { throw Failure.invalidScript }
    let file = try FileHandle(forReadingFrom: actual)
    defer { try? file.close() }
    let data = try file.read(upToCount: 9_000_001) ?? Data()
    guard !data.isEmpty, data.count <= 9_000_000,
      SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == hash,
      let source = String(data: data, encoding: .utf8)
    else { throw Failure.invalidScript }
    return source
  }

  private static func header(_ key: String, _ source: String) -> String? {
    let beginning = source.prefix(4096)
    guard let end = beginning.range(of: "*/") else { return nil }
    let marker = "@\(key) "
    for line in beginning[..<end.lowerBound].split(whereSeparator: \.isNewline) {
      let field = line.trimmingCharacters(
        in: .whitespacesAndNewlines.union(.init(charactersIn: "*")))
      if field.hasPrefix(marker) { return String(field.dropFirst(marker.count).prefix(200)) }
    }
    return nil
  }

  private static func json(_ value: Any) -> String? {
    guard let data = try? JSONSerialization.data(withJSONObject: value) else { return nil }
    return String(data: data, encoding: .utf8)
  }

  private static let bindings = [
    "send_inited", "dispatch_done", "dispatch_failed", "timer_schedule", "timer_cancel",
    "http_request", "http_cancel", "console", "update_alert", "crypto", "base64_encode",
    "base64_decode", "base64_encode_bytes", "base64_decode_bytes", "aes_encrypt", "rsa_encrypt",
    "random_bytes",
  ].map { "globalThis.__nm_\($0) = (...args) => __noraHost('\($0)', JSON.stringify(args));" }
    .joined(separator: "\n")
}
