import CoreGraphics
import Foundation
import Observation

/// State of the camera screen. For now: the album button and opening a picked photo.
/// The capture session joins in Task 5.
@Observable
final class CameraModel {
  /// `nil` shows the photo icon: this app has not saved a photo yet.
  private(set) var albumThumbnail: CGImage?
  /// Non-nil presents the editor.
  private(set) var editModel: EditModel?
  private(set) var failure: AppError?

  private let lastSavedPhotoStore: LastSavedPhotoStore
  private let makeEditModel: (PickedPhoto) -> EditModel

  init(
    lastSavedPhotoStore: LastSavedPhotoStore,
    makeEditModel: @escaping (PickedPhoto) -> EditModel
  ) {
    self.lastSavedPhotoStore = lastSavedPhotoStore
    self.makeEditModel = makeEditModel
    albumThumbnail = lastSavedPhotoStore.load()
  }

  /// `data` is `nil` when the picker could not hand over the photo's bytes.
  func openPhoto(_ data: Data?) async {
    do {
      guard let data else { throw AppError(.photoUnreadable) }
      let photo = try await PhotoDecoder.pickedPhoto(from: data)
      editModel = makeEditModel(photo)
      failure = nil
    } catch {
      let failure = error as? AppError ?? AppError(.photoUnreadable, causedBy: error)
      self.failure = failure
      Log.photos.error("open failed: \(failure.code.rawValue, privacy: .public)")
    }
  }

  func closeEditor() {
    editModel = nil
    albumThumbnail = lastSavedPhotoStore.load()
  }

  func dismissFailure() {
    failure = nil
  }
}
