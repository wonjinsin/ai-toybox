import CoreMedia
import CoreVideo
import Testing

@testable import SimpleCamera

struct LiveCorrectorTests {
  /// Largest 8-bit channel difference between the preview and the saved photo.
  private let channelTolerance = 1
  private let photo: CGImage
  private let frame: CVPixelBuffer
  private let mask: SkinMask

  init() throws {
    photo = try noisyImage(width: 48, height: 64)
    frame = try bgraPixelBuffer(of: photo)
    mask = SkinMask(image: try halfMask(width: 48, height: 64))
  }

  private func seconds(_ value: Double) -> CMTime {
    CMTime(seconds: value, preferredTimescale: 1000)
  }

  @Test func offShowsTheFrameWithoutLookingForFaces() {
    let provider = RecordingLiveSkinMaskProvider(answering: mask)
    let corrector = LiveCorrector(skinMaskProvider: provider, recipe: .standard)
    corrector.select(.off)

    let shown = corrector.correct(frame, at: seconds(0))

    #expect(shown === frame)
    #expect(provider.sentTimestamps.isEmpty)
  }

  /// The first frame goes out for a mask; frames after the answer show the correction.
  @Test func classicCorrectsOnceTheMaskArrives() async throws {
    let corrector = LiveCorrector(
      skinMaskProvider: RecordingLiveSkinMaskProvider(answering: mask), recipe: .standard)
    let saved = try await ClassicCorrector(recipe: .standard).render(photo, mask: mask)

    let first = corrector.correct(frame, at: seconds(0))
    let second = corrector.correct(frame, at: seconds(0.033))

    #expect(first === frame)
    #expect(try matchesWithinTolerance(rgbaPixels(of: second), rgbaPixels(of: saved)))
  }

  @Test func frameWithoutAFaceIsShownPlain() {
    let corrector = LiveCorrector(
      skinMaskProvider: RecordingLiveSkinMaskProvider(answering: nil), recipe: .standard)
    _ = corrector.correct(frame, at: seconds(0))

    let shown = corrector.correct(frame, at: seconds(0.033))

    #expect(shown === frame)
  }

  @Test func methodChangeShowsOnTheNextFrame() {
    let corrector = LiveCorrector(
      skinMaskProvider: RecordingLiveSkinMaskProvider(answering: mask), recipe: .standard)
    _ = corrector.correct(frame, at: seconds(0))
    #expect(corrector.correct(frame, at: seconds(0.033)) !== frame)

    corrector.select(.off)

    #expect(corrector.correct(frame, at: seconds(0.066)) === frame)
  }

  @Test func framesInsideTheReuseIntervalKeepTheMask() {
    let provider = RecordingLiveSkinMaskProvider(answering: mask)
    let corrector = LiveCorrector(skinMaskProvider: provider, recipe: .standard)

    for frameIndex in 0..<3 {
      _ = corrector.correct(frame, at: seconds(Double(frameIndex) * 0.033))
    }

    #expect(provider.sentTimestamps == [0])
  }

  /// After a flip the old mask would smooth wherever skin was in the other camera's picture.
  @Test func forgottenMaskShowsPlainAndAsksAgain() {
    let provider = RecordingLiveSkinMaskProvider(answering: mask)
    let corrector = LiveCorrector(skinMaskProvider: provider, recipe: .standard)
    _ = corrector.correct(frame, at: seconds(0))

    corrector.forgetMask()

    #expect(corrector.correct(frame, at: seconds(0.033)) === frame)
    #expect(provider.sentTimestamps == [0, 33])
  }

  /// Skin found before the preview went plain may have moved by the time classic is back.
  @Test func switchingBackToClassicWaitsForAFreshMask() {
    let corrector = LiveCorrector(
      skinMaskProvider: RecordingLiveSkinMaskProvider(answering: mask), recipe: .standard)
    _ = corrector.correct(frame, at: seconds(0))
    corrector.select(.off)
    _ = corrector.correct(frame, at: seconds(0.033))

    corrector.select(.classic)

    #expect(corrector.correct(frame, at: seconds(0.066)) === frame)
  }

  private func matchesWithinTolerance(_ actual: [UInt8], _ expected: [UInt8]) -> Bool {
    actual.count == expected.count
      && zip(actual, expected).allSatisfy { abs(Int($0) - Int($1)) <= channelTolerance }
  }
}
