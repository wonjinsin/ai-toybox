import CoreMedia
import CoreVideo
import Testing

@testable import SimpleCamera

@Suite(.timeLimit(.minutes(1)))  // A picture that never comes fails the test instead of hanging.
struct LiveCorrectorTests {
  /// Largest 8-bit channel difference between the preview and the saved photo.
  private let channelTolerance = 1
  private let photo: CGImage
  private let frame: CVPixelBuffer
  private let mask: SkinMask
  private let shown = ShownPictures()

  init() throws {
    photo = try noisyImage(width: 48, height: 64)
    frame = try bgraPixelBuffer(of: photo)
    mask = SkinMask(image: try halfMask(width: 48, height: 64))
  }

  private func send(_ frame: CVPixelBuffer, to corrector: LiveCorrector, at milliseconds: Int) {
    corrector.correct(
      frame, at: CMTime(value: CMTimeValue(milliseconds), timescale: 1000), show: shown.show)
  }

  @Test func offShowsTheFrameAtOnceWithoutLookingForFaces() async throws {
    let provider = RecordingLiveSkinMaskProvider()
    let corrector = LiveCorrector(skinMaskProvider: provider)
    corrector.select(.off)

    send(frame, to: corrector, at: 0)

    #expect(shown.count == 1)
    #expect(try await shown.next() === frame)
    #expect(provider.sentTimestamps.isEmpty)
  }

  /// A mask from an earlier frame sits where the face was, so it trails a moving face. The
  /// correction itself is the photo path's.
  @Test func everyFrameIsCorrectedWithItsOwnMask() async throws {
    let (corrector, provider) = try await correctorWithOneAnswer()
    let movedMask = SkinMask(image: try halfMask(width: 48, height: 64, skin: 0))
    send(frame, to: corrector, at: 33)
    provider.answer(33, with: mask)
    #expect(try await matchesSavedPhoto(shown.next(), mask: mask))

    send(frame, to: corrector, at: 66)
    provider.answer(66, with: movedMask)

    #expect(try await matchesSavedPhoto(shown.next(), mask: movedMask))
  }

  @Test func frameWithoutAFaceIsShownPlain() async throws {
    let (corrector, provider) = try await correctorWithOneAnswer()
    send(frame, to: corrector, at: 33)

    provider.answer(33, with: nil)

    #expect(try await shown.next() === frame)
  }

  /// The whole-picture tone must not come and go with the face, nor with the first mask.
  @Test func brightTonesEveryFrameWithOrWithoutAMask() async throws {
    let provider = RecordingLiveSkinMaskProvider()
    let corrector = LiveCorrector(skinMaskProvider: provider)
    corrector.select(.bright)
    let toned = try await ClassicCorrector().render(photo, mask: nil, recipe: .bright)

    send(frame, to: corrector, at: 0)
    #expect(try await matches(shown.next(), toned))

    provider.answer(0, with: nil)
    send(frame, to: corrector, at: 33)
    provider.answer(33, with: nil)
    #expect(try await matches(shown.next(), toned))
  }

  /// The models load with the first frame, so its answer is late; the preview must not be empty.
  @Test func framesAreShownPlainUntilTheFirstMaskArrives() async throws {
    let provider = RecordingLiveSkinMaskProvider()
    let corrector = LiveCorrector(skinMaskProvider: provider)

    send(frame, to: corrector, at: 0)

    #expect(shown.count == 1)
    #expect(try await shown.next() === frame)
  }

  /// Frames go out plain while the first masks are worked on; showing those frames again,
  /// corrected, would make the picture jump back.
  @Test func lateAnswersNeverShowAnOlderFrame() async throws {
    let provider = RecordingLiveSkinMaskProvider()
    let corrector = LiveCorrector(skinMaskProvider: provider)
    for milliseconds in [0, 33, 66] {
      send(frame, to: corrector, at: milliseconds)
      #expect(try await shown.next() === frame)
    }

    provider.answer(0, with: mask)
    provider.answer(33, with: mask)
    send(frame, to: corrector, at: 99)
    provider.answer(99, with: mask)

    #expect(try await matchesSavedPhoto(shown.next(), mask: mask))
    #expect(shown.count == 4)
  }

