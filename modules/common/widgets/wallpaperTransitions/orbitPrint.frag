#version 440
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


float curve(float t) { return t*t*(3.0-2.0*t); }
vec2 frame(vec2 p) { return clamp(p, vec2(0.001), vec2(0.999)); }
vec4 oldAt(vec2 p) { return texture(source1, frame(p)); }
vec4 newAt(vec2 p) { return texture(source2, frame(p)); }

// An off-centre set of moving circular masks. Adjacent prints turn in
// opposite directions and settle at the same focal length.
void transition() {
    float t = curve(u_progress);
    vec2 p = v_uv;
    vec2 aspect = u_res / max(u_res.y,1.);
    vec2 center = vec2(0.37,0.48);
    vec2 v = (p-center)*aspect;
    float farthest = length(max(center,1.-center)*aspect);
    float r = length(v)/farthest;
    float d = r - mix(-0.44,1.36,t);
    float mask = 1.-smoothstep(0.07,0.36,abs(d));
    float band = floor((d+0.04)*10.);
    float turn = (mod(band,2.)-0.5)*0.24*mask;
    float c = cos(turn), s = sin(turn);
    vec2 u = center+mat2(c,s,-s,c)*v*(1.-mask*(0.042+0.023*abs(band)))/aspect;
    float aa = max(fwidth(d),0.0003);
    float edge = 1.-smoothstep(0.,aa*1.4,abs(fract((d+0.04)*10.+0.5)-0.5)*0.1);
    frag = mix(newAt(u),oldAt(u),smoothstep(-0.04-aa,-0.04+aa,d));
    frag.rgb = mix(frag.rgb,vec3(0.99,0.97,0.90),edge*mask*0.62);
}
void main() {
    if (ubuf.progress <= 0.0) frag = texture(source1, v_uv);
    else if (ubuf.progress >= 1.0) frag = texture(source2, v_uv);
    else transition();
    fragColor = frag * ubuf.qt_Opacity;
}
