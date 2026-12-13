import Foundation
import Testing

@testable import SimpleCamera

struct MediaPipeTasksTests {
  private final class TestBundleToken {}

  @Test func bothModelsLoadFromTheAppBundle() throws {
    _ = try MediaPipeTasks(bundle: .main)
  }

  @Test func bundleWithoutModelsThrowsModelMissing() {
    let bundleWithoutModels = Bundle(for: TestBundleToken.self)

    #expect(throws: AppError(.modelMissing)) {
      try MediaPipeTasks(bundle: bundleWithoutModels)
    }
  }
}
