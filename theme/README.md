# NoraMusic 主题开发指南

本文面向第三方主题开发者，说明如何制作、打包和发布 `.noratheme` 主题包。内容以当前代码为准，涉及的源码位置都给出了路径，方便核对。

## 1. 当前能做什么

主题目前是**纯静态**的：只能修改颜色、排版、间距、圆角、尺寸、动效参数、组件参数、背景图和字体。

| 能力 | 状态 |
| --- | --- |
| 颜色、排版、间距、圆角、组件参数 | 支持 |
| 背景图、自定义字体 | 支持 |
| 播放页场景：背景模式、封面形态（含黑胶）、光晕、歌词样式、翻译 | 支持，见 5.8 |
| 深色主题 | 不支持，安装后一律按浅色渲染 |
| Lua 脚本、自定义 Shader、粒子、频谱可视化 | 不支持，包里出现 `.lua`、`.frag` 会被拒绝 |
| 替换页面或组件 | 不支持 |
| 本地导入主题文件 | 不支持，只能通过后台主题商店分发 |

早期的 Lua 脚本、组件替换、Shader 渲染实验代码已从客户端移除。主题包只包含声明式数据（JSON、图片、字体）。

## 2. 快速开始

**第一步：准备目录**

```text
my-theme/
├── manifest.json
├── theme.json
└── assets/            # 可选，放背景图和字体
    ├── backgrounds/bg.jpg
    └── fonts/MyFont.ttf
```

**第二步：写 `manifest.json`**

```json
{
  "schemaVersion": 2,
  "id": "my-warm-theme",
  "name": "暖纸",
  "version": "1.0.0",
  "author": { "name": "作者名" },
  "description": "米白纸张底色配琥珀色强调色。",
  "license": "MIT",
  "tags": ["warm", "light"]
}
```

**第三步：写 `theme.json`**，最少只需要 `colors`：

```json
{
  "schemaVersion": 2,
  "colors": {
    "canvas": "#FFFAF6EF",
    "accent": "#FFC77A16",
    "accentPress": "#FFA86512",
    "accentSubtle": "#1AC77A16",
    "currentPlaying": "#FFC77A16",
    "textPrimary": "#FF2A2520"
  }
}
```

没写的字段会回退到默认主题 Nora Light 的值。

**第四步：打包**。在主题目录里执行：

```bash
zip -r -X ../my-theme.noratheme manifest.json theme.json assets -x '*.DS_Store' '*.bak'
```

没有 `assets` 目录就去掉命令里的 `assets`。不要用 macOS 访达的"压缩"，它会多出 `__MACOSX/` 目录，导致上传被拒。

**第五步：发布**。交给后台管理员上传并发布，流程见第 6 节。

## 3. 主题包格式

`.noratheme` 是一个 ZIP 文件。`manifest.json` 和 `theme.json` 必须放在压缩包根目录，不能多套一层文件夹。后台和客户端用同一套规则校验：后台在 `backend/internal/server/admin_themes.go`，客户端在 `mobile/lib/theme/theme_package.dart`。

**文件限制**

- 只允许这些扩展名，大小写不限：`.json` `.png` `.jpg` `.jpeg` `.webp` `.ttf` `.otf`。出现任何其他文件，整个包都会被拒，包括 `.lua`、`.frag`、`.gif`、`.md`、`.bak`、`.DS_Store`。
- 最多 512 个文件。
- 单个文件解压后不超过 32 MiB，压缩比不超过 200 倍。
- 解压后总大小不超过 128 MiB。
- 上传大小由后台策略决定：默认 32 MiB，局域网部署默认 64 MiB，管理员可以在 1–128 MiB 之间调整。
- `manifest.json` 不超过 64 KiB，`theme.json` 不超过 1 MiB。

**路径限制**

- 只能用相对路径，用 `/` 分隔，长度不超过 240 个字符。
- 不能出现 `..`、`\`、`:`、`./`、`//`，也不能是绝对路径。
- 不能有符号链接。
- 文件名不能在忽略大小写后重名。

## 4. manifest.json

| 字段 | 类型 | 必填 | 规则 |
| --- | --- | --- | --- |
| `schemaVersion` | 整数 | 是 | 必须是 `2` |
| `id` | 字符串 | 是 | `^[a-zA-Z0-9][a-zA-Z0-9_-]{0,63}$` |
| `name` | 字符串 | 是 | 不能为空，最多 160 字节 |
| `version` | 字符串 | 是 | `主.次.修订`，每段 1–5 位数字，例如 `1.2.0`。不能带 `-beta` 之类的后缀 |
| `author` | 对象 | 否 | `{ "name": "..." }`，`name` 最多 160 字节。必须是对象，写成字符串会被拒 |
| `description` | 字符串 | 否 | 最多 2000 字节 |
| `tags` | 字符串数组 | 否 | 最多 12 个，每个最多 64 字节 |
| `license` | 字符串 | 否 | 无限制 |
| `preview` | 字符串 | 否 | 预览图路径，**文件必须真的在包里**。不提供图片就不要写这个字段 |

