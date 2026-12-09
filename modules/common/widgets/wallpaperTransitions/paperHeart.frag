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
const vec2 HEART_RISE = vec2(0.02, 0.22);
const vec2 HEART_EXPAND = vec2(0.47, 0.94);
const vec2 HEART_GROW = vec2(0.1, 0.48);
const vec2 HEART_DRIFT = vec2(0.12, 0.48);
const vec2 HEART_PRINT = vec2(0.265, 0.345);
const vec2 HEART_COLOUR = vec2(0.435, 0.515);
const vec2 HEART_VISIBLE = vec2(0.03, 0.16);
const vec2 HEART_DRAW = vec2(0.28, 0.43);
const vec2 HEART_END = vec2(0.94, 0.985);
const vec3 HEART_WASH = vec3(0.10588235, 0.09411765, 0.14117647);
const vec3 HEART_RED = vec3(0.91372549, 0.29411765, 0.25882353);
const vec3 HEART_PINK = vec3(1.0, 0.74509804, 0.70196078);
const int HEART_SEGMENTS = 48;
const vec2 HEART_TIP = vec2(0.0, 0.83);
const vec2 HEART_CLEFT = vec2(0.0, -0.48);
const vec2 HEART_LEFT_A = vec2(-1.55, -0.05);
const vec2 HEART_LEFT_B = vec2(-0.87, -1.22);
const vec2 HEART_RIGHT_A = vec2(0.87, -1.22);
const vec2 HEART_RIGHT_B = vec2(1.55, -0.05);
const vec2 HEART_STAGE = vec2(0.08, 0.78);
const vec2 HEART_CENTER = vec2(0.4, 0.54);
const vec2 HEART_CENTER_MOVE = vec2(0.1, -0.045);
const vec2 HEART_ENTRY = vec2(0.35, 0.9);
const vec2 HEART_RADIUS = vec2(0.25, 0.43);
const float HEART_FINAL_RADIUS = 1.5;
const vec2 HEART_ROTATION = vec2(-0.14, 0.11);
const float HEART_ROTATION_WAVE = 7.0;
const float HEART_CAMERA_ZOOM = 0.09;
const float HEART_WASH_ALPHA = 0.44;
const vec3 HEART_WASH_PHASE = vec3(0.15, 0.43, 0.94);
const vec2 HEART_SHADOW_OFFSET = vec2(0.015, 0.025);
const float HEART_SHADOW_ALPHA = 0.33333333;
const float HEART_PRINT_CONTRAST = 1.15;
const float HEART_PAPER_LINE = 0.006;
const float HEART_INK_LINE = 0.012;
const float HEART_INNER_OFFSET = 0.04;
const float HEART_INNER_SCALE = 0.87;
const float HEART_INNER_ALPHA = 0.22;
const float HEART_OUTER_SCALE = 1.045;
const float HEART_PATH_LENGTH = 6.2;

