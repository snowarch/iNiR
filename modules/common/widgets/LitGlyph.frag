#version 440
// A glyph or drawing as a body of light over the night: fibres fan out of a root, the rim catches the light and the
// edges split it into its colours. `mask` is the drawing's coverage, padded to the middle of its texture and mipmapped:
// its wider levels stand for the distance to the edge. One static pass; it draws again only while it wakes.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 box;      // px size, corner radius, 1 on paper (light ground)
    vec4 cool;     // rgb, a = wake
    vec4 warm;     // rgb, a = seed
    vec4 pale;     // rgb, a = fibre strength
    vec4 ground;   // rgb, a = cover
    vec4 pose;     // centre (0..1), body size in px, turn
    vec4 hand;     // pointer (0..1), dust presence, reach in px
    vec4 lens;     // the mask's side in px, 0, 0, 0
    vec4 origin;   // the fibres' root in the drawing (-1..1), then fade from the left edge and from the top, 0..1 of the box
} u;
layout(binding = 1) uniform sampler2D mask;


float hash(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}
float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fibres(vec2 p) { return 0.5 * noise(p) + 0.31 * noise(p * 2.17 + 7.1) + 0.19 * noise(p * 4.63 + 3.7); }

float cover(vec2 m, float lod) {
    vec2 e = step(vec2(0.0), m) * step(m, vec2(1.0));
    return textureLod(mask, clamp(m, 0.0, 1.0), lod).a * e.x * e.y;
}
// The coverage blurred over `r` (a share of the texture): golden-angle taps on the level that matches their spacing.
float soft(vec2 m, float r) {
    float lod = max(0.0, log2(r * u.lens.x * 0.55));
    float sum = cover(m, lod), weight = 1.0;
    for (int i = 1; i < 12; i++) {
        float k = sqrt(float(i) / 11.0);
        float a = float(i) * 2.39996;
        float w = exp(-k * k * 1.6);
        sum += cover(m + vec2(cos(a), sin(a)) * k * r, lod) * w;
        weight += w;
    }
    return sum / weight;
}
vec3 vivid(vec3 c, float amount) {
    float grey = dot(c, vec3(0.3, 0.59, 0.11));
    return clamp(mix(vec3(grey), c, amount), 0.0, 1.0);
}

// The light at a point of the box.
vec3 light(vec2 px) {
    float wake = u.cool.a, seed = u.warm.a;
    vec2 p = (px - u.pose.xy * u.box.xy) / max(u.pose.z, 1.0);
    float c = cos(u.pose.w), s = sin(u.pose.w);
    p = mat2(c, -s, s, c) * p;
    // The drawing fills the middle 60 % of its texture.
    vec2 m = p * 0.6 + 0.5;
    float near_ = soft(m, 0.016), mid = soft(m, 0.05), far_ = soft(m, 0.12);
    float glow = soft(m, 0.26);
    if (glow < 0.003) return vec3(0.0);

    const float e = 0.05;
    vec2 slope = vec2(soft(m + vec2(e, 0.0), 0.07) - soft(m - vec2(e, 0.0), 0.07), soft(m + vec2(0.0, e), 0.07) - soft(m - vec2(0.0, e), 0.07));
    float steep = length(slope);
    vec2 outward = -slope / max(steep, 1e-4);

    vec2 root = u.origin.xy * 0.5;
    vec2 from = p - root;
    float r = length(from);
    vec2 ring = from / max(r, 1e-3);
    float bend = smoothstep(0.02, 0.5, steep);
    // The fibres fan out of the root and lean a little with the surface, so they follow its body.
    ring = normalize(ring + vec2(-outward.y, outward.x) * bend * 0.03);

    // The drawing, its edge melting into its own glow as an overexposed one does.
    float spread = mix(0.004, 0.009, wake) * bend;
    vec3 sharp = vec3(cover(m - outward * spread, 0.6), cover(m, 0.6), cover(m + outward * spread, 0.6));
    float inside = smoothstep(0.1, 0.9, sharp.g) * smoothstep(0.3, 0.86, near_ + 0.14);

    float deep = 0.3 * smoothstep(0.5, 1.0, near_) + 0.35 * smoothstep(0.5, 1.0, mid) + 0.35 * smoothstep(0.42, 0.92, far_);
    float lip = 1.0 - smoothstep(0.5, 1.0, mid);
    vec2 sun = normalize(vec2(-0.55, -0.83));
    float facing = 0.5 + 0.5 * dot(outward, sun);

    // Long soft streaks with fine ones inside them.
    float stretch = r * 0.22 + seed * 3.0;
    float broad = fibres(ring * 8.5 + seed * 9.0 + stretch);
    float fine = fibres(ring * 34.0 + seed * 4.0 + stretch * 1.6);
    float split = fibres(ring * 8.5 + seed * 9.0 + stretch + 0.16);
    float streak = mix(0.4, smoothstep(0.28, 0.76, broad) * (0.45 + 1.0 * fine), u.pale.a);
    float reach = exp(-r * r * mix(2.1, 1.5, wake));
    float bow = exp(-pow((r - 0.62 - 0.16 * broad) / 0.3, 2.0));

    float body = inside * (0.1 + streak * (0.34 + 0.95 * reach + 0.42 * bow) + lip * (0.1 + 0.46 * facing * facing));

    vec3 cool = vivid(u.cool.rgb, 1.9);
    vec3 dusk = cool * cool * vec3(0.6, 0.68, 1.05);
    vec3 pale = vivid(u.pale.rgb, 1.15);
    vec3 gold = vivid(u.warm.rgb, 1.35);
    vec3 ember = vivid(mix(gold, vec3(1.0, 0.1, 0.16), 0.62), 1.35);
    vec3 tint = mix(dusk, cool, smoothstep(0.05, 0.42, body));
    tint = mix(tint, pale, smoothstep(0.62, 1.25, body) * 0.75);
    // On the side away from the light the streaks go through their fire: ember, gold, then white.
    float turned = smoothstep(0.02, 0.2, split - broad) + smoothstep(0.55, 0.78, fibres(p * 1.4 + seed * 7.0 + 2.0));
    float zone = clamp(turned, 0.0, 1.0) * smoothstep(0.62, 0.2, facing * (0.4 + 0.6 * bend) + 0.3 * (1.0 - bend)) * smoothstep(0.16, 0.45, r);
    tint = mix(tint, mix(ember, gold, smoothstep(0.2, 0.75, body)), zone * smoothstep(0.1, 0.4, body));
    // The edge's own fringe, only where it turns from the light.
    vec3 fringe = (sharp - sharp.g) * vec3(1.0, 0.0, 1.0) * (1.0 - facing);

    float white = pow(clamp(body / 1.35, 0.0, 1.0), 2.6);
    vec3 halo = mix(cool, dusk, 0.25) * (pow(far_, 1.3) * pow(1.0 - far_, 1.2) * 1.5 + pow(glow, 1.5) * 0.42) * (1.0 - 0.85 * inside);
    vec3 lit = tint * body * 1.75 + halo + max(fringe, 0.0) * 0.45;
    // Toned on its strongest channel, so a deep colour stays that colour as it brightens; only the hottest whitens.
    float top = max(lit.r, max(lit.g, lit.b));
    lit *= (1.0 - exp(-top * mix(1.25, 1.75, wake))) / max(top, 1e-4);
    return 1.0 - (1.0 - lit) * (1.0 - min(white * mix(0.85, 1.1, wake), 1.0));
}

