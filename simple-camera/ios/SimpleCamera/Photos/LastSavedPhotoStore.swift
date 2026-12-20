import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Keeps a small copy of the last photo this app saved, so the album button can show it
/// without asking to read the photo library.
nonisolated struct LastSavedPhotoStore: Sendable {
  /// 48pt album button at 3x.
  static let maxPixelSize = 144

  private let fileURL: URL

  init(directory: URL) {
    fileURL = directory.appendingPathComponent("last-saved.jpg")
  }

  @concurrent
  func save(_ photo: CGImage) async throws {
    let thumbnail = Thumbnail.make(from: photo, maxPixelSize: Self.maxPixelSize)
    try FileManager.default.createDirectory(
      at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    guard
      let destination = CGImageDestinationCreateWithURL(
        fileURL as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
    else {
      throw AppError(.saveFailed)
    }
    CGImageDestinationAddImage(destination, thumbnail, nil)
    guard CGImageDestinationFinalize(destination) else {
      throw AppError(.saveFailed)
    }
  }

  /// `nil` means this app has not saved a photo yet.
  func load() -> CGImage? {
    guard FileManager.default.fileExists(atPath: fileURL.path),
      let source = CGImageSourceCreateWithURL(fileURL as CFURL, nil)
    else { return nil }
    return CGImageSourceCreateImageAtIndex(source, 0, nil)
  }
}
