/// Correction methods in screen order. Adding a case adds it to every method row.
nonisolated enum CorrectionMethod: String, CaseIterable, Sendable {
  case off
  case classic
  case bright

  static let defaultMethod: CorrectionMethod = .classic

  /// Restores a remembered ID. An ID this build does not know falls back to the default.
  init(storedID: String?) {
    self = storedID.flatMap(CorrectionMethod.init(rawValue:)) ?? .defaultMethod
  }

  var title: String {
    switch self {
    case .off: "없음"
    case .classic: "classic"
    case .bright: "bright"
    }
  }

  /// How this method corrects. `nil` leaves the picture as shot.
  var recipe: ClassicRecipe? {
    switch self {
    case .off: nil
    case .classic: .standard
    case .bright: .bright
    }
  }
}
