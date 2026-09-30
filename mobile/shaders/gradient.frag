#version 460 core
precision mediump float;

#include <flutter/runtime_effect.glsl>

// Uniforms
uniform vec2 uResolution;      // 屏幕分辨率
uniform float uTime;           // 运行时间（秒）
uniform vec4 uColor1;          // 渐变起始颜色
uniform vec4 uColor2;          // 渐变结束颜色
uniform float uAngle;          // 渐变角度（弧度）

out vec4 fragColor;

void main() {
    // 归一化坐标 (0.0 - 1.0)
    vec2 uv = FlutterFragCoord().xy / uResolution;

    // 计算旋转后的坐标
    float cosA = cos(uAngle);
    float sinA = sin(uAngle);
    vec2 rotated = vec2(
        uv.x * cosA - uv.y * sinA,
        uv.x * sinA + uv.y * cosA
    );

    // 动态偏移（随时间变化）
    float offset = sin(uTime * 0.5) * 0.5 + 0.5;
    float t = rotated.y + offset * 0.3;

    // 线性渐变
    vec4 color = mix(uColor1, uColor2, clamp(t, 0.0, 1.0));

    fragColor = color;
}
