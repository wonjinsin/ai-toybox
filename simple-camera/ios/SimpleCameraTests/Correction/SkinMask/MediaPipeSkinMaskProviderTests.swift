import CoreGraphics
import Foundation
import Testing

@testable import SimpleCamera

/// Runs the real bundled models on checked-in photos.
struct MediaPipeSkinMaskProviderTests {
  private final class TestBundleToken {}

  @Test func photoWithoutFaceHasNoMask() async throws {
    let provider = MediaPipeSkinMaskProvider(bundle: .main)

    let mask = try await provider.skinMask(for: try fixturePhoto("cafe"))

    #expect(mask == nil)
  }

  /// Points on portrait.jpg as fractions of width and height from the top-left.
  private enum Portrait {
    static let skin = [(0.56, 0.26), (0.42, 0.48), (0.64, 0.78)]  // Forehead, cheek, neck.
    static let notSkin = [
      (0.42, 0.36), (0.675, 0.345),  // Eyes.
      (0.57, 0.565),  // Lips.
      (0.03, 0.02),  // Leaves in the background.
    ]
  }

  /// Weight treated as clearly skin, and as clearly left alone.
  private let skinWeight: UInt8 = 128
  private let untouchedWeight: UInt8 = 13

  @Test func portraitMaskCoversSkinButNotEyesLipsOrBackground() async throws {
    let provider = MediaPipeSkinMaskProvider(bundle: .main)

    let mask = try #require(try await provider.skinMask(for: try fixturePhoto("portrait")))

    for (x, y) in Portrait.skin {
      #expect(try maskValue(mask.image, x: x, y: y) >= skinWeight, "skin at \(x), \(y)")
    }
    for (x, y) in Portrait.notSkin {
      #expect(try maskValue(mask.image, x: x, y: y) <= untouchedWeight, "not skin at \(x), \(y)")
    }
  }

  @Test func missingModelsThrowModelMissingOnFirstUse() async throws {
    let photo = try fixturePhoto("cafe")
    let provider = MediaPipeSkinMaskProvider(bundle: Bundle(for: TestBundleToken.self))

    await #expect(throws: AppError(.modelMissing)) {
      try await provider.skinMask(for: photo)
    }
  }
}
