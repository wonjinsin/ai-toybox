import CoreGraphics

/// Writes a finished photo to the photo library with add-only access.
nonisolated protocol PhotoSaver: Sendable {
  func save(_ photo: CGImage) async throws
}
