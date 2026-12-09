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
    vec2 res=max(u.resolution,vec2(1.)),p=uv*res;
    float unit=min(res.x,res.y);
    float enter=ease(.025,.25,t), exchange=ease(.26,.74,t), finish=ease(.72,1.,t);
    float gap=unit*.018*enter*(1.-finish);
    float split=res.x*mix(1.06,-.06,exchange);
    float seam=split-p.x, aa=max(fwidth(seam),.65);
    vec3 old=imageAt(source1,uv,1.+.08*enter,vec2(-.04*enter,0.));
    vec3 next=imageAt(source2,uv,1.+.08*(1.-finish),vec2(.04*(1.-finish),0.));
    float left=smoothstep(gap-aa,gap+aa,seam);
    float right=1.-smoothstep(-gap-aa,-gap+aa,seam);
    vec3 result=paper();
    // Soft bevel shadows imply two photographic planes without a ray marcher.
    float shadow=exp(-abs(seam)/max(unit*.019,1.))*enter*(1.-finish);
    result=mix(result,old*(1.-.10*shadow),left);
    result=mix(result,next*(1.-.06*shadow),right);
    return mix(result,texture(source2,uv).rgb,finish);
}

void main() {
    float t=clamp(u.progress,0.,1.);
    vec2 uv=qt_TexCoord0;
    vec3 result=t<=0.?texture(source1,uv).rgb:t>=1.?texture(source2,uv).rgb:effect(uv,t);
    // An exact endpoint and a continuous first frame even for very short manual durations.
    result=mix(texture(source1,uv).rgb,result,smoothstep(0.,.045,t));
    fragColor=vec4(result,1.)*u.qt_Opacity;
}
