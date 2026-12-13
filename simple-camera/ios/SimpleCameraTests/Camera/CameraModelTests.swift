import CoreGraphics
import Foundation
import Testing

@testable import SimpleCamera

struct CameraModelTests {
  private let lastSavedPhotoStore = LastSavedPhotoStore(
    directory: FileManager.default.temporaryDirectory
      .appendingPathComponent("CameraModelTests-\(UUID().uuidString)"))
  private let methodStore: MethodStore
  private let cameraPositionStore: CameraPositionStore

  init() throws {
    let defaults = try #require(UserDefaults(suiteName: "CameraModelTests.\(UUID().uuidString)"))
    methodStore = MethodStore(defaults: defaults)
    cameraPositionStore = CameraPositionStore(defaults: defaults)
  }

  private func makeModel(
    cameraSession: RecordingCameraSession = RecordingCameraSession(),
    provider: RecordingSkinMaskProvider = RecordingSkinMaskProvider(mask: nil),
    saver: RecordingPhotoSaver = RecordingPhotoSaver(),
    lastSavedPhotoStore otherStore: LastSavedPhotoStore? = nil
  ) -> CameraModel {
    let pipeline = CorrectionPipeline(
      skinMaskProvider: provider, classicCorrector: ClassicCorrector(recipe: .standard))
    let lastSavedPhotoStore = otherStore ?? lastSavedPhotoStore
    return CameraModel(
      lastSavedPhotoStore: lastSavedPhotoStore, cameraPositionStore: cameraPositionStore,
      cameraSession: cameraSession, methodStore: methodStore, pipeline: pipeline,
      photoSaver: saver
    ) { [methodStore, lastSavedPhotoStore] in
      EditModel(
        photo: $0, pipeline: pipeline, methodStore: methodStore, photoSaver: saver,
        lastSavedPhotoStore: lastSavedPhotoStore)
    }
  }

  @Test func albumShowsIconStateWhenNothingWasSaved() {
    #expect(makeModel().albumThumbnail == nil)
  }

  @Test func albumShowsTheLastSavedPhoto() async throws {
    try await lastSavedPhotoStore.save(solidImage(width: 40, height: 30))

    #expect(makeModel().albumThumbnail != nil)
  }

  @Test func openingAPhotoPresentsTheEditorUpright() async throws {
    let model = makeModel()
    let data = try jpegData(of: solidImage(width: 40, height: 20), orientation: .right)

    await model.openPhoto(data)

    let editor = try #require(model.editModel)
    #expect(editor.shownPhoto.width == 20)
    #expect(editor.shownPhoto.height == 40)
    #expect(model.failure == nil)
  }

  @Test(arguments: [nil, Data("not an image".utf8)])
  func unreadablePhotoShowsPhotoUnreadable(_ data: Data?) async {
    let model = makeModel()

    await model.openPhoto(data)

    #expect(model.editModel == nil)
    #expect(model.failure?.code == .photoUnreadable)
  }

  @Test func closingTheEditorAfterSavingRefreshesTheAlbum() async throws {
    let model = makeModel()
    await model.openPhoto(try jpegData(of: solidImage(width: 40, height: 30), orientation: .up))
    await model.editModel?.save()

    model.closeEditor()

    #expect(model.editModel == nil)
    #expect(model.albumThumbnail != nil)
  }

  @Test func startsWithTheRememberedCamera() async {
    cameraPositionStore.save(.front)
    let session = RecordingCameraSession()
    let model = makeModel(cameraSession: session)

    await model.startCamera()

    #expect(await session.startedPositions == [.front])
    #expect(model.cameraStatus == .running)
  }

  @Test func deniedAccessShowsThePermissionScreenWithoutAnAlert() async {
    let session = RecordingCameraSession(grantsAccess: false)
    let model = makeModel(cameraSession: session)

    await model.startCamera()

    #expect(model.cameraStatus == .denied)
    #expect(model.failure == nil)
    #expect(await session.startedPositions.isEmpty)
  }

  @Test func deviceWithoutACameraKeepsTheEmptyFrameWithoutAnAlert() async {
    let model = makeModel(cameraSession: RecordingCameraSession(hasCamera: false))

    await model.startCamera()

    #expect(model.cameraStatus == .unavailable)
    #expect(model.failure == nil)
  }

