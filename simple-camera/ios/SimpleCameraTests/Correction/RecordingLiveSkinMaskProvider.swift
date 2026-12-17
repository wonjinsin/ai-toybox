import CoreVideo
import os

@testable import SimpleCamera

/// Answers frames at once, or when the test says so. A lock-guarded class rather than an actor,
/// because `send` is a synchronous call from the frame queue.
final class RecordingLiveSkinMaskProvider: LiveSkinMaskProvider {
  private struct State {
    var sentTimestamps: [Int] = []
    /// Frames sent and not answered yet, by timestamp.
    var waiting: [Int: @Sendable (SkinMask?) -> Void] = [:]
  }

  /// The mask for the frame sent at a timestamp, answered inside `send`. `nil` holds every
  /// answer until `answer(_:with:)`.
  private let instantAnswer: (@Sendable (Int) -> SkinMask?)?
  private let error: (any Error)?
  private let state = OSAllocatedUnfairLock(initialState: State())

  /// `mask` is every frame's answer; `nil` answers "no face".
  init(answering mask: SkinMask?) {
    instantAnswer = { _ in mask }
    error = nil
  }

  /// Every frame waits for `answer(_:with:)`, as while MediaPipe is still working.
  init(holdingAnswers: Void) {
    instantAnswer = nil
    error = nil
  }

  /// Every `send` throws, as when the model files are missing.
  init(failingWith error: any Error) {
    instantAnswer = nil
    self.error = error
  }

  /// Timestamps of the frames sent so far, in order.
  var sentTimestamps: [Int] { state.withLock { $0.sentTimestamps } }

  func send(
    _ frame: CVPixelBuffer, timestampInMilliseconds timestamp: Int,
    answer: @escaping @Sendable (SkinMask?) -> Void
  ) throws {
    state.withLock { $0.sentTimestamps.append(timestamp) }
    if let error { throw error }
    if let instantAnswer {
      answer(instantAnswer(timestamp))
    } else {
      state.withLock { $0.waiting[timestamp] = answer }
    }
  }

  /// Answers the held frame sent at `timestamp`; `mask` is `nil` for no face. Does nothing when
  /// that frame was never sent.
  func answer(_ timestamp: Int, with mask: SkinMask?) {
    let answer = state.withLock { $0.waiting.removeValue(forKey: timestamp) }
    answer?(mask)
  }
}
