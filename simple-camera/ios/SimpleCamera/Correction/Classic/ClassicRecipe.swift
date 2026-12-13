/// The classic look in one place. Task 4 tunes these against the comparison set.
nonisolated struct ClassicRecipe: Sendable {
  /// Smoothing window radius as a fraction of the photo's shorter side, so a preview and
  /// its full-size save look alike.
  let smoothingRadius: Double
  /// Local luma variance at which smoothing is half strength. Busier detail is kept.
  let smoothingEpsilon: Float

  static let standard = ClassicRecipe(smoothingRadius: 0.01, smoothingEpsilon: 0.002)
}
