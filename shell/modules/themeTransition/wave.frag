#version 440
// Wave: a left-to-right wipe with a wavy edge that moves as it advances.
// Compiled with: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o wave.frag.qsb wave.frag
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
    vec2 g = (offset + qt_TexCoord0 * resolution) / extent;
    const float soft = 0.03;
    const float amp = 0.05;
    float edge = mix(-amp - soft, 1.0 + amp + soft, progress)
        + amp * sin(g.y * 18.0 + progress * 9.0) * sin(g.y * 5.0 - progress * 4.0);
    float keep = smoothstep(edge - soft, edge + soft, g.x);
    fragColor = texture(source, qt_TexCoord0) * keep * qt_Opacity;
}
