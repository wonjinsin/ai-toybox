import Foundation

@testable import SimpleCamera

/// An oval face with two eyes for a picture of `width` × `height`, sizes in pixels. `tilt` turns it
/// in the picture, in radians. `turn` moves the far half of its outline toward the middle and, past
/// 1, over it, as on a head seen from the side.
nonisolated func drawnFace(
  centeredAt x: Double, _ y: Double, faceWidth: Double, tilt: Double = 0, turn: Double = 0,
  width: Int, height: Int
) -> FaceShape {
  /// From face widths, `across` to the right and `down` from the middle, to picture fractions.
  func place(_ across: Double, _ down: Double) -> SIMD2<Double> {
    let (right, below) = (across * faceWidth, down * faceWidth)
    return SIMD2(
      (x + right * cos(tilt) - below * sin(tilt)) / Double(width),
      (y + right * sin(tilt) + below * cos(tilt)) / Double(height))
  }
  func outline(reach: Double) -> [SIMD2<Double>] {
    (0...18).map { step in
      let angle = Double(step) / 18 * .pi
      return place(0.5 * reach * sin(angle), -0.62 * cos(angle))
    }
  }
  func eye(at across: Double) -> [SIMD2<Double>] {
    let (down, half) = (-0.05, 0.1)
    return [
      place(across - half, down), place(across + half, down), place(across, down - 0.03),
      place(across, down + 0.03),
    ]
  }
  return FaceShape(
    leftOutline: outline(reach: -1), rightOutline: outline(reach: 1 - turn),
    eyes: [eye(at: -0.22), eye(at: 0.22 * (1 - turn))])
}
