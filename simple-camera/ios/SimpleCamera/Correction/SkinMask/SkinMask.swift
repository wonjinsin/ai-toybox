import CoreGraphics

/// Per-pixel skin weight (0 = untouched, 1 = full correction) covering the whole photo.
/// It may be smaller than the photo; the corrector stretches it to the photo's size.
nonisolated struct SkinMask: Sendable {
  let image: CGImage
}
