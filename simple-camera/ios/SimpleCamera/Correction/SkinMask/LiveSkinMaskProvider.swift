import CoreVideo

/// Finds skin in live camera frames, a few times a second, without holding up the frames.
nonisolated protocol LiveSkinMaskProvider: Sendable {
  /// Hands one upright frame over. `answer` runs later on a background queue with the frame's
  /// mask, `nil` when it has no face, or never when the frame is dropped as too late.
  /// Timestamps must grow from frame to frame.
  func send(
    _ frame: CVPixelBuffer, timestampInMilliseconds: Int,
    answer: @escaping @Sendable (SkinMask?) -> Void) throws
}
