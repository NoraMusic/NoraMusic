import Foundation

/// Uses a dedicated session and bounds both network time and received bytes.
/// The delegate and the callers share the interpreter queue.
final class NoraLxHTTP: NSObject, URLSessionDataDelegate, @unchecked Sendable {
  private final class Request {
    let id: String
    let completion: ([Any]) -> Void
    var data = Data()
    var redirects = 0

    init(id: String, completion: @escaping ([Any]) -> Void) {
      self.id = id
      self.completion = completion
    }
  }

  private let queue: DispatchQueue
  private var requests: [Int: Request] = [:]
  private var tasks: [String: URLSessionDataTask] = [:]
  private static let limit = 8 * 1024 * 1024
  private lazy var session: URLSession = {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.httpShouldSetCookies = false
    configuration.httpCookieStorage = nil
    configuration.urlCredentialStorage = nil
    configuration.urlCache = nil
    configuration.timeoutIntervalForResource = 13
    let delegates = OperationQueue()
    delegates.maxConcurrentOperationCount = 1
    delegates.underlyingQueue = queue
    return URLSession(configuration: configuration, delegate: self, delegateQueue: delegates)
  }()

  init(queue: DispatchQueue) { self.queue = queue }

  func request(
    id: String, url: String, options: String, remaining: UInt64,
    completion: @escaping ([Any]) -> Void
  ) {
    let target = URL(string: url)
    guard let target, Self.isAllowed(target), tasks.count < 4,
      tasks[id] == nil, remaining > 0,
      let options = (try? JSONSerialization.jsonObject(with: Data(options.utf8))) as? [String: Any]
    else {
      queue.async { completion(Self.failure("AccessRestricted", "脚本请求需使用有效的 HTTPS 地址")) }
      return
    }
    let method = (options["method"] as? String ?? "GET").uppercased()
    guard ["GET", "HEAD", "POST", "PUT", "PATCH", "DELETE"].contains(method) else {
      queue.async { completion(Self.failure("AccessRestricted", "脚本请求方法不受支持")) }
      return
    }
    var request = URLRequest(url: target, timeoutInterval: min(Double(remaining) / 1000, 13))
    request.httpMethod = method
    request.httpShouldHandleCookies = false
    if let headers = options["headers"] as? [String: String] {
      for (name, value) in headers where !Self.forbiddenHeaders.contains(name.lowercased()) {
        guard !name.isEmpty, name.utf8.count <= 128, value.utf8.count <= 8_192,
          name.utf8.allSatisfy({ (33...126).contains($0) && $0 != 58 }),
          value.utf8.allSatisfy({ $0 == 9 || ($0 >= 32 && $0 != 127) })
        else { continue }
        request.setValue(value, forHTTPHeaderField: name)
      }
    }
    if let body = options["body"] as? String, method != "GET", method != "HEAD" {
      request.httpBody = Data(body.utf8)
    }
    let task = session.dataTask(with: request)
    tasks[id] = task
    requests[task.taskIdentifier] = Request(id: id, completion: completion)
    task.resume()
  }

  func cancel(id: String) {
    guard let task = tasks.removeValue(forKey: id) else { return }
    requests.removeValue(forKey: task.taskIdentifier)
    task.cancel()
  }

  func cancelAll() {
    for task in tasks.values { task.cancel() }
    tasks.removeAll()
    requests.removeAll()
  }

  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
  ) {
    guard let state = requests[task.taskIdentifier], state.redirects < 5,
      let target = request.url, Self.isAllowed(target)
    else {
      completionHandler(nil)
      return
    }
    state.redirects += 1
    var next = request
    next.httpShouldHandleCookies = false
    if target.host?.lowercased() != response.url?.host?.lowercased() {
      // Rebuild cross-origin requests without script-supplied headers.
      next.allHTTPHeaderFields = nil
      next.httpBody = nil
      next.httpBodyStream = nil
      guard ["GET", "HEAD"].contains(next.httpMethod ?? "") else {
        completionHandler(nil)
        return
      }
    }
    completionHandler(next)
  }

  func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
    guard let request = requests[dataTask.taskIdentifier] else { return }
    guard data.count <= Self.limit - request.data.count else {
      cancel(id: request.id)
      request.completion(Self.failure("AccessRestricted", "脚本响应体超过大小上限"))
      return
    }
    request.data.append(data)
  }

  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    guard let request = requests.removeValue(forKey: task.taskIdentifier) else { return }
    tasks.removeValue(forKey: request.id)
    guard error == nil, let response = task.response as? HTTPURLResponse else {
      let timedOut = (error as? URLError)?.code == .timedOut
      request.completion(
        Self.failure(
          timedOut ? "SourceTimeout" : "ResourceUnavailable",
          timedOut ? "脚本网络请求超时" : "脚本网络请求失败"))
      return
    }
    var headers: [String: String] = [:]
    for (key, value) in response.allHeaderFields {
      guard let name = key as? String, name.lowercased() != "set-cookie" else { continue }
      headers[name.lowercased()] = String(describing: value)
    }
    let metadata: [String: Any] = [
      "status": response.statusCode, "headers": headers,
      "finalUrl": response.url?.absoluteString ?? "",
    ]
    let mime = (response.mimeType ?? "text/plain").lowercased()
    let text =
      ["text", "json", "xml", "javascript"].contains { mime.contains($0) }
      ? String(data: request.data, encoding: .utf8) : nil
    request.completion([
      NSNull(), Self.json(metadata), text ?? request.data.base64EncodedString(), text == nil,
    ])
  }

  private static let forbiddenHeaders: Set<String> = [
    "connection", "content-length", "host", "proxy-authorization", "transfer-encoding",
  ]

  private static func isAllowed(_ url: URL) -> Bool {
    url.scheme?.lowercased() == "https" && url.user == nil && url.password == nil
      && url.host?.isEmpty == false
  }

  private static func failure(_ code: String, _ message: String) -> [Any] {
    [json(["code": code, "message": message]), NSNull(), NSNull(), false]
  }

  private static func json(_ value: [String: Any]) -> String {
    guard let data = try? JSONSerialization.data(withJSONObject: value) else { return "{}" }
    return String(decoding: data, as: UTF8.self)
  }
}
