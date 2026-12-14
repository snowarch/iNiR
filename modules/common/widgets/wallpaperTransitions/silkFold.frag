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

// A curved turned edge with a narrow reverse face and a soft cast shadow.
void transition() {
    float t = curve(u_progress);
    vec2 p = v_uv;
    float k = sin(3.14159265*t);
    float u = p.x + 0.29*(p.y-0.5) + k*0.13*sin(p.y*3.65+1.9*t);
    float d = u - mix(-0.28,1.38,t);
    vec2 n = normalize(vec2(1.0,0.29+0.4745*k*cos(p.y*3.65+1.9*t)));
    float width = 0.13*k+0.0001;
    float z = clamp(d/width,0.,1.);
    vec4 back = newAt(mix(p,vec2(0.47,0.5),0.07*(1.-t)));
    back.rgb *= 1.0-0.33*k*exp(-abs(d)*14.);
    vec4 front = oldAt(p+n*0.035*k*exp(-abs(d)*5.0));
    vec4 fold = oldAt(p-n*(d+width*sin(z*1.5707963)));
    fold.rgb = mix(fold.rgb,vec3(0.98,0.93,0.86),0.24+0.28*sin(3.14159*z));
    fold.rgb *= 0.68+0.53*sin(2.7*z);
    float aa = max(fwidth(d),0.0002);
    frag = mix(back, mix(fold,front,smoothstep(width-aa,width+aa,d)),smoothstep(-aa,aa,d));
}
void main() {
    if (ubuf.progress <= 0.0) frag = texture(source1, v_uv);
    else if (ubuf.progress >= 1.0) frag = texture(source2, v_uv);
    else transition();
    fragColor = frag * ubuf.qt_Opacity;
}
