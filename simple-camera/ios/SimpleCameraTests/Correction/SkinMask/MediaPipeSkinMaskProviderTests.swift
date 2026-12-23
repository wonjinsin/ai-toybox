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
      classicCorrector: ClassicCorrector())

    let result = try await pipeline.apply(.classic, to: photo)

    #expect(result === photo)
  }

  /// Points on portrait.jpg as fractions of width and height from the top-left.
  private enum Portrait {
    static let cheek = (0.42, 0.48)
    static let skin = [(0.56, 0.26), cheek, (0.64, 0.78)]  // Forehead, cheek, neck.
    static let eyes = [(0.42, 0.36), (0.675, 0.345)]
    static let underEyes = [(0.42, 0.4), (0.675, 0.385)]
    static let lips = (0.57, 0.565)
    static let notSkin = eyes + [lips]
    static let hairBesideTheCheek = (0.32, 0.476)
    static let background = [(0.03, 0.02), (0.1, 0.3)]  // Leaves.
  }

  /// Weight treated as clearly skin, and as clearly left alone.
  private let skinWeight: UInt8 = 128
  private let untouchedWeight: UInt8 = 13
  /// Weight of a highlight that shows, and the largest step between two neighbouring pixels that
  /// still looks like a slow fade.
  private let visibleHighlight: UInt8 = 64
  private let smoothStep = 8
  /// Weights closer than this light skin about the same.
  private let similarWeight = 26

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

  /// Eyes and brows keep their depth, while cheeks and lips are lit.
  @Test func portraitFaceLightIsWeakerOnEyesAndBrows() async throws {
    let photo = try fixturePhoto("portrait")
    let provider = MediaPipeSkinMaskProvider(bundle: .main)
    let landmarks = try #require(
      try MediaPipeTasks(bundle: .main).faceLandmarker
        .detect(image: MPImage(cgImage: photo)).faceLandmarks.first)

    let mask = try #require(try await provider.skinMask(for: photo))

    let face = try #require(mask.face)
    let cheek = try maskValue(face, x: Portrait.cheek.0, y: Portrait.cheek.1)
    #expect(cheek >= skinWeight)
    #expect(try maskValue(face, x: Portrait.lips.0, y: Portrait.lips.1) >= skinWeight)
    for (x, y) in Portrait.eyes {
      #expect(try maskValue(face, x: x, y: y) < cheek / 2, "eye at \(x), \(y)")
    }
    for brow in [landmarks[105], landmarks[334]] {
      let weight = try maskValue(face, x: Double(brow.x), y: Double(brow.y))
      #expect(weight < cheek / 2, "brow at \(brow.x), \(brow.y)")
    }
    for (x, y) in Portrait.background {
      #expect(try maskValue(face, x: x, y: y) == 0, "background at \(x), \(y)")
    }
  }

  /// A step in the light would show as a dark ring around an eye.
  @Test func portraitFaceLightFadesSlowlyFromAnEyeToTheCheek() async throws {
    let provider = MediaPipeSkinMaskProvider(bundle: .main)

    let mask = try #require(try await provider.skinMask(for: try fixturePhoto("portrait")))

    let face = try #require(mask.face)
    let weights = try grayPixels(of: face).map(Int.init)
    for eye in Portrait.eyes {
      let column = Int(eye.0 * Double(face.width))
      let rows = Int(eye.1 * Double(face.height))..<Int(Portrait.cheek.1 * Double(face.height))
      let steps = rows.map { row in
        abs(weights[(row + 1) * face.width + column] - weights[row * face.width + column])
      }
      #expect(try #require(steps.max()) <= smoothStep, "below the eye at \(eye.0), \(eye.1)")
    }
  }

  /// Light that spills past the face would show as a glow around it.
  @Test func portraitFaceLightStaysOnSkin() async throws {
    let provider = MediaPipeSkinMaskProvider(bundle: .main)

    let mask = try #require(try await provider.skinMask(for: try fixturePhoto("portrait")))

    let face = try #require(mask.face)
    let (x, y) = Portrait.hairBesideTheCheek
    #expect(try maskValue(face, x: x, y: y) <= untouchedWeight)
  }

  @Test func portraitNoseHighlightLiesOnTheBridgeAndTheTip() async throws {
    let photo = try fixturePhoto("portrait")
    let provider = MediaPipeSkinMaskProvider(bundle: .main)
    let face = try #require(
      try MediaPipeTasks(bundle: .main).faceLandmarker
        .detect(image: MPImage(cgImage: photo)).faceLandmarks.first)

    let mask = try #require(try await provider.skinMask(for: photo))

    let nose = try #require(mask.nose)
    func weight(_ landmark: Int) throws -> UInt8 {
      try maskValue(nose, x: Double(face[landmark].x), y: Double(face[landmark].y))
    }
    let (tip, bridge) = (try weight(4), try weight(6))
    #expect(tip >= skinWeight)
    #expect(bridge >= visibleHighlight && bridge < tip)
    // Both wings of the nose, the inner corners of the eyes, the cheeks and the upper lip.
    for landmark in [129, 358, 133, 362, 50, 280, 0] {
      #expect(try weight(landmark) == 0, "landmark \(landmark)")
    }
  }

  /// A face mask hides the nose, and a white dot on the cloth would look like a stain.
  @Test func coveredNoseGetsNoHighlight() async throws {
    let photo = try redrawn(try fixturePhoto("portrait")) { context, size in
      context.setFillColor(red: 0.35, green: 0.5, blue: 0.65, alpha: 1)
      context.fill(
        CGRect(
          x: 0.36 * size.width, y: 0.3 * size.height, width: 0.4 * size.width,
          height: 0.26 * size.height))
    }
    let provider = MediaPipeSkinMaskProvider(bundle: .main)
    let face = try #require(
      try MediaPipeTasks(bundle: .main).faceLandmarker
        .detect(image: MPImage(cgImage: photo)).faceLandmarks.first)

    let mask = try #require(try await provider.skinMask(for: photo))

    let nose = try #require(mask.nose)
    let weight = try maskValue(nose, x: Double(face[4].x), y: Double(face[4].y))
    #expect(weight <= untouchedWeight)
  }

  /// The area without light around an eye grows with the face. On a small face a fixed one would
  /// reach the cheek and leave a dark band.
  @Test func skinUnderTheEyesOfASmallFaceIsLitLikeThatOfALargeOne() async throws {
    let photo = try fixturePhoto("portrait")
    let share = 0.4
    let small = try redrawn(photo) { context, size in
      let whole = CGRect(origin: .zero, size: size)
      context.setFillColor(gray: 0.6, alpha: 1)
      context.fill(whole)
      context.draw(
        photo,
        in: CGRect(x: 0, y: 0, width: share * size.width, height: share * size.height))
    }
    let provider = MediaPipeSkinMaskProvider(bundle: .main)

    let largeMask = try #require(try await provider.skinMask(for: photo))
    let smallMask = try #require(try await provider.skinMask(for: small))

    let (largeFace, smallFace) = (try #require(largeMask.face), try #require(smallMask.face))
    for (x, y) in Portrait.underEyes {
      let onLarge = Int(try maskValue(largeFace, x: x, y: y))
      let onSmall = Int(try maskValue(smallFace, x: share * x, y: 1 - share * (1 - y)))
      #expect(abs(onSmall - onLarge) <= similarWeight, "\(onSmall) and \(onLarge)")
    }
  }

  /// The photo with `draw` on top. Core Graphics runs bottom-up.
  private func redrawn(_ photo: CGImage, draw: (CGContext, CGSize) -> Void) throws -> CGImage {
    let context = try #require(
      CGContext(
        data: nil, width: photo.width, height: photo.height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    let size = CGSize(width: photo.width, height: photo.height)
    context.draw(photo, in: CGRect(origin: .zero, size: size))
    draw(context, size)
    return try #require(context.makeImage())
  }

  @Test func portraitLipWeightCoversOnlyLips() async throws {
    let provider = MediaPipeSkinMaskProvider(bundle: .main)

    let mask = try #require(try await provider.skinMask(for: try fixturePhoto("portrait")))

    let lips = try #require(mask.lips)
    #expect(try maskValue(lips, x: 0.56, y: 0.585) >= skinWeight)  // Lower lip.
    for (x, y) in Portrait.skin + Portrait.background {
      #expect(try maskValue(lips, x: x, y: y) == 0, "not lips at \(x), \(y)")
    }
  }

  /// Teeth must not turn red. The portrait's mouth is closed, so its lower lip is moved down.
  @Test func openingBetweenTheLipsIsNotLips() throws {
    let photo = try fixturePhoto("portrait")
    let face = try #require(
      try MediaPipeTasks(bundle: .main).faceLandmarker
        .detect(image: MPImage(cgImage: photo)).faceLandmarks.first)
    let lowerLip = [
      95, 88, 178, 87, 14, 317, 402, 318, 324, 146, 91, 181, 84, 17, 314, 405, 321, 375,
    ]
    let dropped: Float = 0.08
    let openFace = face.enumerated().map { index, point in
      NormalizedLandmark(
        x: point.x, y: point.y + (lowerLip.contains(index) ? dropped : 0), z: point.z,
        visibility: nil, presence: nil)
    }
    let (width, height) = (400, 600)

    let weights = try #require(
      SkinMaskBuilder.lipWeights(faces: [openFace], width: width, height: height))

    func weight(x: Float, y: Float) -> UInt8 {
      weights[Int(y * Float(height)) * width + Int(x * Float(width))]
    }
    let (upper, lower) = (openFace[13], openFace[14])
    #expect(weight(x: upper.x, y: (upper.y + lower.y) / 2) == 0)
    #expect(weight(x: lower.x, y: (lower.y + openFace[17].y) / 2) == 255)
  }

  @Test func portraitFaceShapeFollowsTheOutlineAndTheEyes() async throws {
    let provider = MediaPipeSkinMaskProvider(bundle: .main)

    let mask = try #require(try await provider.skinMask(for: try fixturePhoto("portrait")))

    let face = try #require(mask.faceShapes.first)
    #expect(mask.faceShapes.count == 1)
    for outline in [face.leftOutline, face.rightOutline] {
      let (top, chin) = (try #require(outline.first), try #require(outline.last))
      #expect(top.y < Portrait.skin[0].1 && chin.y > Portrait.lips.1)
    }
    #expect(try #require(face.leftOutline.map(\.x).min()) < Portrait.cheek.0)
    #expect(try #require(face.rightOutline.map(\.x).max()) > Portrait.eyes[1].0)
    #expect(face.eyes.count == Portrait.eyes.count)
    for (eye, (x, y)) in zip(face.eyes, Portrait.eyes) {
      let center = eye.reduce(.zero, +) / Double(eye.count)
      #expect(abs(center.x - x) < 0.03 && abs(center.y - y) < 0.03, "eye at \(center)")
      // Corners come first and lids after them, so the first two lie further apart.
      #expect(abs(eye[0].x - eye[1].x) > 3 * abs(eye[2].x - eye[3].x))
      #expect(abs(eye[0].y - eye[1].y) < abs(eye[2].y - eye[3].y))
    }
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
