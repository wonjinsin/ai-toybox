import CoreGraphics
import CoreVideo
import Foundation
import MediaPipeTasksVision
import Testing

@testable import SimpleCamera

/// Runs the real bundled models on checked-in photos.
struct MediaPipeSkinMaskProviderTests {
  private final class TestBundleToken {}

  @Test func photoWithoutFaceHasNoMask() async throws {
    let provider = MediaPipeSkinMaskProvider(bundle: .main)

    let mask = try await provider.skinMask(for: try fixturePhoto("cafe"))

    #expect(mask == nil)
  }

  @Test func photoWithoutFaceLeavesTheClassicPipelineUnchanged() async throws {
    let photo = try fixturePhoto("cafe")
    let pipeline = CorrectionPipeline(
      skinMaskProvider: MediaPipeSkinMaskProvider(bundle: .main),
      classicCorrector: ClassicCorrector(recipe: .standard))

    let result = try await pipeline.apply(.classic, to: photo)

    #expect(result === photo)
  }

  /// Points on portrait.jpg as fractions of width and height from the top-left.
  private enum Portrait {
    static let skin = [(0.56, 0.26), (0.42, 0.48), (0.64, 0.78)]  // Forehead, cheek, neck.
    static let notSkin = [
      (0.42, 0.36), (0.675, 0.345),  // Eyes.
      (0.57, 0.565),  // Lips.
    ]
    static let background = [(0.03, 0.02), (0.1, 0.3)]  // Leaves.
  }

  /// Weight treated as clearly skin, and as clearly left alone.
  private let skinWeight: UInt8 = 128
  private let untouchedWeight: UInt8 = 13

  @Test func portraitMaskCoversSkinButNotEyesOrLips() async throws {
    let provider = MediaPipeSkinMaskProvider(bundle: .main)

    let mask = try #require(try await provider.skinMask(for: try fixturePhoto("portrait")))

    for (x, y) in Portrait.skin {
      #expect(try maskValue(mask.image, x: x, y: y) >= skinWeight, "skin at \(x), \(y)")
    }
    for (x, y) in Portrait.notSkin {
      #expect(try maskValue(mask.image, x: x, y: y) <= untouchedWeight, "not skin at \(x), \(y)")
    }
  }

  /// The camera's method thumbnails run classic on live snapshots this small.
  @Test func faceIsFoundAtLiveSnapshotSize() async throws {
    let snapshot = Thumbnail.make(
      from: try fixturePhoto("portrait"),
      maxPixelSize: SnapshotMaker.pixelSize)
    let provider = MediaPipeSkinMaskProvider(bundle: .main)

    let mask = try #require(try await provider.skinMask(for: snapshot))

    let (x, y) = Portrait.skin[1]
    #expect(try maskValue(mask.image, x: x, y: y) >= skinWeight)
  }

  /// The live preview sends camera frames through MediaPipe's live-stream mode.
  @Test(.timeLimit(.minutes(1)))
  func liveFrameOfAPortraitGetsASkinMask() async throws {
    let frame = try bgraPixelBuffer(of: try fixturePhoto("portrait"))

    let answer = try await liveAnswer(for: frame)

    let mask = try #require(answer)
    let (x, y) = Portrait.skin[1]
    #expect(try maskValue(mask.image, x: x, y: y) >= skinWeight)
  }

  @Test(.timeLimit(.minutes(1)))
  func liveFrameWithoutAFaceHasNoMask() async throws {
    let frame = try bgraPixelBuffer(of: try fixturePhoto("cafe"))

    let answer = try await liveAnswer(for: frame)

    #expect(answer == nil)
  }

  /// Sends one frame and waits for the provider's answer: the mask, or `nil` for no face.
  private func liveAnswer(for frame: CVPixelBuffer) async throws -> SkinMask? {
    let (answers, continuation) = AsyncStream.makeStream(of: SkinMask?.self)
    let provider = MediaPipeLiveSkinMaskProvider(bundle: .main)

    try provider.send(frame, timestampInMilliseconds: 0) { continuation.yield($0) }

    var iterator = answers.makeAsyncIterator()
    return try #require(await iterator.next())
  }

  /// Exactly zero, not merely small: the corrector skips weight-0 pixels and keeps them exact.
  @Test func portraitBackgroundIsLeftCompletelyAlone() async throws {
    let provider = MediaPipeSkinMaskProvider(bundle: .main)

    let mask = try #require(try await provider.skinMask(for: try fixturePhoto("portrait")))

    for (x, y) in Portrait.background {
      #expect(try maskValue(mask.image, x: x, y: y) == 0, "background at \(x), \(y)")
    }
  }

  /// Exactly zero on the outlines too: feathering must not bring smoothing back onto the
  /// edges of eyes, brows and lips.
  @Test func featureOutlinesAreLeftCompletelyAlone() async throws {
    let photo = try fixturePhoto("portrait")
    let provider = MediaPipeSkinMaskProvider(bundle: .main)
    let mask = try #require(try await provider.skinMask(for: photo)).image
    // Landmarks found on a copy the size the provider analyses.
    let analysed = Thumbnail.make(
      from: photo, maxPixelSize: MediaPipeSkinMaskProvider.analysisSize)
    let face = try #require(
      try MediaPipeTasks(bundle: .main).faceLandmarker
        .detect(image: MPImage(cgImage: analysed)).faceLandmarks.first)
    let weights = try grayPixels(of: mask)

    for feature in SkinRegion.excludedFeatures {
      for index in Set(feature.flatMap { [$0.start, $0.end] }) where face.indices.contains(index) {
        let column = min(Int(Double(face[index].x) * Double(mask.width)), mask.width - 1)
        let row = min(Int(Double(face[index].y) * Double(mask.height)), mask.height - 1)
        let weight = weights[row * mask.width + column]
        #expect(weight == 0, "landmark \(index) weight \(weight)")
      }
    }
  }

  @Test func missingModelsThrowModelMissingOnFirstUse() async throws {
    let photo = try fixturePhoto("cafe")
    let provider = MediaPipeSkinMaskProvider(bundle: Bundle(for: TestBundleToken.self))

    await #expect(throws: AppError(.modelMissing)) {
      try await provider.skinMask(for: photo)
    }
  }

  @Test func liveModeWithoutModelsThrowsModelMissing() throws {
    let frame = try bgraPixelBuffer(of: try fixturePhoto("cafe"))
    let provider = MediaPipeLiveSkinMaskProvider(bundle: Bundle(for: TestBundleToken.self))

    #expect(throws: AppError(.modelMissing)) {
      try provider.send(frame, timestampInMilliseconds: 0) { _ in }
    }
  }
}
