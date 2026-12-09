#version 440
// Adapted from skwd-paper (ab6d71d6abaeb0f519003c11ff968c9dc296ed11).
// Source: https://github.com/liixini/skwd-paper
/*
MIT License

Copyright (c) 2025-2026 liixini

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
*/
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float progress;
    float time;
    vec2 aspectRatio;
    vec2 origin;
    vec2 resolution;
    vec4 studioSurface;
    vec4 studioSurfaceVariant;
    vec4 studioPrimary;
    vec4 studioSecondary;
} ubuf;
layout(binding = 1) uniform sampler2D source1;
layout(binding = 2) uniform sampler2D source2;
#define v_uv qt_TexCoord0
#define u_res max(ubuf.resolution, vec2(1.0))
#define u_progress clamp(ubuf.progress, 0.0, 1.0)
#define u_tex_old source1
#define u_tex_new source2
vec4 frag;

const float STUDIO_PI = 3.141592653589793;
const float STUDIO_FIRST = 0.015;
const float STUDIO_LAST = 0.985;
const float STUDIO_SETTLE_SPLIT = 0.72;
const float STUDIO_SETTLE_PEAK = 1.025;
const vec3 STUDIO_IVORY = vec3(0.94509804, 0.92156863, 0.86274510);
const vec3 STUDIO_INK = vec3(0.12549020, 0.12549020, 0.11764706);
const vec3 STUDIO_GRAY_WEIGHTS = vec3(0.2126, 0.7152, 0.0722);

float studio_span(float t, vec2 interval) {
    return clamp((t - interval.x) / (interval.y - interval.x), 0.0, 1.0);
}

float studio_ease(float t) {
    float p = clamp(t, 0.0, 1.0);
    return p < 0.5 ? 4.0 * p * p * p : 1.0 - pow(-2.0 * p + 2.0, 3.0) * 0.5;
}

float studio_out(float t) {
    return 1.0 - pow(1.0 - clamp(t, 0.0, 1.0), 3.0);
}

float studio_settle(float t) {
    float p = clamp(t, 0.0, 1.0);
    return p < STUDIO_SETTLE_SPLIT
        ? studio_out(p / STUDIO_SETTLE_SPLIT) * STUDIO_SETTLE_PEAK
        : mix(STUDIO_SETTLE_PEAK, 1.0, studio_ease((p - STUDIO_SETTLE_SPLIT) / (1.0 - STUDIO_SETTLE_SPLIT)));
}

float studio_pulse(float t, vec3 interval) {
    return t < interval.y ? studio_out(studio_span(t, interval.xy)) : 1.0 - studio_ease(studio_span(t, interval.yz));
}

vec2 studio_turn(vec2 p, float angle) {
    float co = cos(angle);
    float si = sin(angle);
    return vec2(co * p.x - si * p.y, si * p.x + co * p.y);
}

vec2 studio_camera(vec2 uv, float scale, vec2 offset) {
    return (uv - vec2(0.5) - offset) / scale + vec2(0.5);
}

vec4 studio_old(vec2 uv, float scale, vec2 offset) {
    return texture(u_tex_old, clamp(studio_camera(uv, scale, offset), 0.0, 1.0));
}

vec4 studio_new(vec2 uv, float scale, vec2 offset) {
    return texture(u_tex_new, clamp(studio_camera(uv, scale, offset), 0.0, 1.0));
}

vec3 studio_mono(vec3 color, float contrast) {
    float gray = dot(color, STUDIO_GRAY_WEIGHTS);
    return clamp(vec3((gray - 0.5) * contrast + 0.5), 0.0, 1.0);
}

vec4 studio_over(vec4 base, vec4 top, float alpha) {
    return mix(base, top, clamp(alpha, 0.0, 1.0));
}
const float WORLD_HEIGHT = 6.0;
const float WORLD_HALF_FOV = STUDIO_PI / 9.0;
const float WORLD_NEAR = 0.05;
const float WORLD_FAR = 100.0;
const float WORLD_EPSILON = 0.000001;
const float WORLD_EASE_POWER = 4.0;
const float WORLD_EASE_SCALE = 8.0;

float world_ease(float t) {
    float p = clamp(t, 0.0, 1.0);
    return p < 0.5 ? WORLD_EASE_SCALE * pow(p, WORLD_EASE_POWER)
        : 1.0 - pow(-2.0 * p + 2.0, WORLD_EASE_POWER) * 0.5;
}

float world_bell(float t, vec3 interval) {
    return t < interval.y
        ? 1.0 - pow(1.0 - studio_span(t, interval.xy), WORLD_EASE_POWER)
        : 1.0 - world_ease(studio_span(t, interval.yz));
}

