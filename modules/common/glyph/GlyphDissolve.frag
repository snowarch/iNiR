#version 440
// A picture that has no far edge: along its way it loses focus, thins as airbrush does and leaves as points of its own
// colours, smaller and further apart until the surface under it is all there is. One static pass over a mipmapped copy.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 box;   // px size, corner radius, the points' pitch in px
    vec4 run;   // the way it leaves (unit vector), where it starts to go and where nothing is left (0..1 along it)
    vec4 tune;  // grain, how ragged the front is, the light it keeps, seed
} u;
layout(binding = 1) uniform sampler2D source;

float hash(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + 1.0), f.x), f.y);
}
// How far gone the picture is at a point of the box: 0 whole, 1 nothing left.
float gone(vec2 px) {
    vec2 w = u.run.xy, at = px / u.box.xy - 0.5;
    // Two whole steps instead of a unit vector: it leaves toward a corner, round both of its sides.
    float along = abs(w.x) + abs(w.y) > 1.5 ? sqrt(length(pow(max(at * w + 0.5, 0.0), vec2(2.0))))
        : dot(at, w) / (abs(w.x) + abs(w.y)) + 0.5;
    float ragged = 0.0;
    if (u.tune.y > 0.0) {
        vec2 q = px / 90.0 + u.tune.w * 17.0;
        ragged = (noise(q) - 0.5) + 0.5 * (noise(q * 2.7 + 5.3) - 0.5);
    }
    return clamp((along + ragged * u.tune.y - u.run.z) / max(u.run.w - u.run.z, 1e-3), 0.0, 1.0);
}
vec4 sharp(vec2 px, float lod) { return textureLod(source, clamp(px / u.box.xy, 0.001, 0.999), lod); }

void main() {
    vec2 px = qt_TexCoord0 * u.box.xy;
    float g = gone(px);
    vec4 body = g < 0.02 ? texture(source, qt_TexCoord0) : sharp(px, 4.5 * smoothstep(0.0, 0.7, g));
    float whole = 1.0 - smoothstep(0.04, 0.62, g);
    vec4 sum = body * whole;

    if (g > 0.03 && u.tune.z > 0.0) {
        float pitch = u.box.w;
        for (int i = 0; i < 2; i++) {
            float off = float(i) * 0.5;
            vec2 cell = floor(px / pitch + off), at = (cell + 0.5 - off) * pitch;
            float a = hash(cell + float(i) * 71.0 + u.tune.w * 13.0), b = hash(cell + 19.7 + float(i) * 37.0);
            float far_ = gone(at);
            float keep = smoothstep(a, a + 0.16, 1.12 * (1.0 - pow(far_, 0.75))) * smoothstep(0.0, 0.2, far_);
            if (keep < 0.01) continue;
            // Each point carries the colour of where it stood before it left.
            vec4 was = sharp(at - u.run.xy * pitch * (1.0 + 9.0 * b) * far_, 1.5);
            float light = max(was.r, max(was.g, was.b));
            float r = pitch * mix(0.4, 0.15, far_) * mix(0.7, 1.15, b) * keep * mix(0.75, 1.0, light);
            float dot_ = (1.0 - smoothstep(r - 0.6, r + 0.6, length(px - at))) * keep * u.tune.z;
            vec4 ink = vec4(min(was.rgb * mix(1.0, 1.22, b), vec3(was.a)), was.a);
            sum = mix(sum, ink, dot_);
        }
    }
    float n = u.tune.x > 0.0 ? (hash(floor(px) + 3.1) - 0.5) * 0.05 * u.tune.x * sum.a : 0.0;
    vec2 q = abs(px - u.box.xy * 0.5) - u.box.xy * 0.5 + u.box.z;
    float edge = min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - u.box.z;
    sum.rgb = clamp(sum.rgb + n, 0.0, sum.a);
    fragColor = sum * clamp(0.5 - edge, 0.0, 1.0) * u.qt_Opacity;
}
