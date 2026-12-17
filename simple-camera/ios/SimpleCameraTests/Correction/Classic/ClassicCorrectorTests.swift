import CoreGraphics
import Testing

@testable import SimpleCamera

struct ClassicCorrectorTests {
  /// Largest 8-bit channel difference allowed where the mask is 0.
  private let untouchedTolerance = 1
  /// Smallest red-channel rise on mid-gray that counts as visibly whiter.
  private let brighterBy = 8
  /// Smallest rise in red that counts as rosier, and the luma drift rounding may cause with it.
  private let redderBy = 1.0
  private let lumaTolerance = 1.0
  /// How far 8-bit rounding may move a solid colour's saturation.
  private let saturationTolerance = 0.005
  /// Variance ratio that counts as clearly more detail, well above run-to-run noise.
  private let clearlyMoreDetail = 1.5
  private let width = 64
  private let height = 48
  /// Pixels of portrait.jpg (1080 × 1620) that are all cheek, in the half `halfMask` covers.
  private static let rightCheek = CGRect(x: 640, y: 760, width: 50, height: 50)

  /// The standard smoothing with the later stages set as given, so each test sees one stage.
  private func recipe(
    texture: Float = 0, whitening: Float = 0, contrast: Float = 0, rosiness: Float = 0,
    sharpen: Float = 0
  ) -> ClassicRecipe {
    ClassicRecipe(
      smoothingRadius: ClassicRecipe.standard.smoothingRadius,
      smoothingEpsilon: ClassicRecipe.standard.smoothingEpsilon,
      detailRadius: ClassicRecipe.standard.detailRadius, textureAmount: texture,
      whiteningAmount: whitening, contrastAmount: contrast, rosinessAmount: rosiness,
      sharpenAmount: sharpen)
  }