  @Test func flippingSwitchesAndRemembersTheCamera() async {
    let session = RecordingCameraSession()
    let model = makeModel(cameraSession: session)
    await model.startCamera()

    model.flipCamera()
    await model.waitForSession()

    #expect(await session.switchedPositions == [.front])
    #expect(model.cameraPosition == .front)
    #expect(cameraPositionStore.load() == .front)
  }

  @Test func flippingWithoutARunningCameraChangesNothing() async {
    let session = RecordingCameraSession(hasCamera: false)
    let model = makeModel(cameraSession: session)
    await model.startCamera()

    model.flipCamera()
    await model.waitForSession()

    #expect(await session.switchedPositions.isEmpty)
    #expect(cameraPositionStore.load() == .back)
  }

  @Test func stoppingTheCameraStopsTheSession() async {
    let session = RecordingCameraSession()
    let model = makeModel(cameraSession: session)
    await model.startCamera()

    model.stopCamera()
    await model.waitForSession()

    #expect(await session.stops == 1)
    #expect(model.cameraStatus == .idle)
  }

  @Test func flippingTwiceComesBackToTheFirstCamera() async {
    let session = RecordingCameraSession()
    let model = makeModel(cameraSession: session)
    await model.startCamera()

    model.flipCamera()
    model.flipCamera()
    await model.waitForSession()

    #expect(await session.switchedPositions == [.front, .back])
    #expect(model.cameraPosition == .back)
    #expect(cameraPositionStore.load() == .back)
  }

  @Test func failedFlipKeepsAndRemembersTheCurrentCamera() async {
    let model = makeModel(cameraSession: RecordingCameraSession(canSwitch: false))
    await model.startCamera()

    model.flipCamera()
    await model.waitForSession()

    #expect(model.cameraPosition == .back)
    #expect(cameraPositionStore.load() == .back)
  }

  @Test func stoppingWhileTheCameraStartsEndsStopped() async {
    let session = RecordingCameraSession()
    let model = makeModel(cameraSession: session)
    await session.onNextStart { model.stopCamera() }

    await model.startCamera()
    await model.waitForSession()

    #expect(await session.stops == 1)
    #expect(model.cameraStatus == .idle)
  }

  @Test func accessAllowedInSettingsStartsTheCameraOnReturn() async {
    let session = RecordingCameraSession(grantsAccess: false)
    let model = makeModel(cameraSession: session)
    await model.startCamera()

    await session.grantAccess()
    await model.recheckAccess()

    #expect(model.cameraStatus == .running)
  }

  // MARK: Capture

  @Test(arguments: [
    // Off never looks for a face.
    (method: CorrectionMethod.off, faceSearches: 0),
    // Classic looks, finds none, and leaves the photo alone.
    (method: .classic, faceSearches: 1),
  ])
  func captureWithoutCorrectionIsSavedAsTaken(
    _ capture: (method: CorrectionMethod, faceSearches: Int)
  ) async throws {
    methodStore.save(capture.method)
    let data = try jpegData(of: noisyImage(width: 48, height: 64), orientation: .up)
    let provider = RecordingSkinMaskProvider(mask: nil)
    let saver = RecordingPhotoSaver()
    let model = makeModel(
      cameraSession: RecordingCameraSession(photoData: data), provider: provider, saver: saver)
    await model.startCamera()

    await model.capture()

    let saved = try #require(await saver.savedPhotos.first)
    #expect(try rgbaPixels(of: saved) == rgbaPixels(of: PhotoDecoder.uprightImage(from: data)))
    #expect(await provider.requests == capture.faceSearches)
  }

  @Test func classicSavesTheCorrectedCapture() async throws {
    let data = try jpegData(of: noisyImage(width: 48, height: 64), orientation: .up)
    let mask = SkinMask(image: try halfMask(width: 48, height: 64))
    let saver = RecordingPhotoSaver()
    let model = makeModel(
      cameraSession: RecordingCameraSession(photoData: data),
      provider: RecordingSkinMaskProvider(mask: mask), saver: saver)
    await model.startCamera()

    await model.capture()

    let saved = try #require(await saver.savedPhotos.first)
    let captured = try await CapturedPhoto.uprightThreeByFour(from: data)
    let expected = try await ClassicCorrector(recipe: .standard).render(captured, mask: mask)
    #expect(try rgbaPixels(of: saved) == rgbaPixels(of: expected))
  }

