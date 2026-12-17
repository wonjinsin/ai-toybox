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
  /// Frame time of the newest frame shown. `nil` before the first one, and after the waiting
  /// frames were dropped.
  private var lastShown: CMTime?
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
      self.dropWaiting()
    }
  }

  /// Drops the frames still waiting for a mask, for when the camera flips or stops.
  func dropWaitingFrames() {
    queue.async { self.dropWaiting() }
  }

  /// Hands `frame` and the picture to show for it to `show`, once at most and never after a newer
  /// frame. With masks coming, that is when the frame's own mask arrives: corrected, or plain
  /// when it has no face. Otherwise (nothing to correct, models loading or missing, answers lost)
  /// the frame is shown plain at once. A frame that finds every place taken is skipped. `show`
  /// runs on this object's queue.
  func correct(_ frame: CVPixelBuffer, at time: CMTime, show: @escaping Show) {
    queue.sync {
      switch method {
      case .off:
        show(frame, frame)
      case .classic:
        let entry = WaitingFrame(picture: frame, time: time, show: show)
        // Still sent for a mask: its answer tells that masks are coming.
        if !masksAreComing(at: time) { self.show(frame, for: entry) }
        waiting.removeAll { time - $0.time > Self.patience }
        guard waiting.count < Self.maxWaiting else { return }
        do {
          try askForMask(entry)
          waiting.append(entry)
        } catch {
          // No answer will come, so it can't wait for one. The same cause shows as an error when
          // a photo is taken, so it isn't reported here every frame.
          self.show(frame, for: entry)
        }
      }
    }
  }

  private func masksAreComing(at time: CMTime) -> Bool {
    guard let lastAnswered else { return false }
    return time - lastAnswered <= Self.patience
  }

  private func askForMask(_ entry: WaitingFrame) throws {
    let asked = generation
    let time = entry.time
    // Open from the ask to its answer. An ask that never gets one (the send fails, MediaPipe
    // or the provider drops the frame, the build fails) stays open, so Instruments' durations
    // cover answered asks only.
    let maskSignpost = Log.signposter.beginInterval(
      Self.maskSignpostName, id: Log.signposter.makeSignpostID())
    try skinMaskProvider.send(
      entry.picture, timestampInMilliseconds: Int(time.seconds * 1000)
    ) { [weak self] mask in
      Log.signposter.endInterval(Self.maskSignpostName, maskSignpost)
      guard let self else { return }
      queue.async {
        guard asked == self.generation else { return }
        self.receive(mask, for: time)
      }
    }
  }

  /// Shows the frame sent at `time` with its answer. Frames before it lost theirs (MediaPipe
  /// answers in order), so they are let go unshown.
  private func receive(_ mask: SkinMask?, for time: CMTime) {
    guard let index = waiting.firstIndex(where: { $0.time == time }) else { return }
    let answered = waiting[index]
    waiting.removeFirst(index + 1)
    lastAnswered = time
    guard isNews(time) else { return }  // Already shown plain: save the render.
    show(corrected(answered.picture, mask: mask), for: answered)
  }

  private func show(_ picture: CVPixelBuffer, for entry: WaitingFrame) {
    guard isNews(entry.time) else { return }
    lastShown = entry.time
    entry.show(entry.picture, picture)
  }

  /// `false` when the frame at `time`, or a newer one, is already on screen.
  private func isNews(_ time: CMTime) -> Bool {
    lastShown.map { time > $0 } ?? true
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

  private func dropWaiting() {
    waiting = []
    lastAnswered = nil
    lastShown = nil
    generation += 1
  }
}

extension LiveCorrector {
  /// Takes a frame as shot and the picture to show for it.
  typealias Show = @Sendable (_ original: CVPixelBuffer, _ shown: CVPixelBuffer) -> Void

  /// A camera frame held until its mask arrives.
  nonisolated fileprivate struct WaitingFrame {
    let picture: CVPixelBuffer
    let time: CMTime
    let show: Show
  }
}
