import CoreVideo
import Testing
import os

/// What a live corrector showed, in order. Corrected frames are shown later on its own queue, so
/// a test awaits the next picture instead of sleeping.
nonisolated final class ShownPictures: Sendable {
  private struct Picture: @unchecked Sendable {  // Not written after it is shown.
    let buffer: CVPixelBuffer
  }

  private let pictures: AsyncStream<Picture>
  private let continuation: AsyncStream<Picture>.Continuation
  private let total = OSAllocatedUnfairLock(initialState: 0)

  init() {
    (pictures, continuation) = AsyncStream.makeStream()
  }

  /// How many pictures were shown so far, awaited or not.
  var count: Int { total.withLock { $0 } }

  /// Pass as `LiveCorrector.correct`'s `show`.
  func show(_ original: CVPixelBuffer, _ picture: CVPixelBuffer) {
    total.withLock { $0 += 1 }
    continuation.yield(Picture(buffer: picture))
  }

  /// The oldest picture not awaited yet. Waits for one to be shown.
  func next() async throws -> CVPixelBuffer {
    try #require(await pictures.first { _ in true }).buffer
  }
}
