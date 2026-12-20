import CoreGraphics
import Foundation
import ImageIO

/// Turns picked photo bytes into an upright image, so edits and saves see what Photos shows.
nonisolated enum PhotoDecoder {
  /// Decodes off the main actor and makes the screen and thumbnail copies in the same pass.
  @concurrent
  static func pickedPhoto(from data: Data) async throws -> PickedPhoto {
    let image = try uprightImage(from: data)
    let screenCopy = Thumbnail.make(from: image, maxPixelSize: PickedPhoto.screenCopyPixelSize)
    let thumbnail = Thumbnail.make(
      from: screenCopy, maxPixelSize: PickedPhoto.thumbnailPixelSize)
    return PickedPhoto(image: image, screenCopy: screenCopy, thumbnail: thumbnail)
  }

  static func uprightImage(from data: Data) throws -> CGImage {
    guard
      let source = CGImageSourceCreateWithData(data as CFData, nil),
      let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
      let width = properties[kCGImagePropertyPixelWidth] as? Int,
      let height = properties[kCGImagePropertyPixelHeight] as? Int
    else {
      throw AppError(.photoUnreadable)
    }
    // The thumbnail API is the ImageIO path that applies the EXIF orientation;
    // asking for the full longest side keeps the original resolution.
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: max(width, height),
    ]
    guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    else {
      throw AppError(.photoUnreadable)
    }
    return image
  }
}
