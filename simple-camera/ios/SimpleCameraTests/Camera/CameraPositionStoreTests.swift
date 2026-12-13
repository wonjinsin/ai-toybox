import Foundation
import Testing

@testable import SimpleCamera

struct CameraPositionStoreTests {
  private let defaults: UserDefaults

  init() throws {
    let suite = "CameraPositionStoreTests.\(UUID().uuidString)"
    defaults = try #require(UserDefaults(suiteName: suite))
  }

  @Test func nothingStoredStartsWithTheBackCamera() {
    #expect(CameraPositionStore(defaults: defaults).load() == .back)
  }

  @Test func savedPositionSurvivesANewStore() {
    CameraPositionStore(defaults: defaults).save(.front)

    #expect(defaults.string(forKey: "camera.position") == "front")
    #expect(CameraPositionStore(defaults: defaults).load() == .front)
  }

  @Test(arguments: ["", "side"])
  func unknownStoredValueStartsWithTheBackCamera(_ stored: String) {
    defaults.set(stored, forKey: "camera.position")

    #expect(CameraPositionStore(defaults: defaults).load() == .back)
  }
}
