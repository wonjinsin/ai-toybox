import CoreGraphics
import Testing

@testable import SimpleCamera

struct ClassicFrameRendererTests {
  /// Largest 8-bit channel difference between the preview and the saved photo.
  private let channelTolerance = 1

  /// The preview must show the same correction the saved photo gets.
  @Test func liveFrameMatchesThePhotoPath() async throws {
    let photo = try noisyImage(width: 48, height: 64)
    let mask = SkinMask(image: try halfMask(width: 48, height: 64))
    let saved = try await ClassicCorrector(recipe: .standard).render(photo, mask: mask)
    let renderer = ClassicFrameRenderer(recipe: .standard)

    let shown = try renderer.render(try bgraPixelBuffer(of: photo), mask: mask)

    let expected = try rgbaPixels(of: saved)
    let actual = rgbaPixels(of: shown)
    #expect(actual.count == expected.count)
    #expect(zip(expected, actual).allSatisfy { abs(Int($0) - Int($1)) <= channelTolerance })
  }

  /// The renderer keeps the last mask drawn between frames; a new mask must replace it.
  @Test func newMaskReplacesTheOneBefore() async throws {
    let photo = try noisyImage(width: 48, height: 64)
    let first = SkinMask(image: try halfMask(width: 48, height: 64))
    let second = SkinMask(image: try halfMask(width: 48, height: 64, skin: 0))
    let saved = try await ClassicCorrector(recipe: .standard).render(photo, mask: second)
    let renderer = ClassicFrameRenderer(recipe: .standard)
    let frame = try bgraPixelBuffer(of: photo)
    _ = try renderer.render(frame, mask: first)

    let shown = try renderer.render(frame, mask: second)

    let expected = try rgbaPixels(of: saved)
    #expect(
      zip(expected, rgbaPixels(of: shown)).allSatisfy {
        abs(Int($0) - Int($1)) <= channelTolerance
      })
  }
}
