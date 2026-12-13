import MediaPipeTasksVision

/// What counts as skin. Category numbers follow the selfie multiclass model card
/// (0 background, 1 hair, 2 body-skin, 3 face-skin, 4 clothes, 5 others), and
/// `MediaPipeTasksTests` checks them against the model's own labels.
nonisolated enum SkinRegion {
  static let skinCategories = [2, 3]

  /// Face parts smoothing must not blur, as MediaPipe's own landmark contours.
  static let excludedFeatures: [[Connection]] = [
    FaceLandmarksConnections.leftEye, FaceLandmarksConnections.rightEye,
    FaceLandmarksConnections.leftEyebrow, FaceLandmarksConnections.rightEyebrow,
    FaceLandmarksConnections.lips,
  ]
}
