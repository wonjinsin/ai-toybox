import CoreGraphics
import Testing

@testable import SimpleCamera

/// The bright recipe on solid colours, 0...255 per channel, so each tone stage can be read off.
/// The highlight on the nose is classic's too.
struct BrightToneTests {
  private struct Color {
    let red: Double
    let green: Double
    let blue: Double
    var luma: Double { 0.299 * red + 0.587 * green + 0.114 * blue }
  }

  /// Which areas cover the whole picture. `skin` is the smoothing weight, without eyes and lips.
  private struct Areas {
    var skin = false
    var face = false
    var lips = false
    var nose = false

    static let background = Areas()
    static let skin = Areas(skin: true, face: true)
    static let faceWithoutSmoothing = Areas(face: true)
    static let lips = Areas(face: true, lips: true)
    static let nose = Areas(skin: true, face: true, nose: true)
  }

  /// Smallest change that counts as visible, and the drift 8-bit rounding may cause.
  private let visibly = 4.0
  private let rounding = 1.0
  private let side = 16

  private static let cheek = (0.76, 0.60, 0.53)
  private static let lip = (0.65, 0.42, 0.43)

  private func brighten(
    _ color: (Double, Double, Double), as areas: Areas, recipe: ClassicRecipe = .bright
  ) async throws -> (before: Color, after: Color) {
    let photo = try solidImage(
      width: side, height: side, red: color.0, green: color.1, blue: color.2)
    func weight(_ isSet: Bool) throws -> CGImage {
      try halfMask(width: side, height: side, skin: isSet ? 1 : 0)
    }
    let mask = SkinMask(
      image: try weight(areas.skin), face: try weight(areas.face), lips: try weight(areas.lips),
      nose: try weight(areas.nose))
    let result = try await ClassicCorrector().render(photo, mask: mask, recipe: recipe)
    return (try color255(of: photo), try color255(of: result))
  }

  /// The colour well inside the right half, where the areas are.
  private func color255(of image: CGImage) throws -> Color {
    let pixels = try rgbaPixels(of: image)
    let index = (side / 2 * side + side - 2) * 4
    return Color(
      red: Double(pixels[index]), green: Double(pixels[index + 1]),
      blue: Double(pixels[index + 2]))
  }

  @Test func darkPartsOfTheWholePictureAreLifted() async throws {
    let (before, after) = try await brighten((0.12, 0.12, 0.12), as: .background)

    #expect(after.luma > before.luma + visibly)
  }

  @Test(arguments: [0.0, 1.0])
  func blackAndWhiteStayAsTheyAre(gray: Double) async throws {
    let (before, after) = try await brighten((gray, gray, gray), as: .background)

    #expect(after.red == before.red && after.green == before.green && after.blue == before.blue)
  }

  @Test func yellowCastFadesFromTheWholePicture() async throws {
    let (before, after) = try await brighten((0.67, 0.65, 0.59), as: .background)

    #expect(after.green - after.blue < before.green - before.blue - visibly)
  }

  @Test func facesGetMoreLightThanTheirSurroundings() async throws {
    let background = try await brighten(Self.cheek, as: .background).after
    let skin = try await brighten(Self.cheek, as: .skin).after

    #expect(skin.luma > background.luma + visibly)
  }

  /// Smoothing ends sharply around the eyes, and light that did too would leave dark rings there.
  @Test func faceLightFollowsItsOwnWeightAndNotTheSmoothing() async throws {
    let cheek = try await brighten(Self.cheek, as: .skin).after
    let eyelid = try await brighten(Self.cheek, as: .faceWithoutSmoothing).after

    #expect(abs(eyelid.luma - cheek.luma) <= rounding)
  }

  /// What makes a nose stand out: a highlight like shine on skin, lighter and closer to white.
  @Test(arguments: [CorrectionMethod.classic, .bright])
  func noseHighlightIsLighterAndWhiterThanTheSkinAroundIt(
    with method: CorrectionMethod
  ) async throws {
    let recipe = try #require(method.recipe)
    let skin = try await brighten(Self.cheek, as: .skin, recipe: recipe).after
    let nose = try await brighten(Self.cheek, as: .nose, recipe: recipe).after

    #expect(nose.luma > skin.luma + visibly)
    #expect(nose.red - nose.blue < skin.red - skin.blue - visibly)
  }

