import AVFoundation

@testable import SimpleCamera

actor RecordingCameraSession: CameraSession {
  private let grantsAccess: Bool
  private let hasCamera: Bool
  private(set) var startedPositions: [CameraPosition] = []
  private(set) var switchedPositions: [CameraPosition] = []
  private(set) var stops = 0

  init(grantsAccess: Bool = true, hasCamera: Bool = true) {
    self.grantsAccess = grantsAccess
    self.hasCamera = hasCamera
  }

  func requestAccess() -> Bool {
    grantsAccess
  }

  func start(_ position: CameraPosition) -> Bool {
    startedPositions.append(position)
    return hasCamera
  }

  func switchTo(_ position: CameraPosition) {
    switchedPositions.append(position)
  }

  func stop() {
    stops += 1
  }

  nonisolated func connect(_ preview: AVCaptureVideoPreviewLayer) {}
}