  /// Sharpening is the one stage meant to reach outside skin, so it is off here.
  @Test func skinStagesLeavePixelsOutsideTheMaskAlone() async throws {
    let photo = try fixturePhoto("portrait")
    let mask = SkinMask(image: try halfMask(width: photo.width, height: photo.height))
    let skinOnly = recipe(
      texture: ClassicRecipe.standard.textureAmount,
      whitening: ClassicRecipe.standard.whiteningAmount,
      contrast: ClassicRecipe.standard.contrastAmount,
      rosiness: ClassicRecipe.standard.rosinessAmount)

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

  /// The user saw skin turn pale and milky: brighter, with its colour gone.
  @Test func classicKeepsTheColorOfRealSkin() async throws {
    let photo = try fixturePhoto("portrait")
    let mask = SkinMask(image: try halfMask(width: photo.width, height: photo.height))

    let result = try await ClassicCorrector(recipe: .standard).render(photo, mask: mask)

    let before = averageColor(try rgbaPixels(of: photo), width: photo.width, at: Self.rightCheek)
    let after = averageColor(try rgbaPixels(of: result), width: photo.width, at: Self.rightCheek)
    #expect(saturation(after) >= saturation(before))
    #expect(luma(after) >= luma(before))
  }

  /// From fair skin in bright light, where channels crowd near white, to dark skin.
  @Test(arguments: [(0.96, 0.82, 0.75), (0.78, 0.59, 0.47), (0.57, 0.40, 0.34), (0.35, 0.22, 0.16)])
  func classicNeverPalesASkinTone(red: Double, green: Double, blue: Double) async throws {
    let photo = try solidImage(width: width, height: height, red: red, green: green, blue: blue)
    let mask = SkinMask(image: try halfMask(width: width, height: height))

    let result = try await ClassicCorrector(recipe: .standard).render(photo, mask: mask)

    let skin = CGRect(x: width - 10, y: 10, width: 5, height: 5)
    let before = averageColor(try rgbaPixels(of: photo), width: width, at: skin)
    let after = averageColor(try rgbaPixels(of: result), width: width, at: skin)
    #expect(saturation(after) >= saturation(before) - saturationTolerance)
    #expect(luma(after) >= luma(before) - lumaTolerance)
  }

  /// Black and white stay put, so contrast never clips.
  @Test(arguments: [(0.0, 0), (0.25, -1), (0.75, 1), (1.0, 0)])
  func contrastMovesSkinAwayFromMidGray(gray: Double, direction: Int) async throws {
    let photo = try solidImage(width: width, height: height, gray: gray)
    let mask = SkinMask(image: try halfMask(width: width, height: height))

    let result = try await ClassicCorrector(recipe: recipe(contrast: 0.5))
      .render(photo, mask: mask)

    let skinPixel = (height / 2 * width + width - 4) * 4
    let before = Int(try rgbaPixels(of: photo)[skinPixel])
    let change = Int(try rgbaPixels(of: result)[skinPixel]) - before
    #expect(change.signum() == direction)
  }

  /// Skin gets redder, not yellower or brighter.
  @Test func rosinessAddsRedWithoutChangingBrightness() async throws {
    let photo = try solidImage(width: width, height: height, red: 0.8, green: 0.6, blue: 0.5)
    let mask = SkinMask(image: try halfMask(width: width, height: height))

    let result = try await ClassicCorrector(recipe: recipe(rosiness: 0.3))
      .render(photo, mask: mask)

    let skin = CGRect(x: width - 10, y: 10, width: 5, height: 5)
    let before = averageColor(try rgbaPixels(of: photo), width: width, at: skin)
    let after = averageColor(try rgbaPixels(of: result), width: width, at: skin)
    #expect(after.red > before.red + redderBy)
    #expect(after.blue == before.blue)
    #expect(abs(luma(after) - luma(before)) <= lumaTolerance)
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
    #expect(texturedVariance > smoothVariance * clearlyMoreDetail)
  }

  @Test func outsideSkinGetsSharper() async throws {
    let photo = try noisyImage(width: width, height: height)
    let mask = SkinMask(image: try halfMask(width: width, height: height))

    let result = try await ClassicCorrector(recipe: recipe(sharpen: 0.5))
      .render(photo, mask: mask)

    let outside = 2..<(width / 2 - 2)
    let before = redVariance(try rgbaPixels(of: photo), width: width, columns: outside)
    let after = redVariance(try rgbaPixels(of: result), width: width, columns: outside)
    #expect(after > before * clearlyMoreDetail)
  }

  /// Half weight stands in for the real mask's soft edge and low-confidence skin.
  @Test(arguments: [1.0, 0.5])
  func sharpeningNeverReachesSkin(skinWeight: CGFloat) async throws {
    let photo = try noisyImage(width: width, height: height)
    let mask = SkinMask(image: try halfMask(width: width, height: height, skin: skinWeight))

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

  /// Texture restores what smoothing took; where smoothing left the pixel alone (busy detail),
  /// it must add nothing, or it turns into a sharpener on skin.
  @Test func textureNeverAddsMoreDetailThanTheOriginal() async throws {
    let photo = try noisyImage(width: width, height: height)
    let mask = SkinMask(image: try halfMask(width: width, height: height))
    let noSmoothing = ClassicRecipe(
      smoothingRadius: ClassicRecipe.standard.smoothingRadius, smoothingEpsilon: 1e-9,
      detailRadius: ClassicRecipe.standard.detailRadius, textureAmount: 1, whiteningAmount: 0,
      contrastAmount: 0, rosinessAmount: 0, sharpenAmount: 0)

    let result = try await ClassicCorrector(recipe: noSmoothing).render(photo, mask: mask)

    let before = try rgbaPixels(of: photo)
    let after = try rgbaPixels(of: result)
    let largestChange =
      before.indices
      .map { abs(Int(after[$0]) - Int(before[$0])) }
      .max() ?? 0
    #expect(largestChange <= untouchedTolerance)
  }

  /// Texture and sharpening work on a few pixels in a 12 MP save but one in a small photo,
  /// so they touch the same detail at every size.
  @Test func fineDetailGrowsWithThePhoto() {
    let fraction = ClassicRecipe.standard.detailRadius

    #expect(ClassicCorrector.pixelRadius(fraction, width: 1080, height: 1620) == 1)
    #expect(ClassicCorrector.pixelRadius(fraction, width: 3024, height: 4032) == 3)
  }

  private struct AverageColor {
    let red: Double
    let green: Double
    let blue: Double
  }

  /// Mean colour, 0...255, of the pixels inside `area` of an RGBA8 buffer.
  private func averageColor(_ pixels: [UInt8], width: Int, at area: CGRect) -> AverageColor {
    var sums = [0.0, 0.0, 0.0]
    for y in Int(area.minY)..<Int(area.maxY) {
      for x in Int(area.minX)..<Int(area.maxX) {
        for channel in 0..<3 { sums[channel] += Double(pixels[(y * width + x) * 4 + channel]) }
      }
    }
    let count = area.width * area.height
    return AverageColor(red: sums[0] / count, green: sums[1] / count, blue: sums[2] / count)
  }

  /// 0 for gray, 1 for a pure colour.
  private func saturation(_ color: AverageColor) -> Double {
    let highest = max(color.red, color.green, color.blue)
    return (highest - min(color.red, color.green, color.blue)) / highest
  }

  private func luma(_ color: AverageColor) -> Double {
    0.299 * color.red + 0.587 * color.green + 0.114 * color.blue
  }
}
