#include <metal_stdlib>
using namespace metal;

// Must match `ClassicCorrector.SmoothingParams` field for field.
struct SmoothingParams {
  uint width;
  uint height;
  int radius;
  float epsilon;
};

constant float3 kLumaWeights = float3(0.299, 0.587, 0.114);

// Pass 1: horizontal box means of RGB and of luma squared, so pass 2 can get local variance.
kernel void smoothHorizontal(device const uchar4 *photo [[buffer(0)]],
                             device float4 *rowMeans [[buffer(1)]],
                             constant SmoothingParams &params [[buffer(2)]],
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

// Pass 2: vertical box means, then mean-variance smoothing blended in by the skin mask.
// Flat areas (low variance) move toward the local mean; edges (high variance) stay.
kernel void smoothVerticalAndBlend(device uchar4 *photo [[buffer(0)]],
                                   device const float4 *rowMeans [[buffer(1)]],
                                   device const uchar *mask [[buffer(2)]],
                                   constant SmoothingParams &params [[buffer(3)]],
                                   uint2 gid [[thread_position_in_grid]]) {
  if (gid.x >= params.width || gid.y >= params.height) {
    return;
  }
  uint index = gid.y * params.width + gid.x;
  uchar weight = mask[index];
  if (weight == 0) {
    return;  // Outside skin the source bytes stay exactly as they were.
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
  float3 blended = mix(rgb, smoothed, float(weight) / 255.0);
  // Premultiplied pixels must not exceed their alpha.
  blended = clamp(blended, 0.0, float(source.a) / 255.0);
  photo[index] = uchar4(uchar3(round(blended * 255.0)), source.a);
}
