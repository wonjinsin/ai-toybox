import CoreGraphics
import CoreVideo
import Metal

/// Runs a recipe on live camera frames with the same passes as `ClassicCorrector`,
/// so the preview shows the correction the saved photo gets. Keeps its buffers between frames
/// of one size, so it must be used from one queue at a time.
nonisolated final class ClassicFrameRenderer {
  /// `nil` when this device has no Metal; `render` then throws `.renderFailed`.
  private let kernels: ClassicCorrector.Kernels?
  /// `nil` when Core Video can't share frames with Metal; `render` then throws `.renderFailed`.
  private let textureCache: CVMetalTextureCache?
  /// Buffers for the current frame size. `nil` before the first frame.
  private var buffers: FrameBuffers?

  init() {
    kernels = ClassicCorrector.Kernels()
    var cache: CVMetalTextureCache?
    if let device = kernels?.device {
      CVMetalTextureCacheCreate(kCFAllocatorDefault, nil, device, nil, &cache)
    }
    textureCache = cache
  }

  /// Returns a new frame corrected under `mask`, which is `nil` for a frame without a face or
  /// without an answer.
  /// Waits for the GPU, so a camera that drops late frames skips the ones that arrive meanwhile
  /// instead of queueing them.
  func render(_ frame: CVPixelBuffer, mask: SkinMask?, recipe: ClassicRecipe) throws
    -> CVPixelBuffer
  {
    guard let kernels, let textureCache else { throw AppError(.renderFailed) }
    let width = CVPixelBufferGetWidth(frame)
    let height = CVPixelBufferGetHeight(frame)
    let buffers = try frameBuffers(width: width, height: height, device: kernels.device)
    guard ClassicCorrector.drawGray(mask?.image, into: buffers.mask, width: width, height: height)
    else { throw AppError(.renderFailed) }
    var output: CVPixelBuffer?
    CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, buffers.outputPool, &output)
    guard let output,
      let source = Self.texture(of: frame, in: textureCache),
      let target = Self.texture(of: output, in: textureCache),
      let sourceTexture = CVMetalTextureGetTexture(source),
      let targetTexture = CVMetalTextureGetTexture(target),
      let commandBuffer = kernels.queue.makeCommandBuffer()
    else { throw AppError(.renderFailed) }
    // Same colour space tags as the camera frame, so outside the mask it draws like the original.
    CVBufferPropagateAttachments(frame, output)

    var params = ClassicCorrector.ClassicParams(recipe: recipe, width: width, height: height)
    let pass = ClassicCorrector.PassEncoder(
      commandBuffer: commandBuffer, width: width, height: height)
    try pass.run(
      kernels.packFrame, buffers: [buffers.photo], textures: [sourceTexture], params: &params)
    try pass.run(kernels.horizontal, buffers: [buffers.photo, buffers.rowMeans], params: &params)
    try pass.run(
      kernels.correctSkin,
      buffers: [buffers.photo, buffers.rowMeans, buffers.mask, buffers.corrected],
      params: &params)
    try pass.run(
      kernels.sharpenOutsideSkin, buffers: [buffers.photo, buffers.mask, buffers.corrected],
      params: &params)
    if recipe.tone != nil {
      try kernels.runTone(
        pass, on: buffers.corrected, mask: mask, skinWeight: buffers.mask, params: &params)
    }
    var finished = buffers.corrected
    if let warp = recipe.warp(of: mask, width: width, height: height) {
      // The passes above are done with the packed frame, so its buffer takes the moved pixels.
      finished = buffers.photo
      try kernels.runWarp(pass, from: buffers.corrected, to: finished, by: warp, params: &params)
    }
    try pass.run(
      kernels.unpackFrame, buffers: [finished], textures: [targetTexture], params: &params)
    // The Core Video textures must outlive the GPU work that reads and writes them.
    withExtendedLifetime((source, target)) {
      commandBuffer.commit()
      commandBuffer.waitUntilCompleted()
    }
    if let error = commandBuffer.error { throw AppError(.renderFailed, causedBy: error) }
    return output
  }

  private func frameBuffers(width: Int, height: Int, device: any MTLDevice) throws
    -> FrameBuffers
  {
    if let buffers, buffers.width == width, buffers.height == height { return buffers }
    guard let made = FrameBuffers(width: width, height: height, device: device) else {
      throw AppError(.renderFailed)
    }
    buffers = made
    return made
  }

  /// A Metal view of a BGRA frame that kernels may read and write. `nil` when Core Video
  /// can't make one.
  private static func texture(of frame: CVPixelBuffer, in cache: CVMetalTextureCache)
    -> CVMetalTexture?
  {
    var texture: CVMetalTexture?
    let usage = MTLTextureUsage([.shaderRead, .shaderWrite]).rawValue
    let attributes = [kCVMetalTextureUsage: usage] as CFDictionary
    CVMetalTextureCacheCreateTextureFromImage(
      kCFAllocatorDefault, cache, frame, attributes, .bgra8Unorm,
      CVPixelBufferGetWidth(frame), CVPixelBufferGetHeight(frame), 0, &texture)
    return texture
  }
}

extension ClassicFrameRenderer {
  /// GPU memory for one frame size, made once and reused for every frame of that size.
  nonisolated fileprivate struct FrameBuffers {
    let width: Int
    let height: Int
    let photo: any MTLBuffer
    /// Shared, because the mask is drawn on the CPU.
    let mask: any MTLBuffer
    let corrected: any MTLBuffer
    let rowMeans: any MTLBuffer
    let outputPool: CVPixelBufferPool

    init?(width: Int, height: Int, device: any MTLDevice) {
      let pixelCount = width * height
      var pool: CVPixelBufferPool?
      let pixelAttributes =
        [
          kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA,
          kCVPixelBufferWidthKey: width,
          kCVPixelBufferHeightKey: height,
          kCVPixelBufferMetalCompatibilityKey: true,
          kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
        ] as CFDictionary
      CVPixelBufferPoolCreate(kCFAllocatorDefault, nil, pixelAttributes, &pool)
      guard
        let photo = device.makeBuffer(length: pixelCount * 4, options: .storageModePrivate),
        let mask = device.makeBuffer(length: pixelCount, options: .storageModeShared),
        let corrected = device.makeBuffer(length: pixelCount * 4, options: .storageModePrivate),
        let rowMeans = device.makeBuffer(
          length: pixelCount * MemoryLayout<SIMD4<Float>>.stride, options: .storageModePrivate),
        let pool
      else { return nil }
      self.width = width
      self.height = height
      self.photo = photo
      self.mask = mask
      self.corrected = corrected
      self.rowMeans = rowMeans
      outputPool = pool
    }
  }
}
