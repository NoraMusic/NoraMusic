#version 460 core
precision mediump float;

#include <flutter/runtime_effect.glsl>

// Uniforms
uniform vec2 uResolution;      // 屏幕分辨率
uniform float uTime;           // 运行时间（秒）
uniform vec2 uCenter;          // 涟漪中心点（归一化坐标）
uniform vec4 uColor;           // 涟漪颜色
uniform float uSpeed;          // 扩散速度
uniform float uFrequency;      // 波纹频率
uniform float uAmplitude;      // 波纹振幅

out vec4 fragColor;

void main() {
    vec2 uv = FlutterFragCoord().xy / uResolution;

    // 距离中心点的距离
    float dist = distance(uv, uCenter);

    // 时间驱动的波纹
    float wave = sin((dist - uTime * uSpeed) * uFrequency) * uAmplitude;

    // 衰减（距离越远越弱）
    float decay = exp(-dist * 3.0);

    // 波纹强度
    float intensity = wave * decay;

    // 计算颜色
    vec3 color = uColor.rgb * (0.5 + intensity);

    // 透明度随距离衰减
    float alpha = uColor.a * decay * (0.5 + abs(wave) * 0.5);

    fragColor = vec4(color, alpha);
}
