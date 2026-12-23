import simd

/// Gives the faces in a picture a narrower jaw and larger eyes by moving pixels. Works in pixels
/// from the top-left, because fractions of width and height would bend a tilted face.
nonisolated struct FaceWarp {
  /// Grid points along the longer side of the picture. The offsets change slowly, so the GPU can
  /// fill in what lies between.
  private static let gridPoints = 96

  private let faces: [Face]
  private let shape: ClassicRecipe.Shape
  private let size: SIMD2<Double>

  init(faces: [FaceShape], shape: ClassicRecipe.Shape, width: Int, height: Int) {
    let size = SIMD2(Double(width), Double(height))
    self.faces = faces.compactMap { Face($0, size: size) }
    self.shape = shape
    self.size = size
  }

  /// The offsets at points spread evenly over the picture, its edges included, row by row from the
  /// top.
  func grid() -> (columns: Int, rows: Int, offsets: [SIMD2<Float16>]) {
    let spacing = size.max() / Double(Self.gridPoints - 1)
    let columns = max(2, Int((size.x / spacing).rounded()) + 1)
    let rows = max(2, Int((size.y / spacing).rounded()) + 1)
    let steps = size / SIMD2(Double(columns - 1), Double(rows - 1))
    var offsets: [SIMD2<Float16>] = []
    offsets.reserveCapacity(columns * rows)
    for row in 0..<rows {
      for column in 0..<columns {
        let offset = offset(at: SIMD2(Double(column), Double(row)) * steps)
        offsets.append(SIMD2(Float16(offset.x), Float16(offset.y)))
      }
    }
    return (columns, rows, offsets)
  }

  /// How far from `point` in the new picture its colour lies in the old one, in pixels.
  func offset(at point: SIMD2<Double>) -> SIMD2<Double> {
    // Near an edge of the picture the move fades out, since there is nothing beyond to show.
    let room = simd_min(point, size - point)
    return faces.reduce(.zero) { sum, face in
      let offset = jawOffset(at: point, on: face) + eyeOffset(at: point, on: face)
      return sum + offset * simd_clamp(room / (0.3 * face.halfWidth), .zero, .one)
    }
  }

  /// Points away from the middle of the face: what was further out moves in. It grows from the
  /// middle to the edge of the face and from the brows to the jaw, and fades out beside the face
  /// and below the chin.
  private func jawOffset(at point: SIMD2<Double>, on face: Face) -> SIMD2<Double> {
    let fromChin = point - face.chin
    let sideways = dot(fromChin, face.across)
    let height = 1 + dot(fromChin, face.down) / face.eyesToChin  // 0 at the eyes, 1 at the chin.
    let side = sideways < 0 ? face.left : face.right
    // The outline closes at the chin. Following it there would shear what is right below.
    let edge = Face.reach(of: side, down: (min(height, 0.9) - 1) * face.eyesToChin)
    let move =
      shape.jawSlimming * edge * simd_smoothstep(-0.6, 0.8, height)
      * (1 - simd_smoothstep(1, 1.5, height))
    let newEdge = edge - move
    let distance = abs(sideways)
    let share =
      distance < newEdge
      ? (distance / newEdge) * (distance / newEdge)
      : 1 - simd_smoothstep(0, 0.6 * face.halfWidth, distance - newEdge)
    return face.across * (sideways < 0 ? -move : move) * share
  }

  /// Points toward the middle of an eye, up to one eye's width away.
  private func eyeOffset(at point: SIMD2<Double>, on face: Face) -> SIMD2<Double> {
    face.eyes.reduce(.zero) { sum, eye in
      let fromMiddle = point - eye.middle
      let near = max(0, 1 - length_squared(fromMiddle) / (eye.width * eye.width))
      return sum - fromMiddle * shape.eyeGrowth * near * near
    }
  }
}

extension ClassicRecipe {
  /// How this recipe moves the pixels of a picture. `nil` when it changes no shape or there is no
  /// face.
  nonisolated func warp(of mask: SkinMask?, width: Int, height: Int) -> FaceWarp? {
    guard let shape, let faces = mask?.faceShapes, !faces.isEmpty else { return nil }
    return FaceWarp(faces: faces, shape: shape, width: width, height: height)
  }
}

extension FaceWarp {
  /// One face in pixels, with its own directions: `down` runs from the forehead to the chin and
  /// `across` from its left edge to its right one.
  nonisolated private struct Face {
    let chin: SIMD2<Double>
    let down: SIMD2<Double>
    let across: SIMD2<Double>
    let eyesToChin: Double
    let halfWidth: Double
    /// How far the outline reaches out from the middle, and at which place along `down`.
    let left: [(reach: Double, down: Double)]
    let right: [(reach: Double, down: Double)]
    let eyes: [(middle: SIMD2<Double>, width: Double)]

    /// `nil` when the points leave no room for a face, as when it is seen from above.
    init?(_ face: FaceShape, size: SIMD2<Double>) {
      let leftPoints = face.leftOutline.map { $0 * size }
      let rightPoints = face.rightOutline.map { $0 * size }
      let eyes = face.eyes.filter { $0.count >= 2 }.map { eye in
        (
          middle: eye.reduce(.zero, +) / Double(eye.count) * size,
          width: distance(eye[0] * size, eye[1] * size)
        )
      }
      guard let top = leftPoints.first, let chin = leftPoints.last, distance(top, chin) > 0,
        !eyes.isEmpty, !rightPoints.isEmpty
      else { return nil }
      let down = normalize(chin - top)
      let middleOfEyes = eyes.map(\.middle).reduce(.zero, +) / Double(eyes.count)
      let eyesToChin = dot(chin - middleOfEyes, down)
      let across = SIMD2(down.y, -down.x)
      func reaches(_ points: [SIMD2<Double>], toward direction: SIMD2<Double>)
        -> [(reach: Double, down: Double)]
      {
        // On a face turned far away the hidden edge crosses the middle. It then has no reach.
        points.map { (max(0, dot($0 - chin, direction)), dot($0 - chin, down)) }
      }
      left = reaches(leftPoints, toward: -across)
      right = reaches(rightPoints, toward: across)
      halfWidth = ((left.map(\.reach).max() ?? 0) + (right.map(\.reach).max() ?? 0)) / 2
      guard eyesToChin > 0, halfWidth > 0 else { return nil }
      self.chin = chin
      self.down = down
      self.across = across
      self.eyesToChin = eyesToChin
      self.eyes = eyes
    }

    /// How far a side of the outline reaches out at this place along `down`, 0 above the forehead.
    static func reach(of side: [(reach: Double, down: Double)], down: Double) -> Double {
      guard let next = side.firstIndex(where: { $0.down >= down }), next > 0 else { return 0 }
      let (above, below) = (side[next - 1], side[next])
      let share = (down - above.down) / (below.down - above.down)
      return simd_mix(above.reach, below.reach, share)
    }
  }
}
