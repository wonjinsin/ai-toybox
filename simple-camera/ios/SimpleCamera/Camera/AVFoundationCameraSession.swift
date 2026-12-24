import AVFoundation

/// The real camera. Configuration, start, stop, switching and capture all run on `queue`,
/// never on the main thread, because `startRunning()` blocks until the camera is up.
nonisolated final class AVFoundationCameraSession: CameraSession,
  @unchecked Sendable  // `input` and `inFlightCapture` change only on `queue`; the rest is let.
{
  /// The connection angle that turns the sensor's landscape picture upright in this
  /// portrait-only app.
  private static let portraitAngle: CGFloat = 90

  private let session = AVCaptureSession()
  private let queue = DispatchQueue(label: "com.wonjinsin.SimpleCamera.session")
  private let photoOutput = AVCapturePhotoOutput()
  private let videoOutput = AVCaptureVideoDataOutput()
  private let frameRouter: VideoFrameRouter
  private let liveCorrector: LiveCorrector
  /// The camera in the session, touched only on `queue`. `nil` until the first camera is added.
  private var input: AVCaptureDeviceInput?
  /// Kept alive until its photo arrives, because the photo output does not own it. `nil` when
  /// no capture is running.
  private var inFlightCapture: PhotoCaptureDelegate?

  init(liveCorrector: LiveCorrector) {
    self.liveCorrector = liveCorrector
    frameRouter = VideoFrameRouter(liveCorrector: liveCorrector)
    // The live corrector's Metal passes read BGRA; late frames are dropped, not queued.
    videoOutput.videoSettings = [
      kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
    ]
    videoOutput.alwaysDiscardsLateVideoFrames = true
    videoOutput.setSampleBufferDelegate(frameRouter, queue: frameRouter.queue)
  }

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
    await onQueue {
      self.session.stopRunning()
      // Their answers would otherwise show old pictures after the camera comes back.
      self.liveCorrector.dropWaitingFrames()
    }
  }

  func capturePhoto() async throws -> Data {
    try await withCheckedThrowingContinuation { continuation in
      queue.async {
        // Capturing without a live camera raises an exception instead of failing.
        guard self.photoOutput.connection(with: .video)?.isActive == true else {
          continuation.resume(throwing: AppError(.captureFailed))
          return
        }
        let delegate = PhotoCaptureDelegate(continuation: continuation) {
          self.queue.async { self.inFlightCapture = nil }
        }
        self.inFlightCapture = delegate
        self.photoOutput.capturePhoto(with: Self.photoSettings(), delegate: delegate)
      }
    }
  }

  /// Asks for the light the preview shows. By default the camera merges several shots and
  /// brightens faces, and the correction would then brighten them a second time.
  static func photoSettings() -> AVCapturePhotoSettings {
    let settings = AVCapturePhotoSettings()
    settings.photoQualityPrioritization = .speed
    return settings
  }

  func connect(_ preview: PreviewFrames) {
    frameRouter.connect(preview)
  }

  func correctPreview(with method: CorrectionMethod) {
    liveCorrector.select(method)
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
    defer {
      session.commitConfiguration()
      // After the commit, or frames of the camera before could still come in and wait.
      liveCorrector.dropWaitingFrames()
    }
    // The 4:3 photo format, shown upright as 3:4: the preview frame shows the whole picture.
    session.sessionPreset = .photo
    if let input { session.removeInput(input) }
    guard session.canAddInput(newInput) else {
      if let input { session.addInput(input) }
      return false
    }
    session.addInput(newInput)
    input = newInput
    addOutputsOnce()
    orientOutputs(for: position)
    return true
  }

  /// Runs on `queue`, inside a configuration, after the first camera is in.
  private func addOutputsOnce() {
    for output in [photoOutput, videoOutput] as [AVCaptureOutput]
    where !session.outputs.contains(output) && session.canAddOutput(output) {
      session.addOutput(output)
    }
  }

  /// Upright, and mirrored for the front camera like a mirror, so the preview and the saved
  /// photo match. Connections are new after every camera change.
  private func orientOutputs(for position: CameraPosition) {
    for output in [photoOutput, videoOutput] as [AVCaptureOutput] {
      guard let connection = output.connection(with: .video) else { continue }
      if connection.isVideoRotationAngleSupported(Self.portraitAngle) {
        connection.videoRotationAngle = Self.portraitAngle
      }
      if connection.isVideoMirroringSupported {
        connection.automaticallyAdjustsVideoMirroring = false
        connection.isVideoMirrored = position == .front
      }
    }
  }

  private func onQueue<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
    await withCheckedContinuation { continuation in
      queue.async { continuation.resume(returning: work()) }
    }
  }
}
