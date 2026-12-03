#!/usr/bin/env python3
"""由 assets/brand/logo.svg 的音律 N（Monogram）几何生成 Android 与 iOS 启动图标全套产物。

产物：
  android/app/src/main/res/drawable/ic_launcher_foreground.xml   自适应图标前景层（108dp 矢量）
  android/app/src/main/res/mipmap-anydpi-v26/ic_launcher{,_round}.xml  自适应图标描述文件
  android/app/src/main/res/mipmap-*/ic_launcher{,_round}.png     旧版（API < 26）位图
  ios/Runner/Assets.xcassets/AppIcon.appiconset/AppIcon.png      iOS 1024x1024 启动图标

几何常量与 logo.svg 一一对应，改动标记时两边同步后重跑本脚本。

关于自适应图标的尺寸规则：
  108dp 画布 → 系统裁到 72dp 安全区 → 圆形遮罩下只保证 66dp 直径可见。
  这里按"最小包围圆半径 = 28.5dp"缩放居中（相对 33dp 留出 4.5dp 呼吸边距），
  在圆形 / 方圆形 / 圆角矩形 / 方形遮罩下均舒展且不切笔画。
"""
from __future__ import annotations

import shutil
import subprocess
import sys
from pathlib import Path

# parents[0]=tools  [1]=mobile  —— 必须停在 mobile/，多退一级会写到仓库根去
ROOT = Path(__file__).resolve().parents[1]
RES = ROOT / "android/app/src/main/res"
IOS_ICON = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset/AppIcon.png"

# ---- 自适应图标画布 -------------------------------------------------------
CANVAS = 108.0      # 自适应图标画布边长
SAFE = 72.0         # 系统保证可见的安全区边长
MASK_R = 28.5       # 圆形遮罩下留出 4.5dp 呼吸边距的目标半径

# ---- 标记的实测几何（源坐标，512 视口，与 assets/brand/logo.svg 一致）------
# 包围盒 x 142.00-370.00  y 135.00-378.00（228.00 x 243.00）
# 最小包围圆 圆心 (256.00, 256.50)  半径 155.45
MEC_CX, MEC_CY, MEC_R = 256.0, 256.5, 155.45

# 音律 N · Monogram 几何常量（源坐标）
PILLAR_LEFT = (142.0, 142.0, 54.0, 236.0, 27.0)   # (x, y, w, h, rx)
PILLAR_RIGHT = (316.0, 214.0, 54.0, 164.0, 27.0)
RIBBON = ((169.0, 169.0), (343.0, 351.0), 54.0)   # (p0, p1, stroke_width)
DOT = (343.0, 162.0, 27.0)                        # (cx, cy, r)

# 渐变起止点（源坐标）
PILLAR_GRAD_SRC = ((142.0, 142.0), (370.0, 378.0))
RIBBON_GRAD_SRC = ((169.0, 169.0), (343.0, 351.0))
DOT_GRAD_SRC = ((322.0, 141.0), (364.0, 183.0))

# ---- 配色：哑光曜石黑 + 液态银白（去霓虹化） ------------------------------
PILLAR_STOPS = [("0.0", "#FFDCE2EC"), ("0.55", "#FFC2CBD9"), ("1.0", "#FF9CA6B8")]
RIBBON_STOPS = [("0.0", "#FFFFFFFF"), ("0.58", "#FFE7ECF3"), ("1.0", "#FFC5CEDD")]
DOT_STOPS = [("0.0", "#FFFFFFFF"), ("1.0", "#FFCFD7E5")]

SCALE = MASK_R / MEC_R


def num(v: float) -> str:
    s = f"{v:.2f}".rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def pt(x: float, y: float) -> tuple[float, float]:
    """源坐标 → 108dp 画布坐标（按最小包围圆居中）。"""
    return (CANVAS / 2 + (x - MEC_CX) * SCALE, CANVAS / 2 + (y - MEC_CY) * SCALE)