  @Test func facesAreFoundOnTheFullSizeThreeByFourCapture() async throws {
    let data = try jpegData(of: solidImage(width: 3200, height: 2400), orientation: .up)
    let provider = RecordingSkinMaskProvider(mask: nil)
    let saver = RecordingPhotoSaver()
    let model = makeModel(
      cameraSession: RecordingCameraSession(photoData: data), provider: provider, saver: saver)
    await model.startCamera()

    await model.capture()

    #expect(await provider.requestedSizes == [CGSize(width: 1800, height: 2400)])
    let saved = try #require(await saver.savedPhotos.first)
    #expect(saved.width == 1800 && saved.height == 2400)
  }

  @Test func savingACaptureUpdatesTheAlbumButton() async throws {
    let data = try jpegData(of: solidImage(width: 30, height: 40), orientation: .up)
    let model = makeModel(cameraSession: RecordingCameraSession(photoData: data))
    await model.startCamera()

    await model.capture()

    #expect(model.albumThumbnail != nil)
  }

  @Test func shutterDoesNothingWithoutARunningCamera() async throws {
    let session = RecordingCameraSession(hasCamera: false)
    let saver = RecordingPhotoSaver()
    let model = makeModel(cameraSession: session, saver: saver)
    await model.startCamera()

    await model.capture()

    #expect(await session.captures == 0)
    #expect(await saver.savedPhotos.isEmpty)
  }

  @Test func failedCaptureShowsCaptureFailed() async {
    let model = makeModel(
      cameraSession: RecordingCameraSession(captureError: CocoaError(.fileReadUnknown)))
    await model.startCamera()

    await model.capture()

    #expect(model.failure?.code == .captureFailed)
  }

  @Test func failedSaveShowsTheSaverError() async throws {
    let data = try jpegData(of: solidImage(width: 30, height: 40), orientation: .up)
    let model = makeModel(
      cameraSession: RecordingCameraSession(photoData: data),
      saver: RecordingPhotoSaver(failingWith: AppError(.saveDenied)))
    await model.startCamera()

    await model.capture()

    #expect(model.failure?.code == .saveDenied)
    #expect(model.albumThumbnail == nil)
  }

  @Test func failedCorrectionShowsRenderFailed() async throws {
    let data = try jpegData(of: solidImage(width: 30, height: 40), orientation: .up)
    let saver = RecordingPhotoSaver()
    let model = makeModel(
      cameraSession: RecordingCameraSession(photoData: data),
      provider: RecordingSkinMaskProvider(mask: nil, failingWith: CocoaError(.featureUnsupported)),
      saver: saver)
    await model.startCamera()

    await model.capture()

    #expect(model.failure?.code == .renderFailed)
    #expect(await saver.savedPhotos.isEmpty)
  }

  @Test func albumButtonCopyFailingStillKeepsTheSavedPhoto() async throws {
    // A file where the store expects a folder makes every album-button copy fail.
    let blocker = FileManager.default.temporaryDirectory
      .appendingPathComponent("CameraModelTests-blocker-\(UUID().uuidString)")
    try Data().write(to: blocker)
    defer { try? FileManager.default.removeItem(at: blocker) }
    let data = try jpegData(of: solidImage(width: 30, height: 40), orientation: .up)
    let saver = RecordingPhotoSaver()
    let model = makeModel(
      cameraSession: RecordingCameraSession(photoData: data), saver: saver,
      lastSavedPhotoStore: LastSavedPhotoStore(directory: blocker))
    await model.startCamera()

    await model.capture()

    #expect(await saver.savedPhotos.count == 1)
    #expect(model.failure == nil)
  }

  // If a second tap got through, it would wait on the capture it interrupted and hang.
  @Test(.timeLimit(.minutes(1)))
  func secondShutterTapDuringACaptureIsIgnored() async throws {
    let data = try jpegData(of: solidImage(width: 30, height: 40), orientation: .up)
    let session = RecordingCameraSession(photoData: data)
    let saver = RecordingPhotoSaver()
    let model = makeModel(cameraSession: session, saver: saver)
    await model.startCamera()
    await session.onNextCapture { await model.capture() }

    await model.capture()

    #expect(await session.captures == 1)
    #expect(await saver.savedPhotos.count == 1)
  }

