import os

/// Log categories per area. The only shared constants allowed outside App/ composition.
nonisolated enum Log {
  private static let subsystem = "com.wonjinsin.SimpleCamera"

  static let correction = Logger(subsystem: subsystem, category: "correction")
  static let camera = Logger(subsystem: subsystem, category: "camera")
  static let photos = Logger(subsystem: subsystem, category: "photos")
  static let ui = Logger(subsystem: subsystem, category: "ui")
  /// Timing intervals for Instruments' Points of Interest. Measures, never logs.
  static let signposter = OSSignposter(subsystem: subsystem, category: .pointsOfInterest)
}