def len_(u: float) -> float:
    return u * SCALE


def span_from(src: tuple[tuple[float, float], tuple[float, float]]) -> tuple[float, float, float, float]:
    (x1, y1), (x2, y2) = pt(*src[0]), pt(*src[1])
    return x1, y1, x2, y2


def capsule_path(x: float, y: float, w: float, h: float, rx: float) -> str:
    x0, y0 = pt(x, y)
    x1, y1 = pt(x + w, y + h)
    mw, mh = x1 - x0, y1 - y0
    r = min(len_(rx), mw / 2, mh / 2)
    hw, hh = mw - 2 * r, mh - 2 * r
    seg_h = f"h{num(hw)} " if abs(hw) > 1e-6 else ""
    seg_h_back = f"h-{num(hw)} " if abs(hw) > 1e-6 else ""
    return (
        f"M{num(x0 + r)},{num(y0)} {seg_h}"
        f"a{num(r)},{num(r)} 0 0 1 {num(r)},{num(r)} v{num(hh)} "
        f"a{num(r)},{num(r)} 0 0 1 -{num(r)},{num(r)} {seg_h_back}"
        f"a{num(r)},{num(r)} 0 0 1 -{num(r)},-{num(r)} v-{num(hh)} "
        f"a{num(r)},{num(r)} 0 0 1 {num(r)},-{num(r)} Z"
    )


def circle_path(cx: float, cy: float, r: float) -> str:
    mcx, mcy = pt(cx, cy)
    mr = len_(r)
    return (
        f"M{num(mcx + mr)},{num(mcy)} "
        f"A{num(mr)},{num(mr)} 0 1 0 {num(mcx - mr)},{num(mcy)} "
        f"A{num(mr)},{num(mr)} 0 1 0 {num(mcx + mr)},{num(mcy)} Z"
    )


def ribbon_path() -> tuple[str, float]:
    p0, p1, sw = RIBBON
    x0, y0 = pt(*p0)
    x1, y1 = pt(*p1)
    return f"M{num(x0)},{num(y0)} L{num(x1)},{num(y1)}", len_(sw)


def xml_gradient(kind: str, stops: list[tuple[str, str]], span: tuple[float, float, float, float]) -> str:
    items = "\n".join(
        f'                <item android:offset="{o}" android:color="{c}"/>' for o, c in stops
    )
    sx, sy, ex, ey = span
    return f"""        <aapt:attr name="android:{kind}">
            <gradient
                android:type="linear"
                android:startX="{num(sx)}" android:startY="{num(sy)}"
                android:endX="{num(ex)}" android:endY="{num(ey)}">
{items}
            </gradient>
        </aapt:attr>"""


# ---- 产物 1：自适应图标前景层 ---------------------------------------------
def write_foreground() -> None:
    p_span = span_from(PILLAR_GRAD_SRC)
    r_span = span_from(RIBBON_GRAD_SRC)
    d_span = span_from(DOT_GRAD_SRC)
    r_path, r_sw = ribbon_path()

    parts = [
        # 下层左右立柱
        f"""    <path android:pathData="{capsule_path(*PILLAR_LEFT)}">
{xml_gradient("fillColor", PILLAR_STOPS, p_span)}
    </path>
""",
        f"""    <path android:pathData="{capsule_path(*PILLAR_RIGHT)}">
{xml_gradient("fillColor", PILLAR_STOPS, p_span)}
    </path>
""",
        # 上层斜向声波丝带
        f"""    <path
        android:pathData="{r_path}"
        android:strokeWidth="{num(r_sw)}"
        android:strokeLineCap="round">
{xml_gradient("strokeColor", RIBBON_STOPS, r_span)}
    </path>
""",
        # 右上节拍脉冲圆点
        f"""    <path android:pathData="{circle_path(*DOT)}">
{xml_gradient("fillColor", DOT_STOPS, d_span)}
    </path>
""",
    ]

    body = "".join(parts)
    doc = f"""<?xml version="1.0" encoding="utf-8"?>
<!--
  NoraMusic 自适应图标 - 前景层（音律 N · 液态银白）
  【自动生成】由 tools/gen_launcher_icon.py 从 assets/brand/logo.svg 的标记几何产出，
  请勿手改；要调形状请改脚本里的几何常量后重新生成。

  标记按最小包围圆（源坐标 r={MEC_R}）缩放 {SCALE:.6f} 倍并居中于 108dp 画布，
  最大半径为 {num(MASK_R)}dp（圆形遮罩安全半径 33dp 内留出 {num(33.0 - MASK_R)}dp 呼吸边距），
  因此任何遮罩形状（圆 / 方圆形 / 圆角矩形 / 方形）都不会切到笔画。
-->
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    xmlns:aapt="http://schemas.android.com/aapt"
    android:width="{num(CANVAS)}dp"
    android:height="{num(CANVAS)}dp"
    android:viewportWidth="{num(CANVAS)}"
    android:viewportHeight="{num(CANVAS)}">

{body}</vector>
"""
    (RES / "drawable/ic_launcher_foreground.xml").write_text(doc, encoding="utf-8")
    print("wrote res/drawable/ic_launcher_foreground.xml")


