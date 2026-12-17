import CoreImage
import CoreVideo
import Foundation
import MediaPipeTasksVision

/// Skin masks for live camera frames, from MediaPipe's live-stream mode. MediaPipe works on one
/// frame and keeps the newest one sent meanwhile; frames it drops get no answer.
nonisolated final class MediaPipeLiveSkinMaskProvider: LiveSkinMaskProvider,
  @unchecked Sendable  // `tasks`, `pending`, `isBuilding` are touched only on `queue`; rest is let.
{
  /// Longest side frames are analysed at. Faces are still found this small (the live snapshot
  /// test), and the mask is built on the CPU for every answered frame.
  static let analysisSize = 640

  private let bundle: Bundle
  private let queue = DispatchQueue(label: "com.wonjinsin.SimpleCamera.live-mask")
  /// Builds masks on the CPU apart from `queue`, so a frame being sent never waits for one.
  private let buildQueue = DispatchQueue(label: "com.wonjinsin.SimpleCamera.live-mask-build")
  private let context = CIContext()
  /// Loaded on the first frame so the app still opens when model files are missing.
  private var tasks: MediaPipeTasks?
  /// True while a mask is being built. Frames that complete meanwhile get no answer, as MediaPipe
  /// does with frames sent while busy, so slow builds can't pile up stale masks.
  private var isBuilding = false
  /// Frames sent and waiting for both tasks to answer, by timestamp.
  private var pending: [Int: PendingFrame] = [:]

  init(bundle: Bundle) {
    self.bundle = bundle
  }

  /// Throws `.modelMissing` when the models aren't bundled.
  func send(
    _ frame: CVPixelBuffer, timestampInMilliseconds timestamp: Int,
    answer: @escaping @Sendable (SkinMask?) -> Void
  ) throws {
    try queue.sync {
      let tasks = try loadedTasks()
      guard let small = analysisCopy(of: frame) else { throw AppError(.renderFailed) }
      let image = try MPImage(cgImage: small)
      pending[timestamp] = PendingFrame(answer: answer, width: small.width, height: small.height)
      do {
        try tasks.faceLandmarker.detectAsync(image: image, timestampInMilliseconds: timestamp)
        try tasks.imageSegmenter.segmentAsync(image: image, timestampInMilliseconds: timestamp)
      } catch {
        pending[timestamp] = nil
        throw error
      }
    }
  }

  private func loadedTasks() throws -> MediaPipeTasks {
    if let tasks { return tasks }
    let loaded = try MediaPipeTasks(
      bundle: bundle,
      faceResults: { [weak self] result, timestamp in
        guard let self else { return }
        queue.async { self.receive(timestamp) { $0.faces = try result.get().faceLandmarks } }
      },
      segmentResults: { [weak self] result, timestamp in
        guard let self else { return }
        queue.async { self.receive(timestamp) { $0.segmentation = try result.get() } }
      })
    tasks = loaded
    return loaded
  }

  /// Records one task's answer and, once both are in, builds and hands over the mask. A failed
  /// answer drops the frame, and the preview goes on with the next one.
  private func receive(_ timestamp: Int, update: (inout PendingFrame) throws -> Void) {
    guard var frame = pending[timestamp] else { return }
    do {
      try update(&frame)
    } catch {
      pending[timestamp] = nil
      return
    }
    guard let faces = frame.faces, let segmentation = frame.segmentation else {
      pending[timestamp] = frame
      return
    }
    // Older frames still waiting were dropped by one of the tasks and will never complete.
    pending = pending.filter { $0.key > timestamp }
    guard !isBuilding else { return }
    isBuilding = true
    let complete = frame
    buildQueue.async {
      defer { self.queue.async { self.isBuilding = false } }
      let mask: SkinMask?
      do {
        mask = try Log.signposter.withIntervalSignpost("build live mask") {
          try SkinMaskBuilder.mask(
            faces: faces, segmentation: segmentation, width: complete.width,
            height: complete.height)
        }
      } catch {
        return
      }
      complete.answer(mask)
    }
  }

  /// The frame shrunk to `analysisSize` on its longest side, as a CPU image MediaPipe reads.
  /// `nil` when Core Image can't make it.
  private func analysisCopy(of frame: CVPixelBuffer) -> CGImage? {
    let image = CIImage(cvPixelBuffer: frame)
    let longestSide = max(image.extent.width, image.extent.height)
    let scale = min(1, Double(Self.analysisSize) / longestSide)
    let small = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
    return context.createCGImage(small, from: small.extent.integral)
  }
}

extension MediaPipeLiveSkinMaskProvider {
  /// One frame's answers so far. `nil` fields haven't arrived yet.
  nonisolated fileprivate struct PendingFrame {
    let answer: @Sendable (SkinMask?) -> Void
    let width: Int
    let height: Int
    var faces: [[NormalizedLandmark]]?
    var segmentation: ImageSegmenterResult?
  }
}