注意事项：

- 长度限制按字节算。一个汉字占 3 字节，所以 `name` 最多大约 53 个汉字。
- 包里任何地方都不能出现 URL。`author.url` 写 `https://...` 也会导致整个包被拒，见第 7 节。
- `id` 用来在后台识别同一个主题的不同版本。用户设备上的安装目录名由客户端另外生成，和 `id` 无关。
- `id` 加 `version` 一旦上传就不能覆盖。改了内容必须提升版本号再上传。

## 5. theme.json

解析入口在 `mobile/lib/theme/tokens/theme_tokens.dart` 的 `NoraThemeTokens.fromJson`。几条通用规则：

- 所有字段都可以省略，省略后回退到 Nora Light 默认值。拼错的字段名会被**静默忽略**，不会报错。
- `theme.json` 里也要写 `"schemaVersion": 2`。不写时默认按 1 处理，`motion`、`components`、`glass` 会被整段忽略。
- 数值字段要写 JSON 数字。标明"整数"的字段不能写成 `150.0`，否则安装失败。

### 5.1 顶层字段

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `schemaVersion` | 整数 | 写 `2` |
| `colors` | 对象 | **必填，且不能为空**，见 5.2 |
| `typo` | 对象 | 排版，见 5.3。注意是 `typo`，不是 `typography` |
| `space` | 对象 | 间距，见 5.4 |
| `shape` | 对象 | 圆角，见 5.4 |
| `heights` | 对象 | 固定尺寸，见 5.4 |
| `motion` | 对象 | 动效，见 5.5 |
| `glass` | 对象 | 毛玻璃效果，见 5.6 |
| `components` | 对象 | 组件参数，见 5.7 |
| `player` | 对象 | 播放页参数与场景，见 5.8 |
| `backgroundImage` | 字符串 | 背景图在包内的相对路径，见 5.9 |
| `backgroundImageOpacity` | 数字 | 背景图不透明度，默认 `0.3` |
| `backgroundImageBlur` | 数字 | 背景图模糊程度，默认 `0` |
| `fontFamily` | 字符串 | 全局字体名，应用到所有文字样式，见 5.9 |
| `assets` | 对象 | 资源声明，目前只有 `background` 和 `fonts` 生效，见 5.9 |

`id`、`name`、`brightness` 写了也没用：`id` 和 `name` 安装时会被商店信息覆盖，`brightness` 一律按浅色处理。

### 5.2 colors

颜色值写成 `#RRGGBB` 或 `#AARRGGBB`。8 位写法的前两位是不透明度，例如 `#1A2F6BFF` 是 10% 不透明的蓝色。不透明色两种写法都可以，`#2F6BFF` 等同于 `#FF2F6BFF`。

- 后台只接受 `#RRGGBB` 或 8 位十六进制，`#RGB` 简写会被拒。
- 后台不检查 8 位颜色里透明度放在前面还是后面，客户端则固定把前两位当作透明度。按 `#RRGGBBAA` 写的颜色能通过上传，但显示出来的颜色是错的。
- `colors` 里的每个值都必须是合法颜色字符串，包括不认识的字段。
- `colors` 里不能有名为 `background` 的字段。这个字段名会被当作资源路径检查，上传会被拒。

共 26 个颜色字段，定义在 `mobile/lib/theme/tokens/color_tokens.dart`：

| 字段 | 用途 | 默认值 |
| --- | --- | --- |
| `canvas` | 页面底色 | `#FAF9F7` |
| `canvasElevated` | 浮起的底色，如弹层 | `#FFFFFF` |
| `surface` | 卡片、列表块 | `#FFFFFF` |
| `surfaceVariant` | 次级卡片、分组背景 | `#F2F0EC` |
| `surfaceSunken` | 凹陷区域，如输入框、进度条底 | `#F2F0EC` |
| `hairline` | 细分割线 | `#12000000` |
| `hairlineStrong` | 较明显的描边 | `#1F000000` |
| `textPrimary` | 主文字 | `#17181A` |
| `textSecondary` | 次要文字 | `#6B6E76` |
| `textTertiary` | 弱化文字、占位符 | `#9A9CA3` |
| `textOnAccent` | 强调色上的文字 | `#FFFFFF` |
| `accent` | 强调色，用于按钮、选中态 | `#2F6BFF` |
| `accentPress` | 强调色按下态 | `#2455D6` |
| `accentSubtle` | 强调色浅底，用于选中背景 | `#1A2F6BFF` |
| `success` / `successSubtle` | 成功色和它的浅底 | `#1F9D5B` / `#1A1F9D5B` |
| `warning` / `warningSubtle` | 警告色和它的浅底 | `#C77A16` / `#1AC77A16` |
| `danger` / `dangerSubtle` | 错误、危险色和它的浅底 | `#D64545` / `#1AD64545` |
| `scrim` | 弹窗遮罩 | `#73000000` |
| `shadow` | 阴影色，同时决定全局投影 | `#0F000000` |
| `currentPlaying` | 正在播放的歌曲高亮 | `#2F6BFF` |
| `rankFirst` / `rankSecond` / `rankThird` | 排行榜前三名 | `#E0A32E` / `#9AA3AF` / `#C08457` |

