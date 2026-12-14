#version 440
// A glyph or drawing as a body of light over the night, the way an eclipse is lit: a burning rim, then pale, then the
// accent's own colour sinking to dark inside, all of it airbrushed. On its far side the body comes apart: the light is
// drawn out into a lattice of points that thin away. `mask` is the drawing's coverage, padded to the middle of its
// texture and mipmapped: its wider levels stand for the depth under the edge. One static pass, kept as a texture.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 box;      // px size, corner radius, 1 on paper (light ground)
    vec4 cool;     // rgb, a = wake
    vec4 warm;     // rgb, a = seed
    vec4 pale;     // rgb, a = how far it comes apart (0..1)
    vec4 ground;   // rgb, a = cover
    vec4 pose;     // centre (0..1), body size in px, turn
    vec4 lens;     // the mask's side in px, the points' pitch in px, the way they leave (unit vector)
    vec4 calm;     // fade from the left edge and from the top, from the foot, 0..1 of the box; w: softness of the edge
    float compact; // small identity marks retain their body and use finer light particles
} u;
layout(binding = 1) uniform sampler2D mask;

float hash(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float cover(vec2 m, float lod) {
    vec2 e = step(vec2(0.0), m) * step(m, vec2(1.0));
    return textureLod(mask, clamp(m, 0.0, 1.0), lod).a * e.x * e.y;
}
// The coverage blurred over `r` (a share of the texture): golden-angle taps on the level that matches their spacing.
float soft(vec2 m, float r) {
    float lod = max(0.0, log2(r * u.lens.x * 0.6));
    float sum = cover(m, lod), weight = 1.0;
    for (int i = 1; i < 10; i++) {
        float k = sqrt(float(i) / 9.0), a = float(i) * 2.39996, w = exp(-k * k * 1.5);
        sum += cover(m + vec2(cos(a), sin(a)) * k * r, lod) * w;
        weight += w;
    }
    return sum / weight;
}
vec3 vivid(vec3 c, float amount) {
    float grey = dot(c, vec3(0.3, 0.59, 0.11));
    return clamp(mix(vec3(grey), c, amount), 0.0, 1.0);
}
vec2 toDrawing(vec2 px) {
    vec2 p = (px - u.pose.xy * u.box.xy) / max(u.pose.z, 1.0);
    float c = cos(u.pose.w), s = sin(u.pose.w);
    return mat2(c, -s, s, c) * p;
}

// The colour at a depth under the edge (0 at the rim, 1 at the heart); light added, so black is the night showing.
vec3 ramp(float d) {
    vec3 cool = vivid(u.cool.rgb, 1.55), pale = vivid(u.pale.rgb, 1.2), gold = vivid(u.warm.rgb, 1.35);
    vec3 ember = u.box.w > 0.5 ? mix(gold, cool, 0.35) : vivid(gold * gold, 1.3);
    vec3 deep = cool * cool * mix(vec3(0.55), vec3(0.95), cool);
    vec3 c = mix(ember * 0.62, mix(ember, gold, 0.55), smoothstep(0.0, 0.11, d));
    c = mix(c, mix(pale, gold, 0.18) * 0.98, smoothstep(0.08, 0.24, d));
    c = mix(c, mix(pale, cool, 0.35) * 0.95, smoothstep(0.22, 0.42, d));
    c = mix(c, cool * 0.92, smoothstep(0.38, 0.6, d));
    c = mix(c, deep * 0.75, smoothstep(0.56, 0.82, d));
    // Keep the original rim and shaded relief; compact marks keep a coloured
    // core instead of descending into the near-black of an editorial glyph.
    return mix(c, deep * mix(0.12, 0.55, u.compact), smoothstep(0.78, 1.12, d));
}

// Depth of the surface at a point of the drawing, with its near coverage.
vec2 depth(vec2 p, vec2 m) {
    float near_ = soft(m, 0.022 * u.calm.w), mid = soft(m, 0.07), far_ = soft(m, 0.15);
    float h = 0.22 * smoothstep(0.35, 1.0, near_) + 0.43 * smoothstep(0.3, 1.0, mid) + 0.5 * smoothstep(0.22, 0.85, far_);
    // The light comes from below and a little from the side: the lit side's bands run wide, the other's are a thread.
    float seed = u.warm.a;
    float side = dot(p, normalize(vec2(-0.32 + 0.3 * sin(seed * 9.0), 0.95)));
    float drift = noise(p * 2.1 + seed * 11.0) - 0.5 + 0.4 * (noise(p * 4.4 + seed * 5.0) - 0.5);
    float wide = clamp(0.62 + side * 1.15 + drift * 0.55 + 0.16 * u.cool.a, 0.2, 1.7);
    return vec2(h / wide, near_);
}

void main() {
    vec2 px = qt_TexCoord0 * u.box.xy;
    float wake = u.cool.a, seed = u.warm.a;
    vec2 p = toDrawing(px), m = p * 0.6 + 0.5;
    float glow = soft(m, 0.27);
    vec2 way = u.lens.zw;
    float apart = u.pale.a * (1.0 + 0.25 * wake);

    vec3 lit = vec3(0.0);
    float solid = 0.0;
    // How far gone the body is here: nothing on the near side, all of it at the far one.
    float along = dot(p, way) + 0.2 * (noise(p * 5.0 + seed * 3.0) - 0.5);
    float gone = apart * smoothstep(-0.06, 0.5, along);
    if (glow > 0.002) {
        vec2 d = depth(p, m);
        float body = smoothstep(0.24, 0.8, d.y);
        // The thinning body is airbrushed: its own density falls, never a cut.
        solid = body * (1.0 - smoothstep(0.15, 0.85, gone) * mix(1.0, 0.45, u.compact));
        lit = ramp(d.x) * solid;
        vec3 cool = vivid(u.cool.rgb, 1.5), fire = vivid(u.warm.rgb, 1.3);
        float low = clamp(0.5 + p.y * 0.9, 0.0, 1.0);
        float halo = pow(glow, 1.35) * (1.0 - 0.8 * solid);
        if (u.box.w > 0.5) lit += cool * halo * 0.28;
        else lit += mix(cool * cool, mix(cool, fire, 0.75), low * 0.8) * halo * mix(0.5, 0.78, wake);
    }

    // The points: the body's own light drawn out along its way.
    if (apart > 0.01) {
        float pitch = max(u.lens.y, mix(2.0, 1.4, u.compact));
        for (int i = 0; i < 2; i++) {
            vec2 cell = floor(px / pitch + float(i) * 0.5), at = (cell + 0.5 - float(i) * 0.5) * pitch;
            vec2 q = toDrawing(at);
            float a = hash(cell + float(i) * 71.0 + seed * 13.0), b = hash(cell + 19.7 + float(i) * 37.0);
            float far_ = dot(q, way) + 0.2 * (noise(q * 5.0 + seed * 3.0) - 0.5);
            float loose = apart * smoothstep(-0.14, 0.34, far_);
            if (loose < 0.02) continue;
            // Where its light was before it left.
            float run = (i == 0 ? 0.05 : 0.22) * b * loose;
            vec2 from = q - way * run, fm = from * 0.6 + 0.5;
            float there = cover(fm, log2(u.lens.x * 0.03)), around = cover(fm, log2(u.lens.x * 0.1));
            float amount = (0.75 * there + 0.45 * around) * (i == 0 ? 1.0 : 0.8);
            float keep = smoothstep(a * 0.9, a * 0.9 + 0.2, amount * loose * 1.5 * (1.0 - 0.55 * smoothstep(0.25, 0.8, far_)));
            if (keep < 0.01) continue;
            float r = pitch * (0.12 + 0.27 * clamp(amount, 0.0, 1.0) * mix(0.55, 1.0, b)) * keep;
            float dotted = 1.0 - smoothstep(r - 0.55, r + 0.55, length(px - at));
            float d = clamp(0.1 + 0.62 * around + 0.35 * (b - 0.5), 0.03, 0.8);
            lit = mix(lit, ramp(d) * 1.12 + 0.05, dotted * keep * mix(0.55, 1.0, loose));
        }
    }

    // Film grain inside the light, so wide fields of it never band.
    float n = 0.5 * (hash(floor(px) + seed * 37.0) + hash(floor(px * 0.5) + 5.1)) - 0.5;
    float calm = smoothstep(0.0, max(u.calm.x, 1e-4), qt_TexCoord0.x) * smoothstep(0.0, max(u.calm.y, 1e-4), qt_TexCoord0.y)
        * smoothstep(0.0, max(u.calm.z, 1e-4), 1.0 - qt_TexCoord0.y);
    // Without a ground of its own the halo ends before the box does, so the box is never seen.
    vec2 rim = min(px, u.box.xy - px) / (0.2 * min(u.box.x, u.box.y));
    calm *= mix(smoothstep(0.0, 1.0, min(rim.x, rim.y) + 0.02), 1.0, u.ground.a);
    lit = clamp(lit * mix(1.0, 1.12, wake) * (1.0 + n * 0.22), 0.0, 1.0) * calm;

    vec2 q = abs(px - u.box.xy * 0.5) - u.box.xy * 0.5 + u.box.z;
    float edge = min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - u.box.z;
    float shape = clamp(0.5 - edge, 0.0, 1.0) * u.qt_Opacity;
    float top = max(lit.r, max(lit.g, lit.b));

    if (u.box.w > 0.5) {
        // On paper the same light is pigment: its hue laid on at its own strength, the dark heart as ink.
        float heart = solid * calm * (1.0 - smoothstep(0.0, 0.5, top));
        float ink = clamp(top + heart * 0.89, 0.0, 1.0);
        vec3 hue = lit / max(top, 0.02);
        // Light without a hue would be white on white: it prints as graphite, darker toward the heart.
        float grey = 1.0 - smoothstep(0.12, 0.45, 1.0 - min(hue.r, min(hue.g, hue.b)));
        vec3 pigment = hue * mix(0.72, 0.94, top) * mix(1.0, 0.46, grey);
        // Keep pale yellows and warm highlights distinct from the page without shifting hue.
        pigment *= min(1.0, 0.53 / max(0.01, dot(pigment, vec3(0.2126, 0.7152, 0.0722))));
        pigment = mix(pigment, u.cool.rgb * 0.34, heart);
        float cover_ = max(u.ground.a, ink);
        vec3 rgb = mix(u.ground.rgb * u.ground.a, pigment, ink);
        fragColor = vec4(clamp(rgb + n * 0.03 * cover_, 0.0, cover_), cover_) * shape;
        return;
    }
    // Without a ground of its own the light is laid over whatever is there; the heart keeps a little of the night.
    float alpha = max(u.ground.a, max(top, solid * calm * 0.85));
    vec3 rgb = 1.0 - (1.0 - u.ground.rgb * u.ground.a) * (1.0 - lit);
    fragColor = vec4(clamp(rgb + n * 0.012 * u.ground.a, 0.0, alpha), alpha) * shape;
}