  @Test func flipTappedDuringACaptureRunsAfterIt() async throws {
    let data = try jpegData(of: solidImage(width: 30, height: 40), orientation: .up)
    let session = RecordingCameraSession(photoData: data)
    let model = makeModel(cameraSession: session)
    await model.startCamera()
    await session.onNextCapture { model.flipCamera() }

    await model.capture()
    await model.waitForSession()

    #expect(await session.calls == [.start(.back), .capture, .switchCamera(.front)])
  }

  // MARK: Method

  @Test func methodChosenOnTheCameraIsRemembered() {
    let model = makeModel()

    model.select(.off)

    #expect(model.selectedMethod == .off)
    #expect(methodStore.load() == .off)
  }

  @Test func closingTheEditorPicksUpTheMethodChosenThere() async throws {
    let model = makeModel()
    await model.openPhoto(try jpegData(of: solidImage(width: 30, height: 40), orientation: .up))
    model.editModel?.select(.off)

    model.closeEditor()

    #expect(model.selectedMethod == .off)
  }

  // MARK: Live preview

  @Test func rememberedMethodCorrectsThePreviewFromTheStart() {
    methodStore.save(.off)
    let session = RecordingCameraSession()

    _ = makeModel(cameraSession: session)

    #expect(session.previewMethods == [.off])
  }

  @Test func methodChosenOnTheCameraCorrectsThePreview() {
    let session = RecordingCameraSession()
    let model = makeModel(cameraSession: session)

    model.select(.off)

    #expect(session.previewMethods.last == .off)
  }

  @Test func closingTheEditorCorrectsThePreviewWithItsMethod() async throws {
    let session = RecordingCameraSession()
    let model = makeModel(cameraSession: session)
    await model.openPhoto(try jpegData(of: solidImage(width: 30, height: 40), orientation: .up))
    model.editModel?.select(.off)

    model.closeEditor()

    #expect(session.previewMethods.last == .off)
  }

  @Test func holdingCompareShowsTheOriginalUntilReleased() {
    let model = makeModel()

    model.beginComparing()
    #expect(model.isComparing)

    model.endComparing()
    #expect(!model.isComparing)
  }

  /// The compare button leaves with the camera, and a press it can no longer end must not stick.
  @Test func stoppingTheCameraEndsCompare() async {
    let model = makeModel()
    await model.startCamera()
    model.beginComparing()

    model.stopCamera()
    await model.waitForSession()

    #expect(!model.isComparing)
  }

  // MARK: Method thumbnails

  @Test func liveSnapshotsBecomeMethodThumbnails() async throws {
    let snapshot = try noisyImage(width: 480, height: 640)
    let mask = SkinMask(image: try halfMask(width: 48, height: 64))
    let provider = RecordingSkinMaskProvider(mask: mask)
    let model = makeModel(
      cameraSession: RecordingCameraSession(snapshots: [snapshot]), provider: provider)
    #expect(model.thumbnail(for: .classic) == nil)

    await model.renderMethodThumbnails()

    let plain = try #require(model.thumbnail(for: .off))
    let classic = try #require(model.thumbnail(for: .classic))
    #expect(try rgbaPixels(of: classic) != rgbaPixels(of: plain))
    // Classic ran on the snapshot itself, then the result was shrunk.
    #expect(await provider.requestedSizes == [CGSize(width: 480, height: 640)])
  }

  @Test func failedClassicThumbnailQuietlyShowsThePlainSnapshot() async throws {
    let snapshot = try noisyImage(width: 48, height: 64)
    let model = makeModel(
      cameraSession: RecordingCameraSession(snapshots: [snapshot]),
      provider: RecordingSkinMaskProvider(mask: nil, failingWith: AppError(.modelMissing)))

    await model.renderMethodThumbnails()

    let plain = try #require(model.thumbnail(for: .off))
    let classic = try #require(model.thumbnail(for: .classic))
    #expect(try rgbaPixels(of: classic) == rgbaPixels(of: plain))
    #expect(model.failure == nil)
  }
}
