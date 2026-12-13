import CoreGraphics

/// A photo chosen from the library, upright, with smaller copies for the screen and the
/// method thumbnails.
nonisolated struct PickedPhoto: Sendable {
  /// Longest side of the copy the edit screen shows. Saving corrects the full-size `image`.
  static let screenCopyPixelSize = 2048
  /// 56pt method thumbnail at 3x.
  static let thumbnailPixelSize = 168

  let image: CGImage
  let screenCopy: CGImage
  let thumbnail: CGImage
}
