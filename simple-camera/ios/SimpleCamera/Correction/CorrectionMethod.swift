/// Correction methods in screen order. Adding a case adds it to every method row.
nonisolated enum CorrectionMethod: String, CaseIterable, Sendable {
  case off

  // Task 3 adds `classic` and makes it the default.
  static let defaultMethod: CorrectionMethod = .off

  /// Restores a remembered ID. An ID this build does not know falls back to the default.
  init(storedID: String?) {
    self = storedID.flatMap(CorrectionMethod.init(rawValue:)) ?? .defaultMethod
  }

  var title: String {
    switch self {
    case .off: "없음"
    }
  }
}
