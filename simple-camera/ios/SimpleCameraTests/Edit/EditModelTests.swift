import CoreGraphics
import Foundation
import Testing

@testable import SimpleCamera

struct EditModelTests {
  private struct DiskFull: Error {}

  private let methodStore: MethodStore
  private let lastSavedPhotoStore = LastSavedPhotoStore(
    directory: FileManager.default.temporaryDirectory
      .appendingPathComponent("EditModelTests-\(UUID().uuidString)"))
  private let photo: PickedPhoto

  init() throws {
    let defaults = try #require(UserDefaults(suiteName: "EditModelTests.\(UUID().uuidString)"))
    methodStore = MethodStore(defaults: defaults)
    let image = try solidImage(width: 40, height: 30)
    photo = PickedPhoto(image: image, thumbnail: image)
  }

  private func makeModel(saver: RecordingPhotoSaver) -> EditModel {
    EditModel(
      photo: photo, methodStore: methodStore, photoSaver: saver,
      lastSavedPhotoStore: lastSavedPhotoStore)
  }

  @Test func opensWithTheRememberedMethodAndTheWholePhoto() {
    methodStore.save(.off)

    let model = makeModel(saver: RecordingPhotoSaver())

    #expect(model.selectedMethod == .off)
    #expect(model.shownPhoto === photo.image)
    #expect(model.saveState == .ready)
  }

  @Test func choosingAMethodIsRemembered() {
    let model = makeModel(saver: RecordingPhotoSaver())

    model.select(.off)

    #expect(methodStore.load() == .off)
  }

  @Test func savingWritesTheShownPhotoAndKeepsASmallCopy() async throws {
    let saver = RecordingPhotoSaver()
    let model = makeModel(saver: saver)

    await model.save()

    let saved = await saver.savedPhotos
    #expect(saved.count == 1)
    #expect(saved.first === model.shownPhoto)
    #expect(model.saveState == .saved)
    #expect(model.failure == nil)
    #expect(lastSavedPhotoStore.load() != nil)
  }

  @Test func deniedSaveShowsSaveDeniedAndCanBeRetried() async {
    let model = makeModel(saver: RecordingPhotoSaver(failingWith: AppError(.saveDenied)))

    await model.save()

    #expect(model.failure?.code == .saveDenied)
    #expect(model.saveState == .ready)
  }

  @Test func unknownSaveFailureBecomesSaveFailed() async {
    let model = makeModel(saver: RecordingPhotoSaver(failingWith: DiskFull()))

    await model.save()

    #expect(model.failure == AppError(.saveFailed, causedBy: DiskFull()))
    #expect(lastSavedPhotoStore.load() == nil)
  }
}

extension EditModelTests {
  @Test func dismissingTheFailureClearsIt() async {
    let model = makeModel(saver: RecordingPhotoSaver(failingWith: AppError(.saveDenied)))
    await model.save()

    model.dismissFailure()

    #expect(model.failure == nil)
  }
}
