import CoreMedia
import CoreVideo
import Foundation

/// Corrects live camera frames for the preview with the chosen method. A classic frame is held
/// until its own skin mask arrives and is shown with that mask, so the correction never trails a
/// moving face; the preview runs behind the camera by the time a mask takes. The passes are the
/// photo path's. Frames arrive one at a time on the camera's frame queue; the other calls may
/// come from any thread.
nonisolated final class LiveCorrector: @unchecked Sendable {  // State is touched only on `queue`.
  /// One name for both ends of the ask-to-answer interval, so they can't drift apart.
  private static let maskSignpostName: StaticString = "live mask"

  /// How far the camera may get ahead of the last answered frame before frames are shown plain
  /// again, so the preview keeps moving when masks stop coming. Well past a normal answer, or
  /// the correction would blink.
  static let patience = CMTime(value: 500, timescale: 1000)

  /// How many frames wait for a mask at once. MediaPipe works on one frame and keeps one more;
  /// the camera lends only a few buffers, and holding them all would stop it.
  private static let maxWaiting = 2

  private let skinMaskProvider: any LiveSkinMaskProvider
  private let renderer: ClassicFrameRenderer
  private let queue = DispatchQueue(label: "com.wonjinsin.SimpleCamera.live-correction")
  private var method = CorrectionMethod.defaultMethod
  /// Frames sent for a mask and not answered yet, oldest first.
  private var waiting: [WaitingFrame] = []
  /// Frame time of the last answered frame. `nil` before the first answer and after the waiting
  /// frames were dropped.
  private var lastAnswered: CMTime?
  /// Bumped when the waiting frames are dropped, so answers to them are thrown away.
  private var generation = 0

  init(skinMaskProvider: any LiveSkinMaskProvider, recipe: ClassicRecipe) {
    self.skinMaskProvider = skinMaskProvider
    renderer = ClassicFrameRenderer(recipe: recipe)
  }

  /// The method later frames are corrected with.
  func select(_ method: CorrectionMethod) {
    queue.async {
      guard method != self.method else { return }
      self.method = method
      self.forgetWaiting()
    }
  }

  /// Drops the frames still waiting for a mask, for when the camera flips or stops.
  func dropWaitingFrames() {
    queue.async { self.forgetWaiting() }
  }

  /// Hands the picture for `frame` to `show`: at once when nothing is corrected, otherwise when
  /// the frame's mask arrives, corrected, or plain when it has no face. While no masks are coming
  /// (models loading or missing, answers lost) frames are shown plain at once. A frame that
  /// finds every place taken is skipped. `show` runs on this object's queue.
  func correct(
    _ frame: CVPixelBuffer, at time: CMTime, show: @escaping (CVPixelBuffer) -> Void
  ) {
    queue.sync {
      switch method {
      case .off:
        show(frame)
      case .classic:
        if !masksAreComing(at: time) { show(frame) }
        waiting.removeAll { time - $0.time > Self.patience }
        guard waiting.count < Self.maxWaiting else { return }
        askForMask(frame, at: time, show: show)
      }
    }
  }

  private func masksAreComing(at time: CMTime) -> Bool {
    guard let lastAnswered else { return false }
    return time - lastAnswered <= Self.patience
  }

  private func askForMask(
    _ frame: CVPixelBuffer, at time: CMTime, show: @escaping (CVPixelBuffer) -> Void
  ) {
    let asked = generation
    // Open from the ask to its answer. An ask that never gets one (the send fails, MediaPipe
    // or the provider drops the frame, the build fails) stays open, so Instruments' durations
    // cover answered asks only.
    let maskSignpost = Log.signposter.beginInterval(
      Self.maskSignpostName, id: Log.signposter.makeSignpostID())
    let milliseconds = Int(time.seconds * 1000)
    do {
      try skinMaskProvider.send(frame, timestampInMilliseconds: milliseconds) { [weak self] mask in
        Log.signposter.endInterval(Self.maskSignpostName, maskSignpost)
        guard let self else { return }
        queue.async {
          guard asked == self.generation else { return }
          self.receive(mask, for: time)
        }
      }
      waiting.append(WaitingFrame(picture: frame, time: time, show: show))
    } catch {
      // Frames that can't be sent (models missing) leave the preview plain: no answer comes, so
      // they are shown at once. The same cause shows as an error when a photo is taken, so it
      // isn't reported here every frame.
    }
  }

  /// Shows the frame sent at `time` with its answer. Frames before it lost theirs (MediaPipe
  /// answers in order), so they are let go unshown.
  private func receive(_ mask: SkinMask?, for time: CMTime) {
    guard let index = waiting.firstIndex(where: { $0.time == time }) else { return }
    let answered = waiting[index]
    waiting.removeFirst(index + 1)
    lastAnswered = time
    answered.show(corrected(answered.picture, mask: mask))
  }

  /// `frame` itself when it has no face. Waits for the GPU.
  private func corrected(_ frame: CVPixelBuffer, mask: SkinMask?) -> CVPixelBuffer {
    guard let mask else { return frame }
    // A frame that fails to render is shown plain; the next one tries again.
    let rendered = Log.signposter.withIntervalSignpost(
      "render frame", id: .exclusive,
      "\(CVPixelBufferGetWidth(frame))x\(CVPixelBufferGetHeight(frame))"
    ) {
      try? renderer.render(frame, mask: mask)
    }
    return rendered ?? frame
  }

  private func forgetWaiting() {
    waiting = []
    lastAnswered = nil
    generation += 1
  }
}

extension LiveCorrector {
  /// A camera frame held until its mask arrives.
  nonisolated fileprivate struct WaitingFrame {
    let picture: CVPixelBuffer
    let time: CMTime
    let show: (CVPixelBuffer) -> Void
  }
}