`primary`、`background`、`onPrimary`、`error`、`outline` 这类 Material 风格的名字都**不会生效**，请使用上表中的名字。

### 5.3 typo

共 8 种文字样式，每种是一个对象，里面的字段都可以省略：

| 样式 | 默认字号 / 字重 / 行高 | 用途 |
| --- | --- | --- |
| `display` | 28 / 700 / 1.2，字间距 -0.5 | 大标题 |
| `title` | 22 / 700 / 1.25，字间距 -0.2 | 页面标题 |
| `heading` | 17 / 600 / 1.3 | 区块标题 |
| `body` | 15 / 500 / 1.4 | 正文 |
| `bodyStrong` | 15 / 600 / 1.4 | 加粗正文、歌名 |
| `caption` | 13 / 400 / 1.4 | 说明文字、歌手名 |
| `label` | 11 / 500 / 1.2，字间距 0.3 | 小标签 |
| `numeric` | 13 / 600 / 1.2 | 时长、计数等数字 |

样式对象里可以写这些字段：

- `fontFamily`：字符串。
- `fontSize`：数字。
- `fontWeight`：100–900 中的整百数，其他值会被忽略。
- `letterSpacing`：数字。
- `height`：行高倍数。

```json
"typo": {
  "title": { "fontSize": 24, "fontWeight": 800 },
  "body": { "fontSize": 15, "height": 1.5 }
}
```

### 5.4 space、shape、heights

单位都是逻辑像素，只有 `heights.coverLarge` 例外，它是占屏幕宽度的比例。

| 分组 | 字段及默认值 |
| --- | --- |
| `space` 间距 | `xxs` 2, `xs` 4, `sm` 8, `md` 12, `lg` 16, `xl` 20, `xxl` 24, `huge` 32, `pageH` 20（页面左右边距） |
| `shape` 圆角 | `xs` 6, `sm` 10, `md` 14, `lg` 20, `pill` 999 |
| `heights` 尺寸 | `navBar` 56, `miniPlayer` 60, `rowCompact` 56, `rowComfortable` 68, `appBarCompact` 44, `touchTarget` 48, `coverLarge` 0.62, `iconSm` 16, `iconMd` 20, `iconLg` 24 |

阴影没有单独的字段，由 `colors.shadow` 自动生成：向下偏移 4，模糊半径 16。

### 5.5 motion

需要 `schemaVersion: 2`。

| 字段 | 类型 | 默认值 |
| --- | --- | --- |
| `fast` / `normal` / `slow` | 整数，毫秒 | 150 / 200 / 280 |
| `pageTransition` | 整数，毫秒 | 260 |
| `stagger` | 整数，毫秒，列表逐项出现的间隔 | 30 |
| `enter` / `exit` / `emphasis` | 曲线名 | `easeOut` / `easeIn` / `easeOutCubic` |
| `pressScale` | 数字，按下时的缩放 | 0.98 |
| `enterOffset` | 数字，入场位移 | 4 |

可用的曲线名有：

- `linear`
- `easeIn`、`easeOut`、`easeInOut`
- `easeInCubic`、`easeOutCubic`、`easeInOutCubic`
- `easeInQuad`、`easeOutQuad`、`easeInOutQuad`
- `easeInQuart`、`easeOutQuart`、`easeInOutQuart`
- `fastOutSlowIn`、`slowMiddle`
- `bounceIn`、`bounceOut`、`bounceInOut`
- `elasticIn`、`elasticOut`、`elasticInOut`

写了不认识的曲线名会使用默认值。

### 5.6 glass

毛玻璃效果参数，需要 `schemaVersion: 2`。带 `Dark` 后缀的字段在当前只支持浅色的情况下不起作用。浅色主题只需要改这些字段：

