import CoreMedia
import Testing

@testable import SimpleCamera

struct AVFoundationCameraSessionTests {
  /// Closing the editor stops and restarts the same camera; skin may have moved meanwhile.
  @Test func stoppingForgetsTheLiveMask() async throws {
    let frame = try bgraPixelBuffer(of: try noisyImage(width: 48, height: 64))
    let mask = SkinMask(image: try halfMask(width: 48, height: 64))
    let liveCorrector = LiveCorrector(
      skinMaskProvider: RecordingLiveSkinMaskProvider(answering: mask), recipe: .standard)
    let session = AVFoundationCameraSession(liveCorrector: liveCorrector)
    _ = liveCorrector.correct(frame, at: CMTime(value: 0, timescale: 1000))

    await session.stop()

    #expect(liveCorrector.correct(frame, at: CMTime(value: 33, timescale: 1000)) === frame)
  }
}
