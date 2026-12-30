#version 460 core
#include <flutter/runtime_effect.glsl>

// One coordinate system in reference points. The CPU handles everything
// independent of the current pixel. Each row is a vec4 in Lens.bind/sample.
uniform vec4 surface;    // width, height, scale, corner
uniform vec4 origin;     // centre, unit tangent
uniform vec4 shape;      // half spine, radius, lateral stretch, swell
uniform vec4 motion;     // pull, energy, glow, seconds
uniform vec4 edge;       // strength, wipe, fine wipe, held radius
uniform vec4 state;      // launched, captured, light, ring
uniform vec4 lens;       // amplitude, width, dispersion, maximum blur
uniform vec4 feather;    // blur lead/trail, colour lead/trail
uniform vec4 band;       // opacity, contours, colour count, rim width
uniform vec4 border;     // irregularity, pulse, softness, fine width
uniform vec4 fine;       // fine alpha, neutral tint, settled, progress
uniform vec4 grid;       // pitch, halo, lifetime, pixels/point
uniform vec4 hill0, hill1, hill2, hill3, hill4, hill5, hill6;
uniform vec4 ink0, ink1, ink2, ink3, ink4, ink5, ink6, ink7, ink8;
uniform vec4 leading, trailing; // OKLab fringes, leading.w = inverse fade height

uniform sampler2D firstSharp;
uniform sampler2D firstSoft;
uniform sampler2D firstFar;
uniform sampler2D nextSharp;
uniform sampler2D nextSoft;
uniform sampler2D nextFar;

out vec4 fragColor;
const float tau = 6.283185307;
float bell(float x) { return exp(-x * x); }
float sat(float value) { return clamp(value, 0.0, 1.0); }

// Interpolate the cyclic stops in OKLab. Constant indices also work on Skia.
vec3 stopAt(float i) {
  if (i >= band.z) return ink0.rgb;
  if (i < 1.0) return ink0.rgb;
  if (i < 2.0) return ink1.rgb;
  if (i < 3.0) return ink2.rgb;
  if (i < 4.0) return ink3.rgb;
  if (i < 5.0) return ink4.rgb;
  if (i < 6.0) return ink5.rgb;
  if (i < 7.0) return ink6.rgb;
  if (i < 8.0) return ink7.rgb;
  return ink8.rgb;
}

vec3 tint(float phase) {
  float j = fract(phase) * band.z;
  return mix(stopAt(floor(j)), stopAt(floor(j) + 1.0),
             smoothstep(0.0, 1.0, fract(j)));
}

vec3 displayRGB(vec3 lab) {
  vec3 v = mat3(1.0, 1.0, 1.0,
                .396338, -.105561, -.089484,
                .215804, -.063854, -1.291486) * lab;
  vec3 rgb = clamp(mat3(4.076742, -1.268438, -.004196,
                        -3.307712, 2.609757, -.703419,
                        .230970, -.341319, 1.707615) * (v*v*v), 0.0, 1.0);
  return mix(rgb * 12.92, 1.055 * pow(rgb, vec3(1.0/2.4)) - .055,
             step(vec3(.0031308), rgb));
}

// Between any two blur levels only those two textures are needed.
vec3 readFace(vec2 at, float blur, bool next) {
  vec2 uv = clamp(at / surface.xy, vec2(0.0), vec2(1.0));
  if (blur < .01) {
    return next ? texture(nextSharp, uv).rgb : texture(firstSharp, uv).rgb;
  }
  vec3 soft = next ? texture(nextSoft, uv).rgb : texture(firstSoft, uv).rgb;
  if (blur <= 7.0) {
    vec3 crisp = next ? texture(nextSharp, uv).rgb : texture(firstSharp, uv).rgb;
    return mix(crisp, soft, smoothstep(0.0, 7.0, blur));
  }
  vec3 farColor = next ? texture(nextFar, uv).rgb : texture(firstFar, uv).rgb;
  return mix(soft, farColor, smoothstep(7.0, max(7.01, lens.w), blur));
}

// Five spectral taps. Per-channel weights sum to one to preserve neutrals.
vec3 disperse(vec2 pos, vec2 offset, float blur, bool next) {
  vec3 mid = readFace(pos, blur, next);
  if (dot(offset, offset) < .0625) return mid;
  vec3 low = readFace(pos - offset, blur, next);
  vec3 warm = readFace(pos - .5 * offset, blur, next);
  vec3 cool = readFace(pos + .5 * offset, blur, next);
  vec3 high = readFace(pos + offset, blur, next);
  return vec3(.571 * low.r + .343 * warm.r + .086 * mid.r,
              .206 * (warm.g + cool.g) + .588 * mid.g,
              .571 * high.b + .343 * cool.b + .086 * mid.b);
}

