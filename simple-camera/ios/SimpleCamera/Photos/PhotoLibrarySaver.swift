import CoreGraphics
import Foundation
import ImageIO
import Photos
import UniformTypeIdentifiers

/// Saves through PhotoKit asking only for add-only access; this app never reads the library.
nonisolated struct PhotoLibrarySaver: PhotoSaver {
  private static let jpegQuality = 0.95

  @concurrent
  func save(_ photo: CGImage) async throws {
    let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
    guard status == .authorized || status == .limited else {
      throw AppError(.saveDenied)
    }
    let data = try Self.jpegData(of: photo)
    do {
      try await PHPhotoLibrary.shared().performChanges {
        PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
      }
    } catch {
      throw AppError(.saveFailed, causedBy: error)
    }
  }

  private static func jpegData(of photo: CGImage) throws -> Data {
    let data = NSMutableData()
    guard
      let destination = CGImageDestinationCreateWithData(
        data, UTType.jpeg.identifier as CFString, 1, nil)
    else {
      throw AppError(.saveFailed)
    }
    let options = [kCGImageDestinationLossyCompressionQuality: jpegQuality] as CFDictionary
    CGImageDestinationAddImage(destination, photo, options)
    guard CGImageDestinationFinalize(destination) else {
      throw AppError(.saveFailed)
    }
    return data as Data
  }
}
