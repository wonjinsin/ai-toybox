import Foundation
import Testing

@testable import SimpleCamera

struct LightModeTests {
  @Test func appDeclaresLightInterfaceStyle() {
    let style = Bundle.main.object(forInfoDictionaryKey: "UIUserInterfaceStyle") as? String
    #expect(style == "Light")
  }
}
