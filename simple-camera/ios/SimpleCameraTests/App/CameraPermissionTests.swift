import Foundation
import Testing

@testable import SimpleCamera

struct CameraPermissionTests {
  @Test func appExplainsCameraUseInKorean() throws {
    let info = Bundle.main.infoDictionary ?? [:]
    let text = try #require(info["NSCameraUsageDescription"] as? String)

    #expect(text.unicodeScalars.contains { (0xAC00...0xD7A3).contains($0.value) })
  }
}
