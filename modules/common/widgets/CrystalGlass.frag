#version 440
#extension GL_GOOGLE_include_directive : require
// CrystalGlass: a slab of cut glass in one pass (CrystalGlass.qml). It bends the picture behind it (`behind`, the
// screen's wallpaper, small and mipmapped, so any blur is a dozen taps and no offscreen texture), lights its walls and
// its face (Crystal.glsl) and never draws past the surface's own rounded box.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    // xy: the surface's size; z: the wall's thickness; w: one device pixel, all in item units.
    vec4 box;
    // Corner radii: upper left, upper right, lower right, lower left.
    vec4 radii;
    // xy: how far the face sits toward -x, -y (as a slab seen from above shows its near wall), -1..1; z: the key light's
    // angle (radians, y down); w: how far the wall bends what is behind it, in item units.
    vec4 pose;
    // x: light, y: dispersion, z: iridescence, 0..1 and past it; w: 1 on a light scheme.
    vec4 look;
    // The glass's own colour, not premultiplied; a: how much of it covers what is behind.
    vec4 tone;
    // What is behind, pressed toward the glass's tone: x contrast, y brightness, z saturation (each 0 for none);
    // w: the luminance the light inside the face is held under (1: not held).
    vec4 press;
    // Where each channel of the two sheets of light dies; a: unused.
    vec4 reachA;
    vec4 reachB;
    // The surface on the screen: xy its place, zw the screen's size.
    vec4 place;
    // x: 1 once `behind` is there; y: the blur's radius in item units; zw: the picture's size in pixels.
    vec4 back;
} u;
layout(binding = 1) uniform sampler2D behind;

#include "Crystal.glsl"

float slab(vec2 p, vec2 lo, vec2 hi, vec4 r) {
    vec2 c = 0.5 * (lo + hi);
    vec2 h = max(0.5 * (hi - lo), vec2(0.0));
    vec2 d = p - c;
    float k = d.x < 0.0 ? (d.y < 0.0 ? r.x : r.w) : (d.y < 0.0 ? r.y : r.z);
    k = min(k, min(h.x, h.y));
    vec2 q = abs(d) - h + k;
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - k;
}

vec2 slabNormal(vec2 p, vec2 size, vec4 r) {
    vec2 h = 0.5 * size;
    vec2 d = p - h;
    float k = d.x < 0.0 ? (d.y < 0.0 ? r.x : r.w) : (d.y < 0.0 ? r.y : r.z);
    k = min(max(k, 1.5 * u.box.z), min(h.x, h.y));
    vec2 q = abs(d) - h + k;
    vec2 g = min(q.x, q.y) > 0.0 ? normalize(q) : q.x > q.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
    return g * vec2(d.x < 0.0 ? -1.0 : 1.0, d.y < 0.0 ? -1.0 : 1.0);
}

