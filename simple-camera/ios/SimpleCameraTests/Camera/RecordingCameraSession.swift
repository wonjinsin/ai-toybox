import AVFoundation

@testable import SimpleCamera

actor RecordingCameraSession: CameraSession {
  private var grantsAccess: Bool
  private let hasCamera: Bool
  private let canSwitch: Bool
  private(set) var startedPositions: [CameraPosition] = []
  private(set) var switchedPositions: [CameraPosition] = []
  private(set) var stops = 0
  private var whileStarting: (@MainActor @Sendable () -> Void)?

  init(grantsAccess: Bool = true, hasCamera: Bool = true, canSwitch: Bool = true) {
    self.grantsAccess = grantsAccess
    self.hasCamera = hasCamera
    self.canSwitch = canSwitch
  }

  /// Like turning the camera on for this app in Settings.
  func grantAccess() {
    grantsAccess = true
  }

  /// Runs `action` in the middle of the next start, like opening the editor while the camera
  /// is still coming up.
  func onNextStart(_ action: @escaping @MainActor @Sendable () -> Void) {
    whileStarting = action
  }

  func requestAccess() -> Bool {
    grantsAccess
  }

  func start(_ position: CameraPosition) async -> Bool {
    startedPositions.append(position)
    if let action = whileStarting {
      whileStarting = nil
      await action()
    }
    return hasCamera
  }

  func switchCamera(to position: CameraPosition) -> Bool {
    switchedPositions.append(position)
    return canSwitch
  }

  func stop() {
    stops += 1
  }

  nonisolated func connect(_ preview: AVCaptureVideoPreviewLayer) {}
}
