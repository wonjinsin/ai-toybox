import CoreGraphics
import Foundation
import os

@testable import SimpleCamera

actor RecordingCameraSession: CameraSession {
  enum Call: Equatable {
    case start(CameraPosition)
    case switchCamera(CameraPosition)
    case stop
    case capture
  }

  private var grantsAccess: Bool
  private let hasCamera: Bool
  private let canSwitch: Bool
  private let photoData: Data
  private let captureError: (any Error)?
  private let snapshotImages: [CGImage]
  /// Every session call in the order it arrived.
  private(set) var calls: [Call] = []
  private var whileStarting: (@MainActor @Sendable () -> Void)?
  private var whileCapturing: (@MainActor @Sendable () async -> Void)?
  private let previewMethodLog = OSAllocatedUnfairLock(initialState: [CorrectionMethod]())

  init(
    grantsAccess: Bool = true, hasCamera: Bool = true, canSwitch: Bool = true,
    photoData: Data = Data(), captureError: (any Error)? = nil, snapshots: [CGImage] = []
  ) {
    self.grantsAccess = grantsAccess
    self.hasCamera = hasCamera
    self.canSwitch = canSwitch
    self.photoData = photoData
    self.captureError = captureError
    snapshotImages = snapshots
  }

  var startedPositions: [CameraPosition] {
    calls.compactMap {
      guard case .start(let position) = $0 else { return nil }
      return position
    }
  }

  var switchedPositions: [CameraPosition] {
    calls.compactMap {
      guard case .switchCamera(let position) = $0 else { return nil }
      return position
    }
  }

  /// Every method the preview was told to correct with, in order.
  nonisolated var previewMethods: [CorrectionMethod] { previewMethodLog.withLock { $0 } }

  var stops: Int { calls.count { $0 == .stop } }
  var captures: Int { calls.count { $0 == .capture } }

  /// Like turning the camera on for this app in Settings.
  func grantAccess() {
    grantsAccess = true
  }

  /// Runs `action` in the middle of the next start, like opening the editor while the camera
  /// is still coming up.
  func onNextStart(_ action: @escaping @MainActor @Sendable () -> Void) {
    whileStarting = action
  }

  /// Runs `action` in the middle of the next capture, like a tap while the shutter fires.
  func onNextCapture(_ action: @escaping @MainActor @Sendable () async -> Void) {
    whileCapturing = action
  }

  func requestAccess() -> Bool {
    grantsAccess
  }

  func start(_ position: CameraPosition) async -> Bool {
    if let action = whileStarting {
      whileStarting = nil
      await action()
    }
    calls.append(.start(position))
    return hasCamera
  }

  func switchCamera(to position: CameraPosition) -> Bool {
    calls.append(.switchCamera(position))
    return canSwitch
  }

  func stop() {
    calls.append(.stop)
  }

  func capturePhoto() async throws -> Data {
    if let action = whileCapturing {
      whileCapturing = nil
      await action()
    }
    calls.append(.capture)
    if let captureError { throw captureError }
    return photoData
  }

  /// Hands over the snapshots given to init, then ends, so a test can await the whole stream.
  nonisolated func snapshots() -> AsyncStream<CGImage> {
    AsyncStream { continuation in
      for image in snapshotImages { continuation.yield(image) }
      continuation.finish()
    }
  }

  nonisolated func connect(_ preview: PreviewFrames) {}

  nonisolated func correctPreview(with method: CorrectionMethod) {
    previewMethodLog.withLock { $0.append(method) }
  }
}