float ign(vec2 p) {
    return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

// The picture as the screen shows it: cropped to fill.
vec2 sceneUv(vec2 p) {
    vec2 screen = max(u.place.zw, vec2(1.0));
    vec2 fit = max(u.back.zw, vec2(1.0));
    vec2 cover = fit * max(screen.x / fit.x, screen.y / fit.y);
    return clamp((u.place.xy + p - 0.5 * screen) / cover + 0.5, 0.0, 1.0);
}

void main() {
    vec2 size = max(u.box.xy, vec2(1.0));
    vec2 p = qt_TexCoord0 * size;
    float px = max(u.box.w, 1e-3);
    float outer = slab(p, vec2(0.0), size, u.radii);
    float cover = clamp(0.5 - outer / px, 0.0, 1.0);
    if (cover <= 0.0) {
        fragColor = vec4(0.0);
        return;
    }
    float wall = max(u.box.z, 0.0);
    vec2 lean = clamp(u.pose.xy, -1.0, 1.0) * wall;
    vec2 lo = vec2(wall) - lean;
    vec2 hi = size - vec2(wall) - lean;
    float face = slab(p, lo, hi, max(u.radii - vec4(wall), vec4(0.35 * min(wall, max(u.radii.x, u.radii.z)))));
    float depth = max(-outer, 0.0);
    // 0 on the silhouette, 1 where the face begins, even where the two walls differ in width.
    float t = face <= 0.0 ? 1.0 : clamp(depth / max(depth + face, 1e-3), 0.0, 1.0);
    vec2 n = slabNormal(p, size, u.radii);
    vec2 at = p / size - 0.5;
    vec2 q = (p - 0.5 * size) / min(size.x, size.y);
    float inFace = clamp(0.5 - face / px, 0.0, 1.0);
    bool paper = u.look.w > 0.5;
    float key = u.pose.z;
    vec3 look = u.look.xyz;

    vec4 glass = vec4(u.tone.rgb * u.tone.a, u.tone.a);
    if (u.back.x > 0.5) {
        // One walk for the blur and the split: each tap is a wavelength of its own in the wall, so the picture leaves it
        // as a spectrum; on the face the taps are white and it is a plain blur.
        float bend = u.pose.w * crystalBend(t);
        float perTexel = max(u.back.z / max(u.place.z, 1.0), u.back.w / max(u.place.w, 1.0));
        float radius = u.back.y;
        float split = 0.65 * look.y;
        float inWall = smoothstep(0.0, 0.25, bend / max(u.pose.w, 1e-3)) * step(1e-3, u.pose.w);
        float spread = max(radius, inWall * bend * 0.12);
        float level = max(0.0, log2(max(spread * perTexel * 0.8, 1.0)));
        vec3 sum = vec3(0.0);
        vec3 weight = vec3(0.0);
        const int TAPS = 14;
        for (int i = 0; i < TAPS; ++i) {
            float f = (float(i) + 0.5) / float(TAPS);
            float a = float(i) * 2.39996323;
            vec2 o = vec2(cos(a), sin(a)) * sqrt(f) * spread;
            float w = fract(f * 5.0 + 0.1);
            vec3 hue = clamp(vec3(1.6 - 3.4 * w, 1.0 - abs(w - 0.5) * 3.0, 3.4 * w - 1.8), 0.0, 1.0) + 0.02;
            hue = mix(vec3(1.0), hue, inWall * min(1.0, 2.0 * look.y));
            sum += textureLod(behind, sceneUv(p - n * bend * (1.0 + split * (w - 0.5)) + o), level).rgb * hue;
            weight += hue;
        }
        vec3 seen = sum / weight;
        // The wall is clearer than the face: it carries no text, so the press and the glass's own colour thin there.
        float toFace = smoothstep(0.35, 1.0, t);
        vec3 press = u.press.xyz * mix(0.35, 1.0, toFace);
        seen = mix(vec3(dot(seen, vec3(0.2126, 0.7152, 0.0722))), seen, 1.0 + press.z);
        seen = clamp((seen - 0.5) * (1.0 + press.x) + 0.5 + press.y, 0.0, 1.0);
        float veil = u.tone.a * mix(0.55, 1.0, toFace);
        glass = vec4(mix(seen, u.tone.rgb, veil), 1.0);
    }

    // The slab's body: its walls take light away before they give it back, most on the side turned from the key.
    float inSlab = 1.0 - inFace;
    float away = 0.5 - 0.5 * cos(atan(n.y, n.x) - key);
    float shade = inSlab * (paper ? 0.04 + 0.10 * away : 0.10 + 0.26 * away) * smoothstep(0.0, 0.35, t);
    glass.rgb *= 1.0 - shade;
    glass.rgb *= 1.0 - inFace * (paper ? 0.02 : 0.10) * exp(face / max(0.9 * wall, 1.0));

    vec3 light = crystalWall(n, at, t, key, look) * inSlab;
    vec3 inner = crystalFace(at, q, key, look, u.reachA.rgb, u.reachB.rgb) * (0.35 + 0.65 * inFace);
    vec3 lines = wall > 0.0 ? crystalLines(n, at, depth / px, face / px, key, look) : vec3(0.0);

    vec3 base = glass.a > 1e-3 ? glass.rgb / glass.a : u.tone.rgb;
    vec3 lit;
    if (paper) {
        lit = crystalFilmOver(base, inner + light);
        lit = mix(lit, vec3(1.0), clamp(dot(lines, vec3(0.333)) * 0.9, 0.0, 1.0));
        lit *= 1.0 - 0.16 * (1.0 - smoothstep(0.4, 1.6, depth / px)) * away;
    } else {
        // Text stands on the face: held there, the light keeps its colour and gives up its white, but by the lip, where
        // nothing is written, it burns.
        vec2 in2 = exp(-max(0.5 * (hi - lo) - abs(p - 0.5 * (lo + hi)), vec2(0.0)) / max(0.9 * wall, 3.0));
        float rim = 1.0 - (1.0 - in2.x) * (1.0 - in2.y);
        float held = u.press.w < 1.0 ? inFace * (1.0 - 0.6 * rim) : 0.0;
        inner -= 0.65 * held * min(inner.r, min(inner.g, inner.b));
        base = crystalDye(base, inner, held);
        lit = crystalHold(crystalScreen(base, inner * (1.0 + 0.5 * held)), base, mix(1.0, u.press.w, max(held, inFace * step(u.press.w, 0.99) * 0.25)));
        lit = crystalScreen(lit, light + lines);
    }
    lit += (ign(floor(p / px)) - 0.5) / 255.0;
    // Where nothing is behind (the compositor's blur, or no wallpaper) the light itself covers.
    vec3 added = max(lit - base, vec3(0.0));
    float top = max(added.r, max(added.g, added.b));
    float alpha = u.back.x > 0.5 ? 1.0 : glass.a + (1.0 - glass.a) * clamp(0.45 * top + 0.8 * shade, 0.0, 1.0);
    vec3 rgb = u.back.x > 0.5 ? lit : glass.rgb + added;
    fragColor = vec4(clamp(rgb, 0.0, 1.0), alpha) * cover * u.qt_Opacity;
}
