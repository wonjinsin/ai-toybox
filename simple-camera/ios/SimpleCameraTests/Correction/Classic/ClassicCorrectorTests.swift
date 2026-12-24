import CoreGraphics
import Testing

@testable import SimpleCamera

struct ClassicCorrectorTests {
  /// Largest 8-bit channel difference allowed where the mask is 0.
  private let untouchedTolerance = 1
  /// Smallest red-channel rise on light gray that counts as visibly whiter.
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
    texture: Float = 0, shading: Float = 0, whitening: Float = 0, rosiness: Float = 0,
    sharpen: Float = 0, noseLight: Float = 0
  ) -> ClassicRecipe {
    ClassicRecipe(
      smoothingRadius: ClassicRecipe.standard.smoothingRadius,
      smoothingEpsilon: ClassicRecipe.standard.smoothingEpsilon,
      detailRadius: ClassicRecipe.standard.detailRadius, textureAmount: texture,
      shadingAmount: shading, whiteningAmount: whitening, rosinessAmount: rosiness,
      sharpenAmount: sharpen, tone: nil, noseLight: noseLight)
  }

  /// Sharpening is the one stage meant to reach outside skin, so it is off here.
  @Test func skinStagesLeavePixelsOutsideTheMaskAlone() async throws {
    let photo = try fixturePhoto("portrait")
    let mask = SkinMask(image: try halfMask(width: photo.width, height: photo.height))
    let skinOnly = recipe(
      texture: ClassicRecipe.standard.textureAmount, shading: ClassicRecipe.bright.shadingAmount,
      whitening: ClassicRecipe.standard.whiteningAmount,
      rosiness: ClassicRecipe.standard.rosinessAmount)

    let result = try await ClassicCorrector().render(photo, mask: mask, recipe: skinOnly)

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

    let result = try await ClassicCorrector().render(photo, mask: mask, recipe: recipe())

    let skin = (width / 2 + 2)..<(width - 2)  // Away from the soft mask edge.
    let before = redVariance(try rgbaPixels(of: photo), width: width, columns: skin)
    let after = redVariance(try rgbaPixels(of: result), width: width, columns: skin)
    #expect(after < before / 2)
  }

  @Test func smallerMaskIsStretchedToThePhoto() async throws {
    let photo = try noisyImage(width: width, height: height)
    let mask = SkinMask(image: try halfMask(width: width / 2, height: height / 2))

    let result = try await ClassicCorrector().render(photo, mask: mask, recipe: recipe())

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
    let photo = try solidImage(width: width, height: height, gray: 0.7)
    let mask = SkinMask(image: try halfMask(width: width, height: height))

    let result = try await ClassicCorrector()
      .render(photo, mask: mask, recipe: recipe(whitening: 1))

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

    let result = try await ClassicCorrector().render(photo, mask: mask, recipe: .standard)

    let before = averageColor(try rgbaPixels(of: photo), width: photo.width, at: Self.rightCheek)
    let after = averageColor(try rgbaPixels(of: result), width: photo.width, at: Self.rightCheek)
    #expect(saturation(after) >= saturation(before))
    #expect(luma(after) >= luma(before))
  }

  /// From fair skin in bright light, where channels crowd near white, to dark skin in shadow.
  @Test(arguments: [
    (0.96, 0.82, 0.75), (0.78, 0.59, 0.47), (0.57, 0.40, 0.34), (0.35, 0.22, 0.16),
    (0.23, 0.19, 0.165),
  ])
  func classicNeverPalesOrDarkensASkinTone(red: Double, green: Double, blue: Double) async throws {
    let before = AverageColor(red: red * 255, green: green * 255, blue: blue * 255)

    let after = try await classicSkin(red: red, green: green, blue: blue)

    #expect(saturation(after) >= saturation(before) - saturationTolerance)
    #expect(luma(after) >= luma(before) - lumaTolerance)
  }

  /// A face looks flat when its lit and shaded sides come closer together. Very bright skin is
  /// left out: with white fixed, brightening must give up some shading there.
  @Test(arguments: [(0.78, 0.59, 0.47), (0.57, 0.40, 0.34)])
  func classicDeepensTheShadingOfSkin(red: Double, green: Double, blue: Double) async throws {
    let shade = 0.9  // The shaded side, as a share of the lit one.
    let lit = AverageColor(red: red * 255, green: green * 255, blue: blue * 255)

    let litAfter = try await classicSkin(red: red, green: green, blue: blue)
    let shadedAfter = try await classicSkin(
      red: red * shade, green: green * shade, blue: blue * shade)

    #expect(luma(litAfter) - luma(shadedAfter) > luma(lit) * (1 - shade))
  }

  /// Hair and background keep the sharpness they were shot with, in either method.
  @Test func classicLeavesPixelsOutsideSkinAlone() async throws {
    let photo = try noisyImage(width: width, height: height)
    let nothing = try halfMask(width: width, height: height, skin: 0)

    let result = try await ClassicCorrector()
      .render(photo, mask: SkinMask(image: nothing), recipe: .standard)

    #expect(try rgbaPixels(of: result) == rgbaPixels(of: photo))
  }

  /// Highlights that all turn the same white look washed out.
  @Test func highlightsOnBrightSkinStayApart() async throws {
    let (red, green, blue) = (0.96, 0.82, 0.75)
    let dimmer = 0.97  // Skin just beside the highlight, as a share of it.

    let highlight = try await classicSkin(red: red, green: green, blue: blue)
    let beside = try await classicSkin(
      red: red * dimmer, green: green * dimmer, blue: blue * dimmer)

    #expect(highlight.red < 255)
    #expect(luma(highlight) > luma(beside) + lumaTolerance)
  }

  /// Skin gets redder, not yellower or brighter.
  @Test func rosinessAddsRedWithoutChangingBrightness() async throws {
    let photo = try solidImage(width: width, height: height, red: 0.8, green: 0.6, blue: 0.5)
    let mask = SkinMask(image: try halfMask(width: width, height: height))

    let result = try await ClassicCorrector()
      .render(photo, mask: mask, recipe: recipe(rosiness: 0.3))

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

    let smooth = try await ClassicCorrector().render(photo, mask: mask, recipe: recipe())
    let textured = try await ClassicCorrector()
      .render(photo, mask: mask, recipe: recipe(texture: 0.5))

    let skin = (width / 2 + 2)..<(width - 2)
    let smoothVariance = redVariance(try rgbaPixels(of: smooth), width: width, columns: skin)
    let texturedVariance = redVariance(
      try rgbaPixels(of: textured), width: width, columns: skin)
    #expect(texturedVariance > smoothVariance * clearlyMoreDetail)
  }

  @Test func outsideSkinGetsSharper() async throws {
    let photo = try noisyImage(width: width, height: height)
    let mask = SkinMask(image: try halfMask(width: width, height: height))

    let result = try await ClassicCorrector()
      .render(photo, mask: mask, recipe: recipe(sharpen: 0.5))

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

    let plain = try await ClassicCorrector().render(photo, mask: mask, recipe: recipe())
    let sharpened = try await ClassicCorrector()
      .render(photo, mask: mask, recipe: recipe(sharpen: 1))

    let plainPixels = try rgbaPixels(of: plain)
    let sharpenedPixels = try rgbaPixels(of: sharpened)
    let skin = (width / 2 + 2)..<width
    for index in plainPixels.indices where skin.contains((index / 4) % width) {
      #expect(sharpenedPixels[index] == plainPixels[index])
    }
  }

  /// The highlight belongs to the shape of a face, so a recipe that keeps the colours of the
  /// picture may have it too.
  @Test func noseGetsItsHighlightWithoutATone() async throws {
    let photo = try fixturePhoto("portrait")
    let half = try halfMask(width: photo.width, height: photo.height)

    let result = try await ClassicCorrector()
      .render(photo, mask: SkinMask(image: half, nose: half), recipe: recipe(noseLight: 0.2))

    let plain = try await ClassicCorrector()
      .render(photo, mask: SkinMask(image: half), recipe: recipe())
    let before = averageColor(try rgbaPixels(of: plain), width: photo.width, at: Self.rightCheek)
    let after = averageColor(try rgbaPixels(of: result), width: photo.width, at: Self.rightCheek)
    #expect(luma(after) > luma(before) + Double(brighterBy))
    #expect(saturation(after) < saturation(before))
  }

  @Test func noseHighlightLeavesTheRestOfThePictureAlone() async throws {
    let photo = try fixturePhoto("portrait")
    let nothing = try halfMask(width: photo.width, height: photo.height, skin: 0)
    let half = try halfMask(width: photo.width, height: photo.height)

    let result = try await ClassicCorrector()
      .render(photo, mask: SkinMask(image: nothing, nose: half), recipe: recipe(noseLight: 0.2))

    let before = try rgbaPixels(of: photo)
    let after = try rgbaPixels(of: result)
    let beside = 0..<(photo.width / 2 - 2)  // Away from the soft edge of the weight.
    #expect(
      before.indices.allSatisfy {
        !beside.contains(($0 / 4) % photo.width) || after[$0] == before[$0]
      })
  }

  /// Texture restores what smoothing took; where smoothing left the pixel alone (busy detail),
  /// it must add nothing, or it turns into a sharpener on skin.
  @Test func textureNeverAddsMoreDetailThanTheOriginal() async throws {
    let photo = try noisyImage(width: width, height: height)
    let mask = SkinMask(image: try halfMask(width: width, height: height))
    let noSmoothing = ClassicRecipe(
      smoothingRadius: ClassicRecipe.standard.smoothingRadius, smoothingEpsilon: 1e-9,
      detailRadius: ClassicRecipe.standard.detailRadius, textureAmount: 1, shadingAmount: 0,
      whiteningAmount: 0, rosinessAmount: 0, sharpenAmount: 0, tone: nil)

    let result = try await ClassicCorrector().render(photo, mask: mask, recipe: noSmoothing)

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

  /// What the standard recipe makes of a solid skin tone.
  private func classicSkin(red: Double, green: Double, blue: Double) async throws -> AverageColor {
    let photo = try solidImage(width: width, height: height, red: red, green: green, blue: blue)
    let mask = SkinMask(image: try halfMask(width: width, height: height))
    let result = try await ClassicCorrector().render(photo, mask: mask, recipe: .standard)
    return averageColor(
      try rgbaPixels(of: result), width: width,
      at: CGRect(x: width - 10, y: 10, width: 5, height: 5))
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
