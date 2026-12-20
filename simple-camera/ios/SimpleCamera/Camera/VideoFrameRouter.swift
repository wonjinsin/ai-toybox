import AVFoundation

/// The video output's one delegate. Every frame goes to the live corrector, which shows it in
/// the preview or skips it.
nonisolated final class VideoFrameRouter: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate,
  @unchecked Sendable  // `preview` is touched only on `queue`; the rest is let.
{
  /// Serial, as the video output requires, so frames arrive in order.
  let queue = DispatchQueue(label: "com.wonjinsin.SimpleCamera.frames")
  private let liveCorrector: LiveCorrector
  /// Where frames are shown. `nil` until the preview view connects.
  private var preview: PreviewFrames?

  init(liveCorrector: LiveCorrector) {
    self.liveCorrector = liveCorrector
  }

  func connect(_ preview: PreviewFrames) {
    queue.async { self.preview = preview }
  }

  func captureOutput(
    _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
    from connection: AVCaptureConnection
  ) {
    guard let preview, let frame = sampleBuffer.imageBuffer else { return }
    let time = sampleBuffer.presentationTimeStamp
    liveCorrector.correct(frame, at: time) { original, shown in
      Log.signposter.emitEvent("shown frame")
      preview.store(.init(original: original, shown: shown))
    }
  }

  /// Counted in Instruments with the reason, to tell frames the app lost (late, or out of buffers
  /// because waiting frames hold them) from a camera that simply sent fewer.
  func captureOutput(
    _ output: AVCaptureOutput, didDrop sampleBuffer: CMSampleBuffer,
    from connection: AVCaptureConnection
  ) {
    let reason = CMGetAttachment(
      sampleBuffer, key: kCMSampleBufferAttachmentKey_DroppedFrameReason, attachmentModeOut: nil)
    Log.signposter.emitEvent("dropped frame", "\(reason as? String ?? "unknown", privacy: .public)")
  }
}
