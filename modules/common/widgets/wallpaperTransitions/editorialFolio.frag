#version 440
// iNiR original editorial transitions. Two media textures, analytic geometry,
// no intermediate blur, environment texture, dynamic loops or CPU readback.
layout(location=0) in vec2 qt_TexCoord0;
layout(location=0) out vec4 fragColor;
layout(std140,binding=0) uniform buf {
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
} u;
layout(binding=1) uniform sampler2D source1;
layout(binding=2) uniform sampler2D source2;

float ease(float a,float b,float t) {
    float x=clamp((t-a)/(b-a),0.,1.);
    return x*x*(3.-2.*x);
}
float rectDist(vec2 p,vec2 halfSize,float radius) {
    vec2 q=abs(p)-halfSize+radius;
    return length(max(q,0.))+min(max(q.x,q.y),0.)-radius;
}
vec3 imageAt(sampler2D s,vec2 uv,float zoom,vec2 shift) {
    return texture(s,clamp((uv-.5)/zoom+.5+shift,0.,1.)).rgb;
}
vec3 paper() {
    // A neutral, deliberately restrained sheet, tinted by the shell palette.
    return mix(vec3(.91,.90,.87),u.studioSecondary.rgb,.18);
}

vec3 effect(vec2 uv,float t) {
    float open=ease(.02,.32,t), turn=ease(.30,.70,t), close=ease(.67,1.,t);
    vec2 res=max(u.resolution,vec2(1.)), p=uv*res;
    float unit=min(res.x,res.y), margin=unit*.052*open*(1.-close);
    vec2 center=res*vec2(.5,.5);
    vec2 halfSize=res*.5-margin;
    float edge=rectDist(p-center,halfSize,margin*.21);
    float aa=max(fwidth(edge),.65);
    vec3 old=imageAt(source1,uv,1.+.065*open,vec2(-.023*open,0.));
    vec3 next=imageAt(source2,uv,1.+.075*(1.-close),vec2(.024*(1.-close),0.));
    float seam=mix(res.x+margin,-margin,turn);
    float reveal=1.-smoothstep(seam-aa,seam+aa,p.x);
    vec3 photo=mix(old,next,1.-reveal);
    float binding=1.-smoothstep(unit*.002,unit*.006,abs(p.x-seam));
    photo=mix(photo,paper(),binding*open*(1.-close));
    float mask=1.-smoothstep(-aa,aa,edge);
    float shade=.10*exp(-max(edge,0.)/max(unit*.012,1.))*open*(1.-close);
    return mix(paper()*(1.-shade),photo,mask);
}

void main() {
    float t=clamp(u.progress,0.,1.);
    vec2 uv=qt_TexCoord0;
    vec3 result=t<=0.?texture(source1,uv).rgb:t>=1.?texture(source2,uv).rgb:effect(uv,t);
    // An exact endpoint and a continuous first frame even for very short manual durations.
    result=mix(texture(source1,uv).rgb,result,smoothstep(0.,.045,t));
    fragColor=vec4(result,1.)*u.qt_Opacity;
}
