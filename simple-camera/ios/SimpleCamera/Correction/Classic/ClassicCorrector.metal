#include <metal_stdlib>
using namespace metal;

// Must match `ClassicCorrector.ClassicParams` field for field.
struct ClassicParams {
  uint width;
  uint height;
  int radius;
  float epsilon;
  float textureAmount;
  float whitening;
  float sharpenAmount;
};

constant float3 kLumaWeights = float3(0.299, 0.587, 0.114);

// Plain 3×3 mean around a pixel, clamped at the photo edge. The gap between a pixel and this
// mean is the fine detail (pores, grain) that wider smoothing removes.
static float3 fineMean(device const uchar4 *photo, uint2 gid, constant ClassicParams &params) {
  float3 sum = 0;
  for (int dy = -1; dy <= 1; ++dy) {
    for (int dx = -1; dx <= 1; ++dx) {
      uint x = uint(clamp(int(gid.x) + dx, 0, int(params.width) - 1));
      uint y = uint(clamp(int(gid.y) + dy, 0, int(params.height) - 1));
      sum += float3(photo[y * params.width + x].rgb) / 255.0;
    }
  }
  return sum / 9.0;
}

// Lays a share of the original fine detail back over the smoothed colour.
static float3 addTexture(float3 smoothed, float3 rgb, float3 fine, float amount) {
  return smoothed + amount * (rgb - fine);
}

// Lifts midtones toward white along a curve that keeps 0 and 1 where they are, so
// whitening never clips highlights.
static float3 whiten(float3 rgb, float amount) {
  return rgb + amount * rgb * (1.0 - rgb);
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

// Pass 2: vertical box means, then the skin stages in order (mean-variance smoothing,
// texture, whitening), blended in by the skin mask. Flat areas (low variance) move toward the
// local mean; edges (high variance) stay. Writes to `corrected` so neighbours read unchanged.
kernel void correctSkin(device const uchar4 *photo [[buffer(0)]],
                        device const float4 *rowMeans [[buffer(1)]],
                        device const uchar *mask [[buffer(2)]],
                        constant ClassicParams &params [[buffer(3)]],
                        device uchar4 *corrected [[buffer(4)]],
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
  float meanLuma = dot(mean.rgb, kLumaWeights);
  float variance = max(mean.a - meanLuma * meanLuma, 0.0);
  float keep = variance / (variance + params.epsilon);

  uchar4 source = photo[index];
  float3 rgb = float3(source.rgb) / 255.0;
  float3 smoothed = mean.rgb + keep * (rgb - mean.rgb);
  float3 textured = addTexture(smoothed, rgb, fineMean(photo, gid, params), params.textureAmount);
  float3 skin = whiten(textured, params.whitening);
  float3 blended = mix(rgb, skin, float(weight) / 255.0);
  // Premultiplied pixels must not exceed their alpha.
  blended = clamp(blended, 0.0, float(source.a) / 255.0);
  corrected[index] = uchar4(uchar3(round(blended * 255.0)), source.a);
}

// Pass 3: unsharp mask for eyes, brows and hair, faded out where the mask says skin.
// Neighbours come from the untouched photo, so every pixel sharpens against the same input.
// Adding the sharpening change times (1 - weight) to the skin result equals
// mix(sharpened, skin, weight), because the skin result is already mix(rgb, skin, weight).
kernel void sharpenOutsideSkin(device const uchar4 *photo [[buffer(0)]],
                               device const uchar *mask [[buffer(1)]],
                               constant ClassicParams &params [[buffer(2)]],
                               device uchar4 *corrected [[buffer(3)]],
                               uint2 gid [[thread_position_in_grid]]) {
  if (gid.x >= params.width || gid.y >= params.height) {
    return;
  }
  uint index = gid.y * params.width + gid.x;
  uchar weight = mask[index];
  if (weight == 255 || params.sharpenAmount == 0) {
    return;  // Full skin keeps the skin result untouched.
  }
  uchar4 source = photo[index];
  float3 rgb = float3(source.rgb) / 255.0;
  float3 sharpenChange = params.sharpenAmount * (rgb - fineMean(photo, gid, params));
  float3 skin = float3(corrected[index].rgb) / 255.0;
  float3 blended = skin + (1.0 - float(weight) / 255.0) * sharpenChange;
  // Premultiplied pixels must not exceed their alpha.
  blended = clamp(blended, 0.0, float(source.a) / 255.0);
  corrected[index] = uchar4(uchar3(round(blended * 255.0)), source.a);
}
