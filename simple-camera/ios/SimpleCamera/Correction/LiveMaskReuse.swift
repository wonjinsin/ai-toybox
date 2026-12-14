import CoreMedia

/// When the live preview asks for a fresh skin mask, and which mask it shows meanwhile. In
/// between asks it reuses the last one, which the spec allows for speed; saved photos always
/// get a fresh mask.
nonisolated struct LiveMaskReuse {
  /// How long one mask is reused. A longer interval makes the mask trail a moving face for
  /// longer, and since rendering takes most of a frame's time it would save little (inferred
  /// from one device run, not measured at other intervals; concurrency.md).
  static let interval = CMTime(value: 100, timescale: 1000)

  /// The mask to draw frames with. `nil` until one arrives, or when the last frame asked about
  /// had no face; the preview then shows the plain frame, as a photo without a face is saved.
  private(set) var mask: SkinMask?
  /// Frame time of the last ask. `nil` before the first one, and after a reset.
  private var lastAsked: CMTime?
  /// Bumped by every reset, so answers to asks from before it are thrown away.
  private var generation = 0

  /// A ticket when a new mask is due and the frame at `time` should go for it; `nil` while the
  /// last mask is still fresh. Hand the ticket back with the answer.
  mutating func ticketIfDue(at time: CMTime) -> Int? {
    if let lastAsked, time - lastAsked < Self.interval { return nil }
    lastAsked = time
    return generation
  }

  /// Takes the answer to an ask. `mask` is `nil` when that frame had no face.
  mutating func receive(_ mask: SkinMask?, ticket: Int) {
    guard ticket == generation else { return }
    self.mask = mask
  }

  /// Forgets the mask and the timing, so the next frame asks at once. Used after a camera flip,
  /// a stop or a method change, when the skin may no longer be where the old mask says.
  mutating func reset() {
    mask = nil
    lastAsked = nil
    generation += 1
  }
}
