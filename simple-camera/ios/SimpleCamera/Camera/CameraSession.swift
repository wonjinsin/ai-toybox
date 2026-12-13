import CoreGraphics
import Foundation

/// Camera access and the live capture session. A protocol so the camera screen's model can be
/// tested without camera hardware.
nonisolated protocol CameraSession: Sendable {
  /// Asks for access the first time. `false` means the user denied it or it is restricted.
  func requestAccess() async -> Bool
  /// Starts showing `position`. `false` means there is no usable camera there, as on the
  /// simulator.
  func start(_ position: CameraPosition) async -> Bool
  /// Moves the running session to `position`. `false` keeps the current camera: there is no
  /// usable camera at `position`.
  func switchCamera(to position: CameraPosition) async -> Bool
  func stop() async
  /// Takes one photo and returns its encoded bytes, orientation in the metadata.
  func capturePhoto() async throws -> Data
  /// Small upright copies of the live picture, about one a second, for the method thumbnails.
  /// Each call starts a new stream; the newest snapshot replaces one not yet taken.
  func snapshots() -> AsyncStream<CGImage>
  /// Sends every live frame, plain and as shown, to the preview.
  func connect(_ preview: PreviewFrames)
  /// Corrects the live preview with `method` from the next frame on.
  func correctPreview(with method: CorrectionMethod)
}