# ---- 产物 2：自适应图标描述文件 -------------------------------------------
ADAPTIVE = """<?xml version="1.0" encoding="utf-8"?>
<!-- {label}：背景层 + 前景层，Android 8.0(API 26) 起生效。
     monochrome 取前景层 alpha 通道，供 Android 13+ 主题图标着色。 -->
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@drawable/ic_launcher_background"/>
    <foreground android:drawable="@drawable/ic_launcher_foreground"/>
    <monochrome android:drawable="@drawable/ic_launcher_foreground"/>
</adaptive-icon>
"""


def write_adaptive() -> None:
    d = RES / "mipmap-anydpi-v26"
    d.mkdir(parents=True, exist_ok=True)
    for name, label in (("ic_launcher", "标准图标"), ("ic_launcher_round", "圆形启动器图标")):
        (d / f"{name}.xml").write_text(ADAPTIVE.format(label=label), encoding="utf-8")
        print(f"wrote res/mipmap-anydpi-v26/{name}.xml")


# ---- 产物 3：旧版位图（API < 26）------------------------------------------
LEGACY_VIEWBOX = (CANVAS / 2 - SAFE / 2, CANVAS / 2 - SAFE / 2, SAFE, SAFE)
DENSITIES = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}


def mark_svg_elements() -> str:
    r_path, r_sw = ribbon_path()
    return "\n".join([
        f'    <path d="{capsule_path(*PILLAR_LEFT)}" fill="url(#pillar)"/>',
        f'    <path d="{capsule_path(*PILLAR_RIGHT)}" fill="url(#pillar)"/>',
        f'    <path d="{r_path}" fill="none" stroke="url(#ribbon)" stroke-width="{num(r_sw)}" stroke-linecap="round"/>',
        f'    <path d="{circle_path(*DOT)}" fill="url(#dot)"/>',
    ])


