import MediaPipeTasksVision

/// What counts as skin. Category numbers follow the selfie multiclass model card
/// (0 background, 1 hair, 2 body-skin, 3 face-skin, 4 clothes, 5 others), and
/// `MediaPipeTasksTests` checks them against the model's own labels.
nonisolated enum SkinRegion {
  static let skinCategories = [2, 3]

  static let eyesAndBrows: [[Connection]] = [
    FaceLandmarksConnections.leftEye, FaceLandmarksConnections.rightEye,
    FaceLandmarksConnections.leftEyebrow, FaceLandmarksConnections.rightEyebrow,
  ]
  /// Face parts smoothing must not blur, as MediaPipe's own landmark contours.
  static let excludedFeatures = eyesAndBrows + [FaceLandmarksConnections.lips]

  /// The ridge of the nose from between the eyes to just above the tip, and the tip.
  static let noseBridge = [168, 6, 197, 195]
  static let noseTip = 4

  /// The outer edge of the lips and the edge of the opening between them, as landmark numbers in
  /// drawing order. MediaPipe's `lips` contour names the same landmarks without an order.
  static let lipsOutline = [
    61, 146, 91, 181, 84, 17, 314, 405, 321, 375, 291, 409, 270, 269, 267, 0, 37, 39, 40, 185,
  ]
  static let mouthOpening = [
    78, 95, 88, 178, 87, 14, 317, 402, 318, 324, 308, 415, 310, 311, 312, 13, 82, 81, 80, 191,
  ]
}
