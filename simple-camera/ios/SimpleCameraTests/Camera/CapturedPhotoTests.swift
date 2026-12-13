import CoreGraphics
import Foundation
import ImageIO
import Testing

@testable import SimpleCamera

struct CapturedPhotoTests {
  @Test(arguments: [
    // A landscape 4:3 frame loses its sides.
    (width: 80, height: 60, orientation: CGImagePropertyOrientation.up, expected: (45, 60)),
    // A sensor frame tagged to show upright is already 3:4.
    (width: 80, height: 60, orientation: .right, expected: (60, 80)),
    // A frame taller than 3:4 loses its top and bottom.
    (width: 30, height: 60, orientation: .up, expected: (30, 40)),
  ])
  func captureComesOutUprightAndThreeByFour(
    _ capture: (
      width: Int, height: Int, orientation: CGImagePropertyOrientation, expected: (Int, Int)
    )
  ) async throws {
    let data = try jpegData(
      of: solidImage(width: capture.width, height: capture.height),
      orientation: capture.orientation)

    let photo = try await CapturedPhoto.uprightThreeByFour(from: data)

    #expect(photo.width == capture.expected.0)
    #expect(photo.height == capture.expected.1)
  }

  @Test func unreadableCaptureShowsCaptureFailed() async {
    let error = await #expect(throws: AppError.self) {
      try await CapturedPhoto.uprightThreeByFour(from: Data([0, 1, 2]))
    }

    #expect(error?.code == .captureFailed)
  }

  // The front camera saves mirrored, so its frames carry a mirrored EXIF orientation.
  @Test func mirroredFrontCaptureComesOutUpright() async throws {
    // `.leftMirrored` (EXIF 5) is a transpose: the sensor's top-right corner shows bottom-left.
    // Plain `.left` would put it top-left, so a size check alone can't tell them apart.
    let data = try jpegData(
      of: imageMarkedTopRight(width: 80, height: 60), orientation: .leftMirrored)

    let photo = try await CapturedPhoto.uprightThreeByFour(from: data)

    #expect(photo.width == 60)
    #expect(photo.height == 80)
    let pixels = try rgbaPixels(of: photo)
    let markerRed: UInt8 = 200
    #expect(pixels[(76 * 60 + 3) * 4] > markerRed)  // bottom-left
    #expect(pixels[(3 * 60 + 3) * 4] < markerRed)  // top-left
  }

  /// Mid-gray with a white 10×10 block in the top-right corner.
  private func imageMarkedTopRight(width: Int, height: Int) throws -> CGImage {
    let context = try #require(
      CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.setFillColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
    // Core Graphics puts y = 0 at the bottom, so the top rows sit at y = height - 10.
    context.fill(CGRect(x: width - 10, y: height - 10, width: 10, height: 10))
    return try #require(context.makeImage())
  }
}
