import Combine
import Foundation

@MainActor
final class NativeLaunchRouter: ObservableObject {
  enum Action: String {
    case chooser, talk, scan, type
  }

  struct Request: Identifiable {
    let id = UUID()
    let action: Action
  }

  static let shared = NativeLaunchRouter()
  @Published private(set) var request: Request?

  func handle(_ url: URL) {
    guard url.scheme?.lowercased() == "nutrient", url.host?.lowercased() == "log",
      url.user == nil, url.password == nil, url.port == nil,
      url.query == nil, url.fragment == nil
    else { return }
    let path = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    guard let action = path.isEmpty ? Action.chooser : Action(rawValue: path) else { return }
    request = Request(action: action)
  }

  func consume(_ consumed: Request) {
    guard request?.id == consumed.id else { return }
    request = nil
  }
}
