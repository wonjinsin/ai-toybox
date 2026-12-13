import Foundation
import Testing

@testable import SimpleCamera

struct AppErrorTests {
  private struct DiskFull: Error {
    let path = "/private/var/mobile/Media/DCIM/IMG_0001.HEIC"
  }

  @Test func causeKeepsOnlyTheTypeName() {
    let error = AppError(.saveFailed, causedBy: DiskFull())

    #expect(error.code == .saveFailed)
    #expect(error.causeType == "DiskFull")
  }

  @Test func errorWithoutCauseHasNoCauseType() {
    #expect(AppError(.modelMissing).causeType == nil)
  }
}
