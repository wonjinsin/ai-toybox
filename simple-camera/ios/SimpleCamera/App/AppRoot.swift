import Foundation

/// Builds the object graph once. No singletons; every owner receives what it uses.
final class AppRoot {
  let cameraModel: CameraModel

  init() {
    let methodStore = MethodStore(defaults: .standard)
    let photoSaver = PhotoLibrarySaver()
    let lastSavedPhotoStore = LastSavedPhotoStore(directory: .applicationSupportDirectory)
    cameraModel = CameraModel(lastSavedPhotoStore: lastSavedPhotoStore) { photo in
      EditModel(
        photo: photo, methodStore: methodStore, photoSaver: photoSaver,
        lastSavedPhotoStore: lastSavedPhotoStore)
    }
  }
}