| 字段 | 默认值 |
| --- | --- |
| `lightBlur` / `mediumBlur` / `heavyBlur` | 10 / 20 / 30 |
| `lightOpacityLight` / `mediumOpacityLight` / `heavyOpacityLight` | 0.7 / 0.85 / 0.9 |
| `borderOpacityLight` / `borderWidth` | 0.5 / 0.5 |
| `shadowBlur` / `shadowOffsetX` / `shadowOffsetY` / `shadowOpacityLight` | 24 / 0 / 8 / 0.08 |
| `pressScale` | 0.96 |

### 5.7 components

组件参数，需要 `schemaVersion: 2`。注意两种情况的回退不一样：

- **整个子块不写**：数值从 `space` 和 `shape` 推导。例如改了 `shape.sm`，列表封面圆角会跟着变。
- **写了子块但缺字段**：缺的字段用下表里的固定默认值，**不再**跟随 `space` / `shape`。

| 子块 | 字段及默认值 |
| --- | --- |
| `button` | `height` 48, `tonalHeight` 44, `ghostHeight` 44, `paddingH` 20, `iconGap` 8, `iconSize` 20, `borderWidth` 0 |
| `chip` | `height` 34, `paddingH` 14, `gap` 6, `iconSize` 16, `borderWidth` 0, `selectedBorderWidth` 1, `radiusFactor` 1.0 |
| `input` | `height` 48, `paddingH` 16, `borderWidth` 0, `focusedBorderWidth` 1, `iconSize` 20, `gap` 10 |
| `list` | `showDividers` true, `dividerIndent` 0, `dividerThickness` 1, `coverSize` 48, `coverRadius` 10, `gap` 12, `leadingBarWidth` 3, `leadingBarRadius` 2 |
| `nav` | `iconSize` 24, `selectedIconSize` 24, `labelGap` 3, `indicatorHeight` 32, `indicatorWidth` 64, `blurSigma` 12, `surfaceOpacity` 0.92, `hairlineWidth` 1 |
| `miniPlayer` | `coverSize` 40, `coverRadius` 8, `gap` 12, `buttonSize` 40, `iconSize` 24, `progressThickness` 2 |
| `sheet` | `radius` 20, `handleWidth` 36, `handleHeight` 4, `handleGap` 12, `maxHeightFactor` 0.9, `dragDownClose` true |
| `dialog` | `radius` 20, `padding` 24, `actionGap` 12 |
| `cover` | `radius` 14, `placeholderStyle` 取 `initial` / `icon` / `plain`，默认 `initial`, `showRingWhenPlaying` true |
| `player` | 字段同 5.8。目前只有 `progressThickness` 和 `thumbSize` 生效，用于全局进度条滑块 |

`mobile/lib/theme/builtin/nora_light_theme.dart` 里有不少字段名解析器并不读取，例如 `button.iconSpacing`、`list.dividerHeight`、`cover.radiusSmall`。组件字段请以上表为准，不要照抄那个文件。

### 5.8 player

播放页和歌词页的参数，写在顶层 `player` 里。所有字段都可选，没写的保持默认值。

| 分组 | 字段及默认值 |
| --- | --- |
| 封面 | `coverSize` 262, `coverRadius` 20, `coverBorderRadius` 34, `coverMaxInset` 24, `coverShadowBlur` 80, `coverShadowOpacity` 0.5 |
| 光晕 | `haloEnabled` true, `haloDuration` 16000（整数，毫秒）, `haloBlur` 120, `haloOpacity` 0.3, `haloSize` 1.8 |
| 呼吸动画 | `breathEnabled` true, `breathDuration` 4500（整数，毫秒）, `breathScale` 1.02 |
| 控制区 | `titleGap` 6, `controlGap` 24, `playButtonSize` 70, `sideButtonSize` 46, `playIconSize` 28, `sideIconSize` 22 |
| 播放按钮阴影 | `playButtonShadowBlur` 26, `playButtonShadowOffsetY` 10, `playButtonShadowOpacity` 0.45 |
| 进度条 | `progressThickness` 3, `thumbSize` 12 |
| 顶栏 | `topBarHeight` 40, `topBarPaddingH` 22, `topBarPaddingTop` 10, `topBarPaddingBottom` 20 |
| 背景 | `backdropOpacity` 0.08, `backdropBlurSigma` 40, `backgroundBlurIntensity` 70, `backgroundOverlayOpacity` 0.4 |
| 背景底色 | `lightBackgroundBase`，`darkBackgroundBase` |
| 歌词页 | `lyricsBackgroundBlur` 70, `lyricsTopBarHeight` 40, `lyricsTopButtonSize` 38, `lyricsTopButtonMargin` 12, `lyricsTopButtonIconSize` 20, `lyricsTitleFontSize` 14, `lyricsFontSizeSmall` 12, `lyricsFontSizeMedium` 15, `lyricsFontSizeLarge` 19 |
| 歌词页遮罩 | `lyricsLightOverlayStart`, `lyricsLightOverlayEnd`, `lyricsDarkOverlayStart`, `lyricsDarkOverlayEnd` |

