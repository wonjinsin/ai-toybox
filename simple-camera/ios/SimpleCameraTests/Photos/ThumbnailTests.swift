import Testing

@testable import SimpleCamera

struct ThumbnailTests {
  @Test func longestSideShrinksToTheLimitKeepingAspect() throws {
    let thumbnail = Thumbnail.make(from: try solidImage(width: 400, height: 300), maxPixelSize: 120)

    #expect(thumbnail.width == 120)
    #expect(thumbnail.height == 90)
  }

  @Test func smallImageIsNotEnlarged() throws {
    let thumbnail = Thumbnail.make(from: try solidImage(width: 60, height: 80), maxPixelSize: 120)

    #expect(thumbnail.width == 60)
    #expect(thumbnail.height == 80)
  }
}
