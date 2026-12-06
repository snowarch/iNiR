#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 tint;
    vec4 place;
    vec2 box;
} u;
layout(binding = 1) uniform sampler2D source;
layout(binding = 2) uniform sampler2D wallpaper;

void main() {
    float coverage = texture(source, qt_TexCoord0).a;
    vec2 uv = clamp((u.place.xy + qt_TexCoord0 * u.box) / max(u.place.zw, vec2(1.0)), 0.0, 1.0);
    vec4 picture = texture(wallpaper, uv);
    vec4 material = u.tint + picture * (1.0 - u.tint.a);
    fragColor = material * coverage * u.qt_Opacity;
}