**类型要求**：

- `haloEnabled`、`breathEnabled` 是布尔值。
- `haloDuration`、`breathDuration` 必须是整数。
- `*BackgroundBase`、`lyrics*Overlay*` 这 6 个颜色字段是 **ARGB 整数**，不是 `#` 字符串。例如 `0xFFF7F6F3` 要写成十进制 `4294440691`。可以用 `printf '%d\n' 0xFFF7F6F3` 换算。
- 类型写错不会安装失败，该字段会回退到默认值。效果不对时先检查类型。

#### 播放页场景

在 `player` 下用 `preset`、`background`、`cover`、`lyrics`、`layout`、`foreground`、`lyricsBackground` 控制播放页的整体效果。解析顺序是**预设 → 显式字段**：先展开 `preset`，再用你写的字段覆盖。不写这几个键时，播放页与旧版完全一致。

```json
"player": {
  "preset": "vinyl",
  "background": { "mode": "coverGradient", "flow": true },
  "cover": { "spin": false },
  "lyrics": { "align": "left", "showTranslation": true }
}
```

`preset` 可选值：

| 预设 | 效果 |
| --- | --- |
| `standard` | 默认，封面模糊背景 + 圆角封面 + 旋转光晕 |
| `immersive` | 沉浸布局：封面铺满全屏做模糊背景、无封面部件、当前歌词浮动在歌曲信息上方；歌词强调色高亮、非当前行轻微模糊 |
| `vinyl` | 封面取色渐变背景，黑胶唱片封面，播放时旋转 |
| `aurora` | 流动的封面取色渐变，柔光光晕，歌词发光高亮 |
| `minimal` | 纯色背景，方形封面，无光晕，歌词左对齐 |

`background`：

| 字段 | 默认值 | 说明 |
| --- | --- | --- |
| `mode` | `coverBlur` | `coverBlur` 封面整体模糊；`coverFocus` 封面中心清晰、向边缘渐隐模糊（类 Apple Music，模糊强度取 `backgroundBlurIntensity`）；`coverGradient` 封面取色渐变；`themeGradient` 用 `colors` 渐变；`image` 包内图片；`solid` 纯色 |
| `flow` | `false` | 渐变类背景是否缓慢流动，仅播放时运行 |
| `flowDuration` | `18000` | 流动周期，毫秒，范围 4000–120000 |
| `colors` | `[]` | `themeGradient` 的颜色，`solid` 取第一个。可写 `#RRGGBB`、`#AARRGGBB` 或 ARGB 整数。不写时用封面取色 |
| `backgroundImage` | 无 | `image` 模式的包内相对路径，和顶层背景图一样必须在包里 |
| `imageBlur` | `0` | `image` 模式的模糊，范围 0–60 |

封面取色在客户端完成，取不到颜色时回退到默认渐变。背景上方始终有一层遮罩，强度由 `backgroundOverlayOpacity` 控制，用来保证文字可读。

> **想让播放页背景透出来，必须给 `lightBackgroundBase` 设置透明度。** 播放页遮罩的颜色从 `lightBackgroundBase` 推导而来，默认值 `0xFFF7F6F3` 完全不透明，会把封面模糊、渐变和图片背景整个盖住。遮罩 alpha 取 `lightBackgroundBase` 的透明度（底部再加深 1.4 倍、封顶不透明），RGB 向白色按 `backgroundOverlayOpacity` 轻微混合。例如 `0x73140D08` 写成十进制 `1930693896`，约 45% 透明度的暖黑遮罩。歌词页的遮罩由 `lyricsLightOverlayStart` / `lyricsLightOverlayEnd` 单独控制，默认就是半透明的。

`layout`：播放页布局，`standard`（默认，中央大封面）或 `immersive`（封面铺满全屏做背景，无封面部件，当前歌词浮动在歌曲信息上方，点歌词进全屏歌词页）。`immersive` 预设自带 `immersive` 布局，可显式写 `layout` 覆盖。

`foreground`：播放页文字/图标明暗，`auto`（默认，跟随主题亮度）、`light`（浅色前景，配半透明深色遮罩）、`dark`。浅色主题做深色遮罩沉浸播放页时记得写 `"foreground": "light"`，否则文字是深色的。

`lyricsBackground`：歌词页独立背景，字段与 `background` 相同，以主背景为底做增量覆盖（只需写差异字段）。不写时歌词页沿用 `background`。例：

```json
"lyricsBackground": {
  "mode": "image",
  "backgroundImage": "assets/backgrounds/bg.jpg"
}
```

`cover`：

