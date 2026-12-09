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
    vec2 depthStrength;
    vec2 depthTransform1;
    vec2 depthTransform2;
} u;
layout(binding=1) uniform sampler2D source1;
layout(binding=2) uniform sampler2D source2;
layout(binding=3) uniform sampler2D depth1;
layout(binding=4) uniform sampler2D depth2;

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

vec3 spatialAt(sampler2D photo,sampler2D depth,vec2 uv,float zoom,vec2 shift,vec2 transform,float enabled,vec2 motion) {
    vec2 at=clamp((uv-.5)/zoom+.5+shift,0.,1.);
    if(enabled>.5) {
        float z=texture(depth,clamp((at-.5)*transform+.5,0.,1.)).r;
        // Relative inverse depth: foreground travels further. Overscan and
        // a restrained baseline avoid exposed borders or exaggerated warp.
        at=clamp(at+motion*(z-.5),0.,1.);
    }
    return texture(photo,at).rgb;
}
vec3 effect(vec2 uv,float t) {
    vec2 res=max(u.resolution,vec2(1.)),p=uv*res;
    float unit=min(res.x,res.y);
    float enter=ease(.025,.30,t), expand=ease(.38,.94,t), settle=ease(.72,1.,t);
    vec2 c=res*mix(vec2(.58,.46),vec2(.5),expand);
    vec2 size=mix(vec2(.27,.31)*res,res*.505,expand);
    size*=mix(.22,1.,enter);
    float d=rectDist(p-c,size,unit*.014*(1.-expand));
    float aa=max(fwidth(d),.65);
    vec3 old=spatialAt(source1,depth1,uv,1.+.09*enter,vec2(-.025*enter,.009*enter),u.depthTransform1,u.depthStrength.x,vec2(.042,-.014)*enter*(1.-settle));
    float neutral=dot(old,vec3(.2126,.7152,.0722));
    old=mix(old,vec3(neutral),.22*enter*(1.-settle));
    float shadow=.26*exp(-max(d,0.)/max(unit*.024,1.))*enter*(1.-expand);
    old*=1.-shadow;
    vec2 innerUv=(p-c)/max(size*2.,vec2(1.))+.5;
    // Match the media aspect throughout the opening, so no image is stretched.
    vec2 ratio=(size*2.)/res;
    innerUv=(innerUv-.5)*ratio/max(max(ratio.x,ratio.y),.001)+.5;
    vec3 next=spatialAt(source2,depth2,innerUv,1.+.09*(1.-settle),vec2(0.),u.depthTransform2,u.depthStrength.y,vec2(-.032,.012)*enter*(1.-settle));
    float border=unit*.006*enter*(1.-expand);
    float outer=1.-smoothstep(border-aa,border+aa,d);
    float inner=1.-smoothstep(-aa,aa,d);
    vec3 result=mix(old,paper(),outer*enter);
    result=mix(result,next,inner*enter);
    return mix(result,texture(source2,uv).rgb,settle);
}

void main() {
    float t=clamp(u.progress,0.,1.);
    vec2 uv=qt_TexCoord0;
    vec3 result=t<=0.?texture(source1,uv).rgb:t>=1.?texture(source2,uv).rgb:effect(uv,t);
    // An exact endpoint and a continuous first frame even for very short manual durations.
    result=mix(texture(source1,uv).rgb,result,smoothstep(0.,.045,t));
    fragColor=vec4(result,1.)*u.qt_Opacity;
}
