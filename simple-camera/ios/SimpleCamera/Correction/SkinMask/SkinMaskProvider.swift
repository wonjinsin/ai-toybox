import CoreGraphics

/// Finds skin in one still photo. Returns nil when the photo has no face.
nonisolated protocol SkinMaskProvider: Sendable {
  func skinMask(for photo: CGImage) async throws -> SkinMask?
}
