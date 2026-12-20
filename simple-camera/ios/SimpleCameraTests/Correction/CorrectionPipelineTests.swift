import CoreGraphics
import Testing

@testable import SimpleCamera

struct CorrectionPipelineTests {
  @Test func photoWithoutFaceComesBackUnchanged() async throws {
    let photo = try solidImage(width: 4, height: 4)
    let provider = RecordingSkinMaskProvider(mask: nil)
    let pipeline = CorrectionPipeline(
      skinMaskProvider: provider, classicCorrector: ClassicCorrector())

    let result = try await pipeline.apply(.classic, to: photo)

    #expect(result === photo)
    #expect(await provider.requests == 1)
  }

  /// The whole-picture tone must not come and go with the face in the preview.
  @Test func brightTonesAPhotoWithoutAFace() async throws {
    let photo = try solidImage(width: 4, height: 4, gray: 0.2)
    let pipeline = CorrectionPipeline(
      skinMaskProvider: RecordingSkinMaskProvider(mask: nil),
      classicCorrector: ClassicCorrector())

    let result = try await pipeline.apply(.bright, to: photo)

    #expect(try rgbaPixels(of: result)[0] > rgbaPixels(of: photo)[0])
  }

  @Test func offNeverRunsFaceDetection() async throws {
    let photo = try solidImage(width: 4, height: 4)
    let provider = RecordingSkinMaskProvider(mask: nil)
    let pipeline = CorrectionPipeline(
      skinMaskProvider: provider, classicCorrector: ClassicCorrector())

    let result = try await pipeline.apply(.off, to: photo)

    #expect(result === photo)
    #expect(await provider.requests == 0)
  }
}
