#!/usr/bin/env python3
"""
自动构建测试主题包
- 生成占位图片
- 下载字体
- 打包为 .noratheme
"""

import os
import json
import urllib.request
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
from PIL import Image, ImageDraw, ImageFont

# 路径配置
REPO_ROOT = Path(__file__).parent
THEME_PACKAGES_DIR = REPO_ROOT / "docs" / "theme-packages"
MOBILE_ASSETS_DIR = REPO_ROOT / "mobile" / "assets" / "themes"
DOWNLOAD_DIR = Path.home() / "Downloads"

# 主题配置
THEMES = {
    "ink-wash-mountains-pro": {
        "colors": {
            "main_bg": "#F5F5DC",
            "far_mountain": (100, 100, 100, 128),
            "near_mountain": (60, 60, 60, 180),
            "paper": "#F5F5DC",
        },
        "images": [
            ("backgrounds/main.jpg", (1920, 1080), "RGB", "#F5F5DC", "水墨山水 Main"),
            ("backgrounds/far-mountain.png", (1920, 1080), "RGBA", None, None),
            ("backgrounds/near-mountain.png", (1920, 1080), "RGBA", None, None),
            ("textures/paper.png", (512, 512), "RGB", "#F5F5DC", None),
        ],
        "font_url": "https://github.com/google/fonts/raw/main/ofl/mashanzheng/MaShanZheng-Regular.ttf",
        "font_name": "ma-shan-zheng.ttf",
    },
    "cosmic-universe-pro": {
        "colors": {
            "main_bg": "#0A0E27",
            "nebula": (139, 92, 246, 102),
            "stars": (255, 255, 255, 255),
        },
        "images": [
            ("backgrounds/deep-space.jpg", (1920, 1080), "RGB", "#0A0E27", "Deep Space"),
            ("backgrounds/nebula.png", (1920, 1080), "RGBA", None, None),
            ("backgrounds/stars.png", (1920, 1080), "RGBA", None, None),
        ],
    },
    "sakura-dream-pro": {
        "colors": {
            "main_bg": "#FFF5F7",
            "sakura_near": (255, 168, 213, 153),
            "sakura_far": (255, 182, 193, 76),
        },
        "images": [
            ("backgrounds/sakura-tree.jpg", (1920, 1080), "RGB", "#FFF5F7", "Sakura Tree"),
            ("backgrounds/sakura-near.png", (1920, 1080), "RGBA", None, None),
            ("backgrounds/sakura-far.png", (1920, 1080), "RGBA", None, None),
        ],
    },
}


def create_placeholder_image(theme_name, image_spec):
    """创建占位图片"""
    rel_path, size, mode, bg_color, text = image_spec

    if mode == "RGB":
        img = Image.new(mode, size, color=bg_color)
        if text:
            draw = ImageDraw.Draw(img)
            # 使用默认字体
            try:
                font = ImageFont.truetype("/System/Library/Fonts/PingFang.ttc", 72)
            except:
                font = ImageFont.load_default()

            # 计算文本位置（居中）
            bbox = draw.textbbox((0, 0), text, font=font)
            text_width = bbox[2] - bbox[0]
            text_height = bbox[3] - bbox[1]
            x = (size[0] - text_width) // 2
            y = (size[1] - text_height) // 2

            draw.text((x, y), text, fill="#2C3E50", font=font)
    else:
        # RGBA 透明图层
        img = Image.new(mode, size, color=(0, 0, 0, 0))
        draw = ImageDraw.Draw(img)

        colors = THEMES[theme_name]["colors"]

        if "mountain" in rel_path:
            # 绘制山的形状
            if "far" in rel_path:
                color = colors.get("far_mountain", (100, 100, 100, 128))
                points = [(0, 800), (500, 400), (1000, 800), (0, 800)]
            else:
                color = colors.get("near_mountain", (60, 60, 60, 180))
                points = [(800, 900), (1200, 500), (1600, 900), (800, 900)]
            draw.polygon(points, fill=color)

        elif "nebula" in rel_path:
            # 绘制星云
            color = colors.get("nebula", (139, 92, 246, 102))
            draw.ellipse([460, 240, 1460, 840], fill=color)

        elif "stars" in rel_path:
            # 绘制星星点点
            import random
            random.seed(42)
            for _ in range(200):
                x = random.randint(0, size[0])
                y = random.randint(0, size[1])
                r = random.randint(1, 3)
                draw.ellipse([x-r, y-r, x+r, y+r], fill=(255, 255, 255, 255))

        elif "sakura" in rel_path:
            # 绘制樱花
            if "near" in rel_path:
                color = colors.get("sakura_near", (255, 168, 213, 153))
                circles = [(400, 300, 200), (1500, 400, 180)]
            else:
                color = colors.get("sakura_far", (255, 182, 193, 76))
                circles = [(800, 600, 250)]

            for cx, cy, r in circles:
                draw.ellipse([cx-r, cy-r, cx+r, cy+r], fill=color)

    return img


def download_font(theme_name):
    """下载字体文件"""
    if theme_name not in THEMES or "font_url" not in THEMES[theme_name]:
        return None

    font_url = THEMES[theme_name]["font_url"]
    font_name = THEMES[theme_name]["font_name"]

    font_path = DOWNLOAD_DIR / font_name

    if font_path.exists():
        print(f"  ✓ 字体已存在: {font_path}")
        return font_path

    print(f"  📥 下载字体: {font_name}")
    try:
        urllib.request.urlretrieve(font_url, font_path)
        print(f"  ✓ 下载完成: {font_path}")
        return font_path
    except Exception as e:
        print(f"  ✗ 下载失败: {e}")
        return None


