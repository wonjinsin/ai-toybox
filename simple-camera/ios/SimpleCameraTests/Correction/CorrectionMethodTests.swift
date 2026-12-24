import Testing

@testable import SimpleCamera

struct CorrectionMethodTests {
  @Test func listIsOffThenClassicThenBright() {
    #expect(CorrectionMethod.allCases == [.off, .classic, .bright])
    #expect(CorrectionMethod.allCases.map(\.title) == ["없음", "classic", "bright"])
  }

  @Test func onlyOffCorrectsNothing() {
    #expect(CorrectionMethod.allCases.filter { $0.recipe == nil } == [.off])
  }

  /// The user wants the same shaping from both and only other colours.
  @Test func classicShapesFacesAsBrightDoes() throws {
    let (classic, bright) = (ClassicRecipe.standard, ClassicRecipe.bright)
    let (classicShape, brightShape) = (try #require(classic.shape), try #require(bright.shape))

    #expect(classic.shadingAmount > 0 && classic.shadingAmount == bright.shadingAmount)
    #expect(classic.noseLight > 0 && classic.noseLight == bright.noseLight)
    #expect(classicShape.jawSlimming == brightShape.jawSlimming)
    #expect(classicShape.eyeGrowth == brightShape.eyeGrowth)
  }

  @Test func classicIsTheDefault() {
    #expect(CorrectionMethod.defaultMethod == .classic)
  }

  @Test(arguments: CorrectionMethod.allCases)
  func knownStoredIDRestoresThatMethod(_ method: CorrectionMethod) {
    #expect(CorrectionMethod(storedID: method.rawValue) == method)
  }

  @Test(arguments: [nil, "", "beauty-v9"])
  func unknownStoredIDFallsBackToDefault(_ storedID: String?) {
    #expect(CorrectionMethod(storedID: storedID) == .defaultMethod)
  }
}
