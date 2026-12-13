import CoreVideo
import os

@testable import SimpleCamera

/// Answers every frame at once with the same mask. A lock-guarded class rather than an actor,
/// because `send` is a synchronous call from the frame queue.
final class RecordingLiveSkinMaskProvider: LiveSkinMaskProvider {
  private let mask: SkinMask?
  private let sent = OSAllocatedUnfairLock(initialState: [Int]())

  /// `mask` is every frame's answer; `nil` answers "no face".
  init(answering mask: SkinMask?) {
    self.mask = mask
  }

  /// Timestamps of the frames sent so far, in order.
  var sentTimestamps: [Int] { sent.withLock { $0 } }

  func send(
    _ frame: CVPixelBuffer, timestampInMilliseconds: Int,
    answer: @escaping @Sendable (SkinMask?) -> Void
  ) throws {
    sent.withLock { $0.append(timestampInMilliseconds) }
    answer(mask)
  }
}
