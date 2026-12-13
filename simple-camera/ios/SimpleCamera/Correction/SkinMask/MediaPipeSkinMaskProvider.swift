import Accelerate
import CoreGraphics
import Foundation
import MediaPipeTasksVision

/// Builds skin masks with MediaPipe. The multiclass segmenter says which pixels are skin;
/// face landmarks say whether there is a face and where the eyes, brows and lips are.
actor MediaPipeSkinMaskProvider: SkinMaskProvider {
  /// Longest side photos are analysed at. The mask is smooth, so more pixels only add time;
  /// the corrector stretches it back to the photo.
  nonisolated private static let analysisSize = 1024
  /// Blur radius that softens the mask edge, as a fraction of the longest side.
  nonisolated private static let featherRadius = 0.006
  /// How far past their landmark outline eyes, brows and lips are kept out, as a fraction
  /// of the analysis image's longest side. Wider than the blur by about two pixels, so the
  /// softened edge has fallen to zero by the time it reaches the outline.
  nonisolated private static let featureMargin = featherRadius + 0.002
  /// Skin confidence at or below this counts as none. The segmenter leaves a few percent
  /// everywhere, and a weight above zero would let the corrector touch the background.
  nonisolated private static let confidenceFloor: Float = 0.1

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
    guard !faces.isEmpty else { return nil }

    let segmentation = try tasks.imageSegmenter.segment(image: image)
    guard
      let skin = skinWeights(from: segmentation, width: small.width, height: small.height),
      let keep = featureCutout(faces: faces, width: small.width, height: small.height)
    else {
      throw AppError(.renderFailed)
    }
    let weights = zip(skin, keep).map { UInt8(UInt16($0) * UInt16($1) / 255) }
    guard let mask = featheredImage(weights, width: small.width, height: small.height) else {
      throw AppError(.renderFailed)
    }
    return SkinMask(image: mask)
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

  /// Body and face skin confidence added together and lifted off `confidenceFloor`,
  /// one byte per pixel, top row first. `nil` when the segmenter output does not match
  /// the model contract.
  private func skinWeights(from result: ImageSegmenterResult, width: Int, height: Int)
    -> [UInt8]?
  {
    guard let masks = result.confidenceMasks,
      let highest = SkinRegion.skinCategories.max(), masks.count > highest
    else { return nil }
    let skinMasks = SkinRegion.skinCategories.map { masks[$0] }
    guard skinMasks.allSatisfy({ $0.width == width && $0.height == height }) else { return nil }
    let confidences = skinMasks.map(\.float32Elements)
    return (0..<(width * height)).map { index in
      let confidence = min(1, confidences.reduce(Float(0)) { $0 + $1[index] })
      let weight = max(0, confidence - Self.confidenceFloor) / (1 - Self.confidenceFloor)
      return UInt8(weight * 255 + 0.5)
    }
  }

  /// 255 everywhere except over each face's eyes, brows and lips, which are 0. `nil` when
  /// Core Graphics cannot make the bitmap.
  private func featureCutout(faces: [[NormalizedLandmark]], width: Int, height: Int)
    -> [UInt8]?
  {
    var keep = [UInt8](repeating: 255, count: width * height)
    let drawn = keep.withUnsafeMutableBytes { bytes -> Bool in
      guard
        let context = CGContext(
          data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8,
          bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
          bitmapInfo: CGImageAlphaInfo.none.rawValue)
      else { return false }
      context.setFillColor(gray: 0, alpha: 1)
      context.setStrokeColor(gray: 0, alpha: 1)
      // A stroke straddles the outline, so half its width grows the cut-out.
      context.setLineWidth(2 * Self.featureMargin * Double(max(width, height)))
      context.setLineJoin(.round)
      for face in faces {
        for feature in SkinRegion.excludedFeatures {
          let indices = Set(feature.flatMap { [$0.start, $0.end] })
          // Landmarks run top-down; Core Graphics runs bottom-up.
          let points = indices.filter(face.indices.contains).map { index in
            CGPoint(
              x: Double(face[index].x) * Double(width),
              y: (1 - Double(face[index].y)) * Double(height))
          }
          let outline = convexHull(points)
          guard outline.count >= 3 else { continue }
          context.addLines(between: outline)
          context.closePath()
          context.drawPath(using: .fillStroke)
        }
      }
      return true
    }
    return drawn ? keep : nil
  }

  /// Softens the mask edge with a tent blur and wraps it as a gray image. `nil` when the
  /// blur or the image cannot be made.
  private func featheredImage(_ weights: [UInt8], width: Int, height: Int) -> CGImage? {
    let radius = max(1, Int((Self.featherRadius * Double(max(width, height))).rounded()))
    var source = weights
    var feathered = [UInt8](repeating: 0, count: width * height)
    let status = source.withUnsafeMutableBytes { sourceBytes in
      feathered.withUnsafeMutableBytes { featheredBytes in
        var sourceBuffer = vImage_Buffer(
          data: sourceBytes.baseAddress, height: vImagePixelCount(height),
          width: vImagePixelCount(width), rowBytes: width)
        var featheredBuffer = vImage_Buffer(
          data: featheredBytes.baseAddress, height: vImagePixelCount(height),
          width: vImagePixelCount(width), rowBytes: width)
        return vImageTentConvolve_Planar8(
          &sourceBuffer, &featheredBuffer, nil, 0, 0, UInt32(2 * radius + 1),
          UInt32(2 * radius + 1), 0, vImage_Flags(kvImageEdgeExtend))
      }
    }
    guard status == kvImageNoError else { return nil }
    return feathered.withUnsafeMutableBytes { bytes in
      CGContext(
        data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8,
        bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
        bitmapInfo: CGImageAlphaInfo.none.rawValue)?.makeImage()
    }
  }

  /// Convex hull by Andrew's monotone chain. Landmark contours come as unordered
  /// connections, and a hull gives a closed outline without ordering them.
  private func convexHull(_ points: [CGPoint]) -> [CGPoint] {
    let sorted = points.sorted { ($0.x, $0.y) < ($1.x, $1.y) }
    guard sorted.count >= 3 else { return sorted }
    func turn(_ origin: CGPoint, _ a: CGPoint, _ b: CGPoint) -> Double {
      (a.x - origin.x) * (b.y - origin.y) - (a.y - origin.y) * (b.x - origin.x)
    }
    func chain(_ points: [CGPoint]) -> [CGPoint] {
      var hull: [CGPoint] = []
      for point in points {
        while hull.count >= 2, turn(hull[hull.count - 2], hull[hull.count - 1], point) <= 0 {
          hull.removeLast()
        }
        hull.append(point)
      }
      return hull.dropLast()
    }
    return chain(sorted) + chain(sorted.reversed())
  }
}
