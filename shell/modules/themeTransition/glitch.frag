#version 440
// Glitch: jumping stripes and blocks, split RGB channels, inverted or tinted stripes, scan lines,
// and bands that vanish at random.
// Compiled with: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o glitch.frag.qsb glitch.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float progress;   // 0 = all of the old content visible, 1 = gone
    vec2 resolution;  // size of this capture in px
    vec2 offset;      // its corner in the space of all screens together
    vec2 extent;      // size of all screens together
};
layout(binding = 1) uniform sampler2D source;


float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void main() {
    vec2 px = qt_TexCoord0 * resolution;
    float tick = floor(progress * 24.0);            // the pattern jumps ~24 times over the whole transition
    // Strong almost the whole time: rises fast at the start and only drops at the end
    float strength = smoothstep(0.0, 0.12, progress) * (1.0 - smoothstep(0.88, 1.0, progress));

    // Horizontal stripes of varying height that jump sideways
    float bandH = mix(4.0, 90.0, hash(vec2(floor(px.y / 90.0), tick)));
    float band = floor(px.y / bandH);
    float r = hash(vec2(band, tick + 7.0));
    vec2 shift = vec2(r > 0.35 ? (r - 0.675) * 600.0 * strength : 0.0, 0.0);

    // Loose blocks shifting both ways (they pull pixels from elsewhere)
    vec2 cellId = floor(px / vec2(140.0, 48.0));
    float rb = hash(cellId + tick * 1.7);
    if (rb > 0.82) shift += (vec2(hash(cellId + 3.1), hash(cellId + 5.3)) - 0.5) * vec2(500.0, 120.0) * strength;

    vec2 uv = qt_TexCoord0 + shift / resolution;
    // Split RGB channels (horizontal and a bit vertical)
    vec2 split = vec2(28.0, 6.0) * strength * (0.5 + r) / resolution;
    vec4 c = texture(source, uv);
    c.r = texture(source, uv + split).r;
    c.b = texture(source, uv - split).b;

    // Some stripes get inverted or tinted
    float flash = hash(vec2(band, tick + 13.0));
    if (flash > 0.94) c.rgb = vec3(c.a) - c.rgb;
    else if (flash > 0.89) c.rgb *= vec3(0.4, 1.4, 1.6);
    // Scan lines
    c.rgb *= 1.0 - 0.18 * strength * step(1.0, mod(px.y, 3.0));

    // Thick bands that fade out each at its own moment
    const float soft = 0.08;
    float t = progress * (1.0 + soft) - soft;
    float keep = smoothstep(t, t + soft, hash(vec2(floor(px.y / 24.0), 3.0)));
    fragColor = c * keep * qt_Opacity;
}
