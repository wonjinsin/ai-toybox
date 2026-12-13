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