def svg_doc(size: int, round_mask: bool) -> str:
    vx, vy, vw, vh = LEGACY_VIEWBOX
    px1, py1, px2, py2 = span_from(PILLAR_GRAD_SRC)
    rx1, ry1, rx2, ry2 = span_from(RIBBON_GRAD_SRC)
    dx1, dy1, dx2, dy2 = span_from(DOT_GRAD_SRC)
    mark = mark_svg_elements()
    clip = ""
    if round_mask:
        clip = ('  <clipPath id="round"><circle cx="54" cy="54" r="36"/></clipPath>\n'
                '  <g clip-path="url(#round)">\n')
    close = "  </g>\n" if round_mask else ""
    return f"""<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}"
     viewBox="{num(vx)} {num(vy)} {num(vw)} {num(vh)}">
  <defs>
    <linearGradient id="bg" gradientUnits="userSpaceOnUse" x1="0" y1="0" x2="43.2" y2="108">
      <stop offset="0" stop-color="#222630"/>
      <stop offset="0.55" stop-color="#13151B"/>
      <stop offset="1" stop-color="#0B0C10"/>
    </linearGradient>
    <radialGradient id="topSheen" gradientUnits="userSpaceOnUse" cx="54" cy="4.3" r="73.4">
      <stop offset="0" stop-color="#FFFFFF" stop-opacity="0.07"/>
      <stop offset="1" stop-color="#FFFFFF" stop-opacity="0"/>
    </radialGradient>
    <linearGradient id="pillar" gradientUnits="userSpaceOnUse"
                    x1="{num(px1)}" y1="{num(py1)}" x2="{num(px2)}" y2="{num(py2)}">
      <stop offset="0" stop-color="#DCE2EC"/>
      <stop offset="0.55" stop-color="#C2CBD9"/>
      <stop offset="1" stop-color="#9CA6B8"/>
    </linearGradient>
    <linearGradient id="ribbon" gradientUnits="userSpaceOnUse"
                    x1="{num(rx1)}" y1="{num(ry1)}" x2="{num(rx2)}" y2="{num(ry2)}">
      <stop offset="0" stop-color="#FFFFFF"/>
      <stop offset="0.58" stop-color="#E7ECF3"/>
      <stop offset="1" stop-color="#C5CEDD"/>
    </linearGradient>
    <linearGradient id="dot" gradientUnits="userSpaceOnUse"
                    x1="{num(dx1)}" y1="{num(dy1)}" x2="{num(dx2)}" y2="{num(dy2)}">
      <stop offset="0" stop-color="#FFFFFF"/>
      <stop offset="1" stop-color="#CFD7E5"/>
    </linearGradient>
  </defs>
{clip}  <rect x="0" y="0" width="108" height="108" fill="url(#bg)"/>
  <rect x="0" y="0" width="108" height="108" fill="url(#topSheen)"/>
{mark}
{close}</svg>
"""


def ios_svg_doc() -> str:
    """iOS 1024x1024 不透明全幅启动图标（系统自动裁切圆角）。"""
    return """<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 512 512">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="0.4" y2="1">
      <stop offset="0%" stop-color="#222630"/>
      <stop offset="55%" stop-color="#13151B"/>
      <stop offset="100%" stop-color="#0B0C10"/>
    </linearGradient>
    <radialGradient id="topSheen" cx="0.5" cy="0.04" r="0.68">
      <stop offset="0%" stop-color="#FFFFFF" stop-opacity="0.07"/>
      <stop offset="100%" stop-color="#FFFFFF" stop-opacity="0"/>
    </radialGradient>
    <linearGradient id="pillar" gradientUnits="userSpaceOnUse" x1="142" y1="142" x2="370" y2="378">
      <stop offset="0%" stop-color="#DCE2EC"/>
      <stop offset="55%" stop-color="#C2CBD9"/>
      <stop offset="100%" stop-color="#9CA6B8"/>
    </linearGradient>
    <linearGradient id="ribbon" gradientUnits="userSpaceOnUse" x1="169" y1="169" x2="343" y2="351">
      <stop offset="0%" stop-color="#FFFFFF"/>
      <stop offset="58%" stop-color="#E7ECF3"/>
      <stop offset="100%" stop-color="#C5CEDD"/>
    </linearGradient>
    <linearGradient id="dot" gradientUnits="userSpaceOnUse" x1="322" y1="141" x2="364" y2="183">
      <stop offset="0%" stop-color="#FFFFFF"/>
      <stop offset="100%" stop-color="#CFD7E5"/>
    </linearGradient>
    <filter id="dropShadow" x="-25%" y="-25%" width="150%" height="150%">
      <feDropShadow dx="0" dy="10" stdDeviation="11" flood-color="#000000" flood-opacity="0.46"/>
    </filter>
    <filter id="layerShadow" x="-25%" y="-25%" width="150%" height="150%">
      <feDropShadow dx="0" dy="8" stdDeviation="9" flood-color="#000000" flood-opacity="0.38"/>
    </filter>
  </defs>
  <rect width="512" height="512" fill="url(#bg)"/>
  <rect width="512" height="512" fill="url(#topSheen)"/>
  <g filter="url(#dropShadow)">
    <rect x="142" y="142" width="54" height="236" rx="27" fill="url(#pillar)"/>
    <rect x="316" y="214" width="54" height="164" rx="27" fill="url(#pillar)"/>
  </g>
  <path d="M169 169 L343 351" fill="none" stroke="url(#ribbon)"
        stroke-width="54" stroke-linecap="round" filter="url(#layerShadow)"/>
  <circle cx="343" cy="162" r="27" fill="url(#dot)" filter="url(#dropShadow)"/>
</svg>
"""