  /// A refused frame gets no answer, so waiting for one would stop the picture.
  @Test func refusedFrameIsShownPlainAtOnce() async throws {
    let (corrector, provider) = try await correctorWithOneAnswer()
    provider.refuseFrames(with: AppError(.renderFailed))
    let shownSoFar = shown.count

    send(frame, to: corrector, at: 33)

    #expect(shown.count == shownSoFar + 1)
    #expect(try await shown.next() === frame)
  }

  /// Showing a newer frame plain first would make the correction blink.
  @Test func frameWaitsForItsMaskOnceMasksAreComing() async throws {
    let (corrector, provider) = try await correctorWithOneAnswer()
    let shownSoFar = shown.count

    send(frame, to: corrector, at: 33)
    #expect(shown.count == shownSoFar)

    provider.answer(33, with: mask)
    #expect(try await matchesSavedPhoto(shown.next(), mask: mask))
  }

  @Test func previewKeepsMovingWhenMasksStopComing() async throws {
    let (corrector, _) = try await correctorWithOneAnswer()
    let late = Int(LiveCorrector.patience.seconds * 1000) + 1
    send(frame, to: corrector, at: 33)
    let shownSoFar = shown.count

    send(frame, to: corrector, at: late)

    #expect(shown.count == shownSoFar + 1)
    #expect(try await shown.next() === frame)
  }

  /// Held frames come from the camera's small buffer pool; holding many would stop the camera.
  @Test func onlyAFewFramesWaitAtOnce() async throws {
    let provider = RecordingLiveSkinMaskProvider()
    let corrector = LiveCorrector(skinMaskProvider: provider)

    for frameIndex in 0..<5 {
      send(frame, to: corrector, at: frameIndex * 33)
    }

    #expect(provider.sentTimestamps == [0, 33])
  }

  /// Answers MediaPipe dropped must not use up the places for good.
  @Test func framesThatNeverGetAMaskGiveUpTheirPlace() async throws {
    let provider = RecordingLiveSkinMaskProvider()
    let corrector = LiveCorrector(skinMaskProvider: provider)
    send(frame, to: corrector, at: 0)
    send(frame, to: corrector, at: 33)
    let late = 33 + Int(LiveCorrector.patience.seconds * 1000) + 1

    send(frame, to: corrector, at: late)

    #expect(provider.sentTimestamps == [0, 33, late])
  }

  @Test func missingModelsLeaveThePreviewPlain() async throws {
    let provider = RecordingLiveSkinMaskProvider()
    provider.refuseFrames(with: AppError(.modelMissing))
    let corrector = LiveCorrector(skinMaskProvider: provider)

    for frameIndex in 0..<3 {
      send(frame, to: corrector, at: frameIndex * 33)
    }

    #expect(shown.count == 3)
    #expect(provider.sentTimestamps == [0, 33, 66])
  }

  /// A corrected frame from before the change would flash up among the plain ones.
  @Test func methodChangeDropsFramesStillWaiting() async throws {
    let (corrector, provider) = try await correctorWithOneAnswer()
    send(frame, to: corrector, at: 33)
    let shownSoFar = shown.count

    corrector.select(.off)
    provider.answer(33, with: mask)
    send(frame, to: corrector, at: 66)

    #expect(shown.count == shownSoFar + 1)
    #expect(try await shown.next() === frame)
  }

  /// A corrector past its first answer, with everything shown so far already awaited.
  private func correctorWithOneAnswer() async throws
    -> (LiveCorrector, RecordingLiveSkinMaskProvider)
  {
    let provider = RecordingLiveSkinMaskProvider()
    let corrector = LiveCorrector(skinMaskProvider: provider)
    send(frame, to: corrector, at: 0)
    provider.answer(0, with: nil)
    _ = try await shown.next()  // Plain, before any mask came.
    return (corrector, provider)
  }

  private func matchesSavedPhoto(_ picture: CVPixelBuffer, mask: SkinMask) async throws -> Bool {
    try await matches(
      picture, ClassicCorrector().render(photo, mask: mask, recipe: .standard))
  }

  private func matches(_ picture: CVPixelBuffer, _ saved: CGImage) throws -> Bool {
    let expected = try rgbaPixels(of: saved)
    let actual = rgbaPixels(of: picture)
    return actual.count == expected.count
      && zip(actual, expected).allSatisfy { abs(Int($0) - Int($1)) <= channelTolerance }
  }
}
