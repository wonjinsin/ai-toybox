import Foundation
import Testing

@testable import SimpleCamera

struct PhotoCaptureDelegateTests {
  private struct SensorBusy: Error {}

  // A hang here would stall the camera's session queue, so fail it instead of waiting forever.
  @Test(.timeLimit(.minutes(1)))
  func captureThatEndsWithoutAPhotoFails() async {
    await #expect(throws: AppError(.captureFailed)) {
      try await capture { $0.finishCapture(error: nil) }
    }
  }

  @Test func processedPhotoArrivesWhenTheCaptureEnds() async throws {
    let bytes = Data([1, 2, 3])

    let data = try await capture {
      $0.finishProcessing(data: bytes, error: nil)
      $0.finishCapture(error: nil)
    }

    #expect(data == bytes)
  }

  @Test func failedProcessingShowsCaptureFailed() async {
    let error = await #expect(throws: AppError.self) {
      try await capture {
        $0.finishProcessing(data: nil, error: SensorBusy())
        $0.finishCapture(error: nil)
      }
    }

    #expect(error?.code == .captureFailed)
    #expect(error?.causeType == "SensorBusy")
  }

  /// Drives the delegate the way `AVCapturePhotoOutput` does, without a camera.
  private func capture(_ events: (PhotoCaptureDelegate) -> Void) async throws -> Data {
    try await withCheckedThrowingContinuation { continuation in
      events(PhotoCaptureDelegate(continuation: continuation, onFinish: {}))
    }
  }
}
