import Accelerate
import CoreGraphics
import MediaPipeTasksVision

/// Turns one picture's MediaPipe results into a `SkinMask`: the multiclass segmenter says
/// which pixels are skin, face landmarks say where the eyes, brows, lips and nose are. Shared by
/// the photo provider and the live one, so the preview masks skin the way a saved photo does.
nonisolated enum SkinMaskBuilder {
  /// Blur radius that softens the mask edge, as a fraction of the longest side.
  private static let featherRadius = 0.006
  /// How far past their landmark outline smoothing leaves out eyes, brows and lips, as a fraction
  /// of the analysis image's longest side. Wider than the blur by about two pixels, so the
  /// softened edge has fallen to zero by the time it reaches the outline.
  private static let featureMargin = featherRadius + 0.002
  /// Skin confidence at or below this counts as none. The segmenter leaves a few percent
  /// everywhere, and a weight above zero would let the corrector touch the background.
  private static let confidenceFloor: Float = 0.1
  /// How far past their outline eyes and brows are left out of the light, the blur that then makes
  /// the light fade toward them, and the sizes and blur of the nose highlight. All are fractions of
  /// a face's longer side, and the blurs go by the largest face.
  private static let lightMargin = 0.022
  private static let lightFadeRadius = 0.13
  private static let noseBridgeWidth = 0.033
  private static let noseTipRadius = 0.028
  private static let noseFeatherRadius = 0.03
  /// Weight of the highlight on the bridge. The tip shines most and has 1.
  private static let noseBridgeWeight = 0.5

  /// The mask for a picture of `width` × `height` that the results were computed on. `nil`
  /// when there is no face. Throws `.renderFailed` when the results don't match the model
  /// contract or Core Graphics can't make the bitmaps.
  static func mask(
    faces: [[NormalizedLandmark]], segmentation: ImageSegmenterResult, width: Int, height: Int
  ) throws -> SkinMask? {
    guard !faces.isEmpty else { return nil }
    let pictureSide = Double(max(width, height))
    let faceSides = faces.map { longerSide(of: $0, width: width, height: height) }
    guard
      let skin = skinWeights(from: segmentation, width: width, height: height),
      let withoutFeatures = cutout(
        SkinRegion.excludedFeatures, margins: faces.map { _ in featureMargin * pictureSide },
        faces: faces, width: width, height: height),
      let withoutEyes = cutout(
        SkinRegion.eyesAndBrows, margins: faceSides.map { lightMargin * $0 },
        faces: faces, width: width, height: height),
      let lips = lipWeights(faces: faces, width: width, height: height),
      let nose = noseWeights(faces: faces, width: width, height: height)
    else {
      throw AppError(.renderFailed)
    }
    let feather = featherRadius * pictureSide
    // One blur serves every face in the picture, so the largest one sets it.
    let largestFace = faceSides.max() ?? 0
    guard
      let smoothing = feathered(
        product(skin, withoutFeatures), radius: feather, width: width, height: height),
      let light = feathered(
        withoutEyes, radius: lightFadeRadius * largestFace, width: width, height: height),
      let softLips = feathered(lips, radius: feather, width: width, height: height),
      let highlight = feathered(
        nose, radius: noseFeatherRadius * largestFace, width: width, height: height),
      let image = grayImage(smoothing, width: width, height: height),
      // Kept on skin after the blur, or a glow would spill onto what is behind the face.
      let faceImage = grayImage(product(skin, light), width: width, height: height),
      let lipsImage = grayImage(softLips, width: width, height: height),
      let noseImage = grayImage(product(skin, highlight), width: width, height: height)
    else {
      throw AppError(.renderFailed)
    }
    return SkinMask(
      image: image, face: faceImage, lips: lipsImage, nose: noseImage,
      faceShapes: faces.map(shape(of:)))
  }

  private static func shape(of face: [NormalizedLandmark]) -> FaceShape {
    func points(_ indices: [Int]) -> [SIMD2<Double>] {
      indices.filter(face.indices.contains).map { SIMD2(Double(face[$0].x), Double(face[$0].y)) }
    }
    return FaceShape(
      leftOutline: points(SkinRegion.leftOutline), rightOutline: points(SkinRegion.rightOutline),
      eyes: SkinRegion.eyes.map(points))
  }

  private static func product(_ weights: [UInt8], _ others: [UInt8]) -> [UInt8] {
    zip(weights, others).map { UInt8(UInt16($0) * UInt16($1) / 255) }
  }

  /// The longer side of the box around a face's landmarks, in pixels.
  private static func longerSide(of face: [NormalizedLandmark], width: Int, height: Int) -> Double {
    let (xs, ys) = (face.map(\.x), face.map(\.y))
    guard let left = xs.min(), let right = xs.max(), let top = ys.min(), let bottom = ys.max()
    else { return 0 }
    return max(Double(right - left) * Double(width), Double(bottom - top) * Double(height))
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

  /// 255 everywhere except over these features of each face, which are 0 up to that face's margin
  /// past their outline, in pixels. `nil` when Core Graphics cannot make the bitmap.
  private static func cutout(
    _ features: [[Connection]], margins: [Double], faces: [[NormalizedLandmark]], width: Int,
    height: Int
  ) -> [UInt8]? {
    drawnWeights(on: 255, width: width, height: height) { context in
      context.setFillColor(gray: 0, alpha: 1)
      context.setStrokeColor(gray: 0, alpha: 1)
      context.setLineJoin(.round)
      for (face, margin) in zip(faces, margins) {
        // A stroke straddles the outline, so half its width grows the cut-out.
        context.setLineWidth(2 * margin)
        for feature in features {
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

  /// A line down the bridge of each nose and a brighter dot on its tip, 0 elsewhere. `nil` when
  /// Core Graphics cannot make the bitmap.
  private static func noseWeights(faces: [[NormalizedLandmark]], width: Int, height: Int)
    -> [UInt8]?
  {
    drawnWeights(on: 0, width: width, height: height) { context in
      context.setStrokeColor(gray: noseBridgeWeight, alpha: 1)
      context.setFillColor(gray: 1, alpha: 1)
      context.setLineCap(.round)
      context.setLineJoin(.round)
      for face in faces {
        let side = longerSide(of: face, width: width, height: height)
        context.setLineWidth(noseBridgeWidth * side)
        context.addLines(
          between: points(SkinRegion.noseBridge, of: face, width: width, height: height))
        context.strokePath()
        let radius = noseTipRadius * side
        for tip in points([SkinRegion.noseTip], of: face, width: width, height: height) {
          context.fillEllipse(
            in: CGRect(
              x: tip.x - radius, y: tip.y - radius, width: 2 * radius, height: 2 * radius))
        }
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

  /// Softens the edges with a tent blur `radius` pixels wide on each side. `nil` when the blur
  /// fails.
  private static func feathered(
    _ weights: [UInt8], radius: Double, width: Int, height: Int
  ) -> [UInt8]? {
    let radius = max(1, Int(radius.rounded()))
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
    return status == kvImageNoError ? feathered : nil
  }

  /// `nil` when Core Graphics cannot make the image.
  private static func grayImage(_ weights: [UInt8], width: Int, height: Int) -> CGImage? {
    var weights = weights
    return weights.withUnsafeMutableBytes { bytes in
      grayContext(over: bytes, width: width, height: height)?.makeImage()
    }
  }

  /// A gray bitmap over `bytes`, one per pixel. `nil` when Core Graphics cannot make it.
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
