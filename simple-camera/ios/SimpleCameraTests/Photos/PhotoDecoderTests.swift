import Foundation
import Testing

@testable import SimpleCamera

struct PhotoDecoderTests {
  @Test func rotatedPhotoComesOutUpright() throws {
    // Orientation 6: stored landscape, shown rotated 90° clockwise as portrait.
    let data = try jpegData(of: solidImage(width: 40, height: 20), orientation: .right)

    let image = try PhotoDecoder.uprightImage(from: data)

    #expect(image.width == 20)
    #expect(image.height == 40)
  }

  @Test func bytesThatAreNotAnImageThrowPhotoUnreadable() {
    #expect(throws: AppError(.photoUnreadable)) {
      try PhotoDecoder.uprightImage(from: Data("not an image".utf8))
    }
  }
}

struct PickedPhotoTests {
  @Test func methodThumbnailIsTheChosenPhotoShrunk() async throws {
    let data = try jpegData(of: solidImage(width: 400, height: 300), orientation: .up)

    let photo = try await PhotoDecoder.pickedPhoto(from: data)

    #expect(photo.image.width == 400)
    #expect(photo.thumbnail.width == PickedPhoto.thumbnailPixelSize)
    #expect(photo.thumbnail.height == PickedPhoto.thumbnailPixelSize * 3 / 4)
  }

  @Test func screenCopyIsTheChosenPhotoShrunk() async throws {
    let data = try jpegData(of: solidImage(width: 2400, height: 1800), orientation: .up)

    let photo = try await PhotoDecoder.pickedPhoto(from: data)

    #expect(photo.image.width == 2400)
    #expect(photo.screenCopy.width == PickedPhoto.screenCopyPixelSize)
    #expect(photo.screenCopy.height == PickedPhoto.screenCopyPixelSize * 3 / 4)
  }
}
