#version 440
// Smooth glow at glyph-cell resolution; the screen pass only upsamples it.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
} u;
layout(binding = 1) uniform sampler2D cells;
void main() {
    vec2 uv = qt_TexCoord0;
    vec3 glow = (textureLod(cells, uv, 1.0).rgb * 0.34 + textureLod(cells, uv, 2.0).rgb * 0.3
        + textureLod(cells, uv, 3.0).rgb * 0.24 + textureLod(cells, uv, 4.5).rgb * 0.18) * 0.24;
    fragColor = vec4(glow, 1.0);
}
