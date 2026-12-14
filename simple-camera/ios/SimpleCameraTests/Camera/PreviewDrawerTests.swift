import CoreGraphics
import Metal
import QuartzCore
import Testing

@testable import SimpleCamera

struct PreviewDrawerTests {
  /// Frames come in already upright and mirrored by the camera connection, so the preview
  /// must draw them as they are: no flip, no mirror, filled and centred like the 3:4 crop.
  /// The target is a Metal layer drawable, what `MTKView` draws into: Core Image writes it in
  /// the opposite vertical order from a pixel-buffer texture.
  @Test func frameFillsThePreviewAsDelivered() throws {
    // 20×20 frame, white 5×5 in its top-left. Into 30×40 it scales ×2 and loses 5 columns
    // each side, so the white lands at x 0..<5, y 0..<10.
    let frame = try bgraPixelBuffer(of: imageMarkedTopLeft(side: 20, marker: 5))
    let drawer = PreviewDrawer()
    let device = try #require(drawer.device)
    let queue = try #require(device.makeCommandQueue())
    let drawable = try layerDrawable(width: 30, height: 40, device: device)
    let commandBuffer = try #require(queue.makeCommandBuffer())

    drawer.draw(frame, into: drawable.texture, commandBuffer: commandBuffer)
    commandBuffer.commit()
    commandBuffer.waitUntilCompleted()

    let red = try redChannel(of: drawable.texture, queue: queue)
    let white: UInt8 = 200
    #expect(red(2, 2) > white)  // top-left
    #expect(red(2, 36) < white)  // bottom-left: a vertical flip would put it here
    #expect(red(27, 2) < white)  // top-right: a mirror would put it here
  }

  @Test func heldCompareDrawsTheFrameAsShot() throws {
    let original = try bgraPixelBuffer(of: solidImage(width: 4, height: 4, gray: 0.2))
    let corrected = try bgraPixelBuffer(of: solidImage(width: 4, height: 4, gray: 0.8))
    let pair = PreviewFrames.Pair(original: original, shown: corrected)
    let drawer = PreviewDrawer()
    #expect(drawer.picture(for: pair) === corrected)

    drawer.showsOriginal = true

    #expect(drawer.picture(for: pair) === original)
  }

  /// A drawable from a Metal layer, the kind of target `MTKView` hands the drawer.
  private func layerDrawable(width: Int, height: Int, device: any MTLDevice) throws
    -> any CAMetalDrawable
  {
    let layer = CAMetalLayer()
    layer.device = device
    layer.pixelFormat = .bgra8Unorm
    layer.framebufferOnly = false
    layer.drawableSize = CGSize(width: width, height: height)
    return try #require(layer.nextDrawable())
  }

  /// Red channel of a BGRA texture at (x, y), row 0 at the top. Copied through a shared texture
  /// first, because a drawable's storage isn't promised to be readable from the CPU.
  private func redChannel(of texture: any MTLTexture, queue: any MTLCommandQueue) throws
    -> (Int, Int) -> UInt8
  {
    let descriptor = MTLTextureDescriptor.texture2DDescriptor(
      pixelFormat: .bgra8Unorm, width: texture.width, height: texture.height, mipmapped: false)
    descriptor.storageMode = .shared
    let readable = try #require(queue.device.makeTexture(descriptor: descriptor))
    let commandBuffer = try #require(queue.makeCommandBuffer())
    let blit = try #require(commandBuffer.makeBlitCommandEncoder())
    blit.copy(from: texture, to: readable)
    blit.endEncoding()
    commandBuffer.commit()
    commandBuffer.waitUntilCompleted()
    let width = texture.width
    var bytes = [UInt8](repeating: 0, count: width * texture.height * 4)
    readable.getBytes(
      &bytes, bytesPerRow: width * 4,
      from: MTLRegionMake2D(0, 0, width, texture.height), mipmapLevel: 0)
    return { x, y in bytes[(y * width + x) * 4 + 2] }
  }

  /// Mid-gray square with a white `marker`-sized block in the top-left corner.
  private func imageMarkedTopLeft(side: Int, marker: Int) throws -> CGImage {
    let context = try #require(
      CGContext(
        data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.setFillColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: side, height: side))
    context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
    // Core Graphics puts y = 0 at the bottom.
    context.fill(CGRect(x: 0, y: side - marker, width: marker, height: marker))
    return try #require(context.makeImage())
  }
}