mat3 world_rotation(vec3 angle) {
    vec3 co = cos(angle);
    vec3 si = sin(angle);
    mat3 around_x = mat3(1.0, 0.0, 0.0, 0.0, co.x, si.x, 0.0, -si.x, co.x);
    mat3 around_y = mat3(co.y, 0.0, -si.y, 0.0, 1.0, 0.0, si.y, 0.0, co.y);
    mat3 around_z = mat3(co.z, si.z, 0.0, -si.z, co.z, 0.0, 0.0, 0.0, 1.0);
    return around_x * around_y * around_z;
}

vec3 world_ray(vec2 uv) {
    float distance = WORLD_HEIGHT * 0.5 / tan(WORLD_HALF_FOV);
    return normalize(vec3((uv.x - 0.5) * WORLD_HEIGHT * u_res.x / u_res.y, (0.5 - uv.y) * WORLD_HEIGHT, -distance));
}

vec4 world_box(vec3 origin, vec3 ray, vec3 half_size) {
    vec3 direction = mix(vec3(-1.0), vec3(1.0), greaterThanEqual(ray, vec3(0.0)));
    vec3 inverse = direction / max(abs(ray), vec3(WORLD_EPSILON));
    vec3 first = (-half_size - origin) * inverse;
    vec3 last = (half_size - origin) * inverse;
    vec3 near_face = min(first, last);
    vec3 far_face = max(first, last);
    float enter = max(max(near_face.x, near_face.y), near_face.z);
    float leave = min(min(far_face.x, far_face.y), far_face.z);
    if (leave < max(enter, WORLD_NEAR)) return vec4(0.0, 0.0, 0.0, WORLD_FAR);
    bool inside = enter < WORLD_NEAR;
    float distance = inside ? leave : enter;
    vec3 face = inside ? far_face : near_face;
    vec3 normal = vec3(0.0);
    if (face.x == distance) normal.x = direction.x;
    else if (face.y == distance) normal.y = direction.y;
    else normal.z = direction.z;
    return vec4(inside ? normal : -normal, distance);
}

float world_plane(vec3 origin, vec3 ray, vec2 size) {
    if (abs(ray.z) < WORLD_EPSILON) return WORLD_FAR;
    float distance = -origin.z / ray.z;
    vec2 p = origin.xy + ray.xy * distance;
    return distance >= WORLD_NEAR && all(lessThanEqual(abs(p), size * 0.5)) ? distance : WORLD_FAR;
}

vec3 world_material(vec3 normal, vec3 view, vec3 color, vec3 finish) {
    const vec3 key = vec3(-0.408248, 0.680414, 0.608581);
    const vec3 rim = vec3(0.707107, 0.141421, -0.69282);
    float diffuse = 0.46 + 0.39 * max(0.0, dot(normal, key))
        + 0.13 * max(0.0, dot(normal, rim));
    float gloss = pow(max(0.0, dot(reflect(-key, normal), view)), mix(48.0, 5.0, finish.x));
    float fresnel = pow(1.0 - max(0.0, dot(normal, view)), 3.0);
    return clamp(color * diffuse + vec3(1.0, 0.94, 0.83) * gloss * (0.08 + finish.y * 0.24)
        + vec3(0.62, 0.75, 0.95) * fresnel * (0.06 + finish.z * 0.14), 0.0, 1.0);
}
const int SLAT_COUNT = 12;
const float SLAT_DEPTH = 0.045;
const float SLAT_FACE_GAP = 0.001;
const float SLAT_FACE_OFFSET = SLAT_DEPTH * 0.5 + SLAT_FACE_GAP;
const vec3 SLAT_SPLIT = vec3(0.075, 0.31, 0.87);
const vec2 SLAT_ASSEMBLY_TURN = vec2(0.18, 0.84);
const vec2 SLAT_DRIFT = vec2(0.15, 0.86);
const vec2 SLAT_SWAY = vec2(0.12, 0.84);
const vec2 SLAT_SPIN = vec2(0.12, 0.76);
const float SLAT_STAGGER = 0.008;
const float SLAT_SPREAD = 0.24;
const vec2 SLAT_SCATTER_PHASE = vec2(2.35, 1.89);
const vec2 SLAT_SCATTER = vec2(0.11, 0.2);
const vec2 SLAT_TILT = vec2(0.14, 0.085);
const vec2 SLAT_ASSEMBLY_TILT = vec2(-0.17, 0.12);
const vec3 SLAT_ASSEMBLY_LIFT = vec3(0.075, 0.13, 0.18);
const float SLAT_CAMERA_PULL = 0.37;
const vec3 SLAT_BACKGROUND = vec3(233.0, 229.0, 221.0) / 255.0;
const vec3 SLAT_EDGE = vec3(233.0, 228.0, 216.0) / 255.0;
const vec3 SLAT_FINISH = vec3(0.28, 0.05, 0.32);

