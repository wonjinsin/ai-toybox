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
}