// Fold the rounded perimeter into a quadrant, then unwrap clockwise from top.
float around(vec2 p, vec2 halfSize, float r) {
  vec2 straight = halfSize - r;
  vec2 delta = abs(p) - straight;
  float quarter = straight.x + straight.y + .25 * tau * r;
  float arc;
  if (min(delta.x, delta.y) > 0.0) {
    arc = straight.x + r * atan(delta.x, delta.y);
  } else if (delta.x > delta.y) {
    arc = quarter - abs(p.y);
  } else {
    arc = abs(p.x);
  }
  if (p.y > 0.0) arc = 2.0 * quarter - arc;
  return fract(sign(p.x) * arc / max(.001, 4.0 * quarter));
}

float bump(vec4 hill, float arc) {
  return hill.z * bell((fract(arc - hill.x + .5) - .5) * hill.y);
}

float thicknessAt(float arc) {
  float profile = .08 + bump(hill0, arc) + bump(hill1, arc)
      + bump(hill2, arc) + bump(hill3, arc) + bump(hill4, arc)
      + bump(hill5, arc) + bump(hill6, arc);
  return max(.04, mix(1.0, profile / 1.0498, border.x));
}

// A two-bit Bayer tile nested in another tile.
float tile(vec2 ij) {
  vec2 b = mod(ij, 2.0);
  return 2.0 * abs(b.x - b.y) + b.y;
}

