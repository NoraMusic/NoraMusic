#!/usr/bin/env python3
"""由 assets/brand/logo.svg 的标记几何生成 Android 启动图标全套产物。

产物：
  res/drawable/ic_launcher_foreground.xml   自适应图标前景层（108dp 画布矢量）
  res/mipmap-anydpi-v26/ic_launcher{,_round}.xml   自适应图标描述文件
  res/mipmap-*/ic_launcher{,_round}.png     旧版（API < 26）位图

几何常量与 logo.svg 一一对应，改动标记时两边同步后重跑本脚本。

关于自适应图标的尺寸规则：
  108dp 画布 → 系统裁到 72dp 安全区 → 圆形遮罩下只保证 66dp 直径可见。
  所以标记按"最小包围圆半径 = 33dp"来缩放居中，任何遮罩形状都不会切到笔画。

关于 mask：logo.svg 里的 <mask> 只罩在柔光层上，作用是把模糊光晕裁成贴着
标记的一圈，并没有在背景上挖出缝隙。VectorDrawable 不支持 mask 和
feGaussianBlur，这里直接省掉柔光层（小尺寸下本来也会糊），标记形状不做任何
外扩——形状与 logo.svg 完全一致。
"""
from __future__ import annotations

import math
import shutil
import subprocess
import sys
from pathlib import Path

# parents[0]=tools  [1]=mobile  —— 必须停在 mobile/，多退一级会写到仓库根去
ROOT = Path(__file__).resolve().parents[1]
RES = ROOT / "android/app/src/main/res"

# ---- 自适应图标画布 -------------------------------------------------------
CANVAS = 108.0      # 自适应图标画布边长
SAFE = 72.0         # 系统保证可见的安全区边长
MASK_R = 33.0       # 圆形遮罩下保证可见的圆半径（66dp 直径）

# ---- 标记的实测几何（源坐标，512 视口）------------------------------------
# 用 logo.svg 里 #glyph 的原始标记渲染后逐像素测量的结果：
#   包围盒 x 92.00-419.67  y 120.00-393.00（327.67 x 273.00）
#   最小包围圆 圆心 (257.16, 252.00)  半径 202.42
# 按最小包围圆而不是包围盒来缩放，是因为标记是斜向的，包围盒的四角是空的，
# 用包围盒会让对角线上的实际笔画顶到圆形遮罩之外。
MEC_CX, MEC_CY, MEC_R = 257.16, 252.00, 202.42

# logo.svg 里 mark 渐变的起止点（源坐标），按同样变换映射到画布，
# 这样标记吃到的色带与 logo.svg 完全一致。
GRAD_SRC = ((96.0, 400.0), (400.0, 120.0))

HEAD_C = (143.0, 352.0)      # 符头圆心
HEAD_R = (52.0, 40.0)        # 符头半轴
HEAD_ROT = -18.0             # 符头旋转角
BEAM = ((152.0, 176.0), (402.0, 138.0))   # 连音横梁两端
BEAM_W = 36.0                # 横梁粗细
STEMS = [                    # (x, y, w, h, rx)
    (153.0, 157.0, 34.0, 195.0, 17.0),
    (257.0, 141.0, 34.0, 135.0, 17.0),
    (355.0, 127.0, 34.0, 193.0, 17.0),
]

# ---- 配色：NoraColors accentLight → accentSecondaryDark -------------------
STOPS = [("0.0", "#FF2563EB"), ("0.45", "#FF3B82F6"), ("1.0", "#FF22D3EE")]
# 背景：NoraColors.bgGradientDark 12161D → 0B0E13 → 0E1626
BG_STOPS = [("0.0", "#FF12161D"), ("0.6", "#FF0B0E13"), ("1.0", "#FF0E1626")]

SCALE = MASK_R / MEC_R


def num(v: float) -> str:
    s = f"{v:.2f}".rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def pt(x: float, y: float) -> tuple[float, float]:
    """源坐标 → 108dp 画布坐标（按最小包围圆居中）。"""
    return (CANVAS / 2 + (x - MEC_CX) * SCALE, CANVAS / 2 + (y - MEC_CY) * SCALE)


def len_(u: float) -> float:
    return u * SCALE


