import CoreGraphics
import Testing

@testable import SimpleCamera

struct ClassicCorrectorTests {
  /// Largest 8-bit channel difference allowed where the mask is 0.
  private let untouchedTolerance = 1
  private let width = 64
  private let height = 48

  @Test func pixelsOutsideTheMaskStayTheSame() async throws {
    let photo = try fixturePhoto("portrait")
    let mask = SkinMask(image: try halfMask(width: photo.width, height: photo.height))

    let result = try await ClassicCorrector(recipe: .standard).render(photo, mask: mask)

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

    let result = try await ClassicCorrector(recipe: .standard).render(photo, mask: mask)

    let skin = (width / 2 + 2)..<(width - 2)  // Away from the soft mask edge.
    let before = redVariance(try rgbaPixels(of: photo), width: width, columns: skin)
    let after = redVariance(try rgbaPixels(of: result), width: width, columns: skin)
    #expect(after < before / 2)
  }

  @Test func smallerMaskIsStretchedToThePhoto() async throws {
    let photo = try noisyImage(width: width, height: height)
    let mask = SkinMask(image: try halfMask(width: width / 2, height: height / 2))

    let result = try await ClassicCorrector(recipe: .standard).render(photo, mask: mask)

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
}
