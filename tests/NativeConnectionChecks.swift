import Foundation

struct NativeFood {
  init(id: String, name: String, serving: String, calories: Double, values: [String: Double?],
    kind: String, source: String, sourceUrl: String) {}
}

final class SiteStub: URLProtocol {
  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
  override func stopLoading() {}
  override func startLoading() {
    let header = request.value(forHTTPHeaderField: "OAI-Sites-Authorization")
    let url = request.url!
    var status = 200
    var body = #"{"configured":true}"#
    switch header {
    case "Bearer working":
      if url.path == "/api/chat" {
        precondition(request.httpMethod == "POST")
        body = #"{"reply":"ok"}"#
      } else {
        precondition(url.path == "/api/status" && request.httpMethod == "GET")
      }
    case "Bearer denied": status = 401
    case "Bearer unavailable": body = #"{"configured":false}"#
    case "Bearer login": body = "<html>Sign in</html>"
    case "Bearer offline":
      client!.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
      return
    default: fatalError("Unexpected credential sent")
    }
    let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
    client!.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    client!.urlProtocol(self, didLoad: Data(body.utf8))
    client!.urlProtocolDidFinishLoading(self)
  }
}

@main struct ConnectionChecks {
  static func main() async throws {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [SiteStub.self]
    let backend = NativeBackend(session: URLSession(configuration: config))
    if CommandLine.arguments.contains("save") {
      try await backend.configure(" Bearer working\n")
      for candidate in ["denied", "unavailable", "offline", "login", "sk-or-test", " ", "bad\ntoken"] {
        do {
          try await backend.configure(candidate)
          fatalError("Invalid replacement accepted")
        } catch {
          let valid = try await backend.checkConnection()
          precondition(valid)
        }
      }
      print("Replacement checks passed")
    } else {
      let reply = try await backend.request(["messages": []])
      precondition(reply == Data(#"{"reply":"ok"}"#.utf8))
      print("Relaunch and chat passed")
    }
  }
}
