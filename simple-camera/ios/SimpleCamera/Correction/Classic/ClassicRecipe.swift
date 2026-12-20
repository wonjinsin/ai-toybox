/// The classic look in one place. Task 4 tunes these against the comparison set; none of
/// them come from a commercial app.
nonisolated struct ClassicRecipe: Sendable {
  /// Smoothing window radius as a fraction of the photo's shorter side, so a preview and
  /// its full-size save look alike.
  let smoothingRadius: Double
  /// Local luma variance at which smoothing is half strength. Busier detail is kept.
  let smoothingEpsilon: Float
  /// Radius of the fine detail texture and sharpening work on, as a fraction of the shorter
  /// side, so pores are the same detail in a 2048 preview and a 12 MP save.
  let detailRadius: Double
  /// Share of the fine detail laid back over smoothed skin, so pores survive.
  let textureAmount: Float
  /// How much skin is brightened, colour kept: light parts more than shaded ones, fading out
  /// toward white. At most 1.
  let whiteningAmount: Float
  /// How much the red in skin is strengthened, at the same brightness.
  let rosinessAmount: Float
  /// Unsharp-mask strength outside the skin mask, for eyes, brows and hair.
  let sharpenAmount: Float

  static let standard = ClassicRecipe(
    smoothingRadius: 0.01, smoothingEpsilon: 0.002, detailRadius: 0.001, textureAmount: 0.35,
    whiteningAmount: 0.8, rosinessAmount: 0.08, sharpenAmount: 0.4)
}