vec4 transition(vec2 pixel) {
  vec2 halfSize = surface.xy * .5;
  vec2 rectPos = pixel - halfSize;
  vec2 gap = abs(rectPos) + surface.w - halfSize;
  float inset = max(0.0, surface.w - length(max(gap, 0.0))
                    - min(0.0, max(gap.x, gap.y)));
  float margin = max(2.2 * band.w * (1.0 + 1.9 * border.x), border.w + 1.0);
  bool nearRim = edge.x > 0.0 && inset < margin;

  // Most of a run is the fading rim. Skip the field in its clear interior.
  if (fine.z > .5 && !nearRim) {
    return state.y < .5 ? vec4(0.0) : texture(nextSharp, pixel / surface.xy);
  }

  vec2 rel = pixel - origin.xy;
  vec2 tangent = origin.zw;
  vec2 normal = vec2(-tangent.y, tangent.x);
  vec2 local = vec2(dot(rel, tangent), dot(rel, normal));
  local.x *= shape.z;
  vec2 nearest = vec2(clamp(local.x, -shape.x, shape.x), 0.0);
  vec2 v = local - nearest;
  float radial = length(v);
  vec2 slope = v * vec2(shape.z, 1.0) / max(.001, radial);
  float g = max(.001, length(slope));
  vec2 direction = (tangent * slope.x + normal * slope.y) / g;
  bool circle = state.w > .5;
  float angle = circle ? atan(local.y, local.x + .00001) : 0.0;
  float t = motion.w;
  vec2 phases = circle ? vec2(2.0, 3.0) * angle : local.x * vec2(.0058, .01218);
  float swell = shape.w * dot(vec2(.62, .38), sin(phases + vec2(1.1*t, 1.7-1.5*t)));
  float dist = (radial - shape.y) / g + swell;
  float fromOrigin = max(length(rel), .001);
  float free = edge.w > .0 ? smoothstep(.9 * edge.w, 1.8 * edge.w, fromOrigin) : 1.0;

  vec4 base = vec4(0.0);
  if (state.y > .5) {
    float stretch = dist > 0.0 ? .85 : 1.5;
    float magnitude = motion.y * lens.x * bell(dist / max(.001, lens.y * stretch));
    vec2 lift = free * magnitude * direction;
    vec2 pull = free * motion.x * rel / fromOrigin;
    vec2 pos = pixel - lift + pull * exp(-fromOrigin / 900.0);
    vec2 dispersion = lens.z * (lift - pull * exp(-fromOrigin / 240.0));
    float blur = motion.y * free * lens.w * bell(dist / (dist > 0.0 ? feather.x : feather.y));
    float old = state.x < .5 ? 1.0 : smoothstep(-60.0, 60.0, dist);
    vec3 value = vec3(0.0);
    if (old < 1.0) value += (1.0 - old) * disperse(pos, dispersion, blur, true);
    if (old > 0.0) value += old * disperse(pos, dispersion, blur, false);
    base = vec4(value, 1.0);
  }

  float across = local.x / shape.z * .0068;
  float front = 0.0;
  if (motion.z > 0.0 && dist < feather.z) {
    float u = 1.0 - sat(dist / feather.z);
    float lead = u*u*u * (10.0 + u * (6.0*u - 15.0));
    vec2 phase = circle ? vec2(2.0, 1.0) * angle : vec2(1.3, .6) * across;
    float lengthFactor = .95 + .35 * sin(phase.x + 1.4*t) * cos(phase.y + 1.2 - .7*t);
    float tail = pow(sat(1.0 + dist / (lengthFactor * feather.w)), 2.3);
    front = (dist >= 0.0 ? lead : tail) * motion.z * band.x * free
        * (.6 + .4 * exp(-inset / 140.0));
    if (band.y > 1.0 && dist < 0.0) {
      float stripe = dist * band.y / feather.w;
      front *= .55 + .45 * bell(5.0 * (fract(stripe + .5) - .5));
    }
  }

  float glow = 0.0, line = 0.0, pulse = .5, dust = 0.0;
  if (nearRim) {
    float arc = around(rectPos, halfSize, surface.w);
    float width = thicknessAt(arc);
    float activeEdge = edge.x * (1.0 - smoothstep(-.7 * feather.z, .5 * feather.z, dist));
    float left = dist + (shape.y - edge.y) / g;
    float keep = smoothstep(-border.z, border.z, left);
    pulse = .5 + .5 * sin(3.4 * t - 2.0 * tau * arc);
    float wash = band.w > .0 ? bell(inset / (band.w * width)) : 0.0;
    glow = activeEdge * wash * keep * mix(1.0, .7 + .3 * pulse, border.y);
    if (border.w > .0) {
      float fineLeft = dist + (shape.y - edge.z) / g;
      float strip = 1.0 - smoothstep(.5 * border.w, .5 * border.w + .75, inset);
      line = strip * smoothstep(-border.z, border.z, fineLeft) * activeEdge * fine.x
          * (.5 + .5 * smoothstep(.1, 1.5, width)) * mix(1.0, .55 + .45*pulse, border.y);
    }
    if (grid.x > .0 && grid.z > .0) {
      dust = activeEdge * wash * (1.0 - keep) * exp(min(left, 0.0) / (grid.z * 410.0))
             * (1.0 - smoothstep(.75, 1.0, fine.w));
    }
  }

  float opacity = front + glow - front * glow;
  if (opacity + line + dust < .0005) {
    return base;
  }
  vec3 lab = vec3(0.0);
  if (front > .0) {
    float flow = circle ? angle / tau : across * .2 + .05 * sin(local.y * .009 + t);
    lab = tint(.62 + flow + .13*t + .0015*dist);
    lab = mix(lab, leading.rgb, .5 * bell((dist - 30.0) / 50.0));
    lab = mix(lab, trailing.rgb, .5 * bell((dist + 84.0) / 72.0));
    lab.yz *= 1.22;
    lab = mix(lab, vec3(.99, 0.0, 0.0), .7 * (1.0 - state.z) * bell((dist + 8.0) / 26.0));
  }
  vec3 rimColor = vec3(0.0);
  if (nearRim) {
    float theta = atan(rectPos.y / surface.y, rectPos.x / surface.x + .00001);
    rimColor = tint(theta / tau + t * (.12 + .25 * border.y) + .0012 * inset);
    rimColor.yz *= 1.1;
    lab = mix(lab, rimColor, (glow + dust) / max(.00001, glow + dust + front));
  }

  vec3 color = displayRGB(lab);
  if (grid.x > .0) {
    vec2 cell = pixel / grid.x;
    vec2 ij = floor(cell);
    float cutoff = (.5 + 4.0*tile(ij) + tile(floor(ij * .5))) / 16.0;
    vec2 fraction = abs(fract(cell) - .5);
    float lit = step(cutoff, sqrt(sat(opacity + dust)));
    float square = step(max(fraction.x, fraction.y), mix(.16, .40, lit));
    color = mix(color, floor(color * 5.0 + cutoff) * .2, square);
    opacity = sat(grid.y * opacity * .55 + square * mix(.12*opacity, .91, lit));
  }
  vec3 hair = mix(displayRGB(rimColor), vec3(1.0 - .95*state.z), fine.y * (.5 + .5*pulse));
  float noise = fract(52.98292 * fract(dot(pixel * grid.w, vec2(.06711056, .00583715)))) - .5;
  float alpha = sat(opacity + line * (1.0 - opacity));
  vec3 light = color * opacity * (1.0 - line) + hair * line;
  // Soft strips can share this pass instead of compositing a separate mask.
  if (leading.w > 0.0) {
    float fade = sat(min(pixel.y, surface.y - pixel.y) * leading.w);
    alpha *= fade;
    light *= fade;
  }
  return vec4(base.rgb * (1.0 - alpha) + light + noise * alpha / 180.0,
                   base.a + (1.0 - base.a) * alpha);
}

void main() {
  fragColor = transition(FlutterFragCoord().xy / surface.z);
}
