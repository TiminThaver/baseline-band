#include <flutter/runtime_effect.glsl>
precision highp float;

uniform vec2 uSize;
uniform float uPhase;
uniform float uSurface;
uniform float uTone;
uniform vec2 uImageSize;
uniform sampler2D uAtmosphere;
out vec4 fragColor;

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  float aspect = (uSize.x / uSize.y) / (uImageSize.x / uImageSize.y);
  vec2 cover = vec2(min(1.0, aspect), min(1.0, 1.0 / aspect));
  // Move the original still image itself, retaining its feathered color and
  // white space. The initial phase has exactly the still image's composition.
  vec2 flow = vec2(
    0.04 * (sin(uPhase + uv.y * 3.0) - sin(uv.y * 3.0)),
    0.12 * sin(uPhase) + 0.025 * (sin(uPhase * 2.0 + uv.x * 3.0) - sin(uv.x * 3.0))
  );
  vec2 sampleUV = clamp((uv - 0.5) * cover + 0.5 + flow, vec2(0.0), vec2(1.0));
  vec3 source = texture(uAtmosphere, sampleUV).rgb;
  float high = max(source.r, max(source.g, source.b));
  float low = min(source.r, min(source.g, source.b));
  float tint = high - low;
  // Preserve intensity and softness while selecting one hue per page.
  vec3 blue = vec3(high - tint, high - tint * 0.5, high);
  vec3 rose = vec3(high, high - tint * 0.8, high - tint * 0.25);
  vec3 page = mix(blue, rose, uTone);
  vec3 action = mix(vec3(0.13, 0.25, 0.43),
      mix(vec3(0.23, 0.39, 0.62), vec3(0.42, 0.24, 0.39), uTone),
      clamp(tint / 0.20, 0.0, 1.0) * 0.75);
  fragColor = vec4(mix(page, action, uSurface), 1.0);
}
