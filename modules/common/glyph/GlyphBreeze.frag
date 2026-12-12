#version 440
#extension GL_GOOGLE_include_directive : require
// A continuous wake over the original picture. Two slow, curved currents catch the light
// along contours. Inside them only the lifted marks travel, never the underlying scene.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 canvas;    // logical size, pitch, hand
    vec4 current;   // seconds, intensity, width, specimen
    vec4 accent;
} u;
layout(binding = 1) uniform sampler2D picture;
#include "GlyphMark.glsl"

float hash(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
float light(vec3 v) { return dot(v, vec3(0.299, 0.587, 0.114)); }
vec3 sampleAt(vec2 p, float level) {
    return textureLod(picture, clamp(p / u.canvas.xy, vec2(0.001), vec2(0.999)), level).rgb;
}

void main() {
    vec2 uv = qt_TexCoord0, px = uv * u.canvas.xy;
    float t = u.current.x, pitch = u.canvas.z;
    bool specimen = u.current.w > 0.5;
    vec3 original = textureLod(picture, uv, 0.0).rgb;
    // Bend each front on a different period. The changing gaps leave places for the eye to rest.
    float wave = sin(uv.y * 5.3 + 0.28 * t + 0.7 * sin(uv.x * 6.2 - 0.23 * t));
    float front = uv.x + 0.24 * uv.y + 0.10 * wave + 0.04 * sin(11.0 * uv.y - t * 0.33);
    float crest = abs(fract(front * 1.45 - 0.048 * t + 0.14) - 0.5);
    float lift = 1.0 - smoothstep(0.0, 0.07 + 0.42 * u.current.z, crest);
    lift *= 0.84 + 0.16 * sin(10.0 * uv.y + 4.0 * uv.x - 0.48 * t);
    if (specimen) lift = smoothstep(-0.18, 0.7, uv.x + 0.16 * uv.y);
    if (lift < 0.003) { fragColor = vec4(original, 1.0) * u.qt_Opacity; return; }

    float force = lift * u.current.y;
    vec2 direction = vec2(1.0, -0.38 + 0.32 * wave);
    vec2 drift = direction * pitch * force;
    float lod = max(log2(pitch) - 0.8, 0.0);
    vec3 soft = sampleAt(px - drift * 0.65, lod + 0.45);
    float day = smoothstep(0.52, 0.82, light(soft));
    vec3 base = mix(original, soft, min(0.95, force * 0.94));
    base *= 1.0 - min(0.38, force * 0.27) * (1.0 - day);
    // The near layer keeps the chosen hand. Smaller loose grains separate from it and travel further.
    for (int i = 0; i < 2; ++i) {
        float kind = i == 0 ? u.canvas.w : 4.0;
        float size = i == 0 ? pitch : pitch * 0.72;
        vec2 grid = size * (kind < 0.5 ? vec2(0.84, 1.0) : kind < 1.5 ? vec2(1.48, 0.78) : vec2(1.0));
        mat2 turn = kind < 3.5 ? mat2(1.0) : i == 0 ? mat2(0.8776, 0.4794, -0.4794, 0.8776)
            : mat2(0.4536, 0.8912, -0.8912, 0.4536);
        vec2 pos = turn * (px - drift * (specimen ? 0.22 : i == 0 ? 1.7 : 4.4)) / grid;
        vec2 cell = floor(pos), f = fract(pos) - 0.5;
        float seed = hash(cell + 23.1), pick = hash(cell);
        if (kind > 3.5) f += (vec2(hash(cell + 3.1), hash(cell + 8.9)) - 0.5) * 0.5;
        vec2 home = ((cell + 0.5) * grid) * turn;
        vec3 ink = sampleAt(home, lod);
        vec3 wide = sampleAt(home, lod + 2.2);
        float edge = smoothstep(0.025, 0.26, length(ink - wide));
        float value = mix(light(ink), 1.0 - light(ink), day);
        float strength = clamp(0.28 + edge * 0.62 + value * 0.63, 0.0, 1.0);
        float density = (specimen ? 1.1 : 0.07 + 1.16 * strength) * force * (i == 0 ? 1.15 : 0.68);
        float born = smoothstep(pick * 0.92, pick * 0.92 + 0.17, density);
        float mask = mark(kind, f, specimen ? 0.92 : strength, seed, 0.62 / min(grid.x, grid.y));
        vec3 hue = mix(ink, u.accent.rgb, (seed > 0.77 ? 0.48 : 0.08));
        float peak = max(0.08, max(hue.r, max(hue.g, hue.b)));
        vec3 glow = mix(hue / peak, vec3(1.0), 0.16 + 0.46 * strength) * (0.46 + 0.54 * strength);
        vec3 pigment = mix(glow, hue * 0.51, day);
        if (specimen) pigment = mix(vec3(1.0), hue * 0.24, day);
        base = mix(base, pigment, mask * born * (i == 0 ? 1.0 : 0.74));
    }
    fragColor = vec4(base, 1.0) * u.qt_Opacity;
}