def ellipse_path(cx: float, cy: float, rx: float, ry: float, deg: float) -> str:
    """旋转椭圆的路径；用两段半弧闭合。

    旋转角必须写进 A 命令的 x-axis-rotation（第 3 个参数），不能只旋转端点——
    只旋转端点得到的是"轴对齐的 rx x ry 椭圆"，而源椭圆是倾斜的，两者包络不同
    （倾斜 18° 的 52x40 椭圆水平半宽 50.98，轴对齐的却是 52）。端点取长轴两端，
    此时 arc 的 lambda 因子恰为 1，两段圆弧与源椭圆完全重合。
    VectorDrawable 的 pathData 支持该参数，与浏览器表现一致。
    """
    t = math.radians(deg)

    def rot(px: float, py: float) -> tuple[float, float]:
        return (cx + px * math.cos(t) - py * math.sin(t), cy + px * math.sin(t) + py * math.cos(t))

    right, left = rot(rx, 0), rot(-rx, 0)
    arc = f"A{num(rx)},{num(ry)} {num(deg)} 0 1"
    return (
        f"M{num(right[0])},{num(right[1])} "
        f"{arc} {num(left[0])},{num(left[1])} "
        f"{arc} {num(right[0])},{num(right[1])} Z"
    )


def capsule_path(x0: float, y0: float, x1: float, y1: float, r: float) -> str:
    """圆角矩形。r clamp 到半宽/半高；符干缩放后圆角恰好等于半宽，
    此时退化成胶囊，这是正确结果而非 bug。"""
    w, h = x1 - x0, y1 - y0
    r = min(r, w / 2, h / 2)
    hw, hh = w - 2 * r, h - 2 * r
    seg_h = f"h{num(hw)} " if abs(hw) > 1e-9 else ""
    seg_h_back = f"h-{num(hw)} " if abs(hw) > 1e-9 else ""
    return (
        f"M{num(x0 + r)},{num(y0)} {seg_h}"
        f"a{num(r)},{num(r)} 0 0 1 {num(r)},{num(r)} v{num(hh)} "
        f"a{num(r)},{num(r)} 0 0 1 -{num(r)},{num(r)} {seg_h_back}"
        f"a{num(r)},{num(r)} 0 0 1 -{num(r)},{num(r)} v-{num(hh)} "
        f"a{num(r)},{num(r)} 0 0 1 {num(r)},-{num(r)} Z"
    )


# ---- 形状集合：同一份几何同时喂给 VectorDrawable 和预览用的 SVG -----------
def shapes() -> list[tuple[str, str, float | None]]:
    """返回 [(路径, 'fill'|'stroke', 线宽)]。"""
    out: list[tuple[str, str, float | None]] = []
    out.append((ellipse_path(*pt(*HEAD_C), len_(HEAD_R[0]), len_(HEAD_R[1]), HEAD_ROT), "fill", None))
    b0, b1 = pt(*BEAM[0]), pt(*BEAM[1])
    out.append((f"M{num(b0[0])},{num(b0[1])} L{num(b1[0])},{num(b1[1])}", "stroke", len_(BEAM_W)))
    for x, y, w, h, rx in STEMS:
        x0, y0 = pt(x, y)
        x1, y1 = pt(x + w, y + h)
        out.append((capsule_path(x0, y0, x1, y1, len_(rx)), "fill", None))
    return out


def grad_span() -> tuple[float, float, float, float]:
    """标记渐变的起止点，映射到画布坐标。"""
    (x1, y1), (x2, y2) = pt(*GRAD_SRC[0]), pt(*GRAD_SRC[1])
    return x1, y1, x2, y2


def xml_gradient(kind: str, stops: list[tuple[str, str]], span=None, radial=None) -> str:
    items = "\n".join(
        f'                <item android:offset="{o}" android:color="{c}"/>' for o, c in stops
    )
    if radial:
        cx, cy, r = radial
        geom = (f'android:type="radial"\n                '
                f'android:centerX="{num(cx)}" android:centerY="{num(cy)}" '
                f'android:gradientRadius="{num(r)}"')
    else:
        sx, sy, ex, ey = span if span else (0.0, CANVAS, CANVAS, 0.0)
        geom = (f'android:type="linear"\n                '
                f'android:startX="{num(sx)}" android:startY="{num(sy)}"\n                '
                f'android:endX="{num(ex)}" android:endY="{num(ey)}"')
    return f"""        <aapt:attr name="android:{kind}">
            <gradient
                {geom}>
{items}
            </gradient>
        </aapt:attr>"""


def xml_path(shape: str, kind: str, stroke_width: float | None) -> str:
    extra = ""
    if stroke_width is not None:
        extra = (f'\n        android:strokeWidth="{num(stroke_width)}"'
                 f'\n        android:strokeLineCap="round"'
                 f'\n        android:strokeLineJoin="round"')
    return f"""    <path android:pathData="{shape}"{extra}>
{xml_gradient("strokeColor" if kind == "stroke" else "fillColor", STOPS, span=grad_span())}
    </path>
"""


