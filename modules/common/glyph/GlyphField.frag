#version 440
// One pass of GlyphField: where the pointer went the picture loses focus and its light sheds grains that drift the
// way the hand moved, in the picture's own colours; then it gathers again. The veil is the same matter leaving for good.
// Only the rectangle the wake touches is drawn (`frame`).
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 box;     // the item: px size, corner radius, mark pitch in px
    vec4 frame;   // the part of it drawn here: x, y, width, height in px
    vec4 hand;    // mark (0 type, 1 dash, 2 coin, 3 tile, 4 dust), paper, 1 with a picture, reach in px
    vec4 veil;    // how far the veil has gone, where it starts (0..1), colour the pointer brings out
    vec4 inkA;    // rgb, a = strength on an empty ground
    vec4 inkB;
    vec4 inkC;
    mat4 wakeA;   // columns: x, y in px, drift x, y in px
    mat4 wakeB;
    vec4 powerA;  // each point's strength
    vec4 powerB;
} u;
layout(binding = 1) uniform sampler2D picture;

float hash(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
vec4 art(vec2 px, float lod) {
    vec4 c = textureLod(picture, clamp(px / u.box.xy, vec2(0.002), vec2(0.998)), lod);
    return vec4(c.rgb / max(c.a, 0.004), c.a);
}
float luma(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }
float rounded(vec2 p, vec2 size, float r) {
    vec2 q = abs(p - size * 0.5) - size * 0.5 + r;
    return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

// How loose the matter is at a point and where it drifts to (z: 0..1).
vec3 stir(vec2 p) {
    float k = 1.6 / (u.hand.w * u.hand.w), keep = 1.0;
    vec2 flow = vec2(0.0);
    float weight = 0.0;
    for (int i = 0; i < 8; i++) {
        float s = i < 4 ? u.powerA[i] : u.powerB[i - 4];
        if (s < 0.004) continue;
        vec4 w = i < 4 ? u.wakeA[i] : u.wakeB[i - 4];
        vec2 d = p - w.xy;
        float e = s * exp(-dot(d, d) * k);
        keep *= 1.0 - e;
        weight += e;
        flow += e * (w.zw + d * 0.2);
    }
    if (u.veil.x > 0.0005) {
        vec2 d = p - u.veil.yz * u.box.xy;
        float far_ = length(d), span = length(u.box.xy);
        float t = clamp((u.veil.x * 1.9 - far_ / span) / 0.8, 0.0, 1.0);
        return vec3((d / max(far_, 1.0) + vec2(0.25, -0.35)) * t * t * u.hand.w * 0.9, t);
    }
    // Doubling back over the same place must not multiply the pointer's velocity.
    return vec3(flow / max(1.0, weight), 1.0 - keep);
}

// The mark a grain is drawn with, `l` its weight 0..1; `soft` one pixel in cell units.
float mark(float kind, vec2 p, float l, float seed, float soft) {
    if (kind < 0.5) {
        // Punctuation in fine strokes: point, dash, plus, slash, cross.
        float n = floor((l * 0.75 + seed * 0.45) * 4.2), w = 0.07, len = 0.27, d;
        vec2 q = abs(p);
        if (n < 1.0) d = length(p) - 0.11;
        else if (n < 2.0) d = max(q.x - len, q.y - w);
        else if (n < 3.0) d = min(max(q.x - len, q.y - w), max(q.y - len, q.x - w));
        else {
            vec2 r = abs(vec2(p.x + p.y, p.x - p.y) * 0.70711);
            d = n < 4.0 ? max(r.x - w, r.y - len * 1.15) : min(max(r.x - len, r.y - w), max(r.y - len, r.x - w));
        }
        return 1.0 - smoothstep(-soft, soft, d);
    }
    if (kind < 1.5) {
        vec2 q = abs(p) - vec2(0.2 + 0.26 * l, 0.09 + 0.05 * l);
        return 1.0 - smoothstep(-soft, soft, length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - 0.03);
    }
    if (kind < 2.5) return 1.0 - smoothstep(-soft, soft, length(p) - (0.1 + 0.32 * sqrt(l)));
    if (kind < 3.5) {
        vec2 q = abs(p) - (0.05 + 0.28 * sqrt(l));
        return 1.0 - smoothstep(-soft, soft, length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - 0.04);
    }
    return 1.0 - smoothstep(-soft, soft, length(p) - (0.08 + 0.2 * l));
}

void main() {
    vec2 size = max(u.box.xy, vec2(1.0));
    vec2 px = u.frame.xy + qt_TexCoord0 * u.frame.zw;
    bool veiled = u.veil.x > 0.0005, pictured = u.hand.z > 0.5;
    vec3 here = stir(px);
    float loose = here.z;
    vec2 flow = here.xy;
    if (loose < 0.006) { fragColor = veiled ? textureLod(picture, px / size, 0.0) * u.qt_Opacity : vec4(0.0); return; }

    float open_ = smoothstep(0.0, 0.85, loose), corner = min(u.box.z, min(size.x, size.y) * 0.5);
    float inside = corner > 0.0 ? clamp(0.5 - rounded(px, size, corner), 0.0, 1.0) : 1.0;

    // The surface out of focus, its colours parting along the drift.
    vec3 ground = vec3(0.0);
    float held = 0.0;
    if (pictured) {
        float blur = open_ * min(u.hand.w * 0.085, 14.0), lod = max(0.0, log2(max(blur, 1.0)) - 0.7);
        vec2 split = flow * 0.05 + vec2(open_ * 0.7, 0.0);
        vec4 sum = vec4(0.0);
        for (int i = 0; i < 7; i++) {
            float a = float(i) * 2.39996, r = sqrt(float(i) / 6.5) * blur;
            vec2 at = px - flow * 0.1 * float(i) / 6.0 + vec2(cos(a), sin(a)) * r;
            vec4 c = art(at, lod);
            c.r = art(at + split, lod).r;
            c.b = art(at - split, lod).b;
            sum += vec4(c.rgb * c.a, c.a);
        }
        ground = sum.rgb / max(sum.a, 0.004);
        held = sum.a / 7.0;
    }

    // Over a bright ground the grains are its shade, over any other its light.
    float day = pictured ? smoothstep(0.62, 0.8, mix(u.hand.y, luma(ground), held)) : 0.0;
    // Three depths of grain: the ones still in their place, the ones on their way, the few that went far.
    vec3 lit = vec3(0.0); // times its cover
    float cover = 0.0;
    for (int i = 0; i < 3; i++) {
        float depth = float(i);
        float kind = i == 0 ? u.hand.x : 4.0;
        float pitch = u.box.w * (i == 0 ? 1.0 : i == 1 ? 0.9 : 1.25);
        vec2 grid = kind < 0.5 ? vec2(pitch * 0.8, pitch) : kind > 0.5 && kind < 1.5 ? vec2(pitch * 1.5, pitch * 0.72) : vec2(pitch);
        // Loose grains never sit in rows: their lattice is turned and each stands off its middle.
        mat2 turned = kind > 3.5 ? (i == 0 ? mat2(0.8776, 0.4794, -0.4794, 0.8776) : i == 1 ? mat2(0.4536, 0.8912, -0.8912, 0.4536) : mat2(0.9689, -0.2474, 0.2474, 0.9689)) : mat2(1.0);
        vec2 q = turned * (px - flow * (i == 0 ? 0.1 : i == 1 ? 0.42 : 0.8)) + depth * 13.7;
        vec2 cell = floor(q / grid), f = q / grid - cell - 0.5;
        float a = hash(cell + depth * 31.0), b = hash(cell + 57.3 + depth * 17.0);
        if (kind > 3.5) f += (vec2(hash(cell + 3.1), hash(cell + 8.9)) - 0.5) * 0.56;
        vec2 home = ((cell + 0.5) * grid - depth * 13.7) * turned;
        float turn = hash(cell + 13.1), tinted = u.veil.w * open_ * step(0.35, b) * (pictured ? 1.0 : 0.6);
        vec3 shade = turn < 0.45 ? u.inkA.rgb : turn < 0.78 ? u.inkB.rgb : u.inkC.rgb;
        float l, w;
        vec3 c;
        if (pictured) {
            vec4 s = art(home, max(0.0, log2(pitch) - 1.0));
            if (s.a < 0.05) continue;
            vec3 wide = art(home, 5.0).rgb;
            float over = luma(s.rgb) - luma(wide);
            // Light and detail shed grains; an even field keeps still but for a few.
            l = max(s.r, max(s.g, s.b));
            float lift = mix(max(over, 0.0), abs(over), day) + 0.3 * length(s.rgb - wide);
            // Graphite on paper has detail in its darkness, even where the source is nearly black.
            float value = mix(l, max(l, 1.0 - l), day);
            w = clamp(0.2 + smoothstep(0.02, 0.24, lift), 0.0, 1.0) * s.a * smoothstep(0.02, 0.16, value);
            // A grain is the light it came from, always a step over the ground it crosses; over a bright one, a step under.
            float bright = min(max(l, max(ground.r, max(ground.g, ground.b))) * 1.18 + 0.08, 1.15);
            c = mix(s.rgb / max(l, 0.05), shade / max(0.05, max(shade.r, max(shade.g, shade.b))), tinted) * bright;
            vec3 ink = mix(s.rgb, shade, tinted);
            c = mix(c, min(ink, mix(vec3(u.hand.y), ground, held) * 0.68), day);
            l = value;
            // One that would not read against that ground stays where it is.
            w *= mix(smoothstep(0.0, 0.1, luma(c) - luma(ground)), 1.0, day);
        } else {
            l = 0.35 + 0.5 * b;
            w = 0.32;
            c = mix(u.inkA.rgb, shade, tinted) * (0.35 + 0.85 * l);
        }
        float chance = open_ * (i == 0 ? 0.95 : i == 1 ? 0.8 : 0.5) * mix(0.1, 1.0, w);
        float born = smoothstep(a * 0.96, a * 0.96 + 0.12, chance);
        if (born < 0.003) continue;
        float heavy = clamp((0.25 + 0.75 * l) * (0.35 + 0.75 * w) * (i == 2 ? 0.75 : 1.0), 0.0, 1.0) * born;
        float m = mark(kind, f, heavy, b, 0.6 / min(grid.x, grid.y)) * born;
        // On their way they thin out.
        float fade = (i == 0 ? 1.0 : i == 1 ? 0.9 : 0.65) * (0.55 + 0.45 * w);
        lit = mix(lit, c, m * fade);
        cover = cover + (1.0 - cover) * m * fade;
    }

    vec4 result;
    if (!pictured) {
        float alpha = u.inkA.a * open_ * (0.05 + 0.6 * cover);
        if (u.hand.y > 0.5) lit *= 0.52;
        result = vec4((u.inkA.rgb * (1.0 - cover) + lit) * alpha, alpha) * inside;
    } else if (veiled) {
        // First its body thins to nothing, then the grains that were it.
        float body = held * (1.0 - smoothstep(0.08, 0.5, loose + (hash(floor(px / 2.0)) - 0.5) * 0.08));
        float stay = 1.0 - smoothstep(0.45, 1.0, loose), dust = cover * stay;
        float alpha = body + (1.0 - body) * dust;
        result = vec4(ground * body * (1.0 - dust) + lit * stay, alpha);
    } else {
        ground *= 1.0 - 0.05 * open_ * (1.0 - day);
        // The lifted grains carry their own coverage across a transparent edge. Only the
        // blurred body stays inside the source, so the wake can leave a dissolving picture.
        float body = held * (1.0 - cover);
        result = vec4(ground * body + lit, body + cover) * smoothstep(0.006, 0.19, loose) * inside;
    }
    fragColor = clamp(result, 0.0, 1.0) * u.qt_Opacity;
}
