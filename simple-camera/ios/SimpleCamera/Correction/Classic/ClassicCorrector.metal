#include <metal_stdlib>
using namespace metal;

// Must match `ClassicCorrector.ClassicParams` field for field.
struct ClassicParams {
  uint width;
  uint height;
  int radius;
  float epsilon;
  int detailRadius;
  float textureAmount;
  float whiteningAmount;
  float contrastAmount;
  float rosinessAmount;
  float sharpenAmount;
};

constant float3 kLumaWeights = float3(0.299, 0.587, 0.114);

// Plain box mean over `detailRadius` around a pixel, clamped at the photo edge. The gap
// between a pixel and this mean is the fine detail (pores, grain) that wider smoothing removes.
static float3 fineMean(device const uchar4 *photo, uint2 gid, constant ClassicParams &params) {
  int r = params.detailRadius;
  float3 sum = 0;
  for (int dy = -r; dy <= r; ++dy) {
    for (int dx = -r; dx <= r; ++dx) {
      uint x = uint(clamp(int(gid.x) + dx, 0, int(params.width) - 1));
      uint y = uint(clamp(int(gid.y) + dy, 0, int(params.height) - 1));
      sum += float3(photo[y * params.width + x].rgb) / 255.0;
    }
  }
  float side = float(2 * r + 1);
  return sum / (side * side);
}

// Share of a pixel's own detail that mean-variance smoothing keeps: near 1 on busy detail
// (edges, hair), near 0 on flat skin. `mean` is the local box mean of RGB and of luma squared.
static float smoothingKeep(float4 mean, float epsilon) {
  float meanLuma = dot(mean.rgb, kLumaWeights);
  float variance = max(mean.a - meanLuma * meanLuma, 0.0);
  return variance / (variance + epsilon);
}

// Moves a pixel toward its local mean by the share smoothing does not keep.
static float3 smooth(float3 rgb, float3 mean, float keep) {
  return mean + keep * (rgb - mean);
}

// Lays a share of the original fine detail back over the smoothed colour, in proportion to
// how much smoothing took away (`removed`). Where smoothing left a pixel alone, nothing is
// added, so texture never acts as a sharpener on busy skin.
static float3 addTexture(float3 smoothed, float3 rgb, float3 fine, float removed, float amount) {
  return smoothed + amount * removed * (rgb - fine);
}

// Brightens midtones along a curve that keeps black and white where they are. All channels grow
// by the same factor, because lifting each one toward white on its own washes the colour out.
// The brightest channel sets the factor, so it never clips and shifts the hue.
static float3 whiten(float3 rgb, float amount) {
  return rgb * (1.0 + amount * (1.0 - max3(rgb.r, rgb.g, rgb.b)));
}

// Moves tones away from mid-gray along a curve that keeps black, mid-gray and white where they
// are, so shading comes back. One factor from the brightest channel, as in `whiten`: a curve per
// channel would pull the channels of bright skin together and pale it.
static float3 addContrast(float3 rgb, float amount) {
  float brightest = max3(rgb.r, rgb.g, rgb.b);
  return rgb * (1.0 + amount * (1.0 - brightest) * (2.0 * brightest - 1.0));
}

// Strengthens the red that skin has over its own luma and takes the same luma out of green, so
// skin looks healthier but not brighter. Blue stays, which keeps skin from turning yellow.
static float3 addRosiness(float3 rgb, float amount) {
  float red = amount * max(rgb.r - dot(rgb, kLumaWeights), 0.0);
  return rgb + float3(red, -red * kLumaWeights.r / kLumaWeights.g, 0.0);
}

// Back to 8 bits. Premultiplied pixels must not exceed their alpha.
static uchar4 premultipliedPixel(float3 rgb, uchar alpha) {
  rgb = clamp(rgb, 0.0, float(alpha) / 255.0);
  return uchar4(uchar3(round(rgb * 255.0)), alpha);
}

// Pass 1: horizontal box means of RGB and of luma squared, so pass 2 can get local variance.
kernel void smoothHorizontal(device const uchar4 *photo [[buffer(0)]],
                             device float4 *rowMeans [[buffer(1)]],
                             constant ClassicParams &params [[buffer(2)]],
                             uint2 gid [[thread_position_in_grid]]) {
  if (gid.x >= params.width || gid.y >= params.height) {
    return;
  }
  int lo = max(int(gid.x) - params.radius, 0);
  int hi = min(int(gid.x) + params.radius, int(params.width) - 1);
  device const uchar4 *row = photo + gid.y * params.width;
  float4 sum = 0;
  for (int x = lo; x <= hi; ++x) {
    float3 rgb = float3(row[x].rgb) / 255.0;
    float luma = dot(rgb, kLumaWeights);
    sum += float4(rgb, luma * luma);
  }
  rowMeans[gid.y * params.width + gid.x] = sum / float(hi - lo + 1);
}

