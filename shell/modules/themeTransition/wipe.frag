#version 440
// Wipe: a soft edge crosses every screen left to right (slightly diagonal) and reveals the new content.
// Compiled with: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o wipe.frag.qsb wipe.frag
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


void main() {
    vec2 g = (offset + qt_TexCoord0 * resolution) / extent;   // 0..1 across all screens
    float d = (g.x + 0.25 * g.y) / 1.25;
    const float soft = 0.06;
    float edge = mix(-soft, 1.0 + soft, progress);
    float keep = smoothstep(edge - soft, edge + soft, d);
    fragColor = texture(source, qt_TexCoord0) * keep * qt_Opacity;
}
