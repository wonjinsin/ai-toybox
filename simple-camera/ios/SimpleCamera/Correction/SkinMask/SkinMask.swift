import CoreGraphics

/// Per-pixel skin weight (0 = untouched, 1 = full correction) covering the whole photo.
/// It may be smaller than the photo; the corrector stretches it to the photo's size.
nonisolated struct SkinMask: Sendable {
  let image: CGImage
  /// Weight of the extra light on faces and skin, lips included. It fades slowly toward eyes and
  /// brows, so they keep their depth without dark rings, and ends where skin ends. `nil` means no
  /// extra light.
  var face: CGImage?
  /// Weight of the lips, without the opening between them. `nil` means no lip colour.
  var lips: CGImage?
  /// Weight of the highlight along the bridge of the nose and on its tip. `nil` means none.
  var nose: CGImage?
  /// Outline and eyes of each face, for a recipe that changes their shape.
  var faceShapes: [FaceShape] = []
}
