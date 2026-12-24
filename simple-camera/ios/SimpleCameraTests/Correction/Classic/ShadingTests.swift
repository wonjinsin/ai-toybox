import CoreGraphics
import Foundation
import Testing

@testable import SimpleCamera

/// What is left of the light and shade that give a face its shape. The skin mask covers the
/// right half of every picture, and `skin` lies well inside it.
struct ShadingTests {
  private typealias Color = SIMD3<Double>

  /// Share of a nose's light and shade that must be left. The user called about 0.65 faded.
  private let clearlyShaped = 0.75
  /// The same for the narrower edge of a nostril wing, which was down to about 0.4.
  private let clearlyEdged = 0.6
  /// Share of a dark spot's brightness that must be left when bright skin surrounds it.
  private let stillReadable = 0.93
  /// Largest difference, 0...255, that doesn't show as a line, and the drift 8-bit rounding may
  /// cause.
  private let unnoticeable = 2.0
  private let rounding = 1.0
  private let side = 300
  private let skin = 180..<276
  private nonisolated static let cheek = Color(0.76, 0.60, 0.53)

  /// Smoothing wider than the side of a nose wipes its edge away.
  @Test func shadingBringsSoftEdgesBack() async throws {
    let photo = try waves(every: 12) { Self.cheek * (1 + 0.04 * $0) }

    let result = try await render(photo, recipe: shadingOnly)

    #expect(try contrast(of: result, in: luma) > contrast(of: photo, in: luma) * 0.85)
  }

  /// A red blotch differs from the skin around it in colour, not in brightness.
  @Test func shadingLeavesBlotchesOfColorEvenedOut() async throws {
    let photo = try waves(every: 6) { Self.cheek + 0.02 * $0 * Color(1, -0.299 / 0.587, 0) }

    let result = try await render(photo, recipe: shadingOnly)

    #expect(try contrast(of: result, in: redness) < contrast(of: photo, in: redness) * 0.5)
  }

  @Test func classicLaysBackAsMuchShadingAsBright() {
    #expect(ClassicRecipe.standard.shadingAmount == ClassicRecipe.bright.shadingAmount)
  }

