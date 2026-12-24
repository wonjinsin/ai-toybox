import CoreGraphics
import Foundation
import Metal

/// Runs a recipe on the GPU: smoothing, shading, texture, whitening and rosiness where
/// the skin mask is set, sharpening only where it is 0, then the recipe's tone everywhere, its
/// highlight on noses and its shape on faces.
nonisolated final class ClassicCorrector: Sendable {
  /// `nil` when this device has no Metal; `render` then throws `.renderFailed`.
  private let kernels: Kernels?

  init() {
    kernels = Kernels()
  }

  /// `mask` is `nil` for a photo without a face.
  @concurrent
  func render(_ photo: CGImage, mask: SkinMask?, recipe: ClassicRecipe) async throws -> CGImage {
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
      Self.drawGray(mask?.image, into: maskBuffer, width: width, height: height)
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
    try kernels.runTone(
      pass, on: correctedBuffer, mask: mask, skinWeight: maskBuffer, params: &params)

    // The CGContext reads photoBuffer, so the result has to end up there.
    if let warp = recipe.warp(of: mask, width: width, height: height) {
      try kernels.runWarp(
        pass, from: correctedBuffer, to: photoBuffer, by: warp, params: &params)
    } else {
      guard let copyBack = commandBuffer.makeBlitCommandEncoder() else {
        throw AppError(.renderFailed)
      }
      copyBack.copy(
        from: correctedBuffer, sourceOffset: 0, to: photoBuffer, destinationOffset: 0,
        size: pixelCount * 4)
      copyBack.endEncoding()
    }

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

  /// Draws the mask stretched to the photo size as one byte per pixel, all 0 without an image.
  static func drawGray(
    _ image: CGImage?, into buffer: any MTLBuffer, width: Int, height: Int
  ) -> Bool {
    guard let image else {
      memset(buffer.contents(), 0, width * height)
      return true
    }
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
    var shadingAmount: Float
    var whiteningAmount: Float
    var rosinessAmount: Float
    var sharpenAmount: Float
    var shadowLift: Float
    var faceLight: Float
    var contour: Float
    var contourRadius: Int32
    var coolness: Float
    var lipDepth: Float
    var noseLight: Float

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
      shadingAmount = recipe.shadingAmount
      whiteningAmount = recipe.whiteningAmount
      rosinessAmount = recipe.rosinessAmount
      sharpenAmount = recipe.sharpenAmount
      shadowLift = recipe.tone?.shadowLift ?? 0
      faceLight = recipe.tone?.faceLight ?? 0
      contour = recipe.tone?.contour ?? 0
      contourRadius = Int32(
        ClassicCorrector.pixelRadius(recipe.tone?.contourRadius ?? 0, width: width, height: height))
      coolness = recipe.tone?.coolness ?? 0
      lipDepth = recipe.tone?.lipDepth ?? 0
      noseLight = recipe.noseLight
    }
  }

  /// Metal state built once; creating pipelines per render would cost milliseconds each time.
  nonisolated struct Kernels: Sendable {
    let device: any MTLDevice
    let queue: any MTLCommandQueue
    let horizontal: any MTLComputePipelineState
    let correctSkin: any MTLComputePipelineState
    let sharpenOutsideSkin: any MTLComputePipelineState
    let averageNearbySkin: any MTLComputePipelineState
    let applyTone: any MTLComputePipelineState
    let movePixels: any MTLComputePipelineState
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
        let nearbyFunction = library.makeFunction(name: "averageNearbySkin"),
        let toneFunction = library.makeFunction(name: "applyTone"),
        let moveFunction = library.makeFunction(name: "movePixels"),
        let packFunction = library.makeFunction(name: "packFrame"),
        let unpackFunction = library.makeFunction(name: "unpackFrame"),
        let horizontal = try? device.makeComputePipelineState(function: horizontalFunction),
        let correctSkin = try? device.makeComputePipelineState(function: skinFunction),
        let sharpenOutsideSkin = try? device.makeComputePipelineState(function: sharpenFunction),
        let averageNearbySkin = try? device.makeComputePipelineState(function: nearbyFunction),
        let applyTone = try? device.makeComputePipelineState(function: toneFunction),
        let movePixels = try? device.makeComputePipelineState(function: moveFunction),
        let packFrame = try? device.makeComputePipelineState(function: packFunction),
        let unpackFrame = try? device.makeComputePipelineState(function: unpackFunction)
      else { return nil }
      self.device = device
      self.queue = queue
      self.horizontal = horizontal
      self.correctSkin = correctSkin
      self.sharpenOutsideSkin = sharpenOutsideSkin
      self.averageNearbySkin = averageNearbySkin
      self.applyTone = applyTone
      self.movePixels = movePixels
      self.packFrame = packFrame
      self.unpackFrame = unpackFrame
    }

    /// Encodes the passes for a recipe's tone and nose highlight after the skin passes wrote
    /// `corrected`. `skinWeight` is `mask` drawn at the picture's size. The weights of the face,
    /// lips and nose stay at their own size, since the GPU stretches them.
    func runTone(
      _ pass: PassEncoder, on corrected: any MTLBuffer, mask: SkinMask?,
      skinWeight: any MTLBuffer, params: inout ClassicParams
    ) throws {
      // Only `contour` reads the skin nearby. Without it the radius is unset, and the grid would
      // be as fine as the picture.
      let nearby =
        params.contour == 0
        ? try weightTexture(of: nil)
        : try nearbySkin(pass, in: corrected, skinWeight: skinWeight, params: &params)
      try pass.run(
        applyTone, buffers: [corrected, skinWeight],
        textures: [
          weightTexture(of: mask?.face), weightTexture(of: mask?.lips),
          weightTexture(of: mask?.nose), nearby,
        ],
        params: &params)
    }

    /// Encodes the pass that writes how bright the skin around each cell of a coarse grid is.
    private func nearbySkin(
      _ pass: PassEncoder, in corrected: any MTLBuffer, skinWeight: any MTLBuffer,
      params: inout ClassicParams
    ) throws -> any MTLTexture {
      // Cells a third of the radius apart are close enough to blend without steps.
      let cell = max(1, Int(params.contourRadius) / 3)
      let grid = PassEncoder(
        commandBuffer: pass.commandBuffer, width: (pass.width + cell - 1) / cell,
        height: (pass.height + cell - 1) / cell)
      let descriptor = MTLTextureDescriptor.texture2DDescriptor(
        pixelFormat: .rg16Float, width: grid.width, height: grid.height, mipmapped: false)
      descriptor.usage = [.shaderRead, .shaderWrite]
      descriptor.storageMode = .private
      guard let nearby = device.makeTexture(descriptor: descriptor) else {
        throw AppError(.renderFailed)
      }
      try grid.run(
        averageNearbySkin, buffers: [corrected, skinWeight], textures: [nearby], params: &params)
      return nearby
    }

    /// Encodes the pass that writes the pixels of `corrected` to `moved` where `warp` puts them.
    func runWarp(
      _ pass: PassEncoder, from corrected: any MTLBuffer, to moved: any MTLBuffer,
      by warp: FaceWarp, params: inout ClassicParams
    ) throws {
      let grid = warp.grid()
      let descriptor = MTLTextureDescriptor.texture2DDescriptor(
        pixelFormat: .rg16Float, width: grid.columns, height: grid.rows, mipmapped: false)
      guard let offsets = device.makeTexture(descriptor: descriptor) else {
        throw AppError(.renderFailed)
      }
      grid.offsets.withUnsafeBytes { bytes in
        guard let start = bytes.baseAddress else { return }
        offsets.replace(
          region: MTLRegionMake2D(0, 0, grid.columns, grid.rows), mipmapLevel: 0,
          withBytes: start, bytesPerRow: grid.columns * MemoryLayout<SIMD2<Float16>>.stride)
      }
      try pass.run(
        movePixels, buffers: [corrected, moved], textures: [offsets], params: &params)
    }

    /// One byte per pixel of a gray image; a single 0 without one.
    private func weightTexture(of image: CGImage?) throws -> any MTLTexture {
      let width = image?.width ?? 1
      let height = image?.height ?? 1
      let descriptor = MTLTextureDescriptor.texture2DDescriptor(
        pixelFormat: .r8Unorm, width: width, height: height, mipmapped: false)
      guard let bytes = device.makeBuffer(length: width * height, options: .storageModeShared),
        ClassicCorrector.drawGray(image, into: bytes, width: width, height: height),
        let texture = device.makeTexture(descriptor: descriptor)
      else { throw AppError(.renderFailed) }
      texture.replace(
        region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0,
        withBytes: bytes.contents(), bytesPerRow: width)
      return texture
    }
  }

  /// Encodes one compute pass over `width` × `height` pixels or grid cells. Buffers and textures
  /// each bind from index 0 in order and the params go right after the buffers, matching every
  /// kernel in ClassicCorrector.metal.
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
