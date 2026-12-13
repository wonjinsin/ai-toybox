import AVFoundation
import SwiftUI

/// The live camera picture. It fills its frame the way the saved photo will be cropped.
struct CameraPreview: UIViewRepresentable {
  let connect: (AVCaptureVideoPreviewLayer) -> Void

  func makeUIView(context: Context) -> LayerView {
    let view = LayerView()
    if let layer = view.layer as? AVCaptureVideoPreviewLayer {
      layer.videoGravity = .resizeAspectFill
      connect(layer)
    }
    return view
  }

  func updateUIView(_ view: LayerView, context: Context) {}

  /// A view backed by the preview layer, so the layer always matches the view's size.
  final class LayerView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
  }
}
