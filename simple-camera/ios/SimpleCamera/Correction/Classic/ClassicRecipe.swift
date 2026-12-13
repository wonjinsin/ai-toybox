/// The classic look in one place. Task 4 tunes these against the comparison set; none of
/// them come from a commercial app.
nonisolated struct ClassicRecipe: Sendable {
  /// Smoothing window radius as a fraction of the photo's shorter side, so a preview and
  /// its full-size save look alike.
  let smoothingRadius: Double
  /// Local luma variance at which smoothing is half strength. Busier detail is kept.
  let smoothingEpsilon: Float
  /// Share of the fine (3×3) detail laid back over smoothed skin, so pores survive.
  let textureAmount: Float
  /// How far skin midtones are lifted toward white; black and white stay put.
  let whitening: Float
  /// Unsharp-mask strength outside the skin mask, for eyes, brows and hair.
  let sharpenAmount: Float

  static let standard = ClassicRecipe(
    smoothingRadius: 0.01, smoothingEpsilon: 0.002, textureAmount: 0.35, whitening: 0.12,
    sharpenAmount: 0.4)
}
