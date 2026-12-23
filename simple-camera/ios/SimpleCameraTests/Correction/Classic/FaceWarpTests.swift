import CoreGraphics
import Testing
import simd

@testable import SimpleCamera

/// Where pixels come from when a face changes shape, on drawn outlines and pictures.
struct FaceWarpTests {
  nonisolated private static let (width, height) = (240, 320)
  /// Upright in the middle, 120 wide: the jaw is widest near y 160 and the chin is at y 234.
  nonisolated private static let face = drawnFace(
    centeredAt: 120, 160, faceWidth: 120, width: width, height: height)
  /// Stronger than bright, so moves of a few pixels show in 8-bit pictures.
  nonisolated private static let strong = ClassicRecipe.Shape(jawSlimming: 0.1, eyeGrowth: 0.15)

  private func warp(_ faces: [FaceShape], _ shape: ClassicRecipe.Shape = strong) -> FaceWarp {
    FaceWarp(faces: faces, shape: shape, width: Self.width, height: Self.height)
  }

  /// The new edge of the jaw shows what the old edge showed, further out.
  @Test func jawMovesInwardOnBothSides() {
    let warp = warp([Self.face])
    let halfWidth = 60 * (1 - pow(30 / 74.4, 2)).squareRoot()  // The oval 30 below its middle.
    let moved = 0.1 * halfWidth

    let left = warp.offset(at: SIMD2(120 - halfWidth + moved, 190))
    let right = warp.offset(at: SIMD2(120 + halfWidth - moved, 190))

    #expect(left.x < -0.7 * moved && left.x > -1.1 * moved)
    #expect(abs(left.x + right.x) < 0.01)
    #expect(abs(left.y) < 0.01 && abs(right.y) < 0.01)
  }

  @Test func middleOfTheFaceStays() {
    let warp = warp([Self.face])

    for y in [130.0, 160, 200, 230] {
      #expect(length(warp.offset(at: SIMD2(120, y))) < 0.1, "at y \(y)")
    }
  }

  /// A point beside the middle of an eye shows what was closer to that middle.
  @Test func eyesGrowFromTheirMiddle() {
    let warp = warp([Self.face], ClassicRecipe.Shape(jawSlimming: 0, eyeGrowth: 0.15))
    let middle = SIMD2(120 - 0.22 * 120, 160 - 0.05 * 120)

    let above = warp.offset(at: middle - SIMD2(0, 4))
    let beside = warp.offset(at: middle + SIMD2(4, 0))

    #expect(length(warp.offset(at: middle)) < 0.01)
    #expect(above.y > 0.4 && above.y < 0.6 && abs(above.x) < 0.01)
    #expect(beside.x < -0.4 && beside.x > -0.6 && abs(beside.y) < 0.01)
  }

  @Test func pixelsFarFromTheFaceStay() {
    let warp = warp([Self.face])

    for point in [SIMD2(4.0, 160), SIMD2(236, 160), SIMD2(120, 20), SIMD2(120, 312)] {
      #expect(warp.offset(at: point) == .zero, "at \(point)")
    }
  }

  nonisolated private static let hardFaces: [[FaceShape]] = [
    [face],
    [drawnFace(centeredAt: 120, 160, faceWidth: 120, tilt: 0.6, width: width, height: height)],
    [drawnFace(centeredAt: 120, 160, faceWidth: 120, turn: 0.8, width: width, height: height)],
    [drawnFace(centeredAt: 120, 160, faceWidth: 120, turn: 1.3, width: width, height: height)],
    [
      drawnFace(centeredAt: 70, 160, faceWidth: 90, width: width, height: height),
      drawnFace(centeredAt: 165, 150, faceWidth: 90, width: width, height: height),
    ],
    [drawnFace(centeredAt: 20, 290, faceWidth: 120, width: width, height: height)],
  ]

  /// Neighbours must keep their order and not spread far apart, or the picture folds or smears.
  /// Tilted, turned, adjacent and cut-off faces.
  @Test(arguments: hardFaces) func pictureNeverFolds(_ faces: [FaceShape]) {
    let warp = warp(faces)
    var stretch = (smallest: Double.infinity, largest: -Double.infinity)
    for y in 0..<Self.height {
      for x in 0..<Self.width {
        let point = SIMD2(Double(x), Double(y))
        let here = warp.offset(at: point)
        let right = warp.offset(at: point + SIMD2(1, 0)) - here
        let below = warp.offset(at: point + SIMD2(0, 1)) - here
        let area = (1 + right.x) * (1 + below.y) - right.y * below.x
        stretch = (min(stretch.smallest, area), max(stretch.largest, area))
      }
    }

    #expect(stretch.smallest > 0.5 && stretch.largest < 1.5, "\(stretch)")
  }

