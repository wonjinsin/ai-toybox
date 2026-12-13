import CoreVideo
import os

/// The newest camera frame and the picture to show for it, handed from the frame queue to the
/// preview's draw loop. Only the newest pair is kept, so a slow screen skips frames.
nonisolated final class PreviewFrames: Sendable {
  /// One frame as shot and as shown; `shown` is `original` itself when nothing is corrected.
  struct Pair: @unchecked Sendable {  // Neither buffer is written after it is stored.
    let original: CVPixelBuffer
    let shown: CVPixelBuffer
  }

  /// `nil` before the first frame.
  private let newestPair = OSAllocatedUnfairLock<Pair?>(initialState: nil)

  func store(_ pair: Pair) {
    newestPair.withLock { $0 = pair }
  }

  /// `nil` before the first frame arrives.
  var newest: Pair? {
    newestPair.withLock { $0 }
  }
}