| 字段 | 默认值 | 说明 |
| --- | --- | --- |
| `shape` | `rounded` | `rounded` 圆角（用 `coverBorderRadius`）；`square`；`circle`；`vinyl` 黑胶 |
| `halo` | `sweep` | `sweep` 旋转光晕；`glow` 静态柔光；`none`。`haloEnabled: false` 时一律不显示 |
| `spin` | `false` | 播放时封面旋转，暂停时停在当前角度 |
| `spinDuration` | `24000` | 旋转一圈的毫秒数，范围 4000–120000 |

`lyrics`（同时作用于播放页歌词和全屏歌词页）：

| 字段 | 默认值 | 说明 |
| --- | --- | --- |
| `align` | `center` | `center` 或 `left` |
| `highlight` | `gradient` | 当前行：`gradient` 强调色渐变；`solid` 强调色纯色；`glow` 强调色发光 |
| `activeScale` | `5` | 当前行比其他行大多少字号，范围 0–16 |
| `inactiveOpacity` | `[0.6, 0.4, 0.25]` | 距当前行 1、2、3 行及以上的不透明度 |
| `blurInactive` | `0` | 非当前行按距离模糊，范围 0–6，实际模糊上限 3 |
| `lineHeight` | `1.5` | 行高，范围 1–2.4 |
| `fadeEdge` | `0.16` | 上下边缘淡出比例，范围 0–0.4 |
| `showTranslation` | `true` | 有翻译歌词时显示在原文下方 |
| `translationScale` | `0.75` | 翻译字号相对原文的比例，范围 0.5–1 |

超出范围的数值会被截断，不认识的枚举值和类型错误的字段回退到默认值。系统开启"移除动画"时，流动背景、光晕旋转、呼吸和封面旋转都会停止，歌词切换不做过渡。

### 5.9 背景图与字体

**背景图**

```json
"backgroundImage": "assets/backgrounds/bg.jpg",
"backgroundImageOpacity": 0.2,
"backgroundImageBlur": 2
```

- 路径是包内的相对路径，文件必须真的在包里，否则上传会被拒。
- 也可以写成 `"assets": { "background": "..." }`。两者同时存在时，以 `assets.background` 为准。
- 背景图建议用 `.webp` 或压缩过的 `.jpg`，长边 2000 像素以内。

**字体**

```json
"assets": {
  "fonts": {
    "body": { "path": "assets/fonts/MyFont.ttf", "family": "MyFont" }
  }
},
"fontFamily": "MyFont"
```

- `assets.fonts` 只负责把字体文件注册到应用，名字取 `family`，不写 `family` 时取键名。
- 字体要生效，还需要在顶层 `fontFamily` 或某个 `typo.*.fontFamily` 里引用这个名字。
- 一个文件只注册一种字重，`weights` 字段目前不起作用。需要多个字重时，每个字重用单独的字体文件和不同的 `family`。
- 字体注册失败不会报错，只会回退到系统字体。

**解析但不生效的字段**：`assets.backgroundLayers`、`assets.textures`、`assets.particles`。

## 6. 发布与分发

```text
作者打包 → 管理员上传（生成草稿）→ 管理员发布 → 客户端主题商店列出
        → 用户下载（校验大小和 SHA-256）→ 安装 → 定期向后台确认授权
```

1. **上传**：管理员在后台进入"主题库"，点"＋ 上传主题包"。接口是 `POST /admin/v1/themes/uploads`，multipart 表单里只放一个名为 `file` 的文件。
   - 后台按第 3–5 节的规则校验，通过后计算 SHA-256，生成**草稿**版本。
   - 同一个 `manifest.id` 再次上传时，会作为同一主题的新版本。
   - `id` 和 `version` 都相同时返回 409 `THEME_VERSION_EXISTS`。
2. **发布**：在后台点"发布"，接口是 `POST /admin/v1/themes/{thm_id}/publish`。没有审核环节，发布后立刻对用户可见。
3. **撤回**：`POST /admin/v1/themes/{thm_id}/withdraw`。撤回后，已安装该版本的用户在下一次授权确认失败时会回退到默认主题。
4. **客户端获取**：
   - 先请求 `GET /api/v1/capabilities`，确认主题功能开启，且支持 `schemaVersion` 2。
   - 再请求 `GET /api/v1/themes` 拿到已发布主题列表，每个主题只列出当前发布的版本。
   - 下载后核对文件大小和 SHA-256，再走一遍同样的静态校验，然后解压安装。
5. **授权确认**：客户端在启动、切换主题、回到前台时，以及每 4 分钟，会请求一次 `POST /api/v1/themes/validate-installed`。
   - 后台的离线策略是 `allow` 时，断网可以继续使用主题。
   - 主题被撤回或无法确认时，客户端回退到 Nora Light。

**版本更新**：客户端目前没有自动更新。新版本会作为另一个主题出现，用户需要手动下载。旧版本在被管理员撤回之前，一直可以下载和使用。

