import CoreGraphics
import Observation

/// State of the edit screen for one photo picked from the library.
@Observable
final class EditModel: Identifiable {
  enum SaveState: Equatable { case ready, saving, saved }

  private(set) var shownPhoto: CGImage
  private(set) var selectedMethod: CorrectionMethod
  private(set) var saveState: SaveState = .ready
  private(set) var failure: AppError?
  let methodThumbnail: CGImage

  private let methodStore: MethodStore
  private let photoSaver: any PhotoSaver
  private let lastSavedPhotoStore: LastSavedPhotoStore

  init(
    photo: PickedPhoto, methodStore: MethodStore, photoSaver: any PhotoSaver,
    lastSavedPhotoStore: LastSavedPhotoStore
  ) {
    shownPhoto = photo.image
    methodThumbnail = photo.thumbnail
    selectedMethod = methodStore.load()
    self.methodStore = methodStore
    self.photoSaver = photoSaver
    self.lastSavedPhotoStore = lastSavedPhotoStore
  }

  func select(_ method: CorrectionMethod) {
    selectedMethod = method
    methodStore.save(method)
  }

  func save() async {
    guard saveState == .ready else { return }
    saveState = .saving
    do {
      try await photoSaver.save(shownPhoto)
    } catch {
      let failure = error as? AppError ?? AppError(.saveFailed, causedBy: error)
      self.failure = failure
      saveState = .ready
      Log.photos.error("save failed: \(failure.code.rawValue, privacy: .public)")
      return
    }
    saveState = .saved
    failure = nil
    do {
      try await lastSavedPhotoStore.save(shownPhoto)
    } catch {
      // The photo is in the library; only the album button preview is stale.
      let causeType = String(describing: type(of: error))
      Log.photos.error("last saved copy failed: \(causeType, privacy: .public)")
    }
  }

  func dismissFailure() {
    failure = nil
  }
}
