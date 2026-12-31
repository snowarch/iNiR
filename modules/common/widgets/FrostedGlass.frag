#version 440
// Sample the shared wallpaper in output coordinates and composite the veil and
// top light under a single rounded edge. Qt supplies premultiplied colours.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 box;   // size, one device pixel, height of the top light
    vec4 radii; // clockwise from top left
    vec4 place; // origin and size of the screen sample
    vec4 veil;
    vec4 glow;
    float ready;
} u;
layout(binding = 1) uniform sampler2D source;

void main() {
    vec2 at = qt_TexCoord0 * u.box.xy;
    vec2 halfSize = 0.5 * u.box.xy;
    vec2 p = at - halfSize;
    float r = p.x < 0.0 ? (p.y < 0.0 ? u.radii.x : u.radii.w)
                       : (p.y < 0.0 ? u.radii.y : u.radii.z);
    r = clamp(r, 0.0, min(halfSize.x, halfSize.y));
    vec2 q = max(abs(p) - halfSize + r, 0.0);
    float coverage = clamp(0.5 + (r - length(q)) / u.box.z, 0.0, 1.0);
    if (q.x == 0.0 || q.y == 0.0) coverage = 1.0;

    vec4 color = vec4(0.0);
    if (u.ready > 0.5) {
        vec2 uv = (u.place.xy + at) / max(u.place.zw, vec2(1.0));
        vec2 inside = step(vec2(0.0), uv) * step(uv, vec2(1.0));
        color = u.veil + texture(source, uv) * ((1.0 - u.veil.a) * inside.x * inside.y);
    }
    if (at.y < u.box.w) color = u.glow + color * (1.0 - u.glow.a);
    fragColor = color * (coverage * u.qt_Opacity);
}
