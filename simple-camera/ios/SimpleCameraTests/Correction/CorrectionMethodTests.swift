import Testing

@testable import SimpleCamera

struct CorrectionMethodTests {
  @Test func listIsOffThenClassic() {
    #expect(CorrectionMethod.allCases == [.off, .classic])
    #expect(CorrectionMethod.allCases.map(\.title) == ["없음", "classic"])
  }

  @Test func onlyOffCorrectsNothing() {
    #expect(CorrectionMethod.allCases.filter { $0.recipe == nil } == [.off])
  }

  @Test func classicIsTheDefault() {
    #expect(CorrectionMethod.defaultMethod == .classic)
  }

  @Test(arguments: [CorrectionMethod.off, .classic])
  func knownStoredIDRestoresThatMethod(_ method: CorrectionMethod) {
    #expect(CorrectionMethod(storedID: method.rawValue) == method)
  }

  @Test(arguments: [nil, "", "beauty-v9"])
  func unknownStoredIDFallsBackToDefault(_ storedID: String?) {
    #expect(CorrectionMethod(storedID: storedID) == .defaultMethod)
  }
}
