import CoreGraphics

/// Per-pixel skin weight (0 = untouched, 1 = full correction) covering the whole photo.
/// It may be smaller than the photo; the corrector stretches it to the photo's size.
nonisolated struct SkinMask: Sendable {
  let image: CGImage
  /// Weight of the whole face and skin, with the eyes, brows and lips that `image` leaves out,
  /// so light on a face leaves no dark rings around them. `nil` means no extra light on the face.
  var face: CGImage?
  /// Weight of the lips, without the opening between them. `nil` means no lip colour.
  var lips: CGImage?
}
