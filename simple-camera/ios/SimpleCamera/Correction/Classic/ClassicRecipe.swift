/// What one correction method does to a picture, in numbers. None of them come from a
/// commercial app's files.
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
  /// Share of the wider light and shade (nose, folds, jaw) laid back over smoothed skin. Only
  /// its brightness, so blotches of colour stay evened out.
  let shadingAmount: Float
  /// How much skin is brightened, colour kept: light parts more than shaded ones, fading out
  /// toward white. At most 1.
  let whiteningAmount: Float
  /// How much the red in skin is strengthened, at the same brightness.
  let rosinessAmount: Float
  /// Unsharp-mask strength outside the skin mask, for eyes, brows and hair.
  let sharpenAmount: Float
  /// Light and colour for the whole picture, after the stages above. `nil` skips this
  /// stage, and callers then leave a picture without a face untouched.
  let tone: Tone?
  /// How far the highlight on a nose moves toward white, as a share of how bright the skin is
  /// there. The tip gets the most. At most 1, which keeps highlights from clipping.
  var noseLight: Float = 0
  /// How faces change shape, after everything else. `nil` leaves every pixel in its place.
  var shape: Shape?

  /// The classic look. Tuned by eye on one portrait; the comparison set has the last word.
  static let standard = ClassicRecipe(
    smoothingRadius: 0.01, smoothingEpsilon: 0.002, detailRadius: 0.001, textureAmount: 0.35,
    shadingAmount: 0, whiteningAmount: 0.8, rosinessAmount: 0.08, sharpenAmount: 0.4, tone: nil)

  /// Airy and clear: classic's smoothing with some shading laid back, and the skin tone stages
  /// replaced by `tone`. Tuned against the colours, the shading of a nose and the outline of a face
  /// measured in a photo the user picked as the goal.
  static let bright = ClassicRecipe(
    smoothingRadius: standard.smoothingRadius, smoothingEpsilon: standard.smoothingEpsilon,
    detailRadius: standard.detailRadius, textureAmount: standard.textureAmount,
    shadingAmount: 0.3, whiteningAmount: 0, rosinessAmount: 0, sharpenAmount: 0,
    tone: Tone(
      shadowLift: 0.8, faceLight: 0.95, contour: 0.6, contourRadius: 0.03, coolness: 0.02,
      lipDepth: 0.19),
    noseLight: 0.23, shape: Shape(jawSlimming: 0.033, eyeGrowth: 0.06))
}

extension ClassicRecipe {
  /// How this recipe moves the pixels of a picture. `nil` when it changes no shape or there is no
  /// face.
  nonisolated func warp(of mask: SkinMask?, width: Int, height: Int) -> FaceWarp? {
    guard let shape, let faces = mask?.faceShapes, !faces.isEmpty else { return nil }
    return FaceWarp(faces: faces, shape: shape, width: width, height: height)
  }

  /// Each amount is 0 for no effect. `shadowLift` and `faceLight` must be at most 1, which keeps
  /// highlights from clipping.
  nonisolated struct Tone: Sendable {
    /// How much dark parts of the whole picture are brightened, colour kept.
    let shadowLift: Float
    /// Extra light on faces and skin, strongest on lit midtones, where the mask's `face` is set.
    let faceLight: Float
    /// Share of the light and shade on skin given back after the two lights above flattened it,
    /// so a nose or a jaw keeps its shape.
    let contour: Float
    /// How far around a pixel the skin is that `contour` compares it with, as a fraction of the
    /// shorter side.
    let contourRadius: Double
    /// Blue added to the whole picture, which takes a yellow cast away. Black and white stay.
    let coolness: Float
    /// How far lips move away from gray toward their own red.
    let lipDepth: Float
  }

  /// Each amount is 0 for no effect. They stay far below 1, or the picture would fold.
  nonisolated struct Shape: Sendable {
    /// How much narrower a face gets at the jaw, as a share of its width there.
    let jawSlimming: Double
    /// How much larger the middle of an eye gets.
    let eyeGrowth: Double
  }
}
