import AVFoundation

/// Receives one photo from `AVCapturePhotoOutput` and hands its bytes to the waiting capture.
nonisolated final class PhotoCaptureDelegate: NSObject, AVCapturePhotoCaptureDelegate {
  private let continuation: CheckedContinuation<Data, any Error>
  private let onFinish: @Sendable () -> Void
  /// `nil` until a photo is processed. AVFoundation calls back one step after another for a
  /// request, so this is never touched from two threads at once.
  private var processed: Result<Data, AppError>?

  /// `onFinish` runs once the capture ends, so the owner can let go of this delegate.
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
    finishProcessing(data: error == nil ? photo.fileDataRepresentation() : nil, error: error)
  }

  func photoOutput(
    _ output: AVCapturePhotoOutput,
    didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: (any Error)?
  ) {
    finishCapture(error: error)
  }

  func finishProcessing(data: Data?, error: (any Error)?) {
    if let error {
      processed = .failure(AppError(.captureFailed, causedBy: error))
    } else if let data {
      processed = .success(data)
    } else {
      processed = .failure(AppError(.captureFailed))
    }
  }

  /// Resumes the capture here, not on processing: the docs name this the request's final
  /// callback, so a capture that never delivers a photo still ends instead of hanging the
  /// session queue.
  func finishCapture(error: (any Error)?) {
    defer { onFinish() }
    switch processed {
    case .success(let data):
      continuation.resume(returning: data)
    case .failure(let failure):
      continuation.resume(throwing: failure)
    case nil:
      continuation.resume(throwing: AppError(.captureFailed, causedBy: error))
    }
  }
}
