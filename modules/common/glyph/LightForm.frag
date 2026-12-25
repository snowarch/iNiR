#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 box;
    vec4 rim;
    vec4 warm;
    vec4 groundColour;
    vec4 pose;
    vec4 lean;
} u;

const float PI = 3.14159265;

float hash(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
               mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fibres(vec2 p) {
    return 0.55 * noise(p) + 0.3 * noise(p * 2.13 + 7.1) + 0.15 * noise(p * 4.31 + 3.7);
}

vec3 vivid(vec3 c, float amount) {
    float grey = dot(c, vec3(0.3, 0.59, 0.11));
    return clamp(mix(vec3(grey), c, amount), 0.0, 1.0);
}

mat2 turn(float a) {
    float c = cos(a), s = sin(a);
    return mat2(c, -s, s, c);
}

vec2 petal(vec2 p, float angle, float len, float wide, float seed) {
    p = turn(angle) * p;
    float t = p.x / len;
    float across = p.y / len;
    across += 0.05 * sin(t * 3.4 + seed * 5.0) * t;
    float w = wide * pow(clamp(t, 0.0, 1.0), 0.62) * pow(clamp(1.0 - t, 0.0, 1.0), 0.36) * 1.9;
    w *= 1.0 + 0.035 * sin(t * 19.0 + seed * 11.0);
    float d = abs(across) - w;
    float tip = max(t - 1.0, -t);
    d = t > 0.0 && t < 1.0 ? d : length(vec2(max(tip, 0.0), across));
    float inside = smoothstep(0.006, -0.006, d);
    float fan = across / max(w, 0.02);
    float lines = fibres(vec2(fan * 9.0 + seed * 13.0, t * 1.5));
    float veins = pow(lines, 1.7) * 1.9;
    float body = inside * (0.1 + veins * (0.95 * exp(-t * 1.55) + 0.24) + 0.5 * smoothstep(0.09, 0.0, -d) * (0.3 + 0.7 * t));
    float halo = exp(-max(d, 0.0) * 15.0) * (1.0 - inside) * smoothstep(-0.1, 0.35, t) * 0.5;
    return vec2(body, halo);
}

vec2 bloom(vec2 p) {
    vec2 sum = vec2(0.0);
    for (int i = 0; i < 6; i++) {
        float k = float(i);
        sum += petal(p, k * PI / 3.0 + 0.16 * sin(k * 2.3), 1.0 + 0.1 * sin(k * 1.9 + 1.0), 0.34, k + 1.0) * 0.8;
    }
    for (int i = 0; i < 5; i++) {
        float k = float(i);
        sum += petal(p, k * PI / 2.5 + 0.5, 0.56 + 0.05 * sin(k * 3.1), 0.3, k + 9.0) * 0.55;
    }
    sum.x *= mix(0.34, 1.0, smoothstep(0.02, 0.42, length(p)));
    sum.x += 0.75 * exp(-dot(p, p) * 130.0);
    return sum;
}

vec2 iris(vec2 p) {
    float r = length(p);
    float a = atan(p.y, p.x) / (2.0 * PI);
    vec2 ring = vec2(cos(a * 2.0 * PI), sin(a * 2.0 * PI));
    float warp = 0.02 * noise(ring * 6.0 + 2.0);
    float pupil = smoothstep(0.3, 0.335, r + warp);
    float limb = smoothstep(1.0, 0.955, r);
    float lines = fibres(vec2(noise(ring * 21.0 + r * 0.7) * 9.0 + ring.x * 17.0, ring.y * 17.0 + r * 1.2));
    float crypt = smoothstep(0.3, 0.8, noise(ring * 5.0 + vec2(r * 4.0, 1.0)));
    float body = pupil * limb * (0.06 + pow(lines, 1.65) * 1.9 * (0.22 + 0.9 * exp(-pow((r - 0.43) / 0.17, 2.0)) + 0.34 * crypt));
    body += pupil * 0.7 * exp(-pow((r - 0.335) / 0.018, 2.0));
    body += limb * 0.42 * exp(-pow((r - 0.955) / 0.03, 2.0));
    float halo = exp(-max(r - 1.0, 0.0) * 8.5) * step(0.97, r) * 0.6;
    return vec2(body, halo);
}

vec2 eclipse(vec2 p) {
    float r = length(p);
    float a = atan(p.y, p.x);
    float facing = 0.5 + 0.5 * cos(a + 2.2);
    float side = pow(facing, 2.6);
    vec2 ring = p / max(r, 1e-3);
    float lines = fibres(ring * 13.0 + r * 0.25);
    float out_ = max(r - 1.0, 0.0);
    float lit = step(1.0, r) + smoothstep(0.985, 1.0, r) * (1.0 - step(1.0, r));
    float corona = exp(-out_ * mix(17.0, 2.5, side)) * (0.14 + 1.35 * side) * mix(1.0, 0.45 + lines * 1.2, smoothstep(0.0, 0.35, out_));
    float edge = exp(-pow((r - 1.0) / 0.016, 2.0)) * (0.2 + 1.15 * side);
    float inner = exp(-max(1.0 - r, 0.0) * 15.0) * step(r, 1.0) * side * 0.32;
    float halo = exp(-out_ * 4.6) * step(1.0, r) * (0.1 + 0.6 * side);
    return vec2(lit * corona + edge + inner, halo);
}

float slab(vec2 p, vec2 half_, float r) {
    vec2 q = abs(p) - half_ + r;
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

vec2 panes(vec2 p) {
    p.x *= 1.0 + 0.2 * p.x;
    p.y *= 1.0 - 0.26 * p.x;
    vec2 sum = vec2(0.0);
    for (int i = 0; i < 4; i++) {
        vec2 at = vec2(i % 2 == 0 ? -0.46 : 0.46, i < 2 ? -0.46 : 0.46);
        vec2 q = p - at;
        float d = slab(q, vec2(0.405), 0.07);
        float inside = smoothstep(0.006, -0.006, d);
        float beam = (p.x * 0.8 + p.y * 0.62) * 1.5;
        float lines = fibres(vec2(beam * 4.6, (p.x - p.y) * 0.6 + float(i) * 0.35));
        float sweep = 0.5 + 0.5 * sin(beam * 2.1 + float(i) * 0.5 - 0.5);
        float body = inside * (0.09 + pow(lines, 1.6) * 1.35 * (0.26 + 0.95 * sweep) + 0.62 * smoothstep(0.05, 0.0, -d) * (0.35 + 0.65 * sweep));
        sum += vec2(body, exp(-max(d, 0.0) * 20.0) * (1.0 - inside) * 0.34);
    }
    return sum;
}

// A screen of character cells, each as full as the light that crosses it.
vec2 cells(vec2 p) {
    vec2 cell = vec2(0.132, 0.27);
    vec2 id = floor(p / cell);
    vec2 at = (id + 0.5) * cell;
    vec2 q = p - at;
    float wave = 0.5 + 0.5 * sin(at.x * 3.1 + at.y * 2.3 + 1.6 * noise(at * 1.7 + 4.0));
    float lit = wave * exp(-dot(at, at) * 0.62) * (0.55 + 0.75 * hash(id + 3.0));
    float level = floor(clamp(lit * 1.5, 0.0, 1.0) * 4.0 + 0.5) / 4.0;
    // A dot, a line at the foot, half a block, a whole one.
    vec2 half_ = level < 0.2 ? vec2(0.012) : cell * vec2(0.41, level < 0.4 ? 0.05 : level < 0.7 ? 0.2 : 0.42);
    q.y -= level < 0.2 ? 0.0 : cell.y * 0.42 - half_.y;
    vec2 d = abs(q) - half_;
    float inside = smoothstep(0.005, -0.005, max(d.x, d.y));
    float screen = smoothstep(1.32, 1.05, max(abs(at.x), abs(at.y)));
    return vec2(inside * screen * (0.12 + lit * 1.5), lit * screen * 0.3 * exp(-max(max(d.x, d.y), 0.0) * 9.0));
}

vec2 shine(vec2 p) {
    float kind = u.lean.z;
    if (kind < 0.5) return bloom(p);
    if (kind < 1.5) return iris(p);
    if (kind < 2.5) return eclipse(p);
    if (kind < 3.5) return panes(p);
    return cells(p);
}

void main() {
    vec2 px = qt_TexCoord0 * u.box.xy;
    float unit = min(u.box.x, u.box.y) * u.pose.z;
    vec2 centre = u.pose.xy * u.box.xy + u.lean.xy * unit * 0.05;
    vec2 p = turn(u.pose.w) * ((px - centre) / max(unit, 1.0));
    float wake = u.rim.a;

    float spread = mix(0.004, 0.015, wake);
    vec2 r = shine(p * (1.0 + spread));
    vec2 g = shine(p);
    vec2 b = shine(p * (1.0 - spread));
    vec3 body = mix(vec3(g.x), vec3(r.x, g.x, b.x), 0.62);
    vec3 halo = vec3(g.y);

    vec3 cool = vivid(u.rim.rgb, 1.7);
    cool = mix(cool * cool * vec3(0.8, 0.8, 1.15), cool, smoothstep(0.12, 0.7, g.x));
    vec3 sun = vivid(u.warm.rgb, 1.25);
    vec3 ember = vivid(mix(sun, vec3(1.0, 0.16, 0.12), 0.55), 1.2);
    float zone = smoothstep(0.46, 0.86, fibres(p * 1.7 + u.lean.w * 3.1));
    float heat = clamp(g.x, 0.0, 1.0);
    vec3 fire = mix(ember, sun, smoothstep(0.12, 0.5, heat));
    vec3 tint = mix(cool, fire, zone * smoothstep(0.03, 0.3, g.x));

    vec3 white = pow(clamp(body / 1.1, 0.0, 1.0), vec3(2.2));
    vec3 lit = tint * body * 1.7 + white * 1.25 + cool * halo * 1.25;
    lit = 1.0 - exp(-lit * mix(1.15, 1.7, wake));
    vec3 rgb = 1.0 - (1.0 - u.groundColour.rgb) * (1.0 - lit);
    rgb += (hash(floor(px) + u.lean.w) - 0.5) * 0.02;

    float r0 = u.box.z;
    vec2 q = abs(px - u.box.xy * 0.5) - u.box.xy * 0.5 + r0;
    float edge = min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r0;
    float alpha = clamp(0.5 - edge, 0.0, 1.0) * u.qt_Opacity;
    fragColor = vec4(clamp(rgb, 0.0, 1.0) * alpha, alpha);
}
