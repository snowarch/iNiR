// Crystal: the optics of a cut slab of clear glass, shared by every shader that draws it (CrystalGlass.frag for any
// surface, the iRiS field for its joined bodies). Nothing here knows the surface's shape: the caller hands in where the
// pixel sits (its outward normal, how far across the slab's wall it is, its place in the surface).
//
// What makes it read as glass and not as a gradient is that each channel of light is worked out on its own: a wall bends
// red, green and blue by different amounts (dispersion), and a light crossing the slab leaves by its edge with each
// channel dying at its own distance, so it runs white, cyan, blue, dark, as through a prism.

const float CRYSTAL_PI = 3.14159265;

// How much of a light at angle `at` a normal at `phi` returns, per channel: the channels part at its ends.
vec3 crystalLobe(float phi, float at, float width, float split) {
    vec3 a = vec3(phi - at) + vec3(-1.0, 0.0, 1.0) * split;
    a = abs(mod(a + CRYSTAL_PI, 2.0 * CRYSTAL_PI) - CRYSTAL_PI) / width;
    return exp(-a * a);
}

// A bright strip across the wall, per channel.
vec3 crystalStrip(float t, float at, float width, float split) {
    vec3 a = (vec3(t - at) + vec3(-1.0, 0.0, 1.0) * split) / width;
    return exp(-a * a);
}

// Thin film: a pale interference colour for a phase.
vec3 crystalFilm(float phase) {
    return 0.5 + 0.5 * cos(2.0 * CRYSTAL_PI * (vec3(0.0, 0.33, 0.67) + phase));
}

// How far the glass bends what is behind it at `t` across its wall (0 at the silhouette, 1 where the face begins).
float crystalBend(float t) {
    float w = 1.0 - clamp(t, 0.0, 1.0);
    return w * w * (0.55 + 0.45 * w);
}

// The light a wall returns: two studio lights mirrored along the cut, and the glints their dispersion leaves between.
// n: outward normal. at: the pixel, -0.5..0.5 across the surface. t: across the wall. key: the light's angle.
// look: x light, y dispersion, z iridescence.
vec3 crystalWall(vec2 n, vec2 at, float t, float key, vec3 look) {
    // A straight side is lit as a slightly bowed one: the light runs along it and dies, as on a real polished edge.
    float phi = atan(n.y, n.x) + 1.25 * dot(at, vec2(-n.y, n.x));
    float split = look.y;
    vec3 lit = crystalLobe(phi, key, 0.40, 0.11 * split) * crystalStrip(t, 0.42, 0.27, 0.09 * split) * 1.25;
    lit += crystalLobe(phi, key + CRYSTAL_PI + 0.30, 0.30, 0.15 * split) * crystalStrip(t, 0.60, 0.25, 0.13 * split) * 0.95;
    lit += crystalLobe(phi, key + 1.95, 0.11, 0.10 * split) * crystalStrip(t, 0.34, 0.24, 0.14 * split) * 0.75;
    lit += crystalLobe(phi, key - 1.75, 0.09, 0.08 * split) * crystalStrip(t, 0.66, 0.22, 0.14 * split) * 0.6;
    lit *= vec3(0.93, 0.98, 1.0);
    // The room: a wide, pale, barely blue reflection on both lit sides, and the film's colour on it.
    float around = 0.5 + 0.5 * cos(phi - key);
    float behind = 0.5 + 0.5 * cos(phi - key - CRYSTAL_PI - 0.3);
    vec3 film = crystalFilm(0.36 * phi + 0.85 * t);
    float room = around * around * 0.16 + behind * behind * 0.20;
    lit += mix(vec3(0.62, 0.80, 1.0), film, 0.55 * look.z) * room * crystalStrip(t, 0.62, 0.42, 0.0);
    // Polished: the middle of a light burns white, its ends stay colour.
    return lit * (0.45 + 1.25 * lit) * look.x;
}

// The two hairlines that close a wall: its outer cut and the lip of the face, each a little split.
// outer, lip: distances in device pixels (outer grows inward from the silhouette; lip is signed, 0 on the lip).
vec3 crystalLines(vec2 n, vec2 at, float outer, float lip, float key, vec3 look) {
    float phi = atan(n.y, n.x) + 0.9 * dot(at, vec2(-n.y, n.x));
    float toKey = 0.5 + 0.5 * cos(phi - key);
    float back = 0.5 + 0.5 * cos(phi - key - CRYSTAL_PI - 0.3);
    vec3 film = mix(vec3(0.80, 0.95, 1.0), crystalFilm(0.30 * phi + 0.12), 0.38 * look.z);
    float cut = 1.0 - smoothstep(0.55, 1.5, outer);
    vec3 a = (vec3(lip) + vec3(-1.0, 0.0, 1.0) * 0.7 * look.y) / 0.85;
    vec3 edge = exp(-a * a);
    vec3 lines = film * cut * (0.22 + 1.25 * toKey * toKey * toKey * toKey + 0.75 * back * back * back * back);
    lines += edge * mix(vec3(0.8, 0.94, 1.0), film, 0.5) * (0.12 + 0.75 * back * back * back + 0.55 * toKey * toKey * toKey * toKey);
    return lines * (0.35 + 0.65 * look.x);
}

