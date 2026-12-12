#version 440
// What GlyphCompose needs to know of the whole picture, in two texels. Left: the background colour to cut away
// (alpha 1 when there is one). Right: the darkest and lightest levels of what is left, and its mean.
// After winchxyz/afterglyph (MIT): its border key and its tonal range, read here from a 16x16 grid of cell averages.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    // x: background 0 by itself, 1 keep all, 2 remove dark, 3 remove light; y: 1 swaps light and dark, and a
    // quarter more says the subject is flat (a word): its darkest letter keeps a third of the ink;
    // zw: where the cut starts and ends, as a colour distance.
    vec4 mode;
    float sampleLod;
} u;
layout(binding = 1) uniform sampler2D picture;

float luma(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }
float separation(vec3 a, vec3 b) {
    // Equal-luminance colours are still different subjects.
    return distance(a, b);
}

void main() {
    if (u.mode.x > 0.5 && u.mode.x < 1.5 && qt_TexCoord0.x < 0.5) {
        fragColor = vec4(0.0);
        return;
    }
    vec3 sum = vec3(0.0), squares = vec3(0.0);
    float solid = 0.0;
    // Sample the four real edges rather than a ring 3% inside the image.
    if (!(u.mode.x > 0.5 && u.mode.x < 1.5)) for (int i = 0; i < 16; i++) {
        float t = (float(i) + 0.5) / 16.0;
        for (int side = 0; side < 4; side++) {
            vec2 uv = side == 0 ? vec2(t, 0.0) : side == 1 ? vec2(t, 1.0)
                : side == 2 ? vec2(0.0, t) : vec2(1.0, t);
            vec4 s = textureLod(picture, uv, max(1.0, u.sampleLod - 1.0));
            vec3 c = s.rgb / max(s.a, 0.001);
            sum += c * s.a;
            squares += c * c * s.a;
            solid += s.a;
        }
    }
    vec3 edge = sum / max(solid, 0.001);
    float spread = dot(max(squares / max(solid, 0.001) - edge * edge, 0.0), vec3(1.0));
    // Continuous confidence avoids the entire background popping in and out as video borders move.
    float confidence = smoothstep(59.0, 64.0, solid) * (1.0 - smoothstep(0.003, 0.016, spread));
    vec4 key = vec4(edge, confidence);
    if (u.mode.x > 2.5) key = vec4(confidence > 0.5 && luma(edge) > 0.6 ? edge : vec3(1.0), 1.0);
    else if (u.mode.x > 1.5) key = vec4(confidence > 0.5 && luma(edge) < 0.4 ? edge : vec3(0.0), 1.0);
    else if (u.mode.x > 0.5) key.a = 0.0;
    else if (confidence > 0.0) {
        // A flat frame or a near-uniform photograph is not an isolated subject.
        float foreground = 0.0;
        for (int j = 0; j < 8; j++) for (int i = 0; i < 8; i++) {
            vec4 s = textureLod(picture, (vec2(float(i), float(j)) + 0.5) / 8.0, u.sampleLod);
            foreground += s.a * smoothstep(u.mode.z, u.mode.w, separation(s.rgb / max(s.a, 0.001), edge));
        }
        key.a *= smoothstep(0.015, 0.075, foreground / 64.0);
    }

    if (qt_TexCoord0.x < 0.5) {
        fragColor = key;
        return;
    }

    float weight = 0.0, mean = 0.0, square = 0.0;
    for (int j = 0; j < 16; j++) for (int i = 0; i < 16; i++) {
        vec4 s = textureLod(picture, (vec2(float(i), float(j)) + 0.5) / 16.0, u.sampleLod);
        vec3 c = s.rgb / max(s.a, 0.001);
        float m = s.a;
        m *= mix(1.0, smoothstep(u.mode.z, u.mode.w, separation(c, key.rgb)), key.a);
        float l = luma(c);
        if (u.mode.y > 0.5) l = 1.0 - l;
        weight += m;
        mean += l * m;
        square += l * l * m;
    }
    mean /= max(weight, 0.001);
    float sigma = sqrt(max(square / max(weight, 0.001) - mean * mean, 0.0));
    // Keep an exposure floor and headroom even on flat or very dark scenes.
    // A minimum span also damps exposure changes between neighbouring video frames.
    float low = clamp(mean - max(1.8 * sigma, 0.12), 0.0, 0.72);
    float high = clamp(mean + max(2.0 * sigma, 0.15), low + 0.20, 1.0);
    if (fract(u.mode.y) > 0.1) low = max(low - 0.5 * (high - low), 0.0);
    fragColor = vec4(low, high, mean, 1.0);
}
