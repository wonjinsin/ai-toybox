import CoreGraphics
import Testing

@testable import SimpleCamera

struct MethodSampleTests {
  /// A new method without a sample would be an empty square in the camera's method row.
  @Test(arguments: CorrectionMethod.allCases)
  func everyMethodHasASquareSampleSharpEnoughForTheRow(_ method: CorrectionMethod) throws {
    let sample = try #require(MethodSample.picture(for: method))

    #expect(sample.width == sample.height)
    #expect(sample.width >= PickedPhoto.thumbnailPixelSize)
  }

  @Test func everyMethodHasItsOwnSample() throws {
    let samples = try CorrectionMethod.allCases.map {
      try rgbaPixels(of: #require(MethodSample.picture(for: $0)))
    }

    #expect(Set(samples).count == samples.count)
  }
}