# ---- 产物 1：自适应图标前景层 ---------------------------------------------
def write_foreground() -> None:
    body = "".join(xml_path(*s) for s in shapes())
    doc = f"""<?xml version="1.0" encoding="utf-8"?>
<!--
  NoraMusic 自适应图标 - 前景层
  【自动生成】由 tools/gen_launcher_icon.py 从 assets/brand/logo.svg 的标记几何产出，
  请勿手改；要调形状请改脚本里的几何常量后重新生成。

  标记按最小包围圆（源坐标 r=202.42）缩放 {SCALE:.6f} 倍并居中于 108dp 画布，
  最短方向到画布中心的距离正好是 {num(MASK_R)}dp，即圆形遮罩下保证可见的 66dp 直径圆，
  因此任何遮罩形状（圆 / 方圆形 / 圆角矩形 / 方形）都不会切到笔画。

  与 logo.svg 的差异仅一处：源文件的柔光层用了 feGaussianBlur + mask，
  VectorDrawable 不支持，且小尺寸下本来也会糊，故省略。标记形状本身不做任何改动。
  渐变起止点按标记自身范围映射，保证吃到的色带与 logo.svg 一致。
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
     monochrome 只取前景层的 alpha 通道，供 Android 13+ 的主题图标着色，
     所以直接复用前景层即可。 -->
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
# 旧版图标没有自适应图标的裁切，直接铺 108dp 画布会让标记显得偏小。
# 这里裁掉自适应图标的 72dp 安全区之外的余量，把安全区映射满整张图，
# 效果等同于"启动器原样显示自适应图标"，标记占 74%，且在圆形遮罩内仍有 3dp 余量。
LEGACY_VIEWBOX = (CANVAS / 2 - SAFE / 2, CANVAS / 2 - SAFE / 2, SAFE, SAFE)
DENSITIES = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}


def svg_doc(size: int, round_mask: bool) -> str:
    vx, vy, vw, vh = LEGACY_VIEWBOX
    x1, y1, x2, y2 = grad_span()
    mark = "\n".join(
        f'    <path d="{d}" fill="{"none" if k == "stroke" else "url(#mark)"}"'
        + (f' stroke="url(#mark)" stroke-width="{num(w)}" stroke-linecap="round"'
           f' stroke-linejoin="round"' if k == "stroke" else "")
        + "/>"
        for d, k, w in shapes()
    )
    clip = ""
    if round_mask:
        clip = ('  <clipPath id="round"><circle cx="54" cy="54" r="36"/></clipPath>\n'
                '  <g clip-path="url(#round)">\n')
    close = "  </g>\n" if round_mask else ""
    return f"""<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}"
     viewBox="{num(vx)} {num(vy)} {num(vw)} {num(vh)}">
  <defs>
    <linearGradient id="bg" gradientUnits="userSpaceOnUse" x1="0" y1="0" x2="108" y2="108">
      <stop offset="0" stop-color="#12161D"/>
      <stop offset="0.6" stop-color="#0B0E13"/>
      <stop offset="1" stop-color="#0E1626"/>
    </linearGradient>
    <radialGradient id="blobA" gradientUnits="userSpaceOnUse" cx="26" cy="22" r="62">
      <stop offset="0" stop-color="#3B82F6" stop-opacity="0.4"/>
      <stop offset="1" stop-color="#3B82F6" stop-opacity="0"/>
    </radialGradient>
    <radialGradient id="blobB" gradientUnits="userSpaceOnUse" cx="74" cy="80" r="66">
      <stop offset="0" stop-color="#22D3EE" stop-opacity="0.35"/>
      <stop offset="1" stop-color="#22D3EE" stop-opacity="0"/>
    </radialGradient>
    <linearGradient id="mark" gradientUnits="userSpaceOnUse"
                    x1="{num(x1)}" y1="{num(y1)}" x2="{num(x2)}" y2="{num(y2)}">
      <stop offset="0" stop-color="#2563EB"/>
      <stop offset="0.45" stop-color="#3B82F6"/>
      <stop offset="1" stop-color="#22D3EE"/>
    </linearGradient>
  </defs>
{clip}  <rect x="0" y="0" width="108" height="108" fill="url(#bg)"/>
  <rect x="0" y="0" width="108" height="108" fill="url(#blobA)"/>
  <rect x="0" y="0" width="108" height="108" fill="url(#blobB)"/>
{mark}
{close}</svg>
"""


def rasterize(svg: str, png: Path, size: int) -> bool:
    """优先用 rsvg-convert / cairosvg，都没有再退回无头 Chrome。"""
    tmp = Path("/tmp") / f"_nora_icon_{size}_{png.parent.name}_{png.stem}.svg"
    tmp.write_text(svg, encoding="utf-8")
    if shutil.which("rsvg-convert"):
        subprocess.run(["rsvg-convert", "-w", str(size), "-h", str(size), "-o", str(png), str(tmp)],
                       check=True)
        return True
    try:
        import cairosvg  # type: ignore
        cairosvg.svg2png(url=str(tmp), write_to=str(png), output_width=size, output_height=size)
        return True
    except ImportError:
        pass
    for chrome in ("/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
                   "/Applications/Chromium.app/Contents/MacOS/Chromium",
                   shutil.which("google-chrome") or "", shutil.which("chromium") or ""):
        if chrome and Path(chrome).exists():
            subprocess.run([chrome, "--headless", "--disable-gpu", "--hide-scrollbars",
                            "--force-device-scale-factor=1", "--default-background-color=00000000",
                            f"--screenshot={png}", f"--window-size={size},{size}", str(tmp)],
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
        print("跳过位图：没找到 rsvg-convert / cairosvg / Chrome，矢量层已生成", file=sys.stderr)


def write_preview() -> None:
    """给人工核对用的预览：四种遮罩下的 48dp 表现。"""
    x1, y1, x2, y2 = grad_span()
    mark = "\n".join(
        f'    <path d="{d}" fill="{"none" if k == "stroke" else "url(#mark)"}"'
        + (f' stroke="url(#mark)" stroke-width="{num(w)}" stroke-linecap="round"'
           f' stroke-linejoin="round"' if k == "stroke" else "")
        + "/>"
        for d, k, w in shapes()
    )
    tiles, labels = [], []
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
            body = (f'<rect x="0" y="0" width="108" height="108" fill="#0B0E13"/>'
                    f'<g clip-path="url(#m{i})">'
                    f'<rect x="0" y="0" width="108" height="108" fill="url(#bg)"/>'
                    f'<rect x="0" y="0" width="108" height="108" fill="url(#blobA)"/>'
                    f'<rect x="0" y="0" width="108" height="108" fill="url(#blobB)"/>'
                    f'{mark}</g>')
        else:
            clip = ""
            body = (f'<rect x="0" y="0" width="108" height="108" fill="url(#bg)"/>'
                    f'<rect x="0" y="0" width="108" height="108" fill="url(#blobA)"/>'
                    f'<rect x="0" y="0" width="108" height="108" fill="url(#blobB)"/>'
                    f'{mark}')
        tiles.append(f'<g transform="translate({i * 132},0)"><defs>{clip}</defs>'
                     f'{body}{label_el}</g>')
    doc = f"""<svg xmlns="http://www.w3.org/2000/svg" width="{len(masks) * 132 - 24}" height="140">
  <defs>
    <linearGradient id="bg" gradientUnits="userSpaceOnUse" x1="0" y1="0" x2="108" y2="108">
      <stop offset="0" stop-color="#12161D"/><stop offset="0.6" stop-color="#0B0E13"/>
      <stop offset="1" stop-color="#0E1626"/>
    </linearGradient>
    <radialGradient id="blobA" gradientUnits="userSpaceOnUse" cx="26" cy="22" r="62">
      <stop offset="0" stop-color="#3B82F6" stop-opacity="0.4"/>
      <stop offset="1" stop-color="#3B82F6" stop-opacity="0"/>
    </radialGradient>
    <radialGradient id="blobB" gradientUnits="userSpaceOnUse" cx="74" cy="80" r="66">
      <stop offset="0" stop-color="#22D3EE" stop-opacity="0.35"/>
      <stop offset="1" stop-color="#22D3EE" stop-opacity="0"/>
    </radialGradient>
    <linearGradient id="mark" gradientUnits="userSpaceOnUse"
                    x1="{num(x1)}" y1="{num(y1)}" x2="{num(x2)}" y2="{num(y2)}">
      <stop offset="0" stop-color="#2563EB"/><stop offset="0.45" stop-color="#3B82F6"/>
      <stop offset="1" stop-color="#22D3EE"/>
    </linearGradient>
  </defs>
  <rect width="100%" height="100%" fill="#F8FAFC"/>
  {"".join(tiles)}
</svg>
"""
    out = Path("/tmp/nora_icon_preview.svg")
    out.write_text(doc, encoding="utf-8")
    rasterize(doc, Path("/tmp/nora_icon_preview.png"), len(masks) * 132 - 24)
    print(f"wrote {out} (+ .png)")


def main() -> None:
    write_foreground()
    write_adaptive()
    write_legacy()
    write_preview()
    print(f"scale={SCALE:.6f}  (标记最小包围圆 r {MEC_R} → {num(MASK_R)}dp)")


if __name__ == "__main__":
    main()
