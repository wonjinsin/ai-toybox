import AVFoundation

/// Which built-in camera the preview uses.
nonisolated enum CameraPosition: String, Sendable {
  case back
  case front

  var opposite: CameraPosition {
    switch self {
    case .back: .front
    case .front: .back
    }
  }

  var devicePosition: AVCaptureDevice.Position {
    switch self {
    case .back: .back
    case .front: .front
    }
  }
}
