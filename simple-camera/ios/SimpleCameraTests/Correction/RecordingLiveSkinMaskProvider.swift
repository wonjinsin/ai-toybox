import CoreVideo
import os

@testable import SimpleCamera

/// Holds every frame's answer until the test gives it, as while MediaPipe is still working. A
/// lock-guarded class rather than an actor, because `send` is a synchronous call from the frame
/// queue.
final class RecordingLiveSkinMaskProvider: LiveSkinMaskProvider {
  private struct State {
    var sentTimestamps: [Int] = []
    /// Frames sent and not answered yet, by timestamp.
    var waiting: [Int: @Sendable (SkinMask?) -> Void] = [:]
    /// Thrown by every `send`. `nil` accepts frames.
    var error: (any Error)?
  }

  private let state = OSAllocatedUnfairLock(initialState: State())

  /// Timestamps of the frames sent so far, in order, refused ones included.
  var sentTimestamps: [Int] { state.withLock { $0.sentTimestamps } }

  func send(
    _ frame: CVPixelBuffer, timestampInMilliseconds timestamp: Int,
    answer: @escaping @Sendable (SkinMask?) -> Void
  ) throws {
    try state.withLock {
      $0.sentTimestamps.append(timestamp)
      if let error = $0.error { throw error }
      $0.waiting[timestamp] = answer
    }
  }

  /// Answers the held frame sent at `timestamp`; `mask` is `nil` for no face. Does nothing when
  /// that frame was never sent.
  func answer(_ timestamp: Int, with mask: SkinMask?) {
    let answer = state.withLock { $0.waiting.removeValue(forKey: timestamp) }
    answer?(mask)
  }

  /// Refuses every later frame, as when the model files are missing.
  func refuseFrames(with error: any Error) {
    state.withLock { $0.error = error }
  }
}
