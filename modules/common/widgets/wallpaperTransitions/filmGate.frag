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

// Three staggered proof prints open on a common image. A moving matte
// conceals the cut, then the crops register as one continuous frame.
void transition() {
    float t = u_progress, k = sin(3.14159265*t);
    vec2 p = v_uv;
    float x = (p.x-0.5)*(1.0-0.12*k)+0.5;
    float i = floor(x*3.0);
    float delay = abs(i-1.0)*0.105 + i*0.045;
    float t0 = curve(clamp((t-delay)/0.79,0.0,1.0));
    float y = mix(p.y,1.0-p.y,step(0.5, i)*step(i,1.5));
    float edge = 1.04 - 1.08*t0;
    float zoom = k*(0.052+0.055*abs(i-1.0));
    vec2 center = vec2((i+0.5)/3.0, 0.5);
    vec2 uv = mix(p, center, zoom);
    float signY = (i==1.0) ? -1.0 : 1.0;
    vec4 a = oldAt(uv + vec2(0,signY*0.10*t0));
    vec4 b = newAt(uv - vec2(0,signY*0.10*(1.0-t0)));
    float matte = min((0.5-abs(fract(x*3.)-0.5))/3.,
                      abs(y-edge)*u_res.y/u_res.x);
    float line = 1.0-smoothstep(0.005*k,0.005*k+1.25/u_res.x,matte);
    frag = mix(mix(a,b,step(edge,y)),vec4(0.047,0.043,0.051,1.0), line*smoothstep(0.,0.18,k));
}
void main() {
    if (ubuf.progress <= 0.0) frag = texture(source1, v_uv);
    else if (ubuf.progress >= 1.0) frag = texture(source2, v_uv);
    else transition();
    fragColor = frag * ubuf.qt_Opacity;
}
