import CoreGraphics
import Foundation
import Metal

/// Runs the classic recipe on the GPU: smoothing, texture, whitening and tone (contrast, then
/// rosiness) where the skin mask is set, sharpening only where it is 0.
nonisolated final class ClassicCorrector: Sendable {
  private let recipe: ClassicRecipe
  /// `nil` when this device has no Metal; `render` then throws `.renderFailed`.
  private let kernels: Kernels?

  init(recipe: ClassicRecipe) {
    self.recipe = recipe
    self.kernels = Kernels()
  }

  @concurrent
  func render(_ photo: CGImage, mask: SkinMask) async throws -> CGImage {
    guard let kernels else { throw AppError(.renderFailed) }
    let width = photo.width
    let height = photo.height
    let pixelCount = width * height
    guard
      let photoBuffer = kernels.device.makeBuffer(
        length: pixelCount * 4, options: .storageModeShared),
      let maskBuffer = kernels.device.makeBuffer(length: pixelCount, options: .storageModeShared),
      let correctedBuffer = kernels.device.makeBuffer(
        length: pixelCount * 4, options: .storageModePrivate),
      let rowMeans = kernels.device.makeBuffer(
        length: pixelCount * MemoryLayout<SIMD4<Float>>.stride, options: .storageModePrivate),
      let photoContext = Self.rgbaContext(drawing: photo, into: photoBuffer),
      Self.drawGray(mask.image, into: maskBuffer, width: width, height: height)
    else {
      throw AppError(.renderFailed)
    }
    try Task.checkCancellation()

    var params = ClassicParams(recipe: recipe, width: width, height: height)
    guard let commandBuffer = kernels.queue.makeCommandBuffer() else {
      throw AppError(.renderFailed)
    }
    let pass = PassEncoder(commandBuffer: commandBuffer, width: width, height: height)
    try pass.run(kernels.horizontal, buffers: [photoBuffer, rowMeans], params: &params)
    try pass.run(
      kernels.correctSkin, buffers: [photoBuffer, rowMeans, maskBuffer, correctedBuffer],
      params: &params)
    try pass.run(
      kernels.sharpenOutsideSkin, buffers: [photoBuffer, maskBuffer, correctedBuffer],
      params: &params)

    // The CGContext reads photoBuffer, so the result is copied back into it.
    guard let copyBack = commandBuffer.makeBlitCommandEncoder() else {
      throw AppError(.renderFailed)
    }
    copyBack.copy(
      from: correctedBuffer, sourceOffset: 0, to: photoBuffer, destinationOffset: 0,
      size: pixelCount * 4)
    copyBack.endEncoding()

    try await Self.run(commandBuffer)
    // The context reads photoBuffer's memory but does not retain the buffer.
    let corrected = withExtendedLifetime(photoBuffer) { photoContext.makeImage() }
    guard let corrected else { throw AppError(.renderFailed) }
    return corrected
  }

  /// A recipe radius (a fraction of the shorter side) in pixels for this photo, at least 1.
  static func pixelRadius(_ fraction: Double, width: Int, height: Int) -> Int {
    max(1, Int((Double(min(width, height)) * fraction).rounded()))
  }

  /// Draws the photo as RGBA8 in its own RGB color space (so Display P3 survives),
  /// falling back to sRGB when that space cannot back an 8-bit bitmap. `nil` when neither can.
  private static func rgbaContext(drawing photo: CGImage, into buffer: any MTLBuffer)
    -> CGContext?
  {
    let srgb = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    let ownSpace = photo.colorSpace.flatMap { $0.model == .rgb ? $0 : nil }
    for space in [ownSpace, srgb].compactMap({ $0 }) {
      guard
        let context = CGContext(
          data: buffer.contents(), width: photo.width, height: photo.height,
          bitsPerComponent: 8, bytesPerRow: photo.width * 4, space: space,
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
      else { continue }
      context.draw(photo, in: CGRect(x: 0, y: 0, width: photo.width, height: photo.height))
      return context
    }
    return nil
  }

  /// Draws the mask stretched to the photo size as one byte per pixel.
  static func drawGray(
    _ image: CGImage, into buffer: any MTLBuffer, width: Int, height: Int
  ) -> Bool {
    guard
      let context = CGContext(
        data: buffer.contents(), width: width, height: height, bitsPerComponent: 8,
        bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
        bitmapInfo: CGImageAlphaInfo.none.rawValue)
    else { return false }
    context.interpolationQuality = .high
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    return true
  }

  private static func run(_ commandBuffer: any MTLCommandBuffer) async throws {
    let _: Void = try await withCheckedThrowingContinuation { continuation in
      commandBuffer.addCompletedHandler { finished in
        if let error = finished.error {
          continuation.resume(throwing: AppError(.renderFailed, causedBy: error))
        } else {
          continuation.resume()
        }
      }
      commandBuffer.commit()
    }
  }
}

extension ClassicCorrector {
  /// Must match `ClassicParams` in ClassicCorrector.metal field for field.
  nonisolated struct ClassicParams {
    var width: UInt32
    var height: UInt32
    var radius: Int32
    var epsilon: Float
    var detailRadius: Int32
    var textureAmount: Float
    var whiteningAmount: Float
    var contrastAmount: Float
    var rosinessAmount: Float
    var sharpenAmount: Float

    /// The recipe for a picture of this size, with its radii turned into pixels.
    init(recipe: ClassicRecipe, width: Int, height: Int) {
      self.width = UInt32(width)
      self.height = UInt32(height)
      radius = Int32(
        ClassicCorrector.pixelRadius(recipe.smoothingRadius, width: width, height: height))
      epsilon = recipe.smoothingEpsilon
      detailRadius = Int32(
        ClassicCorrector.pixelRadius(recipe.detailRadius, width: width, height: height))
      textureAmount = recipe.textureAmount
      whiteningAmount = recipe.whiteningAmount
      contrastAmount = recipe.contrastAmount
      rosinessAmount = recipe.rosinessAmount
      sharpenAmount = recipe.sharpenAmount
    }
  }

  /// Metal state built once; creating pipelines per render would cost milliseconds each time.
  nonisolated struct Kernels: Sendable {
    let device: any MTLDevice
    let queue: any MTLCommandQueue
    let horizontal: any MTLComputePipelineState
    let correctSkin: any MTLComputePipelineState
    let sharpenOutsideSkin: any MTLComputePipelineState
    /// Live frames only: into and out of the packed RGBA layout the passes above read.
    let packFrame: any MTLComputePipelineState
    let unpackFrame: any MTLComputePipelineState

    init?() {
      guard let device = MTLCreateSystemDefaultDevice(),
        let queue = device.makeCommandQueue(),
        let library = try? device.makeDefaultLibrary(bundle: Bundle(for: ClassicCorrector.self)),
        let horizontalFunction = library.makeFunction(name: "smoothHorizontal"),
        let skinFunction = library.makeFunction(name: "correctSkin"),
        let sharpenFunction = library.makeFunction(name: "sharpenOutsideSkin"),
        let packFunction = library.makeFunction(name: "packFrame"),
        let unpackFunction = library.makeFunction(name: "unpackFrame"),
        let horizontal = try? device.makeComputePipelineState(function: horizontalFunction),
        let correctSkin = try? device.makeComputePipelineState(function: skinFunction),
        let sharpenOutsideSkin = try? device.makeComputePipelineState(function: sharpenFunction),
        let packFrame = try? device.makeComputePipelineState(function: packFunction),
        let unpackFrame = try? device.makeComputePipelineState(function: unpackFunction)
      else { return nil }
      self.device = device
      self.queue = queue
      self.horizontal = horizontal
      self.correctSkin = correctSkin
      self.sharpenOutsideSkin = sharpenOutsideSkin
      self.packFrame = packFrame
      self.unpackFrame = unpackFrame
    }
  }

  /// Encodes one compute pass over every pixel. Buffers and textures each bind from index 0 in
  /// order and the params go right after the buffers, matching every kernel in
  /// ClassicCorrector.metal.
  nonisolated struct PassEncoder {
    let commandBuffer: any MTLCommandBuffer
    let width: Int
    let height: Int

    func run(
      _ pipeline: any MTLComputePipelineState, buffers: [any MTLBuffer],
      textures: [any MTLTexture] = [], params: inout ClassicParams
    ) throws {
      guard let encoder = commandBuffer.makeComputeCommandEncoder() else {
        throw AppError(.renderFailed)
      }
      encoder.setComputePipelineState(pipeline)
      for (index, buffer) in buffers.enumerated() {
        encoder.setBuffer(buffer, offset: 0, index: index)
      }
      for (index, texture) in textures.enumerated() {
        encoder.setTexture(texture, index: index)
      }
      encoder.setBytes(
        &params, length: MemoryLayout<ClassicParams>.stride, index: buffers.count)
      let groupWidth = pipeline.threadExecutionWidth
      let groupHeight = max(1, pipeline.maxTotalThreadsPerThreadgroup / groupWidth)
      encoder.dispatchThreadgroups(
        MTLSize(
          width: (width + groupWidth - 1) / groupWidth,
          height: (height + groupHeight - 1) / groupHeight, depth: 1),
        threadsPerThreadgroup: MTLSize(width: groupWidth, height: groupHeight, depth: 1))
      encoder.endEncoding()
    }
  }
}
