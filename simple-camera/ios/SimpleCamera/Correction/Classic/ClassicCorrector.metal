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
  float shadingAmount;
  float whiteningAmount;
  float rosinessAmount;
  float sharpenAmount;
  float shadowLift;
  float faceLight;
  float contour;
  int contourRadius;
  float coolness;
  float lipDepth;
  float noseLight;
};

constant float3 kLumaWeights = float3(0.299, 0.587, 0.114);
// The mean of nearby skin comes from this many samples on each side of a grid cell, both ways.
constant int kContourSamples = 6;
// Most that a pixel may differ from nearby skin and still get all of its shade back, as a share
// of that brightness. Without it nostrils come out too dark.
constant float kContourLimit = 0.2;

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

// Lays a share of the light and shade wider than the fine detail back, again in proportion to
// what smoothing took away. The same light goes to every channel, so the shape of a nose returns
// and a red blotch does not.
static float3 addShading(float3 smoothed, float3 mean, float3 fine, float removed, float amount) {
  return smoothed + amount * removed * dot(fine - mean, kLumaWeights);
}

// Brightens skin, light parts more than shaded ones, so a face does not look flat. Toward white
// the effect fades out, so highlights stay apart instead of clipping, at the cost of some shading
// on very bright skin. All channels grow by one factor: lifting each on its own pulls them
// together and pales the colour. Amounts up to 1 never clip.
static float3 whiten(float3 rgb, float amount) {
  float luma = dot(rgb, kLumaWeights);
  float headroom = 1.0 - max3(rgb.r, rgb.g, rgb.b);
  return rgb * (1.0 + amount * luma * luma * luma * headroom);
}

// Strengthens the red that skin has over its own luma and takes the same luma out of green, so
// skin looks healthier but not brighter. Blue stays, which keeps skin from turning yellow.
static float3 addRosiness(float3 rgb, float amount) {
  float red = amount * max(rgb.r - dot(rgb, kLumaWeights), 0.0);
  return rgb + float3(red, -red * kLumaWeights.r / kLumaWeights.g, 0.0);
}

// How far a colour's brightest channel is from white. `addLight` may ask about colours past
// white, where the stages below must add nothing instead of taking light away.
static float headroom(float3 rgb) {
  return max(1.0 - max3(rgb.r, rgb.g, rgb.b), 0.0);
}

// Brightens dark parts most and fades out toward white. All channels grow by one factor, so
// colour stays. Headroom instead of a plain fade keeps vivid colours from clipping.
static float3 liftShadows(float3 rgb, float amount) {
  float shade = 1.0 - dot(rgb, kLumaWeights);
  return rgb * (1.0 + amount * shade * shade * headroom(rgb));
}

// Lays the same light over every channel, as a lamp in front of the face would, so the red in
// skin stays as strong as it was. Pupils and brows get little of it, and the headroom keeps
// highlights apart.
static float3 lightFace(float3 rgb, float amount) {
  float luma = dot(rgb, kLumaWeights);
  return rgb + amount * luma * luma * headroom(rgb);
}

static float3 addPlainLight(float3 rgb, float face, constant ClassicParams &params) {
  return lightFace(liftShadows(rgb, params.shadowLift), params.faceLight * face);
}

// Adds light without flattening a nose. Plain light brightens a light pixel by a smaller factor
// than a dark one, so on skin this lights the brightness of the skin around the pixel instead and
// lays the pixel's own light or shade over that. `share` is how much of this to take. `nearby` is
// what `averageNearbySkin` wrote.
static float3 addLight(float3 rgb, float face, float2 nearby, float share,
                       constant ClassicParams &params) {
  float3 lit = addPlainLight(rgb, face, params);
  if (share == 0 || nearby.g == 0) {
    return lit;
  }
  float shading = dot(rgb, kLumaWeights) / max(nearby.r / nearby.g, 0.05);
  shading = clamp(shading, 1.0 - kContourLimit, 1.0 + kContourLimit);
  float3 even = addPlainLight(rgb / shading, face, params);
  // Fading the lighter side out toward white keeps highlights from clipping.
  float room = shading > 1.0 ? min(4.0 * headroom(lit), 1.0) : 1.0;
  return lit + share * room * (shading * even - lit);
}

