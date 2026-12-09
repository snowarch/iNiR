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
const vec2 RELAY_ENTER = vec2(0.04, 0.27);
const vec2 RELAY_REFRAME = vec2(0.36, 0.5);
const vec2 RELAY_BREATH = vec2(0.55, 0.68);
const vec2 RELAY_RELEASE = vec2(0.73, 0.97);
const vec2 RELAY_PRESENCE = vec2(0.04, 0.23);
const vec2 RELAY_ALIGN = vec2(0.19, 0.29);
const vec2 RELAY_CARRY = vec2(0.29, 0.49);
const vec2 RELAY_HANDOFF = vec2(0.49, 0.57);
const vec2 RELAY_EXIT = vec2(0.59, 0.73);
const vec2 RELAY_BAND = vec2(0.64, 0.48);
const float RELAY_BAND_TOP = 0.26;
const float RELAY_CAMERA_SCALE = 1.22;
const vec3 RELAY_SCALE = vec3(0.075, 0.09, -0.025);
const vec3 RELAY_OFFSET = vec3(0.045, -0.025, 0.008);
const float RELAY_VERTICAL = -0.018;
const float RELAY_SEAM_ALPHA = 0.55;
const float RELAY_LANDING = 0.18;
const float RELAY_EXIT_DISTANCE = 1.15;
const float RELAY_CAMERA_Y = 0.035;

void transition() {
    float t = u_progress;
    if (t <= STUDIO_FIRST) {
        frag = texture(u_tex_old, v_uv);
        return;
    }
    if (t >= STUDIO_LAST) {
        frag = texture(u_tex_new, v_uv);
        return;
    }

    float enter = studio_settle(studio_span(t, RELAY_ENTER));
    float reframe = studio_settle(studio_span(t, RELAY_REFRAME));
    float breath = studio_ease(studio_span(t, RELAY_BREATH));
    float release = studio_ease(studio_span(t, RELAY_RELEASE));
    float presence = studio_ease(studio_span(t, RELAY_PRESENCE)) * (1.0 - release);
    float seam = u_res.x * mix(1.0, 0.5, enter) * (1.0 - release);
    float scale = 1.0 + presence * (RELAY_SCALE.x + RELAY_SCALE.y * reframe + RELAY_SCALE.z * breath);
    float align = 1.0 - studio_ease(studio_span(t, RELAY_ALIGN));
    float offset = presence * (RELAY_OFFSET.x * align + RELAY_OFFSET.y * reframe + RELAY_OFFSET.z * breath);
    vec2 camera = vec2(offset, RELAY_VERTICAL * presence * reframe);
    vec2 p = v_uv * u_res;

    vec4 result = studio_old(v_uv, scale, camera);
    if (p.x >= seam) {
        result = studio_new(v_uv, scale, vec2(-camera.x, camera.y));
    }
    if (abs(p.x - seam) <= 0.5) {
        result = studio_over(result, vec4(STUDIO_IVORY, 1.0), presence * RELAY_SEAM_ALPHA);
    }

    if (t > RELAY_CARRY.x && t < RELAY_EXIT.y) {
        float carry = studio_settle(studio_span(t, RELAY_CARRY));
        float handoff = studio_ease(studio_span(t, RELAY_HANDOFF));
        float depart = studio_ease(studio_span(t, RELAY_EXIT));
        vec2 size = u_res * RELAY_BAND;
        vec2 origin = vec2(mix(-size.x, u_res.x * RELAY_LANDING, carry) + depart * u_res.x * RELAY_EXIT_DISTANCE,
                           u_res.y * RELAY_BAND_TOP);
        if (all(greaterThanEqual(p, origin)) && all(lessThan(p, origin + size))) {
            vec2 crop = vec2((origin.x + size.x * 0.5 - u_res.x * 0.5) / u_res.x, RELAY_CAMERA_Y);
            result = studio_old(v_uv, RELAY_CAMERA_SCALE, crop);
            if (p.x < origin.x + size.x * handoff) {
                result = studio_new(v_uv, RELAY_CAMERA_SCALE, crop);
            }
        }
    }
    frag = result;
}

void main() {
    if (ubuf.progress <= 0.0) frag = texture(source1, v_uv);
    else if (ubuf.progress >= 1.0) frag = texture(source2, v_uv);
    else transition();
    fragColor = frag * ubuf.qt_Opacity;
}
