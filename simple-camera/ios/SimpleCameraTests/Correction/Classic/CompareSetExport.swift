import CoreGraphics
import Foundation
import Testing

@testable import SimpleCamera

/// Not a check: writes this app's result of every method for every photo in the local comparison
/// set, one folder per method, using the real models and shader. Runs only through
/// `scripts/export-compare-set.sh`, which sets `COMPARE_SET_DIR`; the simulator can read and
/// write the Mac's disk directly.
struct CompareSetExport {
  nonisolated private static let folder = ProcessInfo.processInfo.environment["COMPARE_SET_DIR"]

  @Test(.enabled(if: folder != nil))
  func writeEveryMethodsResults() async throws {
    let root = URL(filePath: try #require(Self.folder))
    let originals = root.appending(path: "originals")
    let pipeline = CorrectionPipeline(
      skinMaskProvider: MediaPipeSkinMaskProvider(bundle: .main),
      classicCorrector: ClassicCorrector())

    let names = try FileManager.default.contentsOfDirectory(atPath: originals.path())
      .filter {
        ["jpg", "jpeg", "heic", "png"].contains(($0 as NSString).pathExtension.lowercased())
      }
    #expect(!names.isEmpty, "no photos in \(originals.path())")
    for name in names.sorted() {
      let photo = try PhotoDecoder.uprightImage(
        from: Data(contentsOf: originals.appending(path: name)))
      for method in CorrectionMethod.allCases where method.recipe != nil {
        let output = root.appending(path: method.rawValue)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let corrected = try await pipeline.apply(method, to: photo)
        let target = output.appending(path: (name as NSString).deletingPathExtension + ".jpg")
        try jpegData(of: corrected, orientation: .up).write(to: target)
      }
    }
  }
}
