#!/bin/bash

echo "=== NoraMusic 主题包诊断工具 ==="
echo ""

# 检查主题包文件
echo "1. 检查主题包文件："
if [ -d "mobile/assets/themes" ]; then
    echo "✓ themes 目录存在"
    ls -lh mobile/assets/themes/*.noratheme 2>/dev/null || echo "✗ 没有找到 .noratheme 文件"
else
    echo "✗ themes 目录不存在"
fi
echo ""

# 检查 pubspec.yaml
echo "2. 检查 pubspec.yaml 配置："
if grep -q "assets/themes/" mobile/pubspec.yaml; then
    echo "✓ pubspec.yaml 已配置 assets/themes/"
else
    echo "✗ pubspec.yaml 未配置 assets/themes/"
fi
echo ""

# 验证主题包内容
echo "3. 验证主题包内容："
for theme in mobile/assets/themes/*.noratheme; do
    if [ -f "$theme" ]; then
        echo "检查: $(basename $theme)"
        unzip -t "$theme" >/dev/null 2>&1
        if [ $? -eq 0 ]; then
            echo "  ✓ ZIP 格式正确"
            echo "  内容:"
            unzip -l "$theme" | grep -E "(manifest\.json|theme\.json)" | awk '{print "    " $4}'
        else
            echo "  ✗ ZIP 格式损坏"
        fi
    fi
done
echo ""

# 检查编译后的 assets
echo "4. 检查编译后的 assets："
if [ -d "mobile/build/app/intermediates/flutter/release/flutter_assets/assets/themes" ]; then
    echo "✓ Release build 包含 themes"
    ls mobile/build/app/intermediates/flutter/release/flutter_assets/assets/themes/
elif [ -d "mobile/build/app/intermediates/flutter/debug/flutter_assets/assets/themes" ]; then
    echo "✓ Debug build 包含 themes"
    ls mobile/build/app/intermediates/flutter/debug/flutter_assets/assets/themes/
else
    echo "⚠ 尚未编译，或 assets 未打包"
fi
echo ""

# 检查主题加载代码
echo "5. 检查主题加载代码："
if grep -r "loadBuiltinPackage" mobile/lib/ >/dev/null 2>&1; then
    echo "✓ 找到 loadBuiltinPackage 调用"
    echo "位置:"
    grep -rn "loadBuiltinPackage" mobile/lib/ --include="*.dart" | head -5
else
    echo "⚠ 未找到 loadBuiltinPackage 调用"
fi
echo ""

echo "=== 诊断完成 ==="
