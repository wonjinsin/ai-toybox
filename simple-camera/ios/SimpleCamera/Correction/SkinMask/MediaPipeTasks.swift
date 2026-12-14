import Foundation
import MediaPipeTasksVision

/// The two MediaPipe tasks a skin mask needs, created once from bundled model files.
nonisolated final class MediaPipeTasks {
  /// Faces past this count keep their eyes and lips inside the skin mask, so it covers
  /// group photos rather than just selfies.
  private static let maxFaces = 5

  let faceLandmarker: FaceLandmarker
  let imageSegmenter: ImageSegmenter

  /// Image mode, for still photos. Throws `AppError(.modelMissing)` when a model file is
  /// absent, e.g. before `scripts/fetch-models.sh` has run.
  convenience init(bundle: Bundle) throws {
    try self.init(bundle: bundle, runningMode: .image, faceResults: nil, segmentResults: nil)
  }

  /// Live-stream mode, for camera frames. Answers come back through the two handlers on
  /// MediaPipe's own background queues. Throws like `init(bundle:)`.
  convenience init(
    bundle: Bundle, faceResults: @escaping FaceLandmarkerOptions.LiveStreamResultHandler,
    segmentResults: @escaping ImageSegmenterOptions.LiveStreamResultHandler
  ) throws {
    try self.init(
      bundle: bundle, runningMode: .liveStream, faceResults: faceResults,
      segmentResults: segmentResults)
  }

  /// The handlers are `nil` exactly when `runningMode` is not `.liveStream`.
  private init(
    bundle: Bundle, runningMode: VisionRunningMode,
    faceResults: FaceLandmarkerOptions.LiveStreamResultHandler?,
    segmentResults: ImageSegmenterOptions.LiveStreamResultHandler?
  ) throws {
    guard
      let faceModel = bundle.path(forResource: "face_landmarker", ofType: "task"),
      let segmentModel = bundle.path(forResource: "selfie_multiclass_256x256", ofType: "tflite")
    else {
      throw AppError(.modelMissing)
    }

    // Live answers have to keep up with a moving face: on an iPhone 13 the CPU took about 0.24s
    // per frame, the GPU about 50ms in a short sample. Still photos have time and keep the CPU.
    let delegate: Delegate = runningMode == .liveStream ? .gpu : .cpu

    var faceOptions = FaceLandmarkerOptions()
    faceOptions.baseOptions.modelAssetPath = faceModel
    faceOptions.baseOptions.delegate = delegate
    faceOptions.runningMode = runningMode
    faceOptions.numFaces = Self.maxFaces
    faceOptions.liveStreamResultHandler = faceResults
    faceLandmarker = try FaceLandmarker(options: faceOptions)

    var segmentOptions = ImageSegmenterOptions()
    segmentOptions.baseOptions.modelAssetPath = segmentModel
    segmentOptions.baseOptions.delegate = delegate
    segmentOptions.runningMode = runningMode
    segmentOptions.liveStreamResultHandler = segmentResults
    imageSegmenter = try ImageSegmenter(options: segmentOptions)
  }
}
