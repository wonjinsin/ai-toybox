import CoreGraphics
import Foundation
import Metal

/// Runs the classic recipe on the GPU. Smoothing happens only where the skin mask is set.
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

    var params = ClassicParams(
      width: UInt32(width), height: UInt32(height),
      radius: Int32(max(1, (Double(min(width, height)) * recipe.smoothingRadius).rounded())),
      epsilon: recipe.smoothingEpsilon, textureAmount: recipe.textureAmount,
      whitening: recipe.whitening, sharpenAmount: recipe.sharpenAmount)
    guard let commandBuffer = kernels.queue.makeCommandBuffer(),
      let horizontal = commandBuffer.makeComputeCommandEncoder()
    else {
      throw AppError(.renderFailed)
    }
    horizontal.setComputePipelineState(kernels.horizontal)
    horizontal.setBuffer(photoBuffer, offset: 0, index: 0)
    horizontal.setBuffer(rowMeans, offset: 0, index: 1)
    horizontal.setBytes(&params, length: MemoryLayout<ClassicParams>.stride, index: 2)
    Self.dispatch(kernels.horizontal, on: horizontal, width: width, height: height)
    horizontal.endEncoding()

    guard let skin = commandBuffer.makeComputeCommandEncoder() else {
      throw AppError(.renderFailed)
    }
    skin.setComputePipelineState(kernels.skin)
    skin.setBuffer(photoBuffer, offset: 0, index: 0)
    skin.setBuffer(rowMeans, offset: 0, index: 1)
    skin.setBuffer(maskBuffer, offset: 0, index: 2)
    skin.setBytes(&params, length: MemoryLayout<ClassicParams>.stride, index: 3)
    skin.setBuffer(correctedBuffer, offset: 0, index: 4)
    Self.dispatch(kernels.skin, on: skin, width: width, height: height)
    skin.endEncoding()

    guard let sharpen = commandBuffer.makeComputeCommandEncoder() else {
      throw AppError(.renderFailed)
    }
    sharpen.setComputePipelineState(kernels.sharpen)
    sharpen.setBuffer(photoBuffer, offset: 0, index: 0)
    sharpen.setBuffer(maskBuffer, offset: 0, index: 1)
    sharpen.setBytes(&params, length: MemoryLayout<ClassicParams>.stride, index: 2)
    sharpen.setBuffer(correctedBuffer, offset: 0, index: 3)
    Self.dispatch(kernels.sharpen, on: sharpen, width: width, height: height)
    sharpen.endEncoding()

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
  private static func drawGray(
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

  private static func dispatch(
    _ pipeline: any MTLComputePipelineState, on encoder: any MTLComputeCommandEncoder,
    width: Int, height: Int
  ) {
    let groupWidth = pipeline.threadExecutionWidth
    let groupHeight = max(1, pipeline.maxTotalThreadsPerThreadgroup / groupWidth)
    encoder.dispatchThreadgroups(
      MTLSize(
        width: (width + groupWidth - 1) / groupWidth,
        height: (height + groupHeight - 1) / groupHeight, depth: 1),
      threadsPerThreadgroup: MTLSize(width: groupWidth, height: groupHeight, depth: 1))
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
  nonisolated fileprivate struct ClassicParams {
    var width: UInt32
    var height: UInt32
    var radius: Int32
    var epsilon: Float
    var textureAmount: Float
    var whitening: Float
    var sharpenAmount: Float
  }

  /// Metal state built once; creating pipelines per render would cost milliseconds each time.
  nonisolated fileprivate struct Kernels: Sendable {
    let device: any MTLDevice
    let queue: any MTLCommandQueue
    let horizontal: any MTLComputePipelineState
    let skin: any MTLComputePipelineState
    let sharpen: any MTLComputePipelineState

    init?() {
      guard let device = MTLCreateSystemDefaultDevice(),
        let queue = device.makeCommandQueue(),
        let library = try? device.makeDefaultLibrary(bundle: Bundle(for: ClassicCorrector.self)),
        let horizontalFunction = library.makeFunction(name: "smoothHorizontal"),
        let skinFunction = library.makeFunction(name: "correctSkin"),
        let sharpenFunction = library.makeFunction(name: "sharpenOutsideSkin"),
        let horizontal = try? device.makeComputePipelineState(function: horizontalFunction),
        let skin = try? device.makeComputePipelineState(function: skinFunction),
        let sharpen = try? device.makeComputePipelineState(function: sharpenFunction)
      else { return nil }
      self.device = device
      self.queue = queue
      self.horizontal = horizontal
      self.skin = skin
      self.sharpen = sharpen
    }
  }
}
