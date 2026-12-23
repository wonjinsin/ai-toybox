import CoreGraphics
import CoreVideo
import Testing

@testable import SimpleCamera

struct ClassicFrameRendererTests {
  /// Largest 8-bit channel difference between the preview and the saved photo.
  private let channelTolerance = 1

  /// The preview must show the same correction the saved photo gets.
  @Test(arguments: [CorrectionMethod.classic, .bright])
  func liveFrameMatchesThePhotoPath(_ method: CorrectionMethod) async throws {
    let recipe = try #require(method.recipe)
    // Large enough for the grid of nearby skin to be coarser than the picture.
    let photo = try noisyImage(width: 360, height: 480)
    let half = try halfMask(width: 360, height: 480)
    let mask = SkinMask(
      image: half, face: half, lips: half, nose: half,
      faceShapes: [drawnFace(centeredAt: 180, 240, faceWidth: 200, width: 360, height: 480)])
    let saved = try await ClassicCorrector().render(photo, mask: mask, recipe: recipe)
    let renderer = ClassicFrameRenderer()

    let shown = try renderer.render(try bgraPixelBuffer(of: photo), mask: mask, recipe: recipe)

    let expected = try rgbaPixels(of: saved)
    let actual = rgbaPixels(of: shown)
    #expect(actual.count == expected.count)
    #expect(zip(expected, actual).allSatisfy { abs(Int($0) - Int($1)) <= channelTolerance })
  }

  /// The camera tags frames with their colour space (P3 on recent iPhones). The corrected frame
  /// must carry the same tag, or the preview shifts colour when compare is let go.
  @Test func correctedFrameKeepsTheCameraColorSpace() throws {
    let frame = try bgraPixelBuffer(of: try noisyImage(width: 48, height: 64))
    CVBufferSetAttachment(
      frame, kCVImageBufferColorPrimariesKey, kCVImageBufferColorPrimaries_P3_D65,
      .shouldPropagate)
    let renderer = ClassicFrameRenderer()

    let shown = try renderer.render(
      frame, mask: SkinMask(image: try halfMask(width: 48, height: 64)), recipe: .standard)

    let primaries = CVBufferCopyAttachment(shown, kCVImageBufferColorPrimariesKey, nil)
    #expect(primaries as? String == kCVImageBufferColorPrimaries_P3_D65 as String)
  }

  /// The renderer keeps its mask buffer between frames; a new mask must replace what is in it.
  @Test func newMaskReplacesTheOneBefore() async throws {
    let photo = try noisyImage(width: 48, height: 64)
    let first = SkinMask(image: try halfMask(width: 48, height: 64))
    let second = SkinMask(image: try halfMask(width: 48, height: 64, skin: 0))
    let saved = try await ClassicCorrector().render(photo, mask: second, recipe: .standard)
    let renderer = ClassicFrameRenderer()
    let frame = try bgraPixelBuffer(of: photo)
    _ = try renderer.render(frame, mask: first, recipe: .standard)

    let shown = try renderer.render(frame, mask: second, recipe: .standard)

    let expected = try rgbaPixels(of: saved)
    #expect(
      zip(expected, rgbaPixels(of: shown)).allSatisfy {
        abs(Int($0) - Int($1)) <= channelTolerance
      })
  }
}
