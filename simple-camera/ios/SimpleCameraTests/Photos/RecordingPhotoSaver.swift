import CoreGraphics

@testable import SimpleCamera

actor RecordingPhotoSaver: PhotoSaver {
  private let error: (any Error)?
  private(set) var savedPhotos: [CGImage] = []
  private var whileSaving: (@MainActor @Sendable () -> Void)?

  init(failingWith error: (any Error)? = nil) {
    self.error = error
  }

  /// Runs `action` in the middle of the next save, like a tap while the photo is saving.
  func onNextSave(_ action: @escaping @MainActor @Sendable () -> Void) {
    whileSaving = action
  }

  func save(_ photo: CGImage) async throws {
    if let action = whileSaving {
      whileSaving = nil
      await action()
    }
    if let error { throw error }
    savedPhotos.append(photo)
  }
}