def rasterize(svg: str, png: Path, width: int, height: int | None = None) -> bool:
    """优先用 rsvg-convert / cairosvg，都没有再退回无头 Chrome。"""
    h = height if height is not None else width
    tmp = Path("/tmp") / f"_nora_icon_{width}x{h}_{png.parent.name}_{png.stem}.svg"
    tmp.write_text(svg, encoding="utf-8")
    if shutil.which("rsvg-convert"):
        subprocess.run(["rsvg-convert", "-w", str(width), "-h", str(h), "-o", str(png), str(tmp)],
                       check=True)
        return True
    try:
        import cairosvg  # type: ignore
        cairosvg.svg2png(url=str(tmp), write_to=str(png), output_width=width, output_height=h)
        return True
    except ImportError:
        pass
    for chrome in ("/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
                   "/Applications/Chromium.app/Contents/MacOS/Chromium",
                   shutil.which("google-chrome") or "", shutil.which("chromium") or ""):
        if chrome and Path(chrome).exists():
            subprocess.run([chrome, "--headless", "--disable-gpu", "--hide-scrollbars",
                            "--force-device-scale-factor=1", "--default-background-color=00000000",
                            f"--screenshot={png}", f"--window-size={width},{h}", str(tmp)],
                           check=True, capture_output=True)
            return True
    return False


def write_legacy() -> None:
    ok = True
    for dpi, size in DENSITIES.items():
        d = RES / f"mipmap-{dpi}"
        d.mkdir(parents=True, exist_ok=True)
        for name, rounded in (("ic_launcher", False), ("ic_launcher_round", True)):
            if not rasterize(svg_doc(size, rounded), d / f"{name}.png", size):
                ok = False
                break
    if ok:
        print("wrote res/mipmap-*/ic_launcher{,_round}.png  (5 densities)")
    else:
        print("跳过 Android 旧版位图：没找到 rsvg-convert / cairosvg / Chrome", file=sys.stderr)


def write_ios() -> None:
    IOS_ICON.parent.mkdir(parents=True, exist_ok=True)
    if rasterize(ios_svg_doc(), IOS_ICON, 1024, 1024):
        print("wrote ios/Runner/Assets.xcassets/AppIcon.appiconset/AppIcon.png")
    else:
        print("跳过 iOS 图标：没找到 rsvg-convert / cairosvg / Chrome", file=sys.stderr)