const vec2 HEART_POINTS[33] = vec2[33](vec2(0.00000000,0.83000000),vec2(-0.26499023,0.66213867),vec2(-0.48070313,0.49070312),vec2(-0.65012695,0.31891602),vec2(-0.77625000,0.15000000),vec2(-0.86206055,-0.01282227),vec2(-0.91054687,-0.16632812),vec2(-0.92469727,-0.30729492),vec2(-0.90750000,-0.43250000),vec2(-0.86194336,-0.53872070),vec2(-0.79101562,-0.62273437),vec2(-0.69770508,-0.68131836),vec2(-0.58500000,-0.71125000),vec2(-0.45588867,-0.70930664),vec2(-0.31335937,-0.67226562),vec2(-0.16040039,-0.59690430),vec2(0.00000000,-0.48000000),vec2(0.16040039,-0.59690430),vec2(0.31335937,-0.67226563),vec2(0.45588867,-0.70930664),vec2(0.58500000,-0.71125000),vec2(0.69770508,-0.68131836),vec2(0.79101562,-0.62273437),vec2(0.86194336,-0.53872070),vec2(0.90750000,-0.43250000),vec2(0.92469727,-0.30729492),vec2(0.91054687,-0.16632812),vec2(0.86206055,-0.01282227),vec2(0.77625000,0.15000000),vec2(0.65012695,0.31891602),vec2(0.48070313,0.49070313),vec2(0.26499023,0.66213867),vec2(0.00000000,0.83000000));
const float HEART_DISTANCE[33] = float[33](0.00000000,0.31368336,0.58922319,0.83050154,1.04130867,1.22535904,1.38634032,1.52801555,1.65439616,1.76997404,1.87992421,1.99010107,2.10671298,2.23583894,2.38310277,2.55361899,2.75210048,2.95058196,3.12109818,3.26836201,3.39748797,3.51409988,3.62427674,3.73422692,3.84980479,3.97618540,4.11786063,4.27884191,4.46289228,4.67369941,4.91497776,5.19051759,5.50420095);
vec2 heart_edge(vec2 p, float radius) {
    vec2 q = p / max(radius, 0.001);
    if (abs(q.x)>1.5 || abs(q.y)>1.5) return vec2(radius, 0.0);
    float closest = 100.0;
    float phase = 0.0;
    bool inside = false;
    for (int i = 1; i <= 32; ++i) {
        vec2 previous = HEART_POINTS[i-1];
        vec2 next = HEART_POINTS[i];
        vec2 edge = next - previous;
        float side = clamp(dot(q-previous,edge)/dot(edge,edge),0.0,1.0);
        vec2 delta = q-previous-edge*side;
        float squared = dot(delta,delta);
        if (squared < closest) {
            closest = squared;
            phase = mix(HEART_DISTANCE[i-1],HEART_DISTANCE[i],side) / HEART_DISTANCE[32];
        }
        if ((previous.y > q.y) != (next.y > q.y)) {
            float cross_x = previous.x+(q.y-previous.y)*edge.x/edge.y;
            if(q.x<cross_x) inside=!inside;
        }
    }
    return vec2((inside ? -1.0 : 1.0) * sqrt(closest)*radius,phase);
}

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

    float unit = min(u_res.x, u_res.y);
    float p = studio_span(t, HEART_STAGE);
    float rise = studio_out(studio_span(t, HEART_RISE));
    float expand = studio_ease(studio_span(t, HEART_EXPAND));
    float radius = mix(unit * mix(HEART_RADIUS.x, HEART_RADIUS.y, studio_out(studio_span(t, HEART_GROW))),
                       length(u_res) * HEART_FINAL_RADIUS, expand);
    vec2 center = vec2(
        u_res.x * (HEART_CENTER.x + HEART_CENTER_MOVE.x * studio_out(studio_span(t, HEART_DRIFT))) + (1.0 - rise) * u_res.x * HEART_ENTRY.x,
        u_res.y * (HEART_CENTER.y + HEART_CENTER_MOVE.y * sin(p * STUDIO_PI)) + (1.0 - rise) * u_res.y * HEART_ENTRY.y
    );
    float rotation = (HEART_ROTATION.x + sin(p * HEART_ROTATION_WAVE) * HEART_ROTATION.y) * (1.0 - expand);
    float print = studio_ease(studio_span(t, HEART_PRINT));
    float colour = studio_ease(studio_span(t, HEART_COLOUR));
    float visibility = studio_ease(studio_span(t, HEART_VISIBLE));
    vec2 local = studio_turn(v_uv * u_res - center, -rotation);

    vec4 result = studio_old(v_uv, 1.0 + HEART_CAMERA_ZOOM * p * (1.0 - expand), vec2(0.0));
    float wash = studio_pulse(t, HEART_WASH_PHASE) * HEART_WASH_ALPHA;
    result = studio_over(result, vec4(HEART_WASH, 1.0), wash);

    float paper = 1.0 - print;
    if (visibility == 0.0) {
        frag = studio_over(result, texture(u_tex_new, v_uv), studio_ease(studio_span(t, HEART_END)));
        return;
    }
    if (paper > 0.0) {
        vec2 shadow = heart_edge(local - unit * HEART_SHADOW_OFFSET, radius);
        float shadow_aa = max(fwidth(shadow.x),0.5);
        float shadow_fill = 1.0 - smoothstep(-shadow_aa, shadow_aa, shadow.x);
        result = studio_over(result, vec4(0.0, 0.0, 0.0, 1.0), visibility * paper * HEART_SHADOW_ALPHA * shadow_fill);
    }
    vec2 boundary = heart_edge(local, radius);
    float edge_aa = max(fwidth(boundary.x),0.5);
    float fill = 1.0 - smoothstep(-edge_aa, edge_aa, boundary.x);
    if (fill > 0.0) {
        vec4 body = vec4(HEART_RED, 1.0);
        vec4 next_image = texture(u_tex_new, v_uv);
        body = studio_over(body, vec4(studio_mono(next_image.rgb, HEART_PRINT_CONTRAST), next_image.a), print);
        body = studio_over(body, next_image, colour);
        result = studio_over(result, body, visibility * fill);
    }

    float paper_line = unit * HEART_PAPER_LINE;
    float paper_stroke = 1.0 - smoothstep(paper_line * 0.5 - edge_aa, paper_line * 0.5 + edge_aa, abs(boundary.x));
    result = studio_over(result, vec4(HEART_PINK, 1.0), visibility * paper * paper_stroke);
    if (paper > 0.0) {
        vec2 inner = heart_edge(local + radius * vec2(HEART_INNER_OFFSET), radius * HEART_INNER_SCALE);
        float inner_aa = fwidth(inner.x);
        float inner_stroke = 1.0 - smoothstep(paper_line * 0.5 - inner_aa, paper_line * 0.5 + inner_aa, abs(inner.x));
        result = studio_over(result, vec4(1.0), visibility * paper * HEART_INNER_ALPHA * inner_stroke);
    }
    float ink_line = unit * HEART_INK_LINE;
    float ink_stroke = 1.0 - smoothstep(ink_line * 0.5 - edge_aa, ink_line * 0.5 + edge_aa, abs(boundary.x));
    result = studio_over(result, vec4(STUDIO_IVORY, 1.0), visibility * print * ink_stroke);
    if (print > 0.0) {
        vec2 outer = heart_edge(local, radius * HEART_OUTER_SCALE);
        if (outer.y <= studio_out(studio_span(t, HEART_DRAW))) {
            float outer_aa = fwidth(outer.x);
            float outer_stroke = 1.0 - smoothstep(1.0 - outer_aa, 1.0 + outer_aa, abs(outer.x));
            result = studio_over(result, vec4(STUDIO_INK, 1.0), visibility * print * outer_stroke);
        }
    }
    frag = studio_over(result, texture(u_tex_new, v_uv), studio_ease(studio_span(t, HEART_END)));
}

void main() {
    if (ubuf.progress <= 0.0) frag = texture(source1, v_uv);
    else if (ubuf.progress >= 1.0) frag = texture(source2, v_uv);
    else transition();
    fragColor = frag * ubuf.qt_Opacity;
}
