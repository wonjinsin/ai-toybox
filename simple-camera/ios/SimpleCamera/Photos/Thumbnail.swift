import CoreGraphics

/// Small copies for method thumbnails and the album button.
nonisolated enum Thumbnail {
  /// Shrinks the longest side to `maxPixelSize`, keeping the aspect ratio. Never enlarges.
  static func make(from image: CGImage, maxPixelSize: Int) -> CGImage {
    let longest = max(image.width, image.height)
    guard longest > maxPixelSize else { return image }
    let scale = Double(maxPixelSize) / Double(longest)
    let width = Int((Double(image.width) * scale).rounded())
    let height = Int((Double(image.height) * scale).rounded())
    guard
      let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return image }
    context.interpolationQuality = .high
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    return context.makeImage() ?? image
  }
}
