import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

/// Draws a solid sRGB image so tests need no checked-in photo for size and orientation checks.
nonisolated func solidImage(width: Int, height: Int, gray: CGFloat = 0.5) throws -> CGImage {
  let context = try #require(
    CGContext(
      data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
  context.setFillColor(red: gray, green: gray, blue: gray, alpha: 1)
  context.fill(CGRect(x: 0, y: 0, width: width, height: height))
  return try #require(context.makeImage())
}

/// JPEG bytes carrying an EXIF orientation, as the photo picker hands them over.
nonisolated func jpegData(of image: CGImage, orientation: CGImagePropertyOrientation) throws
  -> Data
{
  let data = NSMutableData()
  let destination = try #require(
    CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
  let properties = [kCGImagePropertyOrientation: orientation.rawValue] as CFDictionary
  CGImageDestinationAddImage(destination, image, properties)
  #expect(CGImageDestinationFinalize(destination))
  return data as Data
}

/// Gray noise around mid-gray with a fixed seed, standing in for skin texture.
nonisolated func noisyImage(width: Int, height: Int) throws -> CGImage {
  var state: UInt32 = 12345
  var pixels = [UInt8](repeating: 255, count: width * height * 4)
  for index in 0..<(width * height) {
    state = state &* 1_664_525 &+ 1_013_904_223  // Numerical Recipes LCG.
    let value = UInt8(108 + Int(state >> 24) % 40)
    pixels[index * 4] = value
    pixels[index * 4 + 1] = value
    pixels[index * 4 + 2] = value
  }
  // The context must not outlive the pointer it draws from.
  return try pixels.withUnsafeMutableBytes { bytes in
    let context = try #require(
      CGContext(
        data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    return try #require(context.makeImage())
  }
}

/// A gray mask that is 0 on the left half and `skin` (0...1, full skin by default) on the
/// right half.
nonisolated func halfMask(width: Int, height: Int, skin: CGFloat = 1) throws -> CGImage {
  let context = try #require(
    CGContext(
      data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
  context.setFillColor(gray: 0, alpha: 1)
  context.fill(CGRect(x: 0, y: 0, width: width, height: height))
  context.setFillColor(gray: skin, alpha: 1)
  let left = Double(width) / 2
  context.fill(CGRect(x: left, y: 0, width: Double(width) - left, height: Double(height)))
  return try #require(context.makeImage())
}

/// RGBA8 sRGB bytes of an image, row 0 at the top, for pixel comparisons.
nonisolated func rgbaPixels(of image: CGImage) throws -> [UInt8] {
  var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
  try pixels.withUnsafeMutableBytes { bytes in
    let context = try #require(
      CGContext(
        data: bytes.baseAddress, width: image.width, height: image.height,
        bitsPerComponent: 8, bytesPerRow: image.width * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
  }
  return pixels
}

/// Variance of the red channel over columns `columns` of an RGBA8 buffer.
nonisolated func redVariance(_ pixels: [UInt8], width: Int, columns: Range<Int>) -> Double {
  let values = stride(from: 0, to: pixels.count, by: 4)
    .filter { columns.contains(($0 / 4) % width) }
    .map { Double(pixels[$0]) }
  let mean = values.reduce(0, +) / Double(values.count)
  return values.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(values.count)
}
