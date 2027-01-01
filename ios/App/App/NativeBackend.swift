import Foundation
import Security

// Native networking. The private service credential stays in Keychain;
// the OpenRouter credential exists only on the server.
final class NativeBackend {
  private let origin = "https://nutrient-kggreco11.blue-brush-8571.chatgpt.site"
  private var query: [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "com.kggreco11.nutrient",
      kSecAttrAccount as String: "nutrient-private-backend",
    ]
  }
  private let session: URLSession

  private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
      willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
      completionHandler: @escaping (URLRequest?) -> Void) {
      completionHandler(nil)
    }
  }

  init(session: URLSession = NativeBackend.privateSession) {
    self.session = session
  }

  private static let privateSession: URLSession = {
    let config = URLSessionConfiguration.ephemeral
    config.httpShouldSetCookies = false
    config.httpCookieStorage = nil
    config.urlCache = nil
    return URLSession(configuration: config, delegate: NoRedirects(), delegateQueue: nil)
  }()

  private func storedToken() throws -> String? {
    var q = query
    q[kSecReturnData as String] = true
    q[kSecMatchLimit as String] = kSecMatchLimitOne
    var result: CFTypeRef?
    let status = SecItemCopyMatching(q as CFDictionary, &result)
    if status == errSecItemNotFound { return nil }
    guard status == errSecSuccess, let data = result as? Data,
      let value = String(data: data, encoding: .utf8), !value.isEmpty
    else { throw failure("Couldn’t read Keychain. Unlock your iPhone and try again.") }
    return value
  }

  private func normalized(_ input: String) throws -> String {
    var value = input.trimmingCharacters(in: .whitespacesAndNewlines)
    if value.lowercased().hasPrefix("bearer ") {
      value = String(value.dropFirst(7)).trimmingCharacters(in: .whitespaces)
    }
    guard !value.hasPrefix("sk-or-") else {
      throw failure("That’s an OpenRouter key. Enter the Nutrient site access token instead.")
    }
    guard !value.isEmpty, value.utf8.allSatisfy({ (33...126).contains($0) }) else {
      throw failure("Enter a site access token without spaces or line breaks.")
    }
    return value
  }

  private func save(_ token: String) throws {
    let data = Data(token.utf8)
    var result = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
    if result == errSecItemNotFound {
      var q = query
      q[kSecValueData as String] = data
      q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
      result = SecItemAdd(q as CFDictionary, nil)
    }
    guard result == errSecSuccess, try storedToken() == token else {
      throw failure("Couldn’t verify the token in Keychain. Try saving again.")
    }
  }

  func bootstrap() {
    guard let value = ProcessInfo.processInfo.environment["NUTRIENT_SERVICE_TOKEN"] else { return }
    unsetenv("NUTRIENT_SERVICE_TOKEN")
    do {
      if try storedToken() == nil { try save(normalized(value)) }
    } catch {
      NSLog("Nutrient could not initialize the assistant connection.")
    }
  }

  func configure(_ input: String) async throws {
    let token = try normalized(input)
    try await verify(token)
    try Task.checkCancellation()
    try save(token)
  }

  func checkConnection() async throws -> Bool {
    guard let token = try storedToken() else { return false }
    try await verify(normalized(token))
    return true
  }

  private func verify(_ token: String) async throws {
    struct Status: Decodable { let configured: Bool }
    let data = try await send(token, path: "/api/status", body: nil)
    guard let status = try? JSONDecoder().decode(Status.self, from: data) else {
      throw failure("Couldn’t verify the Nutrient service. Try again.")
    }
    guard status.configured else { throw failure("The server needs an OpenRouter key.") }
  }

  private func failure(_ message: String) -> NSError {
    NSError(domain: "Nutrient", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
  }

  func request(_ payload: [String: Any], path: String = "/api/chat") async throws -> Data {
    guard let token = try storedToken() else {
      throw failure("Add a site access token in Settings → Assistant connection.")
    }
    return try await send(normalized(token), path: path, body: JSONSerialization.data(withJSONObject: payload))
  }

  private func send(_ token: String, path: String, body: Data?) async throws -> Data {
    var request = URLRequest(url: URL(string: origin + path)!)
    request.httpMethod = body == nil ? "GET" : "POST"
    request.timeoutInterval = body == nil ? 12 : 180
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
    request.setValue("Bearer " + token, forHTTPHeaderField: "OAI-Sites-Authorization")
    request.httpBody = body
    let (data, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse else {
      throw failure("Couldn't reach chat. Try again.")
    }
    if http.statusCode == 401 || http.statusCode == 403 || (300..<400).contains(http.statusCode) {
      throw failure("Site access denied. Check the token in Settings → Assistant connection.")
    }
    guard (200..<300).contains(http.statusCode) else {
      if body == nil { throw failure("Couldn’t verify the connection. Try again.") }
      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
      throw failure(json?["error"] as? String ?? "Couldn't send that message. Try again.")
    }
    return data
  }
  func barcode(_ code: String) async throws -> NativeFood {
    guard (8...14).contains(code.count), code.allSatisfy(\.isNumber) else {
      throw failure("Enter an 8–14 digit barcode.")
    }
    let url = URL(
      string:
        "https://world.openfoodfacts.org/api/v2/product/\(code).json?fields=product_name,brands,nutriments,code"
    )!
    let (data, _) = try await URLSession.shared.data(from: url)
    guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
      (json["status"] as? Int) == 1, let product = json["product"] as? [String: Any],
      let nutrition = product["nutriments"] as? [String: Any]
    else { throw failure("No product found. Search foods or enter the label.") }
    func value(_ key: String, scale: Double = 1) -> Double? {
      let raw = nutrition[key + "_100g"]
      let number = (raw as? NSNumber)?.doubleValue ?? Double(raw as? String ?? "")
      guard let number, number.isFinite, number >= 0 else { return nil }
      return number * scale
    }
    guard let calories = value("energy-kcal") ?? value("energy-kj").map({ $0 / 4.184 }) else {
      throw failure("This product has no calorie data. Enter its label instead.")
    }
    let map: [String: (String, Double)] = [
      "protein": ("proteins", 1), "carbs": ("carbohydrates", 1), "fat": ("fat", 1),
      "fiber": ("fiber", 1), "vitA": ("vitamin-a", 1_000_000), "vitC": ("vitamin-c", 1000),
      "vitD": ("vitamin-d", 1_000_000), "vitE": ("vitamin-e", 1000),
      "vitK": ("vitamin-k", 1_000_000), "b1": ("vitamin-b1", 1000), "b2": ("vitamin-b2", 1000),
      "b6": ("vitamin-b6", 1000),
      "b5": ("pantothenic-acid", 1000), "biotin": ("biotin", 1_000_000),
      "choline": ("choline", 1000),
      "phosphorus": ("phosphorus", 1000), "sodium": ("sodium", 1000),
      "chloride": ("chloride", 1000),
      "copper": ("copper", 1000), "iodine": ("iodine", 1_000_000), "manganese": ("manganese", 1000),
      "molybdenum": ("molybdenum", 1_000_000), "chromium": ("chromium", 1_000_000),
      "fluoride": ("fluoride", 1000), "b12": ("vitamin-b12", 1_000_000),
      "folate": ("folates", 1_000_000), "calcium": ("calcium", 1000), "iron": ("iron", 1000),
      "magnesium": ("magnesium", 1000), "potassium": ("potassium", 1000), "zinc": ("zinc", 1000),
      "selenium": ("selenium", 1_000_000), "omega3": ("omega-3-fat", 1),
    ]
    var values: [String: Double?] = [:]
    for (id, entry) in map { values[id] = .some(value(entry.0, scale: entry.1)) }
    values["b3"] = .some(nil)  // Product niacin alone does not establish niacin equivalents.
    let name = product["product_name"] as? String ?? "Packaged food"
    return NativeFood(
      id: "off-" + code, name: name, serving: "100 g", calories: calories, values: values,
      kind: "food", source: "Open Food Facts",
      sourceUrl: "https://world.openfoodfacts.org/product/" + code)
  }
}