// The light inside the face. Two sheets of it cross the slab and leave by its far edge and a corner, white at the edge
// and dying inward channel by channel (`reach`, the colour of the tail); a third crosses it as a faint streak.
// at: -0.5..0.5 across the surface. q: the pixel from the centre in short sides.
vec3 crystalFace(vec2 at, vec2 q, float key, vec3 look, vec3 reachA, vec3 reachB) {
    vec2 d = vec2(cos(key), sin(key));
    vec2 ext = vec2(max(abs(d.x) + abs(d.y), 1e-3));
    float s = dot(at, d) / ext.x;
    float l = dot(at, vec2(-d.y, d.x)) / ext.x;
    // A: enters by the far side (away from the key), fans toward the middle.
    float xa = 0.5 + s - 0.20 * l + 0.35 * l * l;
    float fanA = exp(-pow(abs(l - 0.16 + 0.35 * xa) / (0.26 + 0.30 * max(xa, 0.0)), 2.0));
    vec3 a = exp(-pow(max(vec3(xa), vec3(0.0)) / reachA, vec3(1.9))) * fanA;
    // B: the other colour, from the key's corner.
    float xb = 0.5 - s + 0.42 * l;
    float fanB = exp(-pow(abs(l + 0.10 - 0.30 * xb) / (0.14 + 0.38 * max(xb, 0.0)), 2.0));
    vec3 b = exp(-pow(max(vec3(xb), vec3(0.0)) / reachB, vec3(1.3))) * fanB;
    // C: a streak across, sharp on one side, its colours fanned out on the other.
    vec3 along = vec3(s * 0.62 + l * 0.78 + 0.09 + 0.5 * s * l) + vec3(0.045, 0.0, -0.045) * (0.3 + look.y);
    vec3 c = smoothstep(vec3(-0.07), vec3(0.06), along) * exp(-max(along, vec3(0.0)) / (0.03 + 0.42 * reachB));
    c *= smoothstep(0.66, 0.05, abs(l + 0.18));
    return (a * (0.75 + 1.1 * a) + b * 0.20 + c * 0.26) * look.z * look.x;
}

// Light over a colour: screened, so glass never clips to flat white.
vec3 crystalScreen(vec3 base, vec3 light) {
    return vec3(1.0) - (vec3(1.0) - clamp(base, 0.0, 1.0)) * exp(-light);
}

// The same light on a light scheme: white is lost in white, so colour stays as a film over the glass and only the
// brightest of it burns.
vec3 crystalFilmOver(vec3 base, vec3 light) {
    float top = max(light.r, max(light.g, light.b));
    vec3 hue = light / max(top, 1e-3);
    float a = 1.0 - exp(-top * 0.9);
    float pale = min(hue.r, min(hue.g, hue.b));
    return mix(base, min(base * mix(vec3(1.0), hue, 0.8) + 0.06 * a, vec3(1.0)), a * (1.0 - 0.6 * pale)) + vec3(0.30 * a * pale * pale);
}

// The glass takes the colour of the light in it: a bright picture behind the face is seen through that colour, where light
// screened over it would only wash it grey.
vec3 crystalDye(vec3 base, vec3 light, float amount) {
    float top = max(light.r, max(light.g, light.b));
    float a = amount * (1.0 - exp(-2.6 * top)) * smoothstep(0.08, 0.4, dot(base, vec3(0.2126, 0.7152, 0.0722)));
    return base * mix(vec3(1.0), 0.25 + 0.75 * light / max(top, 1e-3), a);
}

// Held under the luminance the scheme's ink reads on (`cap`, linear; 1 for a surface with no text on it).
vec3 crystalHold(vec3 lit, vec3 base, float cap) {
    const vec3 w = vec3(0.2126, 0.7152, 0.0722);
    float was = dot(base * base, w);
    float lum = dot(lit * lit, w);
    float held = max(was, cap * lum / (lum + cap));
    return cap >= 1.0 ? lit : lit * sqrt(min(1.0, held / max(lum, 1e-5)));
}
