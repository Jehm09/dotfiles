#version 440
// Desenfoque: lo anterior se desenfoca cada vez más mientras se desvanece.
// Compilado con: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o blur.frag.qsb blur.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float progress;   // 0 = se ve todo lo anterior, 1 = ya se fue
    vec2 resolution;  // tamaño de esta captura en px
    vec2 offset;      // su esquina en el espacio de todas las pantallas juntas
    vec2 extent;      // tamaño de todas las pantallas juntas
};
layout(binding = 1) uniform sampler2D source;


void main() {
    float radius = 48.0 * smoothstep(0.0, 0.8, progress);
    vec4 sum = texture(source, qt_TexCoord0);
    float total = 1.0;
    // 32 muestras en espiral (ángulo áureo): un solo paso alcanza para lo que dura
    for (int i = 1; i <= 32; i++) {
        float r = radius * sqrt(float(i) / 32.0);
        float a = float(i) * 2.39996;
        sum += texture(source, qt_TexCoord0 + vec2(cos(a), sin(a)) * r / resolution);
        total += 1.0;
    }
    float keep = 1.0 - smoothstep(0.35, 1.0, progress);
    fragColor = (sum / total) * keep * qt_Opacity;
}