// Moves green and blue further below red, so lips gain their own colour and not a painted one.
static float3 deepenLips(float3 rgb, float amount) {
  return rgb.r + (1.0 + amount) * (rgb - rgb.r);
}

// Adds an even bit of blue against a yellow cast, easing off just before black and white so
// both stay neutral.
static float3 coolDown(float3 rgb, float amount) {
  float luma = dot(rgb, kLumaWeights);
  return rgb + float3(0.0, 0.0, amount * min(10.0 * luma * (1.0 - luma), 1.0));
}

// Moves a nose toward white, like shine on skin. Dark skin has more room toward white, so without
// the luma it would get far more light than fair skin and the tip would look like chalk.
static float3 addShine(float3 rgb, float amount) {
  return mix(rgb, 1.0, amount * dot(rgb, kLumaWeights));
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

// Pass 2: vertical box means, then the skin stages in order (mean-variance smoothing, shading,
// texture, whitening, rosiness), blended in by the skin mask. Flat areas (low variance) move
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
  float3 fine = fineMean(photo, gid, params);
  float3 shaded = addShading(smoothed, mean.rgb, fine, 1.0 - keep, params.shadingAmount);
  float3 textured = addTexture(shaded, rgb, fine, 1.0 - keep, params.textureAmount);
  float3 skin = addRosiness(whiten(textured, params.whiteningAmount), params.rosinessAmount);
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

// Pass 4, only for recipes with a contour: how bright the skin around each cell of a coarse grid
// over the picture is. Red is luma times skin weight and green the weight alone. Dividing them
// only after the sampler blended cells keeps hair and background out of the mean.
kernel void averageNearbySkin(device const uchar4 *corrected [[buffer(0)]],
                              device const uchar *mask [[buffer(1)]],
                              constant ClassicParams &params [[buffer(2)]],
                              texture2d<float, access::write> nearby [[texture(0)]],
                              uint2 gid [[thread_position_in_grid]]) {
  float2 cells = float2(nearby.get_width(), nearby.get_height());
  if (gid.x >= uint(cells.x) || gid.y >= uint(cells.y)) {
    return;
  }
  float2 center = (float2(gid) + 0.5) / cells * float2(params.width, params.height);
  float spacing = float(params.contourRadius) / float(kContourSamples);
  float2 sum = 0;
  for (int dy = -kContourSamples; dy <= kContourSamples; ++dy) {
    for (int dx = -kContourSamples; dx <= kContourSamples; ++dx) {
      int2 at = int2(floor(center + float2(dx, dy) * spacing));
      if (at.x < 0 || at.y < 0 || at.x >= int(params.width) || at.y >= int(params.height)) {
        continue;
      }
      uint index = uint(at.y) * params.width + uint(at.x);
      float weight = float(mask[index]) / 255.0;
      sum += weight * float2(dot(float3(corrected[index].rgb) / 255.0, kLumaWeights), 1.0);
    }
  }
  float side = float(2 * kContourSamples + 1);
  nearby.write(float4(sum / (side * side), 0.0, 1.0), gid);
}

// Pass 5: the light and colour of the recipe's tone for the whole picture, with extra light on
// the face and more colour on the lips, and the highlight on the nose, which needs no tone.
// Amounts of 0 leave every byte as it is. Works in place, since no pixel looks at its neighbours.
// The textures are small and the sampler stretches them over the picture.
kernel void applyTone(device uchar4 *corrected [[buffer(0)]],
                      device const uchar *mask [[buffer(1)]],
                      constant ClassicParams &params [[buffer(2)]],
                      texture2d<float, access::sample> face [[texture(0)]],
                      texture2d<float, access::sample> lips [[texture(1)]],
                      texture2d<float, access::sample> nose [[texture(2)]],
                      texture2d<float, access::sample> nearby [[texture(3)]],
                      uint2 gid [[thread_position_in_grid]]) {
  if (gid.x >= params.width || gid.y >= params.height) {
    return;
  }
  constexpr sampler stretched(coord::normalized, address::clamp_to_edge, filter::linear);
  float2 place = (float2(gid) + 0.5) / float2(params.width, params.height);
  uint index = gid.y * params.width + gid.x;
  uchar4 source = corrected[index];
  float share = params.contour * float(mask[index]) / 255.0;
  float3 rgb = addLight(float3(source.rgb) / 255.0, face.sample(stretched, place).r,
                        nearby.sample(stretched, place).rg, share, params);
  rgb = deepenLips(rgb, params.lipDepth * lips.sample(stretched, place).r);
  rgb = coolDown(rgb, params.coolness);
  rgb = addShine(rgb, params.noseLight * nose.sample(stretched, place).r);
  corrected[index] = premultipliedPixel(rgb, source.a);
}

// Shares of four pixels in a row for a point `t` of the way from the second to the third
// (Catmull-Rom). Blending only the nearest two would blur lashes and brows.
static float4 cubicShares(float t) {
  float t2 = t * t;
  float t3 = t2 * t;
  return float4(-0.5 * t + t2 - 0.5 * t3, 1.0 - 2.5 * t2 + 1.5 * t3,
                0.5 * t + 2.0 * t2 - 1.5 * t3, 0.5 * t3 - 0.5 * t2);
}

// Pass 6, only for recipes with a shape and pictures with a face: takes each pixel from the place
// a coarse grid says, as an offset in pixels. Pixels that stay keep their exact bytes.
kernel void movePixels(device const uchar4 *corrected [[buffer(0)]],
                       device uchar4 *moved [[buffer(1)]],
                       constant ClassicParams &params [[buffer(2)]],
                       texture2d<float, access::sample> offsets [[texture(0)]],
                       uint2 gid [[thread_position_in_grid]]) {
  if (gid.x >= params.width || gid.y >= params.height) {
    return;
  }
  constexpr sampler stretched(coord::normalized, address::clamp_to_edge, filter::linear);
  uint index = gid.y * params.width + gid.x;
  // The outer grid points lie on the edges of the picture, not half a cell inside.
  float2 points = float2(offsets.get_width(), offsets.get_height());
  float2 place = (float2(gid) + 0.5) / float2(params.width, params.height);
  float2 offset = offsets.sample(stretched, (place * (points - 1.0) + 0.5) / points).rg;
  if (all(offset == 0.0)) {
    moved[index] = corrected[index];
    return;
  }
  float2 source = float2(gid) + offset;
  int2 corner = int2(floor(source));
  float4 across = cubicShares(source.x - float(corner.x));
  float4 down = cubicShares(source.y - float(corner.y));
  float4 sum = 0;
  for (int row = 0; row < 4; ++row) {
    uint y = uint(clamp(corner.y + row - 1, 0, int(params.height) - 1));
    for (int column = 0; column < 4; ++column) {
      uint x = uint(clamp(corner.x + column - 1, 0, int(params.width) - 1));
      sum += down[row] * across[column] * float4(corrected[y * params.width + x]) / 255.0;
    }
  }
  moved[index] = premultipliedPixel(sum.rgb, uchar(round(saturate(sum.a) * 255.0)));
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

// Live frames, after the last pass: writes the corrected pixels into the frame shown on screen.
kernel void unpackFrame(device const uchar4 *corrected [[buffer(0)]],
                        constant ClassicParams &params [[buffer(1)]],
                        texture2d<float, access::write> output [[texture(0)]],
                        uint2 gid [[thread_position_in_grid]]) {
  if (gid.x >= params.width || gid.y >= params.height) {
    return;
  }
  output.write(float4(corrected[gid.y * params.width + gid.x]) / 255.0, gid);
}
