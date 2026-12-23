import Foundation
import MediaPipeTasksVision
import Testing

@testable import SimpleCamera

struct MediaPipeTasksTests {
  private final class TestBundleToken {}

  @Test func bothModelsLoadFromTheAppBundle() throws {
    _ = try MediaPipeTasks(bundle: .main)
  }

  @Test func segmenterSkinCategoriesAreBodyAndFaceSkin() throws {
    let labels = try MediaPipeTasks(bundle: .main).imageSegmenter.labels

    #expect(SkinRegion.skinCategories.map { labels[$0] } == ["body-skin", "face-skin"])
  }

  @Test func lipLandmarksAreTheOnesMediaPipeNames() {
    let named = Set(FaceLandmarksConnections.lips.flatMap { [$0.start, $0.end] })

    #expect(Set(SkinRegion.lipsOutline + SkinRegion.mouthOpening) == named)
  }

  @Test func outlineLandmarksAreTheOnesMediaPipeNames() {
    let named = Set(FaceLandmarksConnections.faceOval.flatMap { [$0.start, $0.end] })

    #expect(Set(SkinRegion.leftOutline + SkinRegion.rightOutline) == named)
  }

  @Test func bundleWithoutModelsThrowsModelMissing() {
    let bundleWithoutModels = Bundle(for: TestBundleToken.self)

    #expect(throws: AppError(.modelMissing)) {
      try MediaPipeTasks(bundle: bundleWithoutModels)
    }
  }
}
