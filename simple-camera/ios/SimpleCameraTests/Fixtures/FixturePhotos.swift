import CoreGraphics
import Foundation
import ImageIO
import Testing

private final class FixtureBundleToken {}

/// Decodes a photo checked into `SimpleCameraTests/Fixtures/` (see CREDITS.md).
nonisolated func fixturePhoto(_ name: String) throws -> CGImage {
  let url = try #require(
    Bundle(for: FixtureBundleToken.self).url(forResource: name, withExtension: "jpg"))
  let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
  return try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
}

/// Mask weight (0...255) at a point given as fractions of width and height, from the top.
nonisolated func maskValue(_ mask: CGImage, x: Double, y: Double) throws -> UInt8 {
  var pixels = [UInt8](repeating: 0, count: mask.width * mask.height)
  let context = try #require(
    CGContext(
      data: &pixels, width: mask.width, height: mask.height, bitsPerComponent: 8,
      bytesPerRow: mask.width, space: CGColorSpaceCreateDeviceGray(),
      bitmapInfo: CGImageAlphaInfo.none.rawValue))
  context.draw(mask, in: CGRect(x: 0, y: 0, width: mask.width, height: mask.height))
  let column = min(Int(x * Double(mask.width)), mask.width - 1)
  let row = min(Int(y * Double(mask.height)), mask.height - 1)
  return pixels[row * mask.width + column]
}
