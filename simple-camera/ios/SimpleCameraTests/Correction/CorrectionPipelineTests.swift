import CoreGraphics
import Testing

@testable import SimpleCamera

struct CorrectionPipelineTests {
  @Test func photoWithoutFaceComesBackUnchanged() async throws {
    let photo = try solidImage(width: 4, height: 4)
    let provider = RecordingSkinMaskProvider(mask: nil)
    let pipeline = CorrectionPipeline(
      skinMaskProvider: provider, classicCorrector: ClassicCorrector(recipe: .standard))

    let result = try await pipeline.apply(.classic, to: photo)

    #expect(result === photo)
    #expect(await provider.requests == 1)
  }

  @Test func offNeverRunsFaceDetection() async throws {
    let photo = try solidImage(width: 4, height: 4)
    let provider = RecordingSkinMaskProvider(mask: nil)
    let pipeline = CorrectionPipeline(
      skinMaskProvider: provider, classicCorrector: ClassicCorrector(recipe: .standard))

    let result = try await pipeline.apply(.off, to: photo)

    #expect(result === photo)
    #expect(await provider.requests == 0)
  }
}
