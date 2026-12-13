import CoreGraphics
import Foundation
import Testing

@testable import SimpleCamera

struct CameraModelTests {
  private let lastSavedPhotoStore = LastSavedPhotoStore(
    directory: FileManager.default.temporaryDirectory
      .appendingPathComponent("CameraModelTests-\(UUID().uuidString)"))
  private let methodStore: MethodStore

  init() throws {
    let defaults = try #require(UserDefaults(suiteName: "CameraModelTests.\(UUID().uuidString)"))
    methodStore = MethodStore(defaults: defaults)
  }

  private func makeModel() -> CameraModel {
    CameraModel(lastSavedPhotoStore: lastSavedPhotoStore) { [methodStore, lastSavedPhotoStore] in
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
}
