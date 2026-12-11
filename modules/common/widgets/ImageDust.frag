#version 440
layout(location=0) in vec2 qt_TexCoord0;
layout(location=0) out vec4 fragColor;
layout(std140,binding=0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 geometry;
    vec4 interaction;
    vec4 wake;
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
    vec2 size=max(geometry.xy,vec2(1.));
    vec2 px=qt_TexCoord0*size;
    float reach=interaction.w;
    vec2 head=interaction.xy*size;
    vec2 seg=head-wake.xy*size;
    float span=length(seg);
    float kept=min(span,reach*1.6);
    vec2 dir=span>.5?seg/span:vec2(0.);
    vec2 tail=head-dir*kept;
    float along=kept>.5?clamp(dot(px-tail,dir)/kept,0.,1.):1.;
    vec2 d=px-(tail+dir*kept*along);
    float r=reach*mix(.45,1.,along);
    float field=interaction.z*mix(.5,1.,along)*exp(-dot(d,d)/(r*r)*1.65);
    float inside=1.-smoothstep(-.75,.25,rounded(px,size,min(wake.w,min(size.x,size.y)*.5)));
    field*=inside;
    if(field<.01) {
        fragColor=vec4(0.);
        return;
    }

    float pitch=clamp(min(size.x,size.y)*.0145,3.,6.5);
    vec2 cell=floor(px/pitch);
    vec2 f=fract(px/pitch)-.5;
    float lane=floor((cell.x+mod(cell.y*7.,3.))/3.);
    float run=step(.91,hash(vec2(lane,cell.y)+vec2(5.,91.)));
    float seed=mix(hash(cell),hash(vec2(lane,cell.y)+vec2(3.,17.)),run);
    float tone=hash(cell+vec2(19.,37.));
    float spark=hash(cell+vec2(71.,13.));

    float core=smoothstep(seed-.05,seed+.05,field*.94);
    float stray=step(.972,spark)*smoothstep(.02,.12,field)*(1.-smoothstep(.3,.55,field));
    float release=max(core,stray);

    float side=mix(.30,.42,tone);
    vec2 q=abs(f)-vec2(mix(side,.5,run),side);
    float edge=.6/pitch;
    float grain=1.-smoothstep(-edge,edge,max(q.x,q.y));

    vec2 centre=(cell+.5)*pitch;
    vec2 away=(centre-head)/(length(centre-head)+reach*.25);
    float sweep=min(1.,kept/reach);
    float travel=reach*.22*field*(.4+.9*seed);
    vec4 ink=art((centre-(away*.7+dir*sweep*1.1)*travel)/size);
    float lum=dot(ink.rgb,vec3(.299,.587,.114));
    vec3 tint=clamp(mix(vec3(lum),ink.rgb,1.2*wake.z)*(.92+.3*tone+.3*field)+.03*field,0.,1.);
    tint=mix(tint,vec3(1.),stray*.25);

    float base=art(qt_TexCoord0).a;
    float lit=grain*release*(.38+.34*field+stray*.3)*ink.a;
    float gap=(1.-grain)*core*field*.16*base;
    vec2 blur=vec2(pitch*3.)/size;
    vec3 haze=(art(qt_TexCoord0+vec2(blur.x,0.)).rgb+art(qt_TexCoord0-vec2(blur.x,0.)).rgb
        +art(qt_TexCoord0+vec2(0.,blur.y)).rgb+art(qt_TexCoord0-vec2(0.,blur.y)).rgb)*.25;
    float glow=field*.05*base;
    float alpha=clamp(lit+gap+glow*.6,0.,.82);
    vec3 rgb=min(tint*lit+haze*glow,vec3(alpha));
    fragColor=vec4(rgb,alpha)*qt_Opacity;
}