void main() {
    vec2 px = qt_TexCoord0 * u.box.xy;
    vec3 lit = light(px);

    // Under the pointer the light comes apart into its dots, each in the colour it holds (the references' print).
    if (u.hand.z > 0.004) {
        vec2 d = px - u.hand.xy * u.box.xy;
        float field = u.hand.z * exp(-dot(d, d) / (u.hand.w * u.hand.w) * 1.7);
        if (field > 0.01) {
            float pitch = clamp(u.pose.z * 0.016, 4.0, 6.5);
            vec2 cell = floor(px / pitch);
            float seed = hash(cell), seed2 = hash(cell + 41.7);
            vec2 away = d / (length(d) + 20.0);
            vec2 centre = (cell + 0.5) * pitch;
            vec3 held = light(centre - away * field * u.hand.w * 0.1 * (0.4 + seed));
            float level = max(held.r, max(held.g, held.b));
            vec3 hue = 0.5 + 0.5 * cos(6.2832 * (seed2 + vec3(0.0, 0.33, 0.67)));
            held = mix(held, held * (0.45 + 1.25 * hue), 0.5 * field);
            float size = mix(0.14, 0.46, level);
            float dot_ = 1.0 - smoothstep(size - 0.09, size + 0.09, length(fract(px / pitch) - 0.5));
            lit = mix(lit, held * dot_ * 1.35, smoothstep(0.1, 0.65, field + (seed - 0.5) * 0.3));
        }
    }

    lit *= smoothstep(0.0, max(u.origin.z, 1e-4), qt_TexCoord0.x) * smoothstep(0.0, max(u.origin.w, 1e-4), qt_TexCoord0.y);
    float grain = (hash(floor(px) + u.warm.a * 37.0) - 0.5) * 0.022;

    vec2 q = abs(px - u.box.xy * 0.5) - u.box.xy * 0.5 + u.box.z;
    float edge = min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - u.box.z;
    float shape = clamp(0.5 - edge, 0.0, 1.0) * u.qt_Opacity;

    vec3 rgb;
    if (u.box.w > 0.5) {
        // Ink on paper: the light's own colour laid on as pigment, its white left as the paper.
        float amount = max(lit.r, max(lit.g, lit.b));
        vec3 hue = lit / max(amount, 1e-3);
        float ink = amount * (1.0 - 0.72 * min(lit.r, min(lit.g, lit.b)));
        rgb = mix(u.ground.rgb, hue * u.ground.rgb * 0.92, clamp(ink * 1.1, 0.0, 1.0)) + grain;
        fragColor = vec4(clamp(rgb, 0.0, 1.0), 1.0) * shape * max(u.ground.a, clamp(ink * 1.3, 0.0, 1.0));
        return;
    }
    rgb = 1.0 - (1.0 - u.ground.rgb * u.ground.a) * (1.0 - lit);
    float alpha = max(u.ground.a, max(lit.r, max(lit.g, lit.b)));
    fragColor = vec4(clamp(rgb + grain * alpha, 0.0, 1.0), alpha) * shape;
}
