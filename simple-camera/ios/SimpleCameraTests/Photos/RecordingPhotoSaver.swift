import CoreGraphics

@testable import SimpleCamera

actor RecordingPhotoSaver: PhotoSaver {
  private let error: (any Error)?
  private(set) var savedPhotos: [CGImage] = []

  init(failingWith error: (any Error)? = nil) {
    self.error = error
  }

  func save(_ photo: CGImage) async throws {
    if let error { throw error }
    savedPhotos.append(photo)
  }
}