**商店预览色**：列表里的色块取自 `colors.canvas`、`colors.accent`、`colors.textPrimary` 三个字段，建议都写上。

## 7. 内容扫描规则

后台和客户端会递归扫描 `manifest.json` 和 `theme.json` 里的每个键和值，任何一层命中下面的规则，整个包都会被拒：

| 规则 | 错误码 |
| --- | --- |
| 键名以 `script` 开头或结尾，或以 `lua` 开头，不区分大小写 | `THEME_SCRIPTS_DISABLED` |
| 字符串里含 `://`，或以 `file:`、`data:` 开头 | `EXTERNAL_THEME_RESOURCE` |
| 键名是 `path`、`background`、`backgroundImage`、`preview` 之一，但值不是包内存在的文件 | `MISSING_THEME_RESOURCE` |

第三条只看键名，不管这个键出现在哪一层。所以 `colors.background` 和 `assets.fonts.*.path` 同样会被当成资源路径检查。

## 8. 常见上传错误

| 错误码 | 常见原因 |
| --- | --- |
| `THEME_SIZE_LIMIT`（413） | 包体超过后台上传上限 |
| `INVALID_THEME_ARCHIVE` | 不是合法的 ZIP 文件 |
| `UNSUPPORTED_THEME_FILE` | 包里有 `.DS_Store`、`__MACOSX/`、`.bak`、`.lua` 等不允许的文件 |
| `UNSAFE_THEME_PATH` | 路径带 `..`、`./`、反斜杠，或者文件名重复 |
| `THEME_TOO_MANY_FILES` / `THEME_EXPANSION_LIMIT` | 文件数、单文件大小、解压总大小或压缩比超限 |
| `THEME_MANIFEST_REQUIRED` | 根目录没有 `manifest.json`，常见原因是打包时多套了一层文件夹 |
| `INVALID_THEME_MANIFEST` | `schemaVersion` 不是 2、`id` 或 `version` 格式不对、`author` 写成了字符串、长度超限 |
| `THEME_CONFIG_REQUIRED` / `INVALID_THEME_CONFIG` | 缺少 `theme.json`，或它不是合法 JSON |
| `THEME_COLORS_REQUIRED` | `colors` 缺失或为空 |
| `INVALID_THEME_COLOR` | `colors` 里有值不是 `#RRGGBB` 或 8 位十六进制颜色 |
| `THEME_VERSION_EXISTS`（409） | 同一 `id` 的同一版本已经上传过 |

能通过后台校验，但仍可能在客户端安装时失败的情况：

- 字段类型写错，例如 `motion.normal` 写成 `200.0`。`player` 下的字段例外，类型错误只会回退到默认值。
- `components` 的子块写成了非对象。

这类错误在客户端显示为"安装失败：..."。

## 9. 已知问题

| 问题 | 影响 | 位置 |
| --- | --- | --- |
| 只支持浅色 | `brightness` 被忽略，`glass.*Dark` 不起作用 | `mobile/lib/theme/tokens/theme_tokens.dart` |
| 没有自动更新 | 新版本要手动下载，旧版本不会自动替换 | `theme_store_controller.dart` 的 `checkAndUpdateInstalledThemes` 是空实现 |
| 卸载不删除文件 | 卸载后主题目录仍留在设备上 | `theme_controller.dart` 的 `uninstall` |

仓库里的旧资料与当前代码不一致，不要参考：

- `mobile/temp_themes/` 下的示例包：版本号写的是 1，预览图文件缺失，带 `.bak` 文件，颜色字段名不对，放到现在都会被拒绝。
- `docs/宇宙主题系列-README.md`：写的是 Schema 1、URL 背景图、本地导入，都已失效。
- `docs/claude/admin-backend-guide.md` 中的主题审核流程：当前代码没有审核。

## 10. 上传前自查

- [ ] `manifest.json` 和 `theme.json` 在压缩包根目录，两个文件都写了 `"schemaVersion": 2`
- [ ] `id` 只用字母、数字、`_`、`-`；`version` 是 `x.y.z`，并且比已上传的版本高
- [ ] `author` 是对象，包里没有任何 URL
- [ ] 写了 `preview` 时，包里确实有这个文件；不提供预览图就删掉这个字段
- [ ] 颜色字段名来自 5.2 的表格，值是 `#RRGGBB` 或 `#AARRGGBB`
- [ ] `colors` 里没有 `background` 字段
- [ ] 背景图、字体文件都在包里，路径和 JSON 中写的一致，大小写也一致
- [ ] 包里没有 `.DS_Store`、`__MACOSX/`、`.bak` 等多余文件。可以用 `unzip -l my-theme.noratheme` 检查
- [ ] 毫秒数和 `player` 的 6 个颜色字段写的是整数
- [ ] 用了 `player.background.backgroundImage` 或 `player.lyricsBackground.backgroundImage` 时，图片在包里
- [ ] 用了封面模糊、渐变或图片作为播放页背景时，`lightBackgroundBase` 带了透明度

