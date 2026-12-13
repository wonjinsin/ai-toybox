import Foundation
import Testing

@testable import SimpleCamera

struct LastSavedPhotoStoreTests {
  private let directory = FileManager.default.temporaryDirectory
    .appendingPathComponent("LastSavedPhotoStoreTests-\(UUID().uuidString)")

  @Test func nothingSavedLoadsNil() {
    #expect(LastSavedPhotoStore(directory: directory).load() == nil)
  }

  @Test func savedPhotoComesBackAsASmallCopyInANewStore() async throws {
    try await LastSavedPhotoStore(directory: directory).save(solidImage(width: 400, height: 300))

    let loaded = try #require(LastSavedPhotoStore(directory: directory).load())
    #expect(loaded.width == LastSavedPhotoStore.maxPixelSize)
    #expect(loaded.height == LastSavedPhotoStore.maxPixelSize * 3 / 4)
  }
}