  /// Colours from beyond the edge do not exist and would smear along it.
  @Test(arguments: hardFaces) func colorsComeFromInsideThePicture(_ faces: [FaceShape]) {
    let warp = warp(faces)
    let size = SIMD2(Double(Self.width), Double(Self.height))
    for y in stride(from: 0, through: size.y, by: 2) {
      for x in stride(from: 0, through: size.x, by: 2) {
        let source = SIMD2(x, y) + warp.offset(at: SIMD2(x, y))
        #expect(all(source .>= .zero) && all(source .<= size), "from \(source) at \(x), \(y)")
      }
    }
  }

  // MARK: On the GPU

  /// Leaves colours alone, so only moved pixels change.
  private func recipe(_ shape: ClassicRecipe.Shape?) -> ClassicRecipe {
    ClassicRecipe(
      smoothingRadius: 0.01, smoothingEpsilon: 0.002, detailRadius: 0.001, textureAmount: 0,
      shadingAmount: 0, whiteningAmount: 0, rosinessAmount: 0, sharpenAmount: 0, tone: nil,
      shape: shape)
  }

  private func render(
    _ photo: CGImage, faces: [FaceShape], shape: ClassicRecipe.Shape? = strong
  ) async throws -> [UInt8] {
    let nothing = try halfMask(width: Self.width, height: Self.height, skin: 0)
    let mask = SkinMask(image: nothing, faceShapes: faces)
    return try rgbaPixels(
      of: await ClassicCorrector().render(photo, mask: mask, recipe: recipe(shape)))
  }

  /// Red counts columns and green counts rows, so every pixel tells where it came from. A tilted
  /// face would give away a picture moved upside down or mirrored.
  @Test func renderedPixelsComeFromWhereTheWarpSays() async throws {
    let face = drawnFace(
      centeredAt: 130, 150, faceWidth: 110, tilt: 0.4, width: Self.width, height: Self.height)
    let photo = try patternImage(width: Self.width, height: Self.height) { x, y in
      SIMD3(Double(x) / 255, Double(y) / 2 / 255, 0.5)
    }

    let pixels = try await render(photo, faces: [face])

    let warp = warp([face])
    var farthest = 0.0
    for y in 0..<Self.height {
      for x in 0..<Self.width {
        let source =
          SIMD2(Double(x), Double(y)) + warp.offset(at: SIMD2(x: Double(x), y: Double(y)))
        let index = (y * Self.width + x) * 4
        let off = SIMD2(Double(pixels[index]) - source.x, Double(pixels[index + 1]) * 2 - source.y)
        farthest = max(farthest, abs(off.x), abs(off.y))
      }
    }
    #expect(farthest < 2.5)  // Rounding rows to half their number already costs 1.
  }

  @Test func pictureWithoutAFaceOrAShapeKeepsItsBytes() async throws {
    let photo = try noisyImage(width: Self.width, height: Self.height)
    let before = try rgbaPixels(of: photo)

    #expect(try await render(photo, faces: []) == before)
    #expect(try await render(photo, faces: [Self.face], shape: nil) == before)
  }

  @Test func pixelsFarFromTheFaceKeepTheirBytes() async throws {
    let photo = try noisyImage(width: Self.width, height: Self.height)
    let before = try rgbaPixels(of: photo)

    let after = try await render(photo, faces: [Self.face])

    #expect(after != before)
    let topRows = 0..<(40 * Self.width * 4)
    #expect(after[topRows] == before[topRows])
  }

  /// Moving pixels by fractions blurs lashes and brows unless the neighbours are weighed well.
  @Test func fineLinesOnTheFaceStaySharp() async throws {
    let photo = try patternImage(width: Self.width, height: Self.height) { x, _ in
      SIMD3(repeating: x % 4 < 2 ? 0.3 : 0.7)
    }

    let after = try await render(photo, faces: [Self.face])

    let columns = 70..<110  // The cheek, where columns move by every fraction of a pixel.
    let kept =
      redVariance(rows(170..<200, of: after), width: Self.width, columns: columns)
      / redVariance(
        rows(170..<200, of: try rgbaPixels(of: photo)), width: Self.width, columns: columns)
    #expect(kept > 0.75)
  }

  private func rows(_ rows: Range<Int>, of pixels: [UInt8]) -> [UInt8] {
    Array(pixels[(rows.lowerBound * Self.width * 4)..<(rows.upperBound * Self.width * 4)])
  }
}
