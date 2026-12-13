import AVFoundation

/// Receives one photo from `AVCapturePhotoOutput` and hands its bytes to the waiting capture.
nonisolated final class PhotoCaptureDelegate: NSObject, AVCapturePhotoCaptureDelegate {
  private let continuation: CheckedContinuation<Data, any Error>
  private let onFinish: @Sendable () -> Void

  /// `onFinish` runs once the photo arrives or fails, so the owner can let go of this delegate.
  init(
    continuation: CheckedContinuation<Data, any Error>, onFinish: @escaping @Sendable () -> Void
  ) {
    self.continuation = continuation
    self.onFinish = onFinish
  }

  func photoOutput(
    _ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto,
    error: (any Error)?
  ) {
    defer { onFinish() }
    if let error {
      continuation.resume(throwing: AppError(.captureFailed, causedBy: error))
    } else if let data = photo.fileDataRepresentation() {
      continuation.resume(returning: data)
    } else {
      continuation.resume(throwing: AppError(.captureFailed))
    }
  }
}
