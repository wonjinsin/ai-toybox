import CoreGraphics
import Foundation
import Testing

@testable import SimpleCamera

struct EditModelTests {
  private struct DiskFull: Error {}
  private struct LandmarkerCrashed: Error {}

  private let methodStore: MethodStore
  private let lastSavedPhotoStore = LastSavedPhotoStore(
    directory: FileManager.default.temporaryDirectory
      .appendingPathComponent("EditModelTests-\(UUID().uuidString)"))
  private let photo: PickedPhoto

  init() throws {
    let defaults = try #require(UserDefaults(suiteName: "EditModelTests.\(UUID().uuidString)"))
    methodStore = MethodStore(defaults: defaults)
    let image = try solidImage(width: 40, height: 30)
    photo = PickedPhoto(image: image, screenCopy: image, thumbnail: image)
  }

  private func makeModel(
    saver: RecordingPhotoSaver, photo: PickedPhoto? = nil,
    provider: RecordingSkinMaskProvider = RecordingSkinMaskProvider(mask: nil)
  ) -> EditModel {
    EditModel(
      photo: photo ?? self.photo,
      pipeline: CorrectionPipeline(
        skinMaskProvider: provider, classicCorrector: ClassicCorrector()),
      methodStore: methodStore, photoSaver: saver, lastSavedPhotoStore: lastSavedPhotoStore)
  }

  /// A photo whose screen copy is a different size, so preview and save sizes differ.
  private func largePhoto() throws -> PickedPhoto {
    PickedPhoto(
      image: try solidImage(width: 2400, height: 1800),
      screenCopy: try solidImage(width: 1200, height: 900),
      thumbnail: try solidImage(width: 168, height: 126))
  }

  @Test func opensWithTheRememberedMethodAndTheUncorrectedPhoto() {
    methodStore.save(.off)

    let model = makeModel(saver: RecordingPhotoSaver())

    #expect(model.selectedMethod == .off)
    #expect(model.shownPhoto === photo.screenCopy)
    #expect(model.saveState == .ready)
  }

  @Test func methodsAreRenderedOnThePhotosScreenCopy() async throws {
    let provider = RecordingSkinMaskProvider(mask: nil)
    let model = makeModel(saver: RecordingPhotoSaver(), photo: try largePhoto(), provider: provider)

    await model.waitForRender()

    let sizes = await provider.requestedSizes
    #expect(!sizes.isEmpty)
    #expect(sizes.allSatisfy { $0 == CGSize(width: 1200, height: 900) })
  }

  @Test func failedRenderShowsItsErrorAndKeepsTheOriginal() async {
    let provider = RecordingSkinMaskProvider(mask: nil, failingWith: AppError(.modelMissing))
    let model = makeModel(saver: RecordingPhotoSaver(), provider: provider)

    await model.waitForRender()

    #expect(model.failure?.code == .modelMissing)
    #expect(model.shownPhoto === photo.image)
  }

  @Test func failureOfAMethodNotChosenStaysQuiet() async {
    methodStore.save(.off)
    let provider = RecordingSkinMaskProvider(mask: nil, failingWith: AppError(.modelMissing))
    let model = makeModel(saver: RecordingPhotoSaver(), provider: provider)

    await model.waitForRender()

    #expect(model.failure == nil)
  }

  @Test func choosingAMethodThatFailedTriesAgainAndShowsTheError() async {
    methodStore.save(.off)
    let provider = RecordingSkinMaskProvider(mask: nil, failingWith: AppError(.modelMissing))
    let model = makeModel(saver: RecordingPhotoSaver(), provider: provider)
    await model.waitForRender()
    let requestsBefore = await provider.requests

    model.select(.classic)
    await model.waitForRender()

    #expect(model.failure?.code == .modelMissing)
    #expect(await provider.requests > requestsBefore)
  }

  @Test func switchingBetweenRenderedMethodsShowsEachWithoutRenderingAgain() async throws {
    let mask = SkinMask(image: try halfMask(width: 40, height: 30))
    let provider = RecordingSkinMaskProvider(mask: mask)
    let model = makeModel(saver: RecordingPhotoSaver(), provider: provider)
    await model.waitForRender()
    let classicResult = model.shownPhoto
    let requestsBefore = await provider.requests

    model.select(.off)
    #expect(model.shownPhoto !== classicResult)

    model.select(.classic)
    #expect(model.shownPhoto === classicResult)
    #expect(await provider.requests == requestsBefore)
  }

  @Test func holdingCompareShowsTheOriginalUntilReleased() async throws {
    let mask = SkinMask(image: try halfMask(width: 40, height: 30))
    let model = makeModel(
      saver: RecordingPhotoSaver(), provider: RecordingSkinMaskProvider(mask: mask))
    await model.waitForRender()
    let corrected = model.shownPhoto

    model.beginComparing()
    #expect(model.isComparing)
    #expect(model.displayedPhoto === photo.image)

    model.endComparing()
    #expect(!model.isComparing)
    #expect(model.displayedPhoto === corrected)
  }

