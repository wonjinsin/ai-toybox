import CoreGraphics

/// The one correction path that album editing and capture share.
nonisolated final class CorrectionPipeline: Sendable {
  private let skinMaskProvider: any SkinMaskProvider
  private let classicCorrector: ClassicCorrector

  init(skinMaskProvider: any SkinMaskProvider, classicCorrector: ClassicCorrector) {
    self.skinMaskProvider = skinMaskProvider
    self.classicCorrector = classicCorrector
  }

  @concurrent
  func apply(_ method: CorrectionMethod, to photo: CGImage) async throws -> CGImage {
    switch method {
    case .off:
      return photo
    case .classic:
      guard let mask = try await skinMaskProvider.skinMask(for: photo) else {
        return photo  // No face: phase 1 never corrects.
      }
      try Task.checkCancellation()
      return try await classicCorrector.render(photo, mask: mask)
    }
  }
}