## 11. 示例主题

`theme/packages/` 下有六套只用现有能力实现的示例主题，可以直接上传，也可以作为模板改写：

| 目录 | 名称 | 风格要点 |
| --- | --- | --- |
| `crimson-cloud` | 朱红云音 | 白底朱红，经典音乐应用风格。全局淡朱红光晕加黑胶纹路背景，全局文字用站酷庆科黄油体。播放页为封面模糊背景加旋转黑胶唱片（`vinyl` 预设），歌词朱红纯色高亮，无分割线列表 |
| `ink-wash` | 水墨丹青 | 宣纸底色、墨色强调、朱砂点缀。全局和播放页都用远山水墨背景（`image` 模式），方形封面，全局文字用毛笔字体 Ma Shan Zheng，动效舒缓 |
| `sakura-dream` | 樱色星梦 | 二次元粉彩风格。全局星光樱花背景，全局文字用站酷快乐体。播放页流动粉彩渐变（`themeGradient` + `flow`），发光圆形封面和发光歌词，大圆角，按压回弹明显 |
| `rose-belle` | 玫瑰佳人 | 柔雾玫瑰粉配香槟金点缀。全局和播放页都用人像插画背景，播放页为沉浸式图片背景（`immersive` 预设），发光圆角封面和渐变歌词，全局文字用站酷小薇体 |
| `jiang-yiyi` | 依依蓝羽 | 以蒋依依写真为背景的定制主题。雾霾蓝底色配珊瑚粉点缀，播放页为沉浸式写真背景、发光圆形封面和渐变歌词，全局文字用站酷小薇体。写真的肖像权和著作权归原权利人，只适合个人使用，未获授权不要公开上架 |
| `fortune-gold` | 家财万贯 | 中国红配富贵金的招财风格。全局和播放页都用钞票金币雨背景，播放页为沉浸式图片背景、金色光晕旋转圆形封面和发光歌词，全局文字用马善政毛笔楷书。背景只用风格化钞票，不画真实人民币票面 |

商店预览图由 `theme/tools/generate_assets.py` 以各主题包里现有的背景图铺底绘制。背景图可以手动替换；脚本默认保留已有背景，只在缺失时程序化补画，传 `--backgrounds` 才会强制重绘覆盖。修改主题后用 `theme/tools/pack.py` 校验并打包：

```bash
python3 theme/tools/generate_assets.py
```

```bash
python3 theme/tools/pack.py
```

- 两个脚本都需要 Python 3，`generate_assets.py` 额外需要 Pillow。
- `pack.py` 按第 3–5、7 节的规则校验，同时检查 `player` 字段类型。通过后输出 `theme/dist/<id>-<version>.noratheme`，并打印大小和 SHA-256。
- 打包结果可重复：条目排序，时间戳固定，同样的输入总是得到同样的文件。
- `*.noratheme` 已在 `.gitignore` 中忽略，打包产物不进仓库。
- 改了内容再次上传前，记得提升 `manifest.json` 里的 `version`。

每套主题各内置一款字体，均来自 Google Fonts，遵循 SIL Open Font License 1.1：

| 主题 | 字体 | 大小 | 许可证 |
| --- | --- | --- | --- |
| `crimson-cloud` | ZCOOL QingKe HuangYou（站酷庆科黄油体） | 约 8.0 MiB | `theme/licenses/ZCOOLQingKeHuangYou-OFL.txt` |
| `ink-wash`、`fortune-gold` | Ma Shan Zheng（马善政毛笔楷书） | 约 5.6 MiB | `theme/licenses/MaShanZheng-OFL.txt` |
| `sakura-dream` | ZCOOL KuaiLe（站酷快乐体） | 约 1.4 MiB | `theme/licenses/ZCOOLKuaiLe-OFL.txt` |
| `rose-belle`、`jiang-yiyi` | ZCOOL XiaoWei（站酷小薇体） | 约 6.0 MiB | `theme/licenses/ZCOOLXiaoWei-OFL.txt` |

- 每套主题都设置了顶层 `fontFamily`，正文、按钮、导航栏、歌词等所有文字都使用主题字体。
- 这些字体都只有常规字重：需要加粗的地方由系统合成粗体，笔画会比真粗体略糊。
- 这些字体都不含日文假名，歌词里的假名会按字形回退到系统字体。站酷小薇体也没有间隔号「·」。
- 主题包只允许特定扩展名，许可证文本放不进包里，所以在 `manifest.json` 的 `license` 和 `description` 里注明。
