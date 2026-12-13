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
    cameraSession: RecordingCameraSession = RecordingCameraSession()
  ) -> CameraModel {
    CameraModel(
      lastSavedPhotoStore: lastSavedPhotoStore, cameraPositionStore: cameraPositionStore,
      cameraSession: cameraSession
    ) { [methodStore, lastSavedPhotoStore] in
      EditModel(
        photo: $0,
        pipeline: CorrectionPipeline(
          skinMaskProvider: RecordingSkinMaskProvider(mask: nil),
          classicCorrector: ClassicCorrector(recipe: .standard)),
        methodStore: methodStore, photoSaver: RecordingPhotoSaver(),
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
}
