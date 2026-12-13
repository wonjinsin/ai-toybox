import CoreGraphics
import CoreVideo
import Metal
import Testing

@testable import SimpleCamera

struct PreviewDrawerTests {
  /// Frames come in already upright and mirrored by the camera connection, so the preview
  /// must draw them as they are: no flip, no mirror, filled and centred like the 3:4 crop.
  @Test func frameFillsThePreviewAsDelivered() throws {
    // 20×20 frame, white 5×5 in its top-left. Into 30×40 it scales ×2 and loses 5 columns
    // each side, so the white lands at x 0..<5, y 0..<10.
    let frame = try bgraPixelBuffer(of: imageMarkedTopLeft(side: 20, marker: 5))
    let target = try bgraPixelBuffer(of: solidImage(width: 30, height: 40, gray: 0))
    let drawer = PreviewDrawer()
    let device = try #require(drawer.device)
    let commandBuffer = try #require(device.makeCommandQueue()?.makeCommandBuffer())
    let texture = try #require(writableTexture(of: target, device: device))
    let metalTexture = try #require(CVMetalTextureGetTexture(texture))

    drawer.draw(frame, into: metalTexture, commandBuffer: commandBuffer)
    commandBuffer.commit()
    commandBuffer.waitUntilCompleted()

    let pixels = rgbaPixels(of: target)
    let red = { (x: Int, y: Int) in pixels[(y * 30 + x) * 4] }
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

  private func writableTexture(of buffer: CVPixelBuffer, device: any MTLDevice) -> CVMetalTexture? {
    var cache: CVMetalTextureCache?
    CVMetalTextureCacheCreate(kCFAllocatorDefault, nil, device, nil, &cache)
    guard let cache else { return nil }
    var texture: CVMetalTexture?
    let usage = MTLTextureUsage([.shaderRead, .shaderWrite, .renderTarget]).rawValue
    CVMetalTextureCacheCreateTextureFromImage(
      kCFAllocatorDefault, cache, buffer, [kCVMetalTextureUsage: usage] as CFDictionary,
      .bgra8Unorm, CVPixelBufferGetWidth(buffer), CVPixelBufferGetHeight(buffer), 0, &texture)
    return texture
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
