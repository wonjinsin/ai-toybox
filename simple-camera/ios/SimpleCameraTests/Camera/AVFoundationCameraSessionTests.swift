import AVFoundation
import Testing

@testable import SimpleCamera

@Suite(.timeLimit(.minutes(1)))  // A picture that never comes fails the test instead of hanging.
struct AVFoundationCameraSessionTests {
  /// Closing the editor stops and restarts the same camera; a frame from before must not show.
  @Test func stoppingDropsFramesStillWaitingForAMask() async throws {
    let held = try bgraPixelBuffer(of: try noisyImage(width: 48, height: 64))
    let afterStop = try bgraPixelBuffer(of: try noisyImage(width: 48, height: 64))
    let provider = RecordingLiveSkinMaskProvider()
    let liveCorrector = LiveCorrector(skinMaskProvider: provider)
    let session = AVFoundationCameraSession(liveCorrector: liveCorrector)
    let shown = ShownPictures()
    func send(_ frame: CVPixelBuffer, at milliseconds: CMTimeValue) {
      liveCorrector.correct(
        frame, at: CMTime(value: milliseconds, timescale: 1000), show: shown.show)
    }
    send(held, at: 0)
    _ = try await shown.next()
    provider.answer(0, with: nil)  // Masks are coming now, so the next frame waits for its own.
    send(held, at: 33)

    await session.stop()
    provider.answer(33, with: nil)
    send(afterStop, at: 66)

    #expect(try await shown.next() === afterStop)
  }

  /// With the default priority the camera brightens faces by itself, and the preview does not.
  @Test func photosKeepTheLightOfThePreview() {
    #expect(AVFoundationCameraSession.photoSettings().photoQualityPrioritization == .speed)
  }
}