  /// The user saw a nose fade as the face got brighter. The brighter the skin, the more it fades.
  @Test(arguments: [CorrectionMethod.classic, .bright], [cheek, Color(0.70, 0.56, 0.50)])
  func noseKeepsItsShape(with method: CorrectionMethod, on skinTone: SIMD3<Double>) async throws {
    let photo = try waves(every: 24) { skinTone * (1 + 0.04 * $0) }

    let result = try await render(photo, recipe: try #require(method.recipe))

    #expect(try contrast(of: result, in: luma) > contrast(of: photo, in: luma) * clearlyShaped)
  }

  /// Smoothing takes almost half of this away, so it needs the shading laid back.
  @Test(arguments: [CorrectionMethod.classic, .bright], [cheek, Color(0.70, 0.56, 0.50)])
  func nostrilWingKeepsItsEdge(
    with method: CorrectionMethod, on skinTone: SIMD3<Double>
  ) async throws {
    let photo = try waves(every: 12) { skinTone * (1 + 0.04 * $0) }

    let result = try await render(photo, recipe: try #require(method.recipe))

    #expect(try contrast(of: result, in: luma) > contrast(of: photo, in: luma) * clearlyEdged)
  }

  /// A flushed or shaded patch must not turn darker than it was because fair skin surrounds it.
  @Test func patchesOnFairSkinGetBrighter() async throws {
    let patch = Color(0.92, 0.66, 0.62)

    let result = try await brightSpot(patch, on: Color(0.98, 0.87, 0.82))

    #expect(luma(result) > luma(patch * 255) + rounding)
  }

  /// Hair is much darker than skin. Were it part of what skin is compared with, a light line
  /// would run along it.
  @Test func skinBesideHairGetsNoOutline() async throws {
    let photo = try picture { x, _ in x < side / 2 ? Color(0.12, 0.10, 0.10) : Self.cheek }

    let result = try await render(photo, recipe: .bright)

    let beside = try color(of: result, x: side / 2 + 2)
    let away = try color(of: result, x: skin.upperBound)
    #expect(abs(luma(beside) - luma(away)) <= unnoticeable)
  }

  /// Nostrils are dark enough as they are.
  @Test func darkSpotsOnSkinStayReadable() async throws {
    let nostril = Color(0.25, 0.17, 0.16)

    let onSkin = try await brightSpot(nostril, on: Self.cheek)
    let onItsOwn = try await brightSpot(nostril, on: nostril)

    #expect(luma(onSkin) > luma(onItsOwn) * stillReadable - rounding)
  }

  /// Highlights that all turn the same white look washed out.
  @Test func highlightsOnANoseStayApart() async throws {
    let highlight = try await brightSpot(Color(0.98, 0.88, 0.82), on: Self.cheek)
    let dimmer = try await brightSpot(Color(0.95, 0.85, 0.79), on: Self.cheek)

    #expect(highlight.x < 255)
    #expect(highlight.x > dimmer.x + rounding)
  }

  /// Smoothing and the shading laid back over it, with every other stage off.
  private var shadingOnly: ClassicRecipe {
    ClassicRecipe(
      smoothingRadius: ClassicRecipe.standard.smoothingRadius,
      smoothingEpsilon: ClassicRecipe.standard.smoothingEpsilon,
      detailRadius: ClassicRecipe.standard.detailRadius, textureAmount: 0, shadingAmount: 1,
      whiteningAmount: 0, rosinessAmount: 0, sharpenAmount: 0, tone: nil)
  }

  private func render(_ photo: CGImage, recipe: ClassicRecipe) async throws -> CGImage {
    let half = try halfMask(width: side, height: side)
    return try await ClassicCorrector()
      .render(photo, mask: SkinMask(image: half, face: half), recipe: recipe)
  }

  /// What bright makes of a spot about as wide as a nostril in the middle of the skin.
  private func brightSpot(_ spot: Color, on around: Color) async throws -> Color {
    let (x, y) = (225, 150)
    let photo = try picture { abs($0 - x) < 4 && abs($1 - y) < 4 ? spot : around }
    return try color(of: await render(photo, recipe: .bright), x: x, rows: y..<(y + 1))
  }

  private func picture(_ color: (Int, Int) -> Color) throws -> CGImage {
    try patternImage(width: side, height: side, color: color)
  }

  /// Upright soft stripes, `period` pixels apart. `color` gets how far into light (1) or
  /// shade (-1) a pixel is.
  private func waves(every period: Double, color: (Double) -> Color) throws -> CGImage {
    try picture { x, _ in color(sin(2 * .pi * Double(x) / period)) }
  }

  /// How far `measure` swings around its mean from column to column of the skin.
  private func contrast(of image: CGImage, in measure: (Color) -> Double) throws -> Double {
    let pixels = try rgbaPixels(of: image)
    let values = skin.map { measure(color(of: pixels, x: $0, rows: 0..<side)) }
    let mean = values.reduce(0, +) / Double(values.count)
    return (values.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(values.count))
      .squareRoot()
  }

  private func color(of image: CGImage, x: Int, rows: Range<Int>? = nil) throws -> Color {
    color(of: try rgbaPixels(of: image), x: x, rows: rows ?? 0..<side)
  }

  /// Mean colour, 0...255, of one column over `rows`.
  private func color(of pixels: [UInt8], x: Int, rows: Range<Int>) -> Color {
    let sum = rows.reduce(Color.zero) { sum, y in
      let index = (y * side + x) * 4
      return sum
        + Color(Double(pixels[index]), Double(pixels[index + 1]), Double(pixels[index + 2]))
    }
    return sum / Double(rows.count)
  }

  private func luma(_ color: Color) -> Double { (color * Color(0.299, 0.587, 0.114)).sum() }

  private func redness(_ color: Color) -> Double { color.x - color.y }
}
