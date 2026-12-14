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

// A single moving band of fluted glass. Sample dispersion only in the band.
void transition() {
    float t = curve(u_progress);
    vec2 p = v_uv;
    float d = p.x + p.y*0.21 + 0.047*sin(5.3*p.y-2.*t) - mix(-0.36,1.57,t);
    float w = 1.0-smoothstep(0.0,0.29,abs(d));
    vec2 drift = vec2(0.04,0.009)*sin(t*3.14159);
    if(w < 0.001) { frag = d < 0.0 ? newAt(p+drift*(1.-t)) : oldAt(p-drift*t); return; }
    float angle = 54.0*d;
    vec2 refractUv = p + vec2(1.,0.19)*w*(0.033*sin(angle)+0.041*sin(9.*d));
    vec2 split = vec2(w*0.005*(1.0+cos(angle)),0.);
    float reveal = 1.-smoothstep(-0.079,0.079,d);
    vec2 a = refractUv-drift*t, b = refractUv+drift*(1.-t);
    frag = mix(oldAt(a),newAt(b),reveal);
    frag.r = mix(oldAt(a+split).r,newAt(b+split).r,reveal);
    frag.b = mix(oldAt(a-split).b,newAt(b-split).b,reveal);
    float glint = pow(0.5+0.5*cos(angle+0.9),9.0);
    frag.rgb = frag.rgb*(1.-0.12*w) + vec3(0.77,0.91,1.)*w*(0.05+0.23*glint);
}
void main() {
    if (ubuf.progress <= 0.0) frag = texture(source1, v_uv);
    else if (ubuf.progress >= 1.0) frag = texture(source2, v_uv);
    else transition();
    fragColor = frag * ubuf.qt_Opacity;
}
