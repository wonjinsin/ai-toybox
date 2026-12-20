import CoreGraphics
import Foundation
import MediaPipeTasksVision

/// Builds skin masks for still photos with MediaPipe's image mode. Face landmarks say whether
/// there is a face; `SkinMaskBuilder` turns the results into the mask.
actor MediaPipeSkinMaskProvider: SkinMaskProvider {
  /// Longest side photos are analysed at. The mask is smooth, so more pixels only add time;
  /// the corrector stretches it back to the photo.
  nonisolated static let analysisSize = 1024

  private let bundle: Bundle
  /// Loaded on first use so the app still opens when model files are missing.
  private var tasks: MediaPipeTasks?

  init(bundle: Bundle) {
    self.bundle = bundle
  }

  func skinMask(for photo: CGImage) async throws -> SkinMask? {
    let tasks = try loadedTasks()
    guard let small = analysisCopy(of: photo) else { throw AppError(.renderFailed) }
    let image = try MPImage(cgImage: small)
    let faces = try tasks.faceLandmarker.detect(image: image).faceLandmarks
    // Segmenting costs as much again, so a photo without a face skips it.
    guard !faces.isEmpty else { return nil }
    let segmentation = try tasks.imageSegmenter.segment(image: image)
    return try SkinMaskBuilder.mask(
      faces: faces, segmentation: segmentation, width: small.width, height: small.height)
  }

  private func loadedTasks() throws -> MediaPipeTasks {
    if let tasks { return tasks }
    let loaded = try MediaPipeTasks(bundle: bundle)
    tasks = loaded
    return loaded
  }

  /// An upright RGBA copy no larger than `analysisSize` on its longest side. `nil` when
  /// Core Graphics cannot make the bitmap.
  private func analysisCopy(of photo: CGImage) -> CGImage? {
    let scale = min(1, Double(Self.analysisSize) / Double(max(photo.width, photo.height)))
    let width = max(1, Int((Double(photo.width) * scale).rounded()))
    let height = max(1, Int((Double(photo.height) * scale).rounded()))
    guard
      let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    context.interpolationQuality = .high
    context.draw(photo, in: CGRect(x: 0, y: 0, width: width, height: height))
    return context.makeImage()
  }
}
