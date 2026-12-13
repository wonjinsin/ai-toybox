import AVFoundation

/// The real camera. Configuration, start, stop and switching all run on `queue`, never on the
/// main thread, because `startRunning()` blocks until the camera is up.
nonisolated final class AVFoundationCameraSession: CameraSession,
  @unchecked Sendable  // `input` changes only on `queue`; `session` itself is a constant.
{
  private let session = AVCaptureSession()
  private let queue = DispatchQueue(label: "com.wonjinsin.SimpleCamera.session")
  /// The camera in the session, touched only on `queue`. `nil` until the first camera is added.
  private var input: AVCaptureDeviceInput?

  func requestAccess() async -> Bool {
    switch AVCaptureDevice.authorizationStatus(for: .video) {
    case .authorized: true
    case .notDetermined: await AVCaptureDevice.requestAccess(for: .video)
    default: false
    }
  }

  func start(_ position: CameraPosition) async -> Bool {
    await onQueue {
      guard self.useCamera(at: position) else { return false }
      self.session.startRunning()
      return true
    }
  }

  func switchCamera(to position: CameraPosition) async -> Bool {
    await onQueue { self.useCamera(at: position) }
  }

  func stop() async {
    await onQueue { self.session.stopRunning() }
  }

  func capturePhoto() async throws -> Data {
    throw AppError(.captureFailed)
  }

  /// Attaching a preview layer on the main thread is the documented pattern; it only reads the
  /// constant `session`, not the queue's state.
  @MainActor func connect(_ preview: AVCaptureVideoPreviewLayer) {
    preview.session = session
  }

  /// Puts the camera at `position` into the session. Runs on `queue`.
  /// `false` leaves the session as it was: there is no usable camera at `position`.
  private func useCamera(at position: CameraPosition) -> Bool {
    if input?.device.position == position.devicePosition { return true }
    guard
      let device = AVCaptureDevice.default(
        .builtInWideAngleCamera, for: .video, position: position.devicePosition),
      let newInput = try? AVCaptureDeviceInput(device: device)
    else { return false }
    session.beginConfiguration()
    defer { session.commitConfiguration() }
    // The 4:3 photo format, shown upright as 3:4: the preview frame shows the whole picture.
    session.sessionPreset = .photo
    if let input { session.removeInput(input) }
    guard session.canAddInput(newInput) else {
      if let input { session.addInput(input) }
      return false
    }
    session.addInput(newInput)
    input = newInput
    return true
  }

  private func onQueue<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
    await withCheckedContinuation { continuation in
      queue.async { continuation.resume(returning: work()) }
    }
  }
}
