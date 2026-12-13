import Foundation

/// Remembers the last used camera across launches.
struct CameraPositionStore {
  private static let key = "camera.position"
  private let defaults: UserDefaults

  init(defaults: UserDefaults) {
    self.defaults = defaults
  }

  /// A missing or unknown stored value starts with the back camera.
  func load() -> CameraPosition {
    defaults.string(forKey: Self.key).flatMap(CameraPosition.init(rawValue:)) ?? .back
  }

  func save(_ position: CameraPosition) {
    defaults.set(position.rawValue, forKey: Self.key)
  }
}
