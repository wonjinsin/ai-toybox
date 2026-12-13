import Foundation
import MediaPipeTasksVision

/// The two MediaPipe tasks a skin mask needs, created once from bundled model files.
nonisolated final class MediaPipeTasks {
  /// Faces past this count keep their eyes and lips inside the skin mask, so it covers
  /// group photos rather than just selfies.
  private static let maxFaces = 5

  let faceLandmarker: FaceLandmarker
  let imageSegmenter: ImageSegmenter

  /// Throws `AppError(.modelMissing)` when a model file is absent, e.g. before
  /// `scripts/fetch-models.sh` has run.
  init(bundle: Bundle) throws {
    guard
      let faceModel = bundle.path(forResource: "face_landmarker", ofType: "task"),
      let segmentModel = bundle.path(forResource: "selfie_multiclass_256x256", ofType: "tflite")
    else {
      throw AppError(.modelMissing)
    }

    var faceOptions = FaceLandmarkerOptions()
    faceOptions.baseOptions.modelAssetPath = faceModel
    faceOptions.runningMode = .image
    faceOptions.numFaces = Self.maxFaces
    faceLandmarker = try FaceLandmarker(options: faceOptions)

    var segmentOptions = ImageSegmenterOptions()
    segmentOptions.baseOptions.modelAssetPath = segmentModel
    segmentOptions.runningMode = .image
    imageSegmenter = try ImageSegmenter(options: segmentOptions)
  }
}
