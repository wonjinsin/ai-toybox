import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import SimpleCamera

/// Not a check: writes this app's classic result for every photo in the local comparison set,
/// using the real models and shader. Runs only through `scripts/export-compare-set.sh`, which
/// sets `COMPARE_SET_DIR`; the simulator can read and write the Mac's disk directly.
struct CompareSetExport {
  nonisolated private static let folder = ProcessInfo.processInfo.environment["COMPARE_SET_DIR"]

  @Test(.enabled(if: folder != nil))
  func writeClassicResults() async throws {
    let root = URL(filePath: try #require(Self.folder))
    let originals = root.appending(path: "originals")
    let output = root.appending(path: "classic")
    try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    let pipeline = CorrectionPipeline(
      skinMaskProvider: MediaPipeSkinMaskProvider(bundle: .main),
      classicCorrector: ClassicCorrector(recipe: .standard))

    let names = try FileManager.default.contentsOfDirectory(atPath: originals.path())
      .filter {
        ["jpg", "jpeg", "heic", "png"].contains(($0 as NSString).pathExtension.lowercased())
      }
    #expect(!names.isEmpty, "no photos in \(originals.path())")
    for name in names.sorted() {
      let photo = try PhotoDecoder.uprightImage(
        from: Data(contentsOf: originals.appending(path: name)))
      let corrected = try await pipeline.apply(.classic, to: photo)
      let target = output.appending(path: (name as NSString).deletingPathExtension + ".jpg")
      try writeJPEG(corrected, to: target)
    }
  }

  private func writeJPEG(_ image: CGImage, to url: URL) throws {
    let destination = try #require(
      CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
    let options = [kCGImageDestinationLossyCompressionQuality: 0.95] as CFDictionary
    CGImageDestinationAddImage(destination, image, options)
    #expect(CGImageDestinationFinalize(destination))
  }
}
