import UIKit

/// The camera's method row shows one fixed portrait per method, as shot and corrected, instead of
/// the live picture: redoing the correction for the row would cost the preview time and memory.
enum MethodSample {
  /// `nil` when the app has no sample for `method`.
  static func picture(for method: CorrectionMethod) -> CGImage? {
    // UIKit keeps the loaded picture, so redrawing the row does not read the file again.
    UIImage(named: "method-\(method.rawValue)")?.cgImage
  }
}
