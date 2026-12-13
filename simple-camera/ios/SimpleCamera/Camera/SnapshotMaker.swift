import AVFoundation
import CoreImage

/// Turns live video frames into small snapshots, at most one per `interval`, for the method
/// thumbnails. Frames arrive on `queue`, and all of this object's state lives there.
nonisolated final class SnapshotMaker: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate,
  @unchecked Sendable  // Mutable state is touched only on `queue`.
{
  /// One snapshot a second, as the plan asks for the camera's method thumbnails.
  static let interval = CMTime(value: 1, timescale: 1)
  /// Longest side of a snapshot: big enough for face detection, small enough to correct every
  /// second.
  static let pixelSize = 640

  let queue = DispatchQueue(label: "com.wonjinsin.SimpleCamera.snapshots")
  private let context = CIContext()
  /// The stream being fed. `nil` while nobody is watching, so frames are skipped cheaply.
  private var continuation: AsyncStream<CGImage>.Continuation?
  /// Tells streams apart, so an old stream ending can't detach the new one.
  private var streamID = 0
  /// When the last snapshot was taken. `nil` before the first one of a stream.
  private var lastSnapshotTime: CMTime?

  func snapshots() -> AsyncStream<CGImage> {
    AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
      queue.async {
        self.continuation?.finish()
        self.streamID += 1
        let id = self.streamID
        self.continuation = continuation
        self.lastSnapshotTime = nil
        continuation.onTermination = { _ in
          self.queue.async {
            if self.streamID == id { self.continuation = nil }
          }
        }
      }
    }
  }

  func captureOutput(
    _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
    from connection: AVCaptureConnection
  ) {
    guard let continuation else { return }
    let time = sampleBuffer.presentationTimeStamp
    if let lastSnapshotTime, time - lastSnapshotTime < Self.interval { return }
    guard let pixelBuffer = sampleBuffer.imageBuffer, let snapshot = makeSnapshot(of: pixelBuffer)
    else { return }
    lastSnapshotTime = time
    continuation.yield(snapshot)
  }

  /// The frame shrunk to `pixelSize` on its longest side. The connection already turned
  /// it upright and mirrored it like the preview.
  private func makeSnapshot(of pixelBuffer: CVPixelBuffer) -> CGImage? {
    let frame = CIImage(cvPixelBuffer: pixelBuffer)
    let longestSide = max(frame.extent.width, frame.extent.height)
    let scale = min(1, Double(Self.pixelSize) / longestSide)
    let shrunk = frame.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
    return context.createCGImage(shrunk, from: shrunk.extent.integral)
  }
}
