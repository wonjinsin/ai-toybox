import Foundation
import Testing

@testable import SimpleCamera

struct PhotoPermissionTests {
  @Test func appAsksOnlyToAddPhotos() {
    let info = Bundle.main.infoDictionary ?? [:]

    #expect((info["NSPhotoLibraryAddUsageDescription"] as? String)?.isEmpty == false)
    #expect(info["NSPhotoLibraryUsageDescription"] == nil)
  }
}
