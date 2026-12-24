#version 440
// Pixel dissolve: the capture pixelates and breaks into `cell` px blocks that
// vanish in random order while `progress` goes from 0 to 1. Compiled to dissolve.frag.qsb with:
//   /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o dissolve.frag.qsb dissolve.frag
// Used by the color transition (screen capture) and the wallpaper-only one (capture of the previous wallpaper).
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float progress;
    float cell;
    vec2 resolution;
};
layout(binding = 1) uniform sampler2D source;

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void main() {
    vec2 px = qt_TexCoord0 * resolution;
    // Pixelation: the pixel size grows up to `cell` in the first half
    float size = max(1.0, cell * smoothstep(0.0, 0.5, progress));
    vec2 uv = (floor(px / size) + 0.5) * size / resolution;
    // Each block vanishes when progress passes its random threshold (with a soft edge)
    const float soft = 0.12;
    float t = progress * (1.0 + soft) - soft;
    float keep = smoothstep(t, t + soft, hash(floor(px / cell)));
    fragColor = texture(source, uv) * keep * qt_Opacity;
}
