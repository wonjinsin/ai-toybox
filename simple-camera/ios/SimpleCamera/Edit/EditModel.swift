import CoreGraphics
import Observation

/// State of the edit screen for one photo picked from the library.
@Observable
final class EditModel {
  enum SaveState: Equatable { case ready, saving, saved }

  private(set) var shownPhoto: CGImage
  private(set) var selectedMethod: CorrectionMethod
  private(set) var saveState: SaveState = .ready
  private(set) var failure: AppError?
  private(set) var isComparing = false

  /// What the photo area draws: the uncorrected copy while the user holds compare.
  var displayedPhoto: CGImage { isComparing ? preview : shownPhoto }

  private let original: CGImage
  private let preview: CGImage
  private let pipeline: CorrectionPipeline
  private let methodStore: MethodStore
  private let photoSaver: any PhotoSaver
  private let lastSavedPhotoStore: LastSavedPhotoStore
  /// Stands in for a method whose result is not ready, or failed.
  private let plainThumbnail: CGImage
  /// Each method's result on `preview`, kept so switching back is instant.
  private var previews: [CorrectionMethod: CGImage] = [:]
  private var thumbnails: [CorrectionMethod: CGImage] = [:]
  /// The latest preview pass; `nil` only before the first one starts.
  private var renderTask: Task<Void, Never>?

  init(
    photo: PickedPhoto, pipeline: CorrectionPipeline, methodStore: MethodStore,
    photoSaver: any PhotoSaver, lastSavedPhotoStore: LastSavedPhotoStore
  ) {
    original = photo.image
    preview = photo.screenCopy
    shownPhoto = preview
    plainThumbnail = photo.thumbnail
    selectedMethod = methodStore.load()
    self.pipeline = pipeline
    self.methodStore = methodStore
    self.photoSaver = photoSaver
    self.lastSavedPhotoStore = lastSavedPhotoStore
    renderTask = Task { await renderPreviews() }
  }

  func select(_ method: CorrectionMethod) {
    guard method != selectedMethod else { return }
    selectedMethod = method
    methodStore.save(method)
    if saveState == .saved { saveState = .ready }
    if let rendered = previews[method] {
      shownPhoto = rendered
    } else {
      // Not rendered yet, or it failed: queue a pass after the current one.
      renderTask = Task { [previous = renderTask] in
        await previous?.value
        await renderPreviews()
      }
    }
  }

  func save() async {
    guard saveState == .ready else { return }
    let method = selectedMethod
    saveState = .saving
    let corrected: CGImage
    do {
      corrected = try await pipeline.apply(method, to: original)
    } catch is CancellationError {
      saveState = .ready
      return
    } catch {
      let failure = error as? AppError ?? AppError(.renderFailed, causedBy: error)
      Log.correction.error("render for saving failed: \(failure.code.rawValue, privacy: .public)")
      stopSaving(with: failure)
      return
    }
    do {
      try await photoSaver.save(corrected)
    } catch {
      let failure = error as? AppError ?? AppError(.saveFailed, causedBy: error)
      Log.photos.error("save failed: \(failure.code.rawValue, privacy: .public)")
      stopSaving(with: failure)
      return
    }
    failure = nil
    do {
      try await lastSavedPhotoStore.save(corrected)
    } catch {
      // The photo is in the library; only the album button preview is stale.
      let causeType = String(describing: type(of: error))
      Log.photos.error("last saved copy failed: \(causeType, privacy: .public)")
    }
    // A method chosen while saving is not what was saved.
    saveState = selectedMethod == method ? .saved : .ready
  }

  func thumbnail(for method: CorrectionMethod) -> CGImage {
    thumbnails[method] ?? plainThumbnail
  }

  func beginComparing() {
    isComparing = true
  }

  func endComparing() {
    isComparing = false
  }

  func dismissFailure() {
    failure = nil
  }

  /// Lets tests await the latest render without sleeping.
  func waitForRender() async {
    await renderTask?.value
  }

  private func stopSaving(with failure: AppError) {
    self.failure = failure
    saveState = .ready
  }

  /// Renders every method on the screen copy, so thumbnails show real results.
  private func renderPreviews() async {
    for method in CorrectionMethod.allCases where previews[method] == nil {
      do {
        let corrected = try await pipeline.apply(method, to: preview)
        previews[method] = corrected
        thumbnails[method] = Thumbnail.make(
          from: corrected, maxPixelSize: PickedPhoto.thumbnailPixelSize)
        if method == selectedMethod { shownPhoto = corrected }
      } catch is CancellationError {
        return
      } catch {
        let failure = error as? AppError ?? AppError(.renderFailed, causedBy: error)
        Log.correction.error("render failed: \(failure.code.rawValue, privacy: .public)")
        // Only the chosen method speaks up; others keep the plain thumbnail until chosen.
        if method == selectedMethod { self.failure = failure }
      }
    }
  }
}
