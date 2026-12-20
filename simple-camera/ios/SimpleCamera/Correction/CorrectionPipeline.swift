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
    guard let recipe = method.recipe else { return photo }
    let mask = try await skinMaskProvider.skinMask(for: photo)
    // Without a face there is no skin to correct, only a whole-picture tone if the method has one.
    guard mask != nil || recipe.tone != nil else { return photo }
    try Task.checkCancellation()
    return try await classicCorrector.render(photo, mask: mask, recipe: recipe)
  }
}
