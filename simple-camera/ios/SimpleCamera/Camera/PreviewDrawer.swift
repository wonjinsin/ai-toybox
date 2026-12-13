import CoreImage
import MetalKit

/// Draws the newest live frame into the preview, filling it the way the saved photo is cropped:
/// scaled to cover, centred, the overflow cut off. Frames arrive upright and mirrored by the
/// camera connection, so they are drawn exactly as delivered.
final class PreviewDrawer: NSObject, MTKViewDelegate {
  /// Filled from the camera's frame queue; read here on every display tick.
  let frames = PreviewFrames()
  /// `nil` when this device has no Metal; the preview then stays empty.
  let device: (any MTLDevice)?
  /// True while compare is held: draw the frame as shot instead of as corrected.
  var showsOriginal = false

  /// `nil` without Metal, like `device`; nothing is drawn then.
  private let commandQueue: (any MTLCommandQueue)?
  /// `nil` without Metal, like `device`; nothing is drawn then.
  private let context: CIContext?
  /// The picture drawn last, so an unchanged one isn't drawn again every tick. `nil` before the
  /// first draw and after a size change.
  private var lastDrawn: CVPixelBuffer?

  override init() {
    device = MTLCreateSystemDefaultDevice()
    commandQueue = device?.makeCommandQueue()
    context = device.map { CIContext(mtlDevice: $0) }
  }

  /// The frame as shot while compare is held, otherwise the frame as corrected.
  func picture(for pair: PreviewFrames.Pair) -> CVPixelBuffer {
    showsOriginal ? pair.original : pair.shown
  }

  func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
    lastDrawn = nil
  }

  func draw(in view: MTKView) {
    guard let pair = frames.newest else { return }
    let picture = picture(for: pair)
    guard picture !== lastDrawn, let drawable = view.currentDrawable,
      let commandBuffer = commandQueue?.makeCommandBuffer()
    else { return }
    draw(picture, into: drawable.texture, commandBuffer: commandBuffer)
    commandBuffer.present(drawable)
    commandBuffer.commit()
    lastDrawn = picture
  }

  /// Encodes `picture` filling all of `target`.
  func draw(
    _ picture: CVPixelBuffer, into target: any MTLTexture, commandBuffer: any MTLCommandBuffer
  ) {
    guard let context else { return }
    let image = CIImage(cvPixelBuffer: picture)
    let bounds = CGRect(x: 0, y: 0, width: target.width, height: target.height)
    let scale = max(bounds.width / image.extent.width, bounds.height / image.extent.height)
    let scaled = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
    let centered = scaled.transformed(
      by: CGAffineTransform(
        translationX: (bounds.width - scaled.extent.width) / 2 - scaled.extent.minX,
        y: (bounds.height - scaled.extent.height) / 2 - scaled.extent.minY))
    // Core Image counts y from the bottom and a Metal texture from the top; without this flip
    // the preview would be upside down.
    let upright = centered.transformed(
      by: CGAffineTransform(scaleX: 1, y: -1).translatedBy(x: 0, y: -bounds.height))
    context.render(
      upright, to: target, commandBuffer: commandBuffer, bounds: bounds,
      colorSpace: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB())
  }
}
