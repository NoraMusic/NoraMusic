#version 460 core
precision mediump float;

#include <flutter/runtime_effect.glsl>

// Uniforms
uniform vec2 uResolution;      // 屏幕分辨率
uniform float uTime;           // 运行时间（秒）
uniform vec4 uColor1;          // 星云颜色 1
uniform vec4 uColor2;          // 星云颜色 2
uniform vec4 uColor3;          // 星云颜色 3
uniform float uDensity;        // 星云密度
uniform float uSpeed;          // 移动速度

out vec4 fragColor;

// 3D 噪声函数
float hash(vec3 p) {
    p = fract(p * vec3(443.897, 441.423, 437.195));
    p += dot(p, p.yzx + 19.19);
    return fract((p.x + p.y) * p.z);
}

float noise3D(vec3 p) {
    vec3 i = floor(p);
    vec3 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);

    return mix(
        mix(mix(hash(i + vec3(0, 0, 0)), hash(i + vec3(1, 0, 0)), f.x),
            mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
        mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
            mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y),
        f.z
    );
}

// 分形布朗运动（FBM）
float fbm(vec3 p) {
    float value = 0.0;
    float amplitude = 0.5;
    float frequency = 1.0;

    for (int i = 0; i < 5; i++) {
        value += amplitude * noise3D(p * frequency);
        frequency *= 2.0;
        amplitude *= 0.5;
    }

    return value;
}

void main() {
    vec2 uv = FlutterFragCoord().xy / uResolution;
    vec2 centered = (uv - 0.5) * 2.0;

    // 3D 坐标（时间作为第三维）
    vec3 pos = vec3(centered * uDensity, uTime * uSpeed * 0.1);

    // 计算多层噪声
    float n1 = fbm(pos * 1.0);
    float n2 = fbm(pos * 2.0 + vec3(100.0));
    float n3 = fbm(pos * 3.0 + vec3(200.0));

    // 组合噪声
    float density = n1 * 0.5 + n2 * 0.3 + n3 * 0.2;

    // 根据密度混合颜色
    vec3 color;
    if (density < 0.33) {
        color = mix(uColor1.rgb, uColor2.rgb, density * 3.0);
    } else if (density < 0.66) {
        color = mix(uColor2.rgb, uColor3.rgb, (density - 0.33) * 3.0);
    } else {
        color = mix(uColor3.rgb, vec3(1.0), (density - 0.66) * 3.0);
    }

    // 添加星星效果
    float stars = step(0.98, hash(vec3(floor(uv * 200.0), uTime * 0.1)));
    color += stars * 0.5;

    // 径向渐变（中心更亮）
    float dist = length(centered);
    color *= (1.0 - dist * 0.5);

    // 动态亮度调制
    float brightness = 0.8 + sin(uTime * 0.5) * 0.2;
    color *= brightness;

    fragColor = vec4(color, 1.0);
}
