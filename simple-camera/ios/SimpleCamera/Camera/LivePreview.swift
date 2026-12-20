import MetalKit
import SwiftUI

/// The live camera picture with the chosen correction, or as shot while compare is held.
struct LivePreview: UIViewRepresentable {
  let showsOriginal: Bool
  let connect: (PreviewFrames) -> Void

  func makeCoordinator() -> PreviewDrawer {
    PreviewDrawer()
  }

  func makeUIView(context: Context) -> MTKView {
    let drawer = context.coordinator
    let view = MTKView(frame: .zero, device: drawer.device)
    // Core Image writes into the drawable, which a framebuffer-only texture forbids.
    view.framebufferOnly = false
    view.colorPixelFormat = .bgra8Unorm
    view.delegate = drawer
    connect(drawer.frames)
    return view
  }

  func updateUIView(_ view: MTKView, context: Context) {
    context.coordinator.showsOriginal = showsOriginal
  }
}
