// The mark a grain is drawn with, `l` its weight 0..1; `soft` one pixel in cell units.
float mark(float kind, vec2 p, float l, float seed, float soft) {
    if (kind < 0.5) {
        // Punctuation in fine strokes: point, dash, plus, slash, cross.
        float n = floor((l * 0.75 + seed * 0.45) * 4.2), w = 0.07, len = 0.27, d;
        vec2 q = abs(p);
        if (n < 1.0) d = length(p) - 0.11;
        else if (n < 2.0) d = max(q.x - len, q.y - w);
        else if (n < 3.0) d = min(max(q.x - len, q.y - w), max(q.y - len, q.x - w));
        else {
            vec2 r = abs(vec2(p.x + p.y, p.x - p.y) * 0.70711);
            d = n < 4.0 ? max(r.x - w, r.y - len * 1.15) : min(max(r.x - len, r.y - w), max(r.y - len, r.x - w));
        }
        return 1.0 - smoothstep(-soft, soft, d);
    }
    if (kind < 1.5) {
        vec2 q = abs(p) - vec2(0.2 + 0.26 * l, 0.09 + 0.05 * l);
        return 1.0 - smoothstep(-soft, soft, length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - 0.03);
    }
    if (kind < 2.5) return 1.0 - smoothstep(-soft, soft, length(p) - (0.1 + 0.32 * sqrt(l)));
    if (kind < 3.5) {
        vec2 q = abs(p) - (0.05 + 0.28 * sqrt(l));
        return 1.0 - smoothstep(-soft, soft, length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - 0.04);
    }
    return 1.0 - smoothstep(-soft, soft, length(p) - (0.08 + 0.2 * l));
}
