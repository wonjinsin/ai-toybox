import Foundation

/// Builds the object graph once. No singletons; every owner receives what it uses.
final class AppRoot {
  let cameraModel: CameraModel

  init() {
    let methodStore = MethodStore(defaults: .standard)
    let photoSaver = PhotoLibrarySaver()
    let lastSavedPhotoStore = LastSavedPhotoStore(directory: .applicationSupportDirectory)
    let pipeline = CorrectionPipeline(
      skinMaskProvider: MediaPipeSkinMaskProvider(bundle: .main),
      classicCorrector: ClassicCorrector(recipe: .standard))
    cameraModel = CameraModel(
      lastSavedPhotoStore: lastSavedPhotoStore,
      cameraPositionStore: CameraPositionStore(defaults: .standard),
      cameraSession: AVFoundationCameraSession(
        liveCorrector: LiveCorrector(
          skinMaskProvider: MediaPipeLiveSkinMaskProvider(bundle: .main), recipe: .standard)),
      methodStore: methodStore, pipeline: pipeline,
      photoSaver: photoSaver
    ) { photo in
      EditModel(
        photo: photo, pipeline: pipeline, methodStore: methodStore, photoSaver: photoSaver,
        lastSavedPhotoStore: lastSavedPhotoStore)
    }
  }
}
