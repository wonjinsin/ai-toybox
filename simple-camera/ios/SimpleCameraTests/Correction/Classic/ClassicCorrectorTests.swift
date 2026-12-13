import CoreGraphics
import Testing

@testable import SimpleCamera

struct ClassicCorrectorTests {
  /// Largest 8-bit channel difference allowed where the mask is 0.
  private let untouchedTolerance = 1
  /// Smallest red-channel rise on mid-gray that counts as visibly whiter.
  private let brighterBy = 8
  private let width = 64
  private let height = 48

  /// The standard smoothing with the later stages set as given, so each test sees one stage.
  private func recipe(texture: Float = 0, whitening: Float = 0, sharpen: Float = 0)
    -> ClassicRecipe
  {
    ClassicRecipe(
      smoothingRadius: ClassicRecipe.standard.smoothingRadius,
      smoothingEpsilon: ClassicRecipe.standard.smoothingEpsilon,
      textureAmount: texture, whitening: whitening, sharpenAmount: sharpen)
  }

  /// Sharpening is the one stage meant to reach outside skin, so it is off here.
  @Test func skinStagesLeavePixelsOutsideTheMaskAlone() async throws {
    let photo = try fixturePhoto("portrait")
    let mask = SkinMask(image: try halfMask(width: photo.width, height: photo.height))
    let skinOnly = recipe(
      texture: ClassicRecipe.standard.textureAmount, whitening: ClassicRecipe.standard.whitening)

    let result = try await ClassicCorrector(recipe: skinOnly).render(photo, mask: mask)

    let before = try rgbaPixels(of: photo)
    let after = try rgbaPixels(of: result)
    #expect(after.count == before.count)
    let largestChange =
      before.indices
      .filter { ($0 / 4) % photo.width < photo.width / 2 }
      .map { abs(Int(after[$0]) - Int(before[$0])) }
      .max() ?? 0
    #expect(largestChange <= untouchedTolerance)
  }

  @Test func skinInsideTheMaskGetsSmoother() async throws {
    let photo = try noisyImage(width: width, height: height)
    let mask = SkinMask(image: try halfMask(width: width, height: height))

    let result = try await ClassicCorrector(recipe: recipe()).render(photo, mask: mask)

    let skin = (width / 2 + 2)..<(width - 2)  // Away from the soft mask edge.
    let before = redVariance(try rgbaPixels(of: photo), width: width, columns: skin)
    let after = redVariance(try rgbaPixels(of: result), width: width, columns: skin)
    #expect(after < before / 2)
  }

  @Test func smallerMaskIsStretchedToThePhoto() async throws {
    let photo = try noisyImage(width: width, height: height)
    let mask = SkinMask(image: try halfMask(width: width / 2, height: height / 2))

    let result = try await ClassicCorrector(recipe: recipe()).render(photo, mask: mask)

    let before = try rgbaPixels(of: photo)
    let after = try rgbaPixels(of: result)
    let untouched = 0..<(width / 2 - 2)
    for index in before.indices where untouched.contains((index / 4) % width) {
      #expect(abs(Int(after[index]) - Int(before[index])) <= untouchedTolerance)
    }
    let skin = (width / 2 + 2)..<(width - 2)
    #expect(
      redVariance(after, width: width, columns: skin)
        < redVariance(before, width: width, columns: skin) / 2)
  }

  @Test func whiteningBrightensOnlySkin() async throws {
    let photo = try solidImage(width: width, height: height)
    let mask = SkinMask(image: try halfMask(width: width, height: height))

    let result = try await ClassicCorrector(recipe: recipe(whitening: 0.3))
      .render(photo, mask: mask)

    let before = try rgbaPixels(of: photo)
    let after = try rgbaPixels(of: result)
    let skinPixel = (height / 2 * width + width - 4) * 4
    let otherPixel = (height / 2 * width + 4) * 4
    #expect(Int(after[skinPixel]) > Int(before[skinPixel]) + brighterBy)
    #expect(after[otherPixel] == before[otherPixel])
  }

  @Test func textureBringsFineDetailBackOnSkin() async throws {
    let photo = try noisyImage(width: width, height: height)
    let mask = SkinMask(image: try halfMask(width: width, height: height))

    let smooth = try await ClassicCorrector(recipe: recipe()).render(photo, mask: mask)
    let textured = try await ClassicCorrector(recipe: recipe(texture: 0.5))
      .render(photo, mask: mask)

    let skin = (width / 2 + 2)..<(width - 2)
    let smoothVariance = redVariance(try rgbaPixels(of: smooth), width: width, columns: skin)
    let texturedVariance = redVariance(
      try rgbaPixels(of: textured), width: width, columns: skin)
    #expect(texturedVariance > smoothVariance * 1.5)
  }

  @Test func outsideSkinGetsSharper() async throws {
    let photo = try noisyImage(width: width, height: height)
    let mask = SkinMask(image: try halfMask(width: width, height: height))

    let result = try await ClassicCorrector(recipe: recipe(sharpen: 0.5))
      .render(photo, mask: mask)

    let outside = 2..<(width / 2 - 2)
    let before = redVariance(try rgbaPixels(of: photo), width: width, columns: outside)
    let after = redVariance(try rgbaPixels(of: result), width: width, columns: outside)
    #expect(after > before * 1.5)
  }

  @Test func sharpeningNeverReachesSkin() async throws {
    let photo = try noisyImage(width: width, height: height)
    let mask = SkinMask(image: try halfMask(width: width, height: height))

    let plain = try await ClassicCorrector(recipe: recipe()).render(photo, mask: mask)
    let sharpened = try await ClassicCorrector(recipe: recipe(sharpen: 1))
      .render(photo, mask: mask)

    let plainPixels = try rgbaPixels(of: plain)
    let sharpenedPixels = try rgbaPixels(of: sharpened)
    let skin = (width / 2 + 2)..<width
    for index in plainPixels.indices where skin.contains((index / 4) % width) {
      #expect(sharpenedPixels[index] == plainPixels[index])
    }
  }
}
