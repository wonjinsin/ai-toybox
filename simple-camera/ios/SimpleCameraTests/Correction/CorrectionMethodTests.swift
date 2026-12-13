import Testing

@testable import SimpleCamera

struct CorrectionMethodTests {
  @Test func listIsNoneOnlyForNow() {
    #expect(CorrectionMethod.allCases == [.off])
    #expect(CorrectionMethod.off.title == "없음")
  }

  @Test func knownStoredIDRestoresThatMethod() {
    #expect(CorrectionMethod(storedID: "off") == .off)
  }

  @Test(arguments: [nil, "", "beauty-v9"])
  func unknownStoredIDFallsBackToDefault(_ storedID: String?) {
    #expect(CorrectionMethod(storedID: storedID) == .defaultMethod)
  }
}