def build_theme_package(theme_name):
    """构建单个主题包"""
    print(f"\n🎨 构建主题包: {theme_name}")

    theme_dir = THEME_PACKAGES_DIR / theme_name
    assets_dir = theme_dir / "assets"

    # 检查配置文件
    manifest_file = theme_dir / "manifest.json"
    theme_json_file = theme_dir / "theme.json"

    if not manifest_file.exists() or not theme_json_file.exists():
        print(f"  ✗ 配置文件缺失，跳过")
        return False

    # 创建 assets 目录
    assets_dir.mkdir(parents=True, exist_ok=True)

    # 生成图片
    print(f"  🖼️  生成占位图片...")
    for image_spec in THEMES[theme_name]["images"]:
        rel_path = image_spec[0]
        image_path = assets_dir / rel_path

        if image_path.exists():
            print(f"    - 跳过已存在: {rel_path}")
            continue

        image_path.parent.mkdir(parents=True, exist_ok=True)
        img = create_placeholder_image(theme_name, image_spec)

        if rel_path.endswith(".jpg"):
            img.save(image_path, "JPEG", quality=85)
        else:
            img.save(image_path, "PNG")

        print(f"    ✓ {rel_path}")

    # 下载字体
    if "font_url" in THEMES[theme_name]:
        print(f"  📥 处理字体...")
        font_path = download_font(theme_name)
        if font_path:
            font_dest = assets_dir / "fonts" / THEMES[theme_name]["font_name"]
            font_dest.parent.mkdir(parents=True, exist_ok=True)

            if not font_dest.exists():
                import shutil
                shutil.copy(font_path, font_dest)
                print(f"    ✓ 复制字体: {font_dest.name}")
            else:
                print(f"    - 字体已存在: {font_dest.name}")

    # 打包为 .noratheme
    print(f"  📦 打包主题...")
    output_file = MOBILE_ASSETS_DIR / f"{theme_name}.noratheme"
    output_file.parent.mkdir(parents=True, exist_ok=True)

    with ZipFile(output_file, 'w', ZIP_DEFLATED) as zipf:
        # 添加配置文件
        zipf.write(manifest_file, "manifest.json")
        zipf.write(theme_json_file, "theme.json")

        # 添加 assets 目录
        for root, dirs, files in os.walk(assets_dir):
            for file in files:
                file_path = Path(root) / file
                arcname = file_path.relative_to(theme_dir)
                zipf.write(file_path, arcname)

    # 获取文件大小
    size_mb = output_file.stat().st_size / (1024 * 1024)
    print(f"  ✓ 打包完成: {output_file.name} ({size_mb:.2f} MB)")

    return True


def verify_theme_package(package_path):
    """验证主题包内容"""
    print(f"\n🔍 验证主题包: {package_path.name}")

    try:
        with ZipFile(package_path, 'r') as zipf:
            file_list = zipf.namelist()

            # 检查必需文件
            required_files = ["manifest.json", "theme.json"]
            for req_file in required_files:
                if req_file in file_list:
                    print(f"  ✓ {req_file}")
                else:
                    print(f"  ✗ 缺少 {req_file}")
                    return False

            # 检查 assets
            asset_files = [f for f in file_list if f.startswith("assets/")]
            print(f"  ✓ assets 文件数: {len(asset_files)}")

            for asset_file in asset_files:
                print(f"    - {asset_file}")

            # 验证 JSON
            manifest_data = json.loads(zipf.read("manifest.json"))
            theme_data = json.loads(zipf.read("theme.json"))

            print(f"  ✓ manifest 版本: {manifest_data.get('version')}")
            print(f"  ✓ 主题名称: {theme_data.get('name')}")

            return True

    except Exception as e:
        print(f"  ✗ 验证失败: {e}")
        return False


def main():
    """主函数"""
    print("🚀 NoraMusic 主题包构建工具")
    print("=" * 60)

    # 确保目录存在
    MOBILE_ASSETS_DIR.mkdir(parents=True, exist_ok=True)

    # 构建所有主题
    success_count = 0
    for theme_name in THEMES.keys():
        if build_theme_package(theme_name):
            success_count += 1

    print("\n" + "=" * 60)
    print(f"✅ 成功构建 {success_count}/{len(THEMES)} 个主题包")

    # 验证所有主题包
    print("\n" + "=" * 60)
    for theme_name in THEMES.keys():
        package_path = MOBILE_ASSETS_DIR / f"{theme_name}.noratheme"
        if package_path.exists():
            verify_theme_package(package_path)

    # 列出输出文件
    print("\n" + "=" * 60)
    print("📂 输出目录:", MOBILE_ASSETS_DIR)
    print("\n主题包列表:")
    for package_file in sorted(MOBILE_ASSETS_DIR.glob("*.noratheme")):
        size_mb = package_file.stat().st_size / (1024 * 1024)
        print(f"  - {package_file.name} ({size_mb:.2f} MB)")

    print("\n🎉 构建完成！")
    print("\n下一步:")
    print("  1. 确保 mobile/pubspec.yaml 包含:")
    print("     flutter:")
    print("       assets:")
    print("         - assets/themes/")
    print("  2. 运行: cd mobile && flutter pub get")
    print("  3. 在代码中测试加载主题包")


if __name__ == "__main__":
    main()
