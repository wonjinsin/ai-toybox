import Testing

@testable import SimpleCamera

struct ErrorTextTests {
  @Test(arguments: AppError.Code.allCases)
  func everyCodeHasKoreanText(_ code: AppError.Code) {
    let text = ErrorText.message(for: AppError(code))

    #expect(!text.isEmpty)
    #expect(text.unicodeScalars.contains { (0xAC00...0xD7A3).contains($0.value) })
  }
}
