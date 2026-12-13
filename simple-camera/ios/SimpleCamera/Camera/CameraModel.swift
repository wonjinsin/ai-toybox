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
  private(set) var selectedMethod: CorrectionMethod
  /// True from the shutter tap until the photo is saved or fails; further taps are ignored.
  private(set) var isCapturing = false
  /// True while compare is held: the preview shows the uncorrected picture.
  private(set) var isComparing = false

  private let lastSavedPhotoStore: LastSavedPhotoStore
  private let cameraPositionStore: CameraPositionStore
  private let cameraSession: any CameraSession
  private let methodStore: MethodStore
  private let pipeline: CorrectionPipeline
  private let photoSaver: any PhotoSaver
  private let makeEditModel: (PickedPhoto) -> EditModel
  /// Each method's result on the latest live snapshot, shrunk for the method row.
  private var methodThumbnails: [CorrectionMethod: CGImage] = [:]
  /// The latest session call. Each one waits for the one before, so the session sees them in
  /// the order the screen asked. `nil` until the first call is queued.
  private var sessionTask: Task<Void, Never>?

  init(
    lastSavedPhotoStore: LastSavedPhotoStore, cameraPositionStore: CameraPositionStore,
    cameraSession: any CameraSession, methodStore: MethodStore, pipeline: CorrectionPipeline,
    photoSaver: any PhotoSaver, makeEditModel: @escaping (PickedPhoto) -> EditModel
  ) {
    self.lastSavedPhotoStore = lastSavedPhotoStore
    self.cameraPositionStore = cameraPositionStore
    self.cameraSession = cameraSession
    self.methodStore = methodStore
    self.pipeline = pipeline
    self.photoSaver = photoSaver
    self.makeEditModel = makeEditModel
    albumThumbnail = lastSavedPhotoStore.load()
    cameraPosition = cameraPositionStore.load()
    selectedMethod = methodStore.load()
    cameraSession.correctPreview(with: selectedMethod)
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

  /// Sends the live picture to the preview view.
  func connectPreview(_ preview: PreviewFrames) {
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
    // The compare button goes with the camera, so a press held on it could never end.
    isComparing = false
    enqueueSessionCall { [self] in
      await cameraSession.stop()
      // Set here, after any start still in the queue: the permission screen stays as it is,
      // and only a live camera goes back to idle.
      if cameraStatus == .running { cameraStatus = .idle }
    }
  }

  func select(_ method: CorrectionMethod) {
    selectedMethod = method
    methodStore.save(method)
    cameraSession.correctPreview(with: method)
  }

  func beginComparing() {
    isComparing = true
  }

  func endComparing() {
    isComparing = false
  }

  /// `nil` until the first live snapshot arrives; the row then shows an empty thumbnail.
  func thumbnail(for method: CorrectionMethod) -> CGImage? {
    methodThumbnails[method]
  }

  /// Turns each live snapshot into method thumbnails until the stream ends or the task is
  /// cancelled. Snapshots that arrive while one is rendering are dropped by the stream.
  func renderMethodThumbnails() async {
    for await snapshot in cameraSession.snapshots() {
      await renderThumbnails(from: snapshot)
    }
  }

  /// Takes a photo, corrects the full-size 3:4 capture with the chosen method and saves it.
  func capture() async {
    guard cameraStatus == .running, !isCapturing else { return }
    isCapturing = true
    defer { isCapturing = false }
    let method = selectedMethod
    let photo: CGImage
    do {
      photo = try await takePhoto()
    } catch {
      let failure = error as? AppError ?? AppError(.captureFailed, causedBy: error)
      Log.camera.error("capture failed: \(failure.code.rawValue, privacy: .public)")
      self.failure = failure
      return
    }
    let corrected: CGImage
    do {
      corrected = try await pipeline.apply(method, to: photo)
    } catch is CancellationError {
      return
    } catch {
      let failure = error as? AppError ?? AppError(.renderFailed, causedBy: error)
      Log.correction.error("render for capture failed: \(failure.code.rawValue, privacy: .public)")
      self.failure = failure
      return
    }
    do {
      try await photoSaver.save(corrected)
    } catch {
      let failure = error as? AppError ?? AppError(.saveFailed, causedBy: error)
      Log.photos.error("save failed: \(failure.code.rawValue, privacy: .public)")
      self.failure = failure
      return
    }
    do {
      try await lastSavedPhotoStore.save(corrected)
    } catch {
      // The photo is in the library; only the album button preview is stale.
      let causeType = String(describing: type(of: error))
      Log.photos.error("last saved copy failed: \(causeType, privacy: .public)")
    }
    albumThumbnail = lastSavedPhotoStore.load()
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
    // The editor may have changed the remembered method.
    selectedMethod = methodStore.load()
    cameraSession.correctPreview(with: selectedMethod)
  }

  func dismissFailure() {
    failure = nil
  }

  /// Runs every method on the snapshot itself, then shrinks it: a thumbnail-sized copy is too
  /// small to find a face in.
  private func renderThumbnails(from snapshot: CGImage) async {
    let plain = Thumbnail.make(from: snapshot, maxPixelSize: PickedPhoto.thumbnailPixelSize)
    for method in CorrectionMethod.allCases {
      do {
        let corrected = try await pipeline.apply(method, to: snapshot)
        methodThumbnails[method] = Thumbnail.make(
          from: corrected, maxPixelSize: PickedPhoto.thumbnailPixelSize)
      } catch is CancellationError {
        return
      } catch {
        // Not logged: this runs every second. The plain snapshot stands in, as in the editor.
        methodThumbnails[method] = plain
      }
    }
  }

  /// Captures in the session queue, so a flip or stop can't land in the middle of it. Decoding
  /// and cropping run after, outside the queue.
  private func takePhoto() async throws -> CGImage {
    let data = try await enqueueSessionCall { [cameraSession] () -> Result<Data, any Error> in
      do {
        return .success(try await cameraSession.capturePhoto())
      } catch {
        return .failure(error)
      }
    }.value.get()
    return try await CapturedPhoto.uprightThreeByFour(from: data)
  }

  @discardableResult
  private func enqueueSessionCall<Value: Sendable>(
    _ call: @escaping () async -> Value
  ) -> Task<Value, Never> {
    let task = Task { [previous = sessionTask] in
      await previous?.value
      return await call()
    }
    sessionTask = Task { _ = await task.value }
    return task
  }
}
