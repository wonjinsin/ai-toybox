import Foundation
import Testing

@testable import SimpleCamera

struct MethodStoreTests {
  private let defaults: UserDefaults

  init() throws {
    let suite = "MethodStoreTests.\(UUID().uuidString)"
    defaults = try #require(UserDefaults(suiteName: suite))
  }

  @Test func nothingStoredLoadsTheDefault() {
    #expect(MethodStore(defaults: defaults).load() == .defaultMethod)
  }

  @Test func savedMethodSurvivesANewStore() {
    MethodStore(defaults: defaults).save(.off)

    #expect(defaults.string(forKey: "correction.method") == "off")
    #expect(MethodStore(defaults: defaults).load() == .off)
  }
}
