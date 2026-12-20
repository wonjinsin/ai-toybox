import Accelerate
import CoreGraphics
import MediaPipeTasksVision

/// Turns one picture's MediaPipe results into a `SkinMask`: the multiclass segmenter says
/// which pixels are skin, face landmarks say where the eyes, brows and lips are. Shared by the
/// photo provider and the live one, so the preview masks skin the way a saved photo does.
nonisolated enum SkinMaskBuilder {
  /// Blur radius that softens the mask edge, as a fraction of the longest side.
  private static let featherRadius = 0.006
  /// How far past their landmark outline eyes, brows and lips are kept out, as a fraction
  /// of the analysis image's longest side. Wider than the blur by about two pixels, so the
  /// softened edge has fallen to zero by the time it reaches the outline.
  private static let featureMargin = featherRadius + 0.002
  /// Skin confidence at or below this counts as none. The segmenter leaves a few percent
  /// everywhere, and a weight above zero would let the corrector touch the background.
  private static let confidenceFloor: Float = 0.1

  /// The mask for a picture of `width` × `height` that the results were computed on. `nil`
  /// when there is no face. Throws `.renderFailed` when the results don't match the model
  /// contract or Core Graphics can't make the bitmaps.
  static func mask(
    faces: [[NormalizedLandmark]], segmentation: ImageSegmenterResult, width: Int, height: Int
  ) throws -> SkinMask? {
    guard !faces.isEmpty else { return nil }
    guard
      let skin = skinWeights(from: segmentation, width: width, height: height),
      let keep = featureCutout(faces: faces, width: width, height: height),
      let lips = lipWeights(faces: faces, width: width, height: height)
    else {
      throw AppError(.renderFailed)
    }
    let weights = zip(skin, keep).map { UInt8(UInt16($0) * UInt16($1) / 255) }
    guard let mask = featheredImage(weights, width: width, height: height),
      let faceImage = grayImage(skin, width: width, height: height),
      let lipsImage = featheredImage(lips, width: width, height: height)
    else {
      throw AppError(.renderFailed)
    }
    return SkinMask(image: mask, face: faceImage, lips: lipsImage)
  }

  /// Body and face skin confidence added together and lifted off `confidenceFloor`,
  /// one byte per pixel, top row first. `nil` when the segmenter output does not match
  /// the model contract.
  private static func skinWeights(from result: ImageSegmenterResult, width: Int, height: Int)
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
      let weight = max(0, confidence - confidenceFloor) / (1 - confidenceFloor)
      return UInt8(weight * 255 + 0.5)
    }
  }

  /// 255 everywhere except over each face's eyes, brows and lips, which are 0. `nil` when
  /// Core Graphics cannot make the bitmap.
  private static func featureCutout(faces: [[NormalizedLandmark]], width: Int, height: Int)
    -> [UInt8]?
  {
    drawnWeights(on: 255, width: width, height: height) { context in
      context.setFillColor(gray: 0, alpha: 1)
      context.setStrokeColor(gray: 0, alpha: 1)
      // A stroke straddles the outline, so half its width grows the cut-out.
      context.setLineWidth(2 * Self.featureMargin * Double(max(width, height)))
      context.setLineJoin(.round)
      for face in faces {
        for feature in SkinRegion.excludedFeatures {
          let indices = Set(feature.flatMap { [$0.start, $0.end] })
          let outline = convexHull(points(Array(indices), of: face, width: width, height: height))
          guard outline.count >= 3 else { continue }
          context.addLines(between: outline)
          context.closePath()
          context.drawPath(using: .fillStroke)
        }
      }
    }
  }

  /// 255 on each face's lips and 0 elsewhere, the opening between the lips included, so teeth
  /// keep their colour. `nil` when Core Graphics cannot make the bitmap.
  static func lipWeights(faces: [[NormalizedLandmark]], width: Int, height: Int) -> [UInt8]? {
    drawnWeights(on: 0, width: width, height: height) { context in
      context.setFillColor(gray: 1, alpha: 1)
      for face in faces {
        for outline in [SkinRegion.lipsOutline, SkinRegion.mouthOpening] {
          context.addLines(between: points(outline, of: face, width: width, height: height))
          context.closePath()
        }
        context.fillPath(using: .evenOdd)
      }
    }
  }

  /// One byte per pixel, top row first: `background` with `draw`'s shapes on it. `nil` when
  /// Core Graphics cannot make the bitmap.
  private static func drawnWeights(
    on background: UInt8, width: Int, height: Int, draw: (CGContext) -> Void
  ) -> [UInt8]? {
    var weights = [UInt8](repeating: background, count: width * height)
    let drawn = weights.withUnsafeMutableBytes { bytes -> Bool in
      guard let context = grayContext(over: bytes, width: width, height: height) else {
        return false
      }
      draw(context)
      return true
    }
    return drawn ? weights : nil
  }

  /// Where landmarks lie in a bitmap of this size, in the order given. Numbers the face does not
  /// have are left out.
  private static func points(
    _ indices: [Int], of face: [NormalizedLandmark], width: Int, height: Int
  ) -> [CGPoint] {
    // Landmarks run top-down; Core Graphics runs bottom-up.
    indices.filter(face.indices.contains).map { index in
      CGPoint(
        x: Double(face[index].x) * Double(width),
        y: (1 - Double(face[index].y)) * Double(height))
    }
  }

  /// Softens the mask edge with a tent blur and wraps it as a gray image. `nil` when the
  /// blur or the image cannot be made.
  private static func featheredImage(_ weights: [UInt8], width: Int, height: Int) -> CGImage? {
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
    return grayImage(feathered, width: width, height: height)
  }

  /// `nil` when Core Graphics cannot make the image.
  private static func grayImage(_ weights: [UInt8], width: Int, height: Int) -> CGImage? {
    var weights = weights
    return weights.withUnsafeMutableBytes { bytes in
      grayContext(over: bytes, width: width, height: height)?.makeImage()
    }
  }

  /// Draws into `bytes`, one per pixel. `nil` when Core Graphics cannot make the context.
  private static func grayContext(
    over bytes: UnsafeMutableRawBufferPointer, width: Int, height: Int
  ) -> CGContext? {
    CGContext(
      data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8,
      bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
      bitmapInfo: CGImageAlphaInfo.none.rawValue)
  }

  /// Convex hull by Andrew's monotone chain. Landmark contours come as unordered
  /// connections, and a hull gives a closed outline without ordering them.
  private static func convexHull(_ points: [CGPoint]) -> [CGPoint] {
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
