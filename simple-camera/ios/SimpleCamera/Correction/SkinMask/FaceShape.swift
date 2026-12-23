/// Where one face's outline and eyes lie, as fractions of the picture's width and height from the
/// top-left. Plain points, so nothing outside `SkinMask/` needs MediaPipe.
nonisolated struct FaceShape: Sendable {
  /// The halves of the outline on the left and the right of an upright picture, each from the top
  /// of the forehead down to the chin.
  let leftOutline: [SIMD2<Double>]
  let rightOutline: [SIMD2<Double>]
  /// For each eye its two corners, then the middle of the upper and the lower lid.
  let eyes: [[SIMD2<Double>]]
}
