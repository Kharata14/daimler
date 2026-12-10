#version 440
// Liquid glass over a snapshot of the screen behind it (full-screen panels: Control Center,
// search, overview ...). The pane bends the background at its rim like a thick lens, splits
// the colours a little right at the edge, adapts its tint to how bright the background is (so
// text stays readable over a white page as well as a black wallpaper) and catches light on the
// rim facing the top-left. Compiled to glass.frag.qsb by build-shaders.sh.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;         // the pane in its own pixels
    vec4 rect;         // where the pane is on the snapshot, in 0..1 (x, y, w, h)
    float radius;      // corner radius, px
    float bezel;       // how far in from the rim the bending reaches, px
    float refraction;  // how strongly the rim bends (px of shift at the very edge)
    float tintAlpha;   // base darkening
    float adapt;       // extra darkening over bright backgrounds
    vec4 tint;         // tint colour
    float invert;      // 1 = light glass: tint more over DARK backgrounds
};
layout(binding = 1) uniform sampler2D src;

float sdRound(vec2 p, vec2 b, float r) {
    vec2 q = abs(p) - b + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

vec3 sampleAt(vec2 px) {
    vec2 uv = rect.xy + (px / size + 0.5) * rect.zw;
    return texture(src, clamp(uv, vec2(0.0), vec2(1.0))).rgb;
}

void main() {
    vec2 p = (qt_TexCoord0 - 0.5) * size;
    vec2 b = size * 0.5;
    float r = min(radius, min(b.x, b.y));
    float sd = sdRound(p, b, r);
    float inside = -sd;                                  // px from the rim, positive inside
    float alpha = clamp(inside + 0.5, 0.0, 1.0);         // antialiased edge
    if (alpha <= 0.0) { fragColor = vec4(0.0); return; }

    // outward normal of the rounded rectangle
    vec2 e = vec2(0.75, 0.0);
    vec2 n = normalize(vec2(sdRound(p + e.xy, b, r) - sdRound(p - e.xy, b, r),
                            sdRound(p + e.yx, b, r) - sdRound(p - e.yx, b, r)) + 1e-5);

    // lens: near the rim, look further inwards (the background gets squeezed toward the edge)
    float t = 1.0 - clamp(inside / bezel, 0.0, 1.0);
    float bend = refraction * t * t * t;
    vec2 off = -n * bend;
    vec3 col;
    col.r = sampleAt(p + off * 1.00).r;
    col.g = sampleAt(p + off * 1.07).g;
    col.b = sampleAt(p + off * 1.14).b;

    // a touch more saturation: glass makes colours look richer, not greyer
    float lum = dot(col, vec3(0.2126, 0.7152, 0.0722));
    col = mix(vec3(lum), col, 1.25);

    // adaptive tint: bright backgrounds get darker glass so white text stays readable
    float s = smoothstep(0.18, 0.8, lum);
    float k = clamp(tintAlpha + adapt * mix(s, 1.0 - s, invert), 0.0, 0.92);
    col = mix(col, tint.rgb, k);

    // light: a soft gloss from the top and a specular rim facing the top-left light,
    // a fainter catch on the opposite rim, and a slight inner shade near the bottom edge
    float gloss = smoothstep(0.0, -size.y * 0.55, p.y) * 0.07;
    float rimBand = 1.0 - smoothstep(0.0, 2.2, inside);
    float facing = dot(-n, normalize(vec2(0.65, 0.76)));          // >0 on the top-left rim
    float spec = rimBand * (0.55 * max(facing, 0.0) + 0.22 * max(-facing, 0.0));
    float innerGlow = (1.0 - smoothstep(0.0, bezel * 0.9, inside)) * 0.05;
    col += vec3(gloss + spec + innerGlow);

    fragColor = vec4(col, 1.0) * alpha * qt_Opacity;
}