def write_preview() -> None:
    """给人工核对用的预览：四种遮罩下的表现。"""
    px1, py1, px2, py2 = span_from(PILLAR_GRAD_SRC)
    rx1, ry1, rx2, ry2 = span_from(RIBBON_GRAD_SRC)
    dx1, dy1, dx2, dy2 = span_from(DOT_GRAD_SRC)
    mark = mark_svg_elements()
    tiles = []
    masks = [
        ("方形（无遮罩）", ""),
        ("圆形 r=36", '<circle cx="54" cy="54" r="36"/>'),
        ("方圆形", '<path d="M54,6 C74,6 102,34 102,54 C102,74 74,102 54,102 '
                 'C34,102 6,74 6,54 C6,34 34,6 54,6 Z"/>'),
        ("圆角方形 r=27", '<rect x="6" y="6" width="96" height="96" rx="27"/>'),
    ]
    for i, (label, shape) in enumerate(masks):
        label_el = (f'<text x="0" y="126" font-family="-apple-system,Helvetica" font-size="11"'
                    f' fill="#64748B">{label}</text>')
        if shape:
            clip = f'<clipPath id="m{i}">{shape}</clipPath>'
            body = (f'<rect x="0" y="0" width="108" height="108" fill="#0B0C10"/>'
                    f'<g clip-path="url(#m{i})">'
                    f'<rect x="0" y="0" width="108" height="108" fill="url(#bg)"/>'
                    f'<rect x="0" y="0" width="108" height="108" fill="url(#topSheen)"/>'
                    f'{mark}</g>')
        else:
            clip = ""
            body = (f'<rect x="0" y="0" width="108" height="108" fill="url(#bg)"/>'
                    f'<rect x="0" y="0" width="108" height="108" fill="url(#topSheen)"/>'
                    f'{mark}')
        tiles.append(f'<g transform="translate({i * 132},0)"><defs>{clip}</defs>'
                     f'{body}{label_el}</g>')
    w = len(masks) * 132 - 24
    doc = f"""<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="140">
  <defs>
    <linearGradient id="bg" gradientUnits="userSpaceOnUse" x1="0" y1="0" x2="43.2" y2="108">
      <stop offset="0" stop-color="#222630"/><stop offset="0.55" stop-color="#13151B"/>
      <stop offset="1" stop-color="#0B0C10"/>
    </linearGradient>
    <radialGradient id="topSheen" gradientUnits="userSpaceOnUse" cx="54" cy="4.3" r="73.4">
      <stop offset="0" stop-color="#FFFFFF" stop-opacity="0.07"/>
      <stop offset="1" stop-color="#FFFFFF" stop-opacity="0"/>
    </radialGradient>
    <linearGradient id="pillar" gradientUnits="userSpaceOnUse"
                    x1="{num(px1)}" y1="{num(py1)}" x2="{num(px2)}" y2="{num(py2)}">
      <stop offset="0" stop-color="#DCE2EC"/><stop offset="0.55" stop-color="#C2CBD9"/>
      <stop offset="1" stop-color="#9CA6B8"/>
    </linearGradient>
    <linearGradient id="ribbon" gradientUnits="userSpaceOnUse"
                    x1="{num(rx1)}" y1="{num(ry1)}" x2="{num(rx2)}" y2="{num(ry2)}">
      <stop offset="0" stop-color="#FFFFFF"/><stop offset="0.58" stop-color="#E7ECF3"/>
      <stop offset="1" stop-color="#C5CEDD"/>
    </linearGradient>
    <linearGradient id="dot" gradientUnits="userSpaceOnUse"
                    x1="{num(dx1)}" y1="{num(dy1)}" x2="{num(dx2)}" y2="{num(dy2)}">
      <stop offset="0" stop-color="#FFFFFF"/><stop offset="1" stop-color="#CFD7E5"/>
    </linearGradient>
  </defs>
  <rect width="100%" height="100%" fill="#F8FAFC"/>
  {"".join(tiles)}
</svg>
"""
    out = Path("/tmp/nora_icon_preview.svg")
    out.write_text(doc, encoding="utf-8")
    rasterize(doc, Path("/tmp/nora_icon_preview.png"), w, 140)
    print(f"wrote {out} (+ .png)")


def main() -> None:
    write_foreground()
    write_adaptive()
    write_legacy()
    write_ios()
    write_preview()
    print(f"scale={SCALE:.6f}  (标记最小包围圆 r {MEC_R} → {num(MASK_R)}dp)")


if __name__ == "__main__":
    main()
