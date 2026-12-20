import Foundation

/// Remembers the last chosen correction method across launches.
struct MethodStore {
  private static let key = "correction.method"
  private let defaults: UserDefaults

  init(defaults: UserDefaults) {
    self.defaults = defaults
  }

  func load() -> CorrectionMethod {
    CorrectionMethod(storedID: defaults.string(forKey: Self.key))
  }

  func save(_ method: CorrectionMethod) {
    defaults.set(method.rawValue, forKey: Self.key)
  }
}
