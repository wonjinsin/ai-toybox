import CoreMedia
import CoreVideo
import Foundation

/// Corrects live camera frames for the preview with the chosen method. Masks come from a live
/// provider and are reused between asks (`LiveMaskReuse`); the passes are the photo path's.
/// Frames arrive one at a time on the camera's frame queue; the other calls may come from any
/// thread.
nonisolated final class LiveCorrector: @unchecked Sendable {  // State is touched only on `queue`.
  /// One name for both ends of the ask-to-answer interval, so they can't drift apart.
  private static let maskSignpostName: StaticString = "live mask"

  private let skinMaskProvider: any LiveSkinMaskProvider
  private let renderer: ClassicFrameRenderer
  private let queue = DispatchQueue(label: "com.wonjinsin.SimpleCamera.live-correction")
  private var method = CorrectionMethod.defaultMethod
  private var reuse = LiveMaskReuse()

  init(skinMaskProvider: any LiveSkinMaskProvider, recipe: ClassicRecipe) {
    self.skinMaskProvider = skinMaskProvider
    renderer = ClassicFrameRenderer(recipe: recipe)
  }

  /// The method later frames are corrected with. A change drops the mask: skin found before
  /// the preview went plain may have moved by the time classic is back.
  func select(_ method: CorrectionMethod) {
    queue.async {
      guard method != self.method else { return }
      self.method = method
      self.reuse.reset()
    }
  }

  /// Drops the current mask, for when the camera flips or stops and skin has moved.
  func forgetMask() {
    queue.async { self.reuse.reset() }
  }

  /// The picture to show for `frame`: corrected when the method is classic and the last mask
  /// found a face, otherwise `frame` itself. Waits for the GPU, so late frames are dropped by
  /// the camera rather than queued.
  func correct(_ frame: CVPixelBuffer, at time: CMTime) -> CVPixelBuffer {
    Log.signposter.withIntervalSignpost(
      "correct frame", id: .exclusive,
      "\(CVPixelBufferGetWidth(frame))x\(CVPixelBufferGetHeight(frame))"
    ) {
      queue.sync {
        switch method {
        case .off:
          return frame
        case .classic:
          if let ticket = reuse.ticketIfDue(at: time) {
            askForMask(frame, at: time, ticket: ticket)
          }
          guard let mask = reuse.mask else { return frame }
          // A frame that fails to render is shown plain; the next one tries again.
          let rendered = Log.signposter.withIntervalSignpost("render frame") {
            try? renderer.render(frame, mask: mask)
          }
          return rendered ?? frame
        }
      }
    }
  }

  private func askForMask(_ frame: CVPixelBuffer, at time: CMTime, ticket: Int) {
    let milliseconds = Int(time.seconds * 1000)
    // Open from the ask to its answer. An ask that never gets one (the send fails, MediaPipe
    // or the provider drops the frame, the build fails) stays open, so Instruments' durations
    // cover answered asks only.
    let maskSignpost = Log.signposter.beginInterval(
      Self.maskSignpostName, id: Log.signposter.makeSignpostID())
    // A frame that can't be sent (models missing) leaves the preview plain; the same cause
    // shows as an error when a photo is taken, so it isn't reported here every frame.
    try? skinMaskProvider.send(frame, timestampInMilliseconds: milliseconds) { [weak self] mask in
      Log.signposter.endInterval(Self.maskSignpostName, maskSignpost)
      guard let self else { return }
      queue.async { self.reuse.receive(mask, ticket: ticket) }
    }
  }
}
