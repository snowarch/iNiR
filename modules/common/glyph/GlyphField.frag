#version 440
// One pass of GlyphField: the picture where nothing touches it, its glyphs where the pointer went or the veil passes.
// The pointer leaves a wake of twelve points; each turns the picture round itself and loosens it into cells.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 box;     // px size, corner radius, cell pitch in px
    vec4 hand;    // which hand (0 type, 1 dash, 2 coin, 3 tile, 4 dust), glyphs at rest, 1 with a picture, reach in px
    vec4 veil;    // how far the veil has gone, where it starts (0..1), colour the pointer brings out
    vec4 inkA;    // rgb, a = strength on an empty ground
    vec4 inkB;
    vec4 inkC;
    mat4 wakeA;   // columns: x, y in px, strength, turn in radians
    mat4 wakeB;
    mat4 wakeC;
} u;
layout(binding = 1) uniform sampler2D picture;

float hash(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
vec4 point(int i) { return i < 4 ? u.wakeA[i] : i < 8 ? u.wakeB[i - 4] : u.wakeC[i - 8]; }

float field(vec2 p) {
    float keep = 1.0, k = 1.0 / (u.hand.w * u.hand.w);
    for (int i = 0; i < 12; i++) {
        vec4 w = point(i);
        vec2 d = p - w.xy;
        keep *= 1.0 - clamp(w.z, 0.0, 1.0) * exp(-dot(d, d) * k * 1.5);
    }
    return 1.0 - keep;
}
vec2 swim(vec2 p) {
    float k = 1.0 / (u.hand.w * u.hand.w);
    for (int i = 0; i < 12; i++) {
        vec4 w = point(i);
        if (abs(w.w) < 0.002) continue;
        vec2 d = p - w.xy;
        float a = w.w * exp(-dot(d, d) * k * 2.6);
        p = w.xy + vec2(d.x * cos(a) - d.y * sin(a), d.x * sin(a) + d.y * cos(a));
    }
    return p;
}
vec4 art(vec2 px, float lod) { return textureLod(picture, clamp(px / u.box.xy, vec2(0.002), vec2(0.998)), lod); }
float level(vec3 c) { return 0.55 * max(c.r, max(c.g, c.b)) + 0.45 * dot(c, vec3(0.299, 0.587, 0.114)); }

// Three by five letters, light to heavy: - : + x S 0 X 8.
float letter(vec2 f, float l, float seed) {
    float s = clamp(l, 0.0, 1.0) * 6.4 + seed * 1.5;
    float n = s < 1.0 ? 448.0 : s < 2.0 ? 1040.0 : s < 3.0 ? 1488.0 : s < 4.0 ? 2728.0
        : s < 5.2 ? 14478.0 : s < 6.2 ? 31599.0 : s < 7.0 ? 23213.0 : 31727.0;
    vec2 g = floor(f * vec2(4.0, 6.0) - vec2(0.5));
    if (g.x < 0.0 || g.x > 2.0 || g.y < 0.0 || g.y > 4.0) return 0.0;
    return mod(floor(n / exp2(14.0 - g.y * 3.0 - g.x)), 2.0);
}
float rounded(vec2 p, vec2 size, float r) {
    vec2 q = abs(p - size * 0.5) - size * 0.5 + r;
    return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

void main() {
    vec2 size = max(u.box.xy, vec2(1.0));
    vec2 px = qt_TexCoord0 * size;
    float kind = u.hand.x, pitch = max(u.box.w, 1.0);
    bool veiled = u.veil.x > 0.0005, pictured = u.hand.z > 0.5;
    if (!veiled && u.hand.y < 0.001 && field(px) < 0.02) { fragColor = vec4(0.0); return; }

    vec2 step_ = kind < 0.5 ? vec2(pitch * 0.66667, pitch) : vec2(pitch);
    vec2 at = px / step_;
    if (kind > 1.5 && kind < 2.5) at.x += 0.5 * mod(floor(at.y), 2.0);
    vec2 cell = floor(at), f = at - cell;
    vec2 centre = (cell + 0.5) * step_;
    if (kind > 1.5 && kind < 2.5) centre.x -= 0.5 * step_.x * mod(cell.y, 2.0);
    float seed = hash(cell), seed2 = hash(cell + 41.7);
    float near_ = field(centre);

    vec4 held = vec4(0.0);
    vec3 c = vec3(0.0);
    float l = 0.0;
    if (pictured) {
        held = art(swim(centre), max(0.0, log2(pitch) - 0.6));
        c = held.rgb / max(held.a, 0.001);
        l = level(c) * smoothstep(0.02, 0.5, held.a);
    }

    // Loosened cells: the pointer's, the few that stand at the light's edge at rest, and the veil's.
    float gate = mix(0.14, 0.46, seed);
    float on = smoothstep(gate - 0.06, gate + 0.06, near_);
    // At rest a few stand in the dark just outside the light: ink only, nothing of the picture is covered.
    float fringe = smoothstep(0.035, 0.12, l) * (1.0 - smoothstep(0.16, 0.34, l));
    float still = step(seed * 0.95 + 0.05, u.hand.y * fringe) * (1.0 - on);
    float broken = 0.0, gone = 0.0;
    if (veiled) {
        float front = u.veil.x * 1.75 - length(centre - u.veil.yz * size) / length(size);
        broken = smoothstep(0.0, 0.16, front - seed * 0.14);
        gone = smoothstep(0.2, 0.46, front - seed2 * 0.26);
        on = max(on, broken);
    }
    float ground = veiled ? on : smoothstep(0.1, 0.5, field(px));
    if (max(max(on, ground), still) < 0.004) { fragColor = veiled ? art(px, 0.0) * u.qt_Opacity : vec4(0.0); return; }

    // The mark of the cell.
    float mark;
    vec2 p = f - 0.5;
    float soft = 0.7 / pitch;
    if (kind < 0.5) mark = letter(f, l, seed2);
    else if (kind < 1.5) {
        float lit = step(seed2 * 0.62, l + 0.06);
        bool right = hash(cell + vec2(1.0, 0.0) + 41.7) * 0.62 <= l && hash(cell + 7.3) < 0.2 + l * 0.6;
        bool left = hash(cell - vec2(1.0, 0.0) + 7.3) < 0.2 + l * 0.6;
        float wide = (p.x > 0.0 && right) || (p.x < 0.0 && left) ? 0.5 : 0.3;
        mark = lit * step(abs(p.x), wide) * (1.0 - smoothstep(0.26 - soft, 0.26 + soft, abs(p.y)));
    } else if (kind < 2.5) {
        float r = 0.16 + 0.31 * sqrt(clamp(l, 0.0, 1.0)), d = length(p);
        mark = (1.0 - smoothstep(r - soft, r + soft, d)) * (1.0 - 0.5 * smoothstep(0.13, 0.05, abs(d - r * 0.5)) * step(0.3, r));
    } else if (kind < 3.5) {
        float h = 0.14 + 0.31 * sqrt(clamp(l, 0.0, 1.0));
        vec2 q = abs(p) - h + 0.1;
        mark = 1.0 - smoothstep(-soft, soft, length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - 0.1);
    } else {
        float a = seed2 * 6.2831853, r = mix(0.16, 0.42, seed) * (0.45 + 0.65 * l);
        mark = 1.0 - smoothstep(r - soft, r + soft * 1.5, length(p - vec2(cos(a), sin(a)) * 0.16));
        mark *= step(seed2, 0.3 + l);
    }

    // Its ink: the picture's own, and the theme's tones where the pointer is.
    float top = max(c.r, max(c.g, c.b));
    vec3 ink = c / max(top, 0.1) * mix(0.4, 1.06, smoothstep(0.0, 0.8, l));
    float turn = hash(cell + 13.1);
    vec3 tone = turn < 0.4 ? u.inkA.rgb : turn < 0.72 ? u.inkB.rgb : u.inkC.rgb;
    ink = mix(ink, tone * (0.45 + 0.8 * l), u.veil.w * smoothstep(0.2, 0.75, near_));
    float empty = 1.0 - smoothstep(0.03, 0.09, l);

    vec3 rgb;
    float alpha;
    if (pictured) {
        vec4 own = art(swim(px), 0.0);
        vec3 raw = own.rgb / max(own.a, 0.001);
        float lo = level(raw);
        // Light that is solid stays solid; what is left of the rest is the dark the glyphs stand on.
        float stay = kind < 0.5 ? mix(0.12, 1.0, smoothstep(0.6, 0.92, lo)) : kind < 1.5 ? 0.08 : kind < 2.5 ? 0.07 : kind < 3.5 ? 0.12 : 0.42;
        vec4 wide = art(px, 6.0);
        float paper = smoothstep(0.5, 0.82, level(wide.rgb / max(wide.a, 0.001)));
        vec3 under = mix(raw * stay, mix(raw, wide.rgb / max(wide.a, 0.001), 0.6) * 0.86, paper);
        rgb = under;
        if (veiled) rgb = mix(under, max(under, ink), mark * (1.0 - empty));
        rgb += u.inkA.rgb * empty * (1.0 - paper) * near_ * u.inkA.a * (0.045 + 0.26 * mark * (kind < 0.5 ? step(0.25, seed) : step(0.5, seed)));
        if (veiled) {
            // The old surface goes cell by cell: first the ground between the glyphs, then the glyphs.
            float body = mix(1.0, mark * smoothstep(0.02, 0.2, l + 0.05), broken);
            rgb = mix(rgb, max(ink, tone * 0.35), broken * mark);
            alpha = own.a * body * (1.0 - gone);
            vec4 whole = art(px, 0.0);
            vec4 loose = vec4(clamp(rgb, 0.0, 1.0) * alpha, alpha);
            fragColor = mix(whole, loose, on) * u.qt_Opacity;
            return;
        }
        // The dark comes in softly, the glyphs stand cell by cell.
        float m = mark * (1.0 - empty) * max(on, still * 0.8);
        vec3 lit = mix(max(under, ink), c / max(top, 0.1) * 0.62, still);
        alpha = own.a * (ground + m * (1.0 - ground));
        rgb = (rgb * ground * (1.0 - m) + lit * m) / max(ground + m * (1.0 - ground), 0.001);
        on = 1.0;
    } else {
        // No picture: the bare ground answers with a faint print of its glyphs.
        float print_ = kind < 0.5 ? letter(f, 0.0, seed2) * step(0.22, seed) : mark * step(0.35, seed);
        alpha = u.inkA.a * near_ * (0.05 + 0.42 * print_);
        rgb = mix(u.inkA.rgb, tone, 0.5 * u.veil.w);
        on = 1.0;
    }
    float corner = min(u.box.z, min(size.x, size.y) * 0.5);
    float inside = corner > 0.0 ? clamp(0.5 - rounded(px, size, corner), 0.0, 1.0) : 1.0;
    alpha *= on * inside;
    fragColor = vec4(clamp(rgb, 0.0, 1.0) * alpha, alpha) * u.qt_Opacity;
}
