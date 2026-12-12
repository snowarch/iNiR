#version 440
layout(location=0) in vec2 qt_TexCoord0;
layout(location=0) out vec4 fragColor;
layout(std140,binding=0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 geometry;
    vec4 interaction;
    vec2 finish;
};
layout(binding=1) uniform sampler2D picture;

float hash(vec2 p) {
    vec3 q=fract(vec3(p.xyx)*.1031);
    q+=dot(q,q.yzx+33.33);
    return fract((q.x+q.y)*q.z);
}
vec4 art(vec2 uv) {
    return texture(picture,clamp((uv-.5)*geometry.zw+.5,vec2(0.),vec2(1.)));
}
float rounded(vec2 p,vec2 size,float r) {
    vec2 q=abs(p-size*.5)-size*.5+r;
    return length(max(q,vec2(0.)))+min(max(q.x,q.y),0.)-r;
}
void main() {
    vec2 uv=qt_TexCoord0;
    vec2 size=max(geometry.xy,vec2(1.));
    vec2 px=uv*size;
    vec2 d=px-interaction.xy*size;
    float reach=max(1.,interaction.w);
    float field=interaction.z*exp(-dot(d,d)/(reach*reach)*1.65);
    if(field<.008) {
        fragColor=vec4(0.);
        return;
    }
    vec4 original=art(uv);

    float pitch=clamp(min(size.x,size.y)*.012,2.6,4.6);
    vec2 cell=floor(px/pitch);
    vec2 f=fract(px/pitch)-.5;
    float seed=hash(cell);
    float seed2=hash(cell+vec2(19.,37.));
    float angle=seed2*6.2831853;
    vec2 jitter=vec2(cos(angle),sin(angle));
    float breakup=field*(.42+.18*seed2);
    float release=smoothstep(.96-breakup-.10,.96-breakup+.08,seed);

    vec2 outward=d/(length(d)+18.);
    vec2 from=(cell+.5)*pitch-(outward*(.5+seed)+jitter*.62)*reach*.16*field;
    vec3 fragment=art(from/size).rgb;
    float lum=max(fragment.r,max(fragment.g,fragment.b));
    float r=mix(.20,.48,seed2);
    float grain=.25+.75*seed2;
    float spot=1.-smoothstep(r*.55,r+.20,length(f-jitter*.17));
    float dust=spot*grain*release*field*(.55+.45*lum);
    float glow=(1.-smoothstep(.14,.68,length(f-jitter*.14)))*grain*release*field*lum*.055;

    vec2 blur=vec2(pitch*3.2)/size;
    vec3 haze=(art(uv+vec2(blur.x,0.)).rgb+art(uv-vec2(blur.x,0.)).rgb
        +art(uv+vec2(0.,blur.y)).rgb+art(uv-vec2(0.,blur.y)).rgb)*.25;
    float halo=field*.075*(.25+.75*max(max(haze.r,haze.g),haze.b));
    vec3 emitted=fragment*(dust*.78+glow)+haze*halo;
    emitted=mix(vec3(dot(emitted,vec3(.2126,.7152,.0722))),emitted,finish.x);

    float corner=min(finish.y,min(size.x,size.y)*.5);
    float inside=corner>0.?1.-smoothstep(-.5,.5,rounded(px,size,corner)):1.;
    float alpha=clamp(dust*.78+glow+halo*.64,0.,.42)*original.a*inside;
    emitted=clamp(emitted*inside,vec3(0.),vec3(alpha));
    fragColor=vec4(emitted,alpha)*qt_Opacity;
}
