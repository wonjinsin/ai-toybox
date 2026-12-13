import CoreGraphics

@testable import SimpleCamera

/// Stands in for MediaPipe: hands back a fixed mask (or error) and records each photo's size.
actor RecordingSkinMaskProvider: SkinMaskProvider {
  private let mask: SkinMask?
  private let error: (any Error)?
  private(set) var requestedSizes: [CGSize] = []
  var requests: Int { requestedSizes.count }

  init(mask: SkinMask?, failingWith error: (any Error)? = nil) {
    self.mask = mask
    self.error = error
  }

  func skinMask(for photo: CGImage) async throws -> SkinMask? {
    requestedSizes.append(CGSize(width: photo.width, height: photo.height))
    if let error { throw error }
    return mask
  }
}