  @Test(arguments: [CorrectionMethod.classic, .bright])
  func noseHighlightOnFairSkinShowsWithoutClipping(with method: CorrectionMethod) async throws {
    let recipe = try #require(method.recipe)
    let skin = try await brighten((0.96, 0.82, 0.75), as: .skin, recipe: recipe).after
    let nose = try await brighten((0.96, 0.82, 0.75), as: .nose, recipe: recipe).after

    #expect(nose.luma > skin.luma + visibly)
    #expect(nose.red < 255)
  }

  /// Dark skin has more room toward white, and a highlight that used all of it looks like chalk.
  @Test(arguments: [CorrectionMethod.classic, .bright])
  func noseHighlightOnDarkSkinIsAboutAsStrongAsOnACheek(
    with method: CorrectionMethod
  ) async throws {
    let recipe = try #require(method.recipe)
    let dark = (0.35, 0.22, 0.16)
    func highlight(on color: (Double, Double, Double)) async throws -> Double {
      try await brighten(color, as: .nose, recipe: recipe).after.luma
        - brighten(color, as: .skin, recipe: recipe).after.luma
    }

    let onDark = try await highlight(on: dark)
    let onCheek = try await highlight(on: Self.cheek)

    #expect(onDark > visibly)
    #expect(onDark <= onCheek + visibly)
  }

  @Test func brighterSkinKeepsItsRedness() async throws {
    let (before, after) = try await brighten(Self.cheek, as: .skin)

    #expect(after.red - after.green >= before.red - before.green - rounding)
  }

  @Test func lipsTurnRedderThanTheFaceAroundThem() async throws {
    let asSkin = try await brighten(Self.lip, as: .faceWithoutSmoothing).after
    let asLips = try await brighten(Self.lip, as: .lips).after

    #expect(asLips.red - asLips.green > asSkin.red - asSkin.green + visibly)
  }

  /// From fair skin in bright light to dark skin in shadow.
  @Test(arguments: [
    (0.96, 0.82, 0.75), (0.78, 0.59, 0.47), (0.57, 0.40, 0.34), (0.35, 0.22, 0.16),
    (0.23, 0.19, 0.165),
  ])
  func noSkinToneGetsDarker(red: Double, green: Double, blue: Double) async throws {
    let (before, after) = try await brighten((red, green, blue), as: .skin)

    #expect(after.luma > before.luma)
  }

  /// Highlights that all turn the same white look washed out.
  @Test func highlightsOnFairSkinStayApart() async throws {
    let dimmer = 0.97  // Skin just beside the highlight, as a share of it.

    let highlight = try await brighten((0.96, 0.82, 0.75), as: .skin).after
    let beside = try await brighten((0.96 * dimmer, 0.82 * dimmer, 0.75 * dimmer), as: .skin).after

    #expect(highlight.red < 255)
    #expect(highlight.luma > beside.luma + rounding)
  }

  /// Vivid colours must not clip into flat patches.
  @Test func vividColorsOfTheWholePictureStayApart() async throws {
    let vivid = try await brighten((0.95, 0.10, 0.10), as: .background).after
    let dimmer = try await brighten((0.88, 0.10, 0.10), as: .background).after

    #expect(vivid.red > dimmer.red + rounding)
  }

  /// Classic keeps its own colours: no extra light on faces and no redder lips.
  @Test func classicIgnoresTheAreasOfTheTone() async throws {
    let photo = try noisyImage(width: 48, height: 64)
    let half = try halfMask(width: 48, height: 64)

    let plain = try await ClassicCorrector()
      .render(photo, mask: SkinMask(image: half), recipe: .standard)
    let withAreas = try await ClassicCorrector()
      .render(photo, mask: SkinMask(image: half, face: half, lips: half), recipe: .standard)

    #expect(try rgbaPixels(of: withAreas) == rgbaPixels(of: plain))
  }
}