  @Test func eachMethodThumbnailShowsItsOwnResult() async throws {
    let mask = SkinMask(image: try halfMask(width: 40, height: 30))
    let model = makeModel(
      saver: RecordingPhotoSaver(), provider: RecordingSkinMaskProvider(mask: mask))
    await model.waitForRender()

    // The photo is already smaller than a thumbnail, so each thumbnail is the result itself.
    #expect(model.thumbnail(for: .classic) === model.shownPhoto)
    #expect(model.thumbnail(for: .off) === photo.image)
  }

  @Test func failedMethodKeepsThePlainThumbnail() async throws {
    let plain = try solidImage(width: 4, height: 3)
    let provider = RecordingSkinMaskProvider(mask: nil, failingWith: AppError(.modelMissing))
    let model = makeModel(
      saver: RecordingPhotoSaver(),
      photo: PickedPhoto(image: photo.image, screenCopy: photo.image, thumbnail: plain),
      provider: provider)

    await model.waitForRender()

    #expect(model.thumbnail(for: .classic) === plain)
    #expect(model.thumbnail(for: .off) === photo.image)
  }

  @Test func choosingAMethodIsRemembered() {
    let model = makeModel(saver: RecordingPhotoSaver())

    model.select(.off)

    #expect(methodStore.load() == .off)
  }

  @Test func savingWritesTheCorrectedPhotoAndKeepsASmallCopy() async throws {
    let saver = RecordingPhotoSaver()
    let model = makeModel(saver: saver)

    await model.save()

    let saved = await saver.savedPhotos
    #expect(saved.count == 1)
    #expect(saved.first === photo.image)  // No face, so classic leaves it unchanged.
    #expect(model.saveState == .saved)
    #expect(model.failure == nil)
    #expect(lastSavedPhotoStore.load() != nil)
  }

  @Test func savingCorrectsTheFullSizeOriginal() async throws {
    let saver = RecordingPhotoSaver()
    let provider = RecordingSkinMaskProvider(mask: nil)
    let model = makeModel(saver: saver, photo: try largePhoto(), provider: provider)
    await model.waitForRender()

    await model.save()

    let saved = try #require(await saver.savedPhotos.first)
    #expect(saved.width == 2400 && saved.height == 1800)
    #expect(await provider.requestedSizes.last == CGSize(width: 2400, height: 1800))
  }

  /// The screen copy is a different photo, so a save that corrected it would fail here.
  @Test func savedPhotoIsTheClassicResultOfTheOriginal() async throws {
    let (width, height) = (64, 48)
    let image = try noisyImage(width: width, height: height)
    let mask = SkinMask(image: try halfMask(width: width, height: height))
    let saver = RecordingPhotoSaver()
    let model = makeModel(
      saver: saver,
      photo: PickedPhoto(
        image: image, screenCopy: try solidImage(width: width, height: height),
        thumbnail: image),
      provider: RecordingSkinMaskProvider(mask: mask))

    await model.save()

    let saved = try #require(await saver.savedPhotos.first)
    let expected = try await ClassicCorrector().render(image, mask: mask, recipe: .standard)
    #expect(try rgbaPixels(of: saved) == rgbaPixels(of: expected))
    #expect(try rgbaPixels(of: saved) != rgbaPixels(of: image))
  }

  @Test func changingTheMethodAfterSavingEnablesSaveAgain() async {
    methodStore.save(.off)
    let model = makeModel(saver: RecordingPhotoSaver())
    await model.save()

    model.select(.classic)

    #expect(model.saveState == .ready)
  }

  @Test func choosingAnotherMethodWhileSavingLeavesSaveEnabled() async {
    let saver = RecordingPhotoSaver()
    let model = makeModel(saver: saver)
    await saver.onNextSave { model.select(.off) }

    await model.save()

    #expect(model.saveState == .ready)
  }

  @Test func choosingTheSameMethodAgainKeepsItSaved() async {
    methodStore.save(.off)
    let model = makeModel(saver: RecordingPhotoSaver())
    await model.save()

    model.select(.off)

    #expect(model.saveState == .saved)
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
  @Test func correctionFailureWhileSavingIsARenderFailure() async {
    let provider = RecordingSkinMaskProvider(mask: nil, failingWith: LandmarkerCrashed())
    let saver = RecordingPhotoSaver()
    let model = makeModel(saver: saver, provider: provider)
    await model.waitForRender()
    model.dismissFailure()

    await model.save()

    #expect(model.failure == AppError(.renderFailed, causedBy: LandmarkerCrashed()))
    #expect(await saver.savedPhotos.isEmpty)
  }

  @Test func cancelledSaveEndsQuietly() async {
    let provider = RecordingSkinMaskProvider(mask: nil, failingWith: CancellationError())
    let model = makeModel(saver: RecordingPhotoSaver(), provider: provider)
    await model.waitForRender()

    await model.save()

    #expect(model.failure == nil)
    #expect(model.saveState == .ready)
  }

  @Test func dismissingTheFailureClearsIt() async {
    let model = makeModel(saver: RecordingPhotoSaver(failingWith: AppError(.saveDenied)))
    await model.save()

    model.dismissFailure()

    #expect(model.failure == nil)
  }
}