void transition() {
    float t = u_progress;
    if (t <= SLAT_SPLIT.x) {
        frag = texture(u_tex_old, v_uv);
        return;
    }
    if (t >= SLAT_SPLIT.z) {
        frag = texture(u_tex_new, v_uv);
        return;
    }
    float width = WORLD_HEIGHT * u_res.x / u_res.y;
    float slat_width = width / float(SLAT_COUNT);
    float split = world_bell(t, SLAT_SPLIT);
    float turn = world_ease(studio_span(t, SLAT_ASSEMBLY_TURN));
    float lift = sin(STUDIO_PI * studio_span(t, SLAT_SPLIT.xz));
    float drift = sin(STUDIO_PI * studio_span(t, SLAT_DRIFT));
    mat3 assembly = world_rotation(vec3(SLAT_ASSEMBLY_TILT.x * lift, STUDIO_PI * turn, SLAT_ASSEMBLY_TILT.y * drift));
    vec3 position = vec3(width * SLAT_ASSEMBLY_LIFT.x * sin(2.0 * STUDIO_PI * studio_span(t, SLAT_SWAY)) * split, SLAT_ASSEMBLY_LIFT.y * lift, SLAT_ASSEMBLY_LIFT.z * lift);
    vec3 camera = vec3(0.0, 0.0, WORLD_HEIGHT * 0.5 / tan(WORLD_HALF_FOV) + SLAT_FACE_OFFSET + SLAT_CAMERA_PULL * split);
    vec3 ray = world_ray(v_uv);
    vec3 origin = transpose(assembly) * (camera - position);
    vec3 direction = transpose(assembly) * ray;
    float nearest = WORLD_FAR;
    vec3 normal = vec3(0.0);
    vec3 color = ubuf.studioSurface.rgb;
    vec2 photoUv = vec2(0.0);
    float photoSide = 0.0;
    bool edge = false;
    for (int idx = 0; idx < SLAT_COUNT; ++idx) {
        float slat = float(idx);
        float home = (slat + 0.5) * slat_width - width * 0.5;
        float phase = (slat - float(SLAT_COUNT - 1) * 0.5) / float(SLAT_COUNT - 1);
        float spin = world_ease(studio_span(t, SLAT_SPIN + slat * SLAT_STAGGER));
        vec3 center = vec3(home * (1.0 + SLAT_SPREAD * split), sin(slat * SLAT_SCATTER_PHASE.x) * SLAT_SCATTER.x * split, sin(slat * SLAT_SCATTER_PHASE.y) * SLAT_SCATTER.y * split);
        mat3 rotation = world_rotation(vec3(phase * SLAT_TILT.x * split, 2.0 * STUDIO_PI * spin, phase * SLAT_TILT.y * split));
        vec3 local_origin = transpose(rotation) * (origin - center);
        vec3 local_ray = transpose(rotation) * direction;
        vec4 body = world_box(local_origin, local_ray, vec3(slat_width, WORLD_HEIGHT, SLAT_DEPTH) * 0.5);
        if (body.w < nearest) {
            nearest = body.w;
            normal = assembly * rotation * body.xyz;
            edge = true;
        }
        float side = local_ray.z < 0.0 ? 1.0 : -1.0;
        float face = world_plane(local_origin - vec3(0.0, 0.0, side * SLAT_FACE_OFFSET), local_ray, vec2(slat_width, WORLD_HEIGHT));
        if (face < nearest) {
            nearest = face;
            vec2 hit = local_origin.xy + local_ray.xy * face;
            vec2 uv = vec2((slat + hit.x / slat_width + 0.5) / float(SLAT_COUNT), 0.5 - hit.y / WORLD_HEIGHT);
            photoUv = uv;
            photoSide = side;
            edge = false;
        }
    }
    if (edge) color = world_material(normal, -ray, mix(ubuf.studioSurfaceVariant.rgb, SLAT_EDGE, 0.35), SLAT_FINISH);
    else if (photoSide > 0.0) color = texture(u_tex_old, clamp(photoUv, 0.0, 1.0)).rgb;
    else if (photoSide < 0.0) color = texture(u_tex_new, clamp(vec2(1.0-photoUv.x, photoUv.y), 0.0, 1.0)).rgb;
    frag = vec4(color, 1.0);
}

void main() {
    if (ubuf.progress <= 0.0) frag = texture(source1, v_uv);
    else if (ubuf.progress >= 1.0) frag = texture(source2, v_uv);
    else transition();
    fragColor = frag * ubuf.qt_Opacity;
}
