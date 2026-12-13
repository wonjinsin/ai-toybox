import AVFoundation
import CoreGraphics
import Foundation
import Observation

/// State of the camera screen: the live camera, the album button and opening a picked photo.
@Observable
final class CameraModel {
  /// What the photo frame shows.
  enum CameraStatus: Equatable {
    /// Not started yet, or stopped while the editor is open.
    case idle
    case running
    /// No usable camera, as on the simulator: the empty frame stays, without an alert.
    case unavailable
    /// Access denied or restricted: the permission screen replaces the camera.
    case denied
  }

  /// `nil` shows the photo icon: this app has not saved a photo yet.
  private(set) var albumThumbnail: CGImage?
  /// Non-nil presents the editor.
  private(set) var editModel: EditModel?
  private(set) var failure: AppError?
  private(set) var cameraStatus: CameraStatus = .idle
  private(set) var cameraPosition: CameraPosition

  private let lastSavedPhotoStore: LastSavedPhotoStore
  private let cameraPositionStore: CameraPositionStore
  private let cameraSession: any CameraSession
  private let makeEditModel: (PickedPhoto) -> EditModel
  /// The latest session call. Each one waits for the one before, so the session sees them in
  /// the order the screen asked. `nil` until the first call is queued.
  private var sessionTask: Task<Void, Never>?

  init(
    lastSavedPhotoStore: LastSavedPhotoStore, cameraPositionStore: CameraPositionStore,
    cameraSession: any CameraSession, makeEditModel: @escaping (PickedPhoto) -> EditModel
  ) {
    self.lastSavedPhotoStore = lastSavedPhotoStore
    self.cameraPositionStore = cameraPositionStore
    self.cameraSession = cameraSession
    self.makeEditModel = makeEditModel
    albumThumbnail = lastSavedPhotoStore.load()
    cameraPosition = cameraPositionStore.load()
  }

  /// Asks for access the first time, then starts the remembered camera.
  func startCamera() async {
    await enqueueSessionCall { [self] in
      guard await cameraSession.requestAccess() else {
        cameraStatus = .denied
        return
      }
      if await cameraSession.start(cameraPosition) {
        cameraStatus = .running
      } else {
        cameraStatus = .unavailable
        Log.camera.error("camera unavailable")
      }
    }.value
  }

  /// Points the preview layer at the camera session.
  func connectPreview(_ preview: AVCaptureVideoPreviewLayer) {
    cameraSession.connect(preview)
  }

  /// Switches between the front and back camera and remembers the camera it switched to.
  func flipCamera() {
    guard cameraStatus == .running else { return }
    enqueueSessionCall { [self] in
      // Read in the queue, so a second quick tap flips from where the first one landed.
      let position = cameraPosition.opposite
      guard await cameraSession.switchCamera(to: position) else {
        Log.camera.error("camera switch failed")
        return
      }
      cameraPosition = position
      cameraPositionStore.save(position)
    }
  }

  /// Tries again when the app comes back while access is denied, so allowing the camera in
  /// Settings shows it without a relaunch.
  func recheckAccess() async {
    guard cameraStatus == .denied else { return }
    await startCamera()
  }

  /// Stops the camera while the editor covers it.
  func stopCamera() {
    enqueueSessionCall { [self] in
      await cameraSession.stop()
      // Set here, after any start still in the queue: the permission screen stays as it is,
      // and only a live camera goes back to idle.
      if cameraStatus == .running { cameraStatus = .idle }
    }
  }

  /// Lets tests await queued session calls without sleeping.
  func waitForSession() async {
    await sessionTask?.value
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

  @discardableResult
  private func enqueueSessionCall(
    _ call: @escaping () async -> Void
  ) -> Task<Void, Never> {
    let task = Task { [previous = sessionTask] in
      await previous?.value
      await call()
    }
    sessionTask = task
    return task
  }
}
