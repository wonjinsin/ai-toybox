import CoreGraphics

/// A photo chosen from the library, upright, with a small copy for method thumbnails.
nonisolated struct PickedPhoto: Sendable {
  /// 56pt method thumbnail at 3x.
  static let thumbnailPixelSize = 168

  let image: CGImage
  let thumbnail: CGImage
}
