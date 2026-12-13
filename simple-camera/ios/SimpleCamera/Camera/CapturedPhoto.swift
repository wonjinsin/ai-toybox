import CoreGraphics
import Foundation

/// Turns the bytes of a captured photo into the upright 3:4 photo the preview showed.
nonisolated enum CapturedPhoto {
  /// Width over height of every saved photo, matching the preview frame.
  static let aspectRatio = 3.0 / 4.0

  /// Decodes off the main actor, applies the EXIF orientation, then crops the middle to 3:4.
  @concurrent
  static func uprightThreeByFour(from data: Data) async throws -> CGImage {
    let upright: CGImage
    do {
      upright = try PhotoDecoder.uprightImage(from: data)
    } catch {
      // The decoder speaks for picked photos; a capture that won't decode is a failed capture.
      throw AppError(.captureFailed, causedBy: error)
    }
    guard let cropped = upright.cropping(to: centeredThreeByFour(in: upright)) else {
      throw AppError(.captureFailed)
    }
    return cropped
  }

  private static func centeredThreeByFour(in image: CGImage) -> CGRect {
    let width = Double(image.width)
    let height = Double(image.height)
    let size =
      width / height > aspectRatio
      ? CGSize(width: (height * aspectRatio).rounded(), height: height)
      : CGSize(width: width, height: (width / aspectRatio).rounded())
    return CGRect(
      x: ((width - size.width) / 2).rounded(.down), y: ((height - size.height) / 2).rounded(.down),
      width: size.width, height: size.height)
  }
}
