#version 460 core
precision mediump float;

#include <flutter/runtime_effect.glsl>

// Uniforms
uniform vec2 uResolution;      // 屏幕分辨率
uniform float uTime;           // 运行时间（秒）
uniform float uBass;           // 低音能量 (0.0 - 1.0)
uniform float uMid;            // 中音能量 (0.0 - 1.0)
uniform float uTreble;         // 高音能量 (0.0 - 1.0)
uniform vec4 uBaseColor;       // 基础颜色

out vec4 fragColor;

// 简单噪声函数
float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);

    float a = hash(i);
    float b = hash(i + vec2(1.0, 0.0));
    float c = hash(i + vec2(0.0, 1.0));
    float d = hash(i + vec2(1.0, 1.0));

    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void main() {
    vec2 uv = FlutterFragCoord().xy / uResolution;
    vec2 centered = (uv - 0.5) * 2.0;

    // 径向距离
    float dist = length(centered);

    // 组合音频能量
    float audioIntensity = uBass * 0.5 + uMid * 0.3 + uTreble * 0.2;

    // 音频驱动的波纹
    float ripple = sin(dist * 10.0 - uTime * 3.0 + uBass * 5.0) * 0.5 + 0.5;
    ripple *= (1.0 - dist * 0.5);

    // 噪声纹理（受音频调制）
    float n = noise(uv * 5.0 + uTime * 0.5 + audioIntensity * 2.0);

    // 音频响应的颜色
    vec3 color = vec3(
        uBass * 0.8 + ripple * 0.2,
        uMid * 0.6 + n * 0.4,
        uTreble * 0.9 + ripple * 0.1
    );

    // 应用基础颜色
    color *= uBaseColor.rgb;

    // 音频强度调制
    color *= (0.5 + audioIntensity * 0.5);

    // 边缘渐变
    color *= (1.0 - dist * 0.6);

    fragColor = vec4(color, uBaseColor.a);
}