// Pass 2: vertical box means, then the skin stages in order (mean-variance smoothing, texture,
// whitening, contrast, rosiness), blended in by the skin mask. Flat areas (low variance) move
// toward the local mean; edges (high variance) stay. Writes to `corrected` so neighbours read
// unchanged.
kernel void correctSkin(device const uchar4 *photo [[buffer(0)]],
                        device const float4 *rowMeans [[buffer(1)]],
                        device const uchar *mask [[buffer(2)]],
                        device uchar4 *corrected [[buffer(3)]],
                        constant ClassicParams &params [[buffer(4)]],
                        uint2 gid [[thread_position_in_grid]]) {
  if (gid.x >= params.width || gid.y >= params.height) {
    return;
  }
  uint index = gid.y * params.width + gid.x;
  uchar weight = mask[index];
  if (weight == 0) {
    corrected[index] = photo[index];  // Outside skin the source bytes stay exactly as they were.
    return;
  }
  int lo = max(int(gid.y) - params.radius, 0);
  int hi = min(int(gid.y) + params.radius, int(params.height) - 1);
  float4 sum = 0;
  for (int y = lo; y <= hi; ++y) {
    sum += rowMeans[uint(y) * params.width + gid.x];
  }
  float4 mean = sum / float(hi - lo + 1);
  float keep = smoothingKeep(mean, params.epsilon);

  uchar4 source = photo[index];
  float3 rgb = float3(source.rgb) / 255.0;
  float3 smoothed = smooth(rgb, mean.rgb, keep);
  float3 textured =
      addTexture(smoothed, rgb, fineMean(photo, gid, params), 1.0 - keep, params.textureAmount);
  float3 whitened = whiten(textured, params.whiteningAmount);
  float3 skin =
      addRosiness(addContrast(whitened, params.contrastAmount), params.rosinessAmount);
  corrected[index] = premultipliedPixel(mix(rgb, skin, float(weight) / 255.0), source.a);
}

// Pass 3: unsharp mask for eyes, brows and hair, only where the mask is exactly 0 (the same
// "outside skin" the skin pass copies through). Any skin weight at all, including the soft
// mask edge, keeps the skin result. Neighbours come from the untouched photo.
kernel void sharpenOutsideSkin(device const uchar4 *photo [[buffer(0)]],
                               device const uchar *mask [[buffer(1)]],
                               device uchar4 *corrected [[buffer(2)]],
                               constant ClassicParams &params [[buffer(3)]],
                               uint2 gid [[thread_position_in_grid]]) {
  if (gid.x >= params.width || gid.y >= params.height) {
    return;
  }
  uint index = gid.y * params.width + gid.x;
  if (mask[index] != 0 || params.sharpenAmount == 0) {
    return;
  }
  uchar4 source = photo[index];
  float3 rgb = float3(source.rgb) / 255.0;
  float3 sharpened = rgb + params.sharpenAmount * (rgb - fineMean(photo, gid, params));
  corrected[index] = premultipliedPixel(sharpened, source.a);
}

// Live frames, before pass 1: copies a camera frame (any 8-bit texture layout) into the packed
// RGBA buffer the passes read, so preview and photo share every pass above.
kernel void packFrame(device uchar4 *photo [[buffer(0)]],
                      constant ClassicParams &params [[buffer(1)]],
                      texture2d<float, access::read> frame [[texture(0)]],
                      uint2 gid [[thread_position_in_grid]]) {
  if (gid.x >= params.width || gid.y >= params.height) {
    return;
  }
  photo[gid.y * params.width + gid.x] = uchar4(round(frame.read(gid) * 255.0));
}

// Live frames, after pass 3: writes the corrected pixels into the frame shown on screen.
kernel void unpackFrame(device const uchar4 *corrected [[buffer(0)]],
                        constant ClassicParams &params [[buffer(1)]],
                        texture2d<float, access::write> output [[texture(0)]],
                        uint2 gid [[thread_position_in_grid]]) {
  if (gid.x >= params.width || gid.y >= params.height) {
    return;
  }
  output.write(float4(corrected[gid.y * params.width + gid.x]) / 255.0, gid);
}
