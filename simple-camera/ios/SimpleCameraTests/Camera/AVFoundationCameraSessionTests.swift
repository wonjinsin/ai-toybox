import CoreMedia
import Testing

@testable import SimpleCamera

@Suite(.timeLimit(.minutes(1)))  // A picture that never comes fails the test instead of hanging.
struct AVFoundationCameraSessionTests {
  /// Closing the editor stops and restarts the same camera; a frame from before must not show.
  @Test func stoppingDropsFramesStillWaitingForAMask() async throws {
    let before = try bgraPixelBuffer(of: try noisyImage(width: 48, height: 64))
    let after = try bgraPixelBuffer(of: try noisyImage(width: 48, height: 64))
    let provider = RecordingLiveSkinMaskProvider(holdingAnswers: ())
    let liveCorrector = LiveCorrector(skinMaskProvider: provider, recipe: .standard)
    let session = AVFoundationCameraSession(liveCorrector: liveCorrector)
    let shown = ShownPictures()
    liveCorrector.correct(before, at: CMTime(value: 0, timescale: 1000), show: shown.show)
    let shownBeforeStop = shown.count

    await session.stop()
    provider.answer(0, with: nil)
    liveCorrector.select(.off)
    liveCorrector.correct(after, at: CMTime(value: 33, timescale: 1000), show: shown.show)

    #expect(shown.count == shownBeforeStop + 1)
  }
}
