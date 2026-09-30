# NoraMusic 主题 API 参考手册

> **版本**: 1.0.0  
> **最后更新**: 2026-09-30

## 目录

1. [组件替换 API](#组件替换-api)
2. [Widget DSL 参考](#widget-dsl-参考)
3. [Icon 映射表](#icon-映射表)
4. [事件回调系统](#事件回调系统)
5. [播放状态 API](#播放状态-api)
6. [音频数据 API](#音频数据-api)
7. [系统信息 API](#系统信息-api)
8. [渲染效果 API](#渲染效果-api)
9. [生命周期钩子](#生命周期钩子)

---

## 组件替换 API

### context.registerComponent()

注册自定义组件或替换现有组件。

**签名**:
```lua
context.registerComponent(componentId, builderFunction)
```

**参数**:
- `componentId` (string): 组件 ID，见[可替换组件列表](#可替换组件列表)
- `builderFunction` (function): 构建器函数，接收 `props` 参数，返回 Widget 描述表

**示例**:
```lua
function createPlayerPage(props)
    return {
        type = "Container",
        child = {
            type = "Text",
            text = "Custom Player"
        }
    }
end

function onLoad()
    context.registerComponent("player_page", createPlayerPage)
end
```

### context.replaceComponent()

`registerComponent()` 的别名。

---

### 可替换组件列表

#### 播放器组件
- `player_page` - 完整播放器页面
- `mini_player` - 迷你播放器
- `now_playing_bar` - 正在播放栏
- `player_controls` - 播放控制按钮组
- `progress_bar` - 进度条
- `volume_slider` - 音量滑块

#### 列表组件
- `track_list` - 曲目列表
- `track_list_item` - 曲目列表项
- `playlist_card` - 播放列表卡片
- `album_card` - 专辑卡片
- `artist_card` - 艺人卡片

#### 歌词组件
- `lyrics_panel` - 歌词面板
- `lyrics_line` - 单行歌词
- `karaoke_view` - 卡拉 OK 视图

#### 可视化组件
- `audio_visualizer` - 音频可视化
- `spectrum_analyzer` - 频谱分析器
- `waveform_view` - 波形视图

#### UI 组件
- `bottom_nav_bar` - 底部导航栏
- `top_app_bar` - 顶部应用栏
- `search_bar` - 搜索栏
- `loading_indicator` - 加载指示器
- `error_view` - 错误视图
- `empty_state` - 空状态视图

---

## Widget DSL 参考

### 布局组件

#### Column
垂直布局容器。

```lua
{
    type = "Column",
    mainAxisAlignment = "start",  -- start|end|center|spaceBetween|spaceAround|spaceEvenly
    crossAxisAlignment = "center", -- start|end|center|stretch|baseline
    children = { ... }
}
```

#### Row
水平布局容器。

```lua
{
    type = "Row",
    mainAxisAlignment = "spaceBetween",
    crossAxisAlignment = "center",
    children = { ... }
}
```

#### Stack
层叠布局容器。

```lua
{
    type = "Stack",
    alignment = "center",  -- topLeft|topCenter|topRight|centerLeft|center|centerRight|bottomLeft|bottomCenter|bottomRight
    children = { ... }
}
```

#### Container
通用容器，支持装饰、尺寸、内外边距。

```lua
{
    type = "Container",
    width = 200,
    height = 100,
    padding = { all = 16 },           -- { all|horizontal|vertical|left|top|right|bottom }
    margin = { horizontal = 8 },
    decoration = {
        color = 0xFF1E1E1E,
        borderRadius = 8,
        gradient = {
            type = "linear",  -- linear|radial
            colors = { 0xFFFF0000, 0xFF00FF00 },
            begin = "topLeft",
            end = "bottomRight"
        }
    },
    child = { ... }
}
```

#### Padding
内边距容器。

```lua
{
    type = "Padding",
    padding = { all = 16 },
    child = { ... }
}
```

#### Center
居中容器。

```lua
{
    type = "Center",
    child = { ... }
}
```

#### Expanded
弹性扩展容器（用于 Column/Row 中）。

```lua
{
    type = "Expanded",
    flex = 1,
    child = { ... }
}
```

#### SizedBox
固定尺寸容器或间距。

```lua
{
    type = "SizedBox",
    width = 100,
    height = 50,
    child = { ... }  -- 可选
}
```

---

### 基础组件

#### Text
文本组件。

```lua
{
    type = "Text",
    text = "Hello World",
    style = {
        fontSize = 16,
        fontWeight = "normal",  -- normal|bold
        color = 0xFFFFFFFF,
    },
    textAlign = "center",  -- left|center|right|justify
    maxLines = 2,
    overflow = "ellipsis",  -- clip|fade|ellipsis|visible
}
```

#### Icon
图标组件。

```lua
{
    type = "Icon",
    icon = "play_arrow",  -- 见 Icon 映射表
    size = 24,
    color = 0xFF2196F3,
}
```

#### Image
图片组件。

```lua
{
    type = "Image",
    url = "https://example.com/image.jpg",  -- 或 "assets/image.png"
    width = 200,
    height = 200,
    fit = "cover",  -- fill|contain|cover|fitWidth|fitHeight|none|scaleDown
}
```

---

### 交互组件

#### InkWell
点击水波纹效果。

```lua
{
    type = "InkWell",
    onTap = "handleTap",  -- 函数名或函数引用
    child = { ... }
}
```

#### GestureDetector
手势检测器。

```lua
{
    type = "GestureDetector",
    onTap = "handleTap",
    onDoubleTap = "handleDoubleTap",
    onLongPress = "handleLongPress",
    child = { ... }
}
```

#### IconButton
图标按钮。

```lua
{
    type = "IconButton",
    icon = "favorite",
    size = 24,
    color = 0xFFFF0000,
    onTap = "toggleFavorite",
}
```

---

### 装饰组件

#### ClipRRect
圆角裁剪。

```lua
{
    type = "ClipRRect",
    borderRadius = 16,
    child = { ... }
}
```

#### Opacity
透明度。

```lua
{
    type = "Opacity",
    opacity = 0.5,  -- 0.0 - 1.0
    child = { ... }
}
```

---

### 原生组件桥接

#### NativeComponent
使用应用原生组件。

```lua
{
    type = "NativeComponent",
    id = "ProgressBar",  -- ProgressBar|VolumeSlider|LyricsView|AlbumArt
    props = {
        position = 30,
        duration = 180,
    }
}
```

---

## Icon 映射表

### 播放控制
- `play_arrow`, `pause`, `stop`
- `skip_next`, `skip_previous`
- `fast_forward`, `fast_rewind`, `replay`
- `shuffle`, `repeat`, `repeat_one`
- `play_circle`, `pause_circle`
- `play_circle_outline`, `pause_circle_outline`

### 音乐和音频
- `music_note`, `library_music`, `album`
- `mic`, `headset`
- `volume_up`, `volume_down`, `volume_off`, `volume_mute`
- `equalizer`, `queue_music`
- `playlist_play`, `playlist_add`, `playlist_add_check`

### 导航
- `home`, `search`, `person`, `settings`
- `menu`, `more_vert`, `more_horiz`
- `arrow_back`, `arrow_forward`, `arrow_upward`, `arrow_downward`
- `close`, `check`, `add`, `remove`

### 媒体
- `favorite`, `favorite_border`
- `share`, `download`, `upload`
- `cloud_download`, `cloud_upload`
- `folder`, `folder_open`
- `image`, `photo`, `camera`, `video_library`

### 编辑
- `edit`, `delete`, `save`
- `undo`, `redo`
- `copy`, `cut`, `paste`

### 状态
- `error`, `error_outline`
- `warning`, `info`, `info_outline`
- `help`, `help_outline`
- `check_circle`, `check_circle_outline`
- `cancel`

### 设备
- `phone`, `tablet`, `laptop`, `desktop_windows`, `tv`, `watch`
- `bluetooth`, `wifi`, `signal_cellular_4_bar`
- `battery_full`, `battery_charging_full`

### 时间和日历
- `access_time`, `schedule`
- `today`, `calendar_today`, `event`
- `alarm`, `timer`

### UI 元素
- `visibility`, `visibility_off`
- `lock`, `lock_open`
- `star`, `star_border`, `star_half`
- `thumb_up`, `thumb_down`
- `refresh`, `sync`, `cached`

### 箭头和方向
- `keyboard_arrow_up`, `keyboard_arrow_down`
- `keyboard_arrow_left`, `keyboard_arrow_right`
- `expand_more`, `expand_less`
- `chevron_left`, `chevron_right`

### 其他
- `brightness_high`, `brightness_low`, `brightness_medium`
- `dark_mode`, `light_mode`
- `fullscreen`, `fullscreen_exit`
- `zoom_in`, `zoom_out`
- `palette`, `color_lens`, `brush`, `gradient`

完整列表：155+ 图标。详见 `material_icon_map.dart`。

---

## 事件回调系统

### 回调方式

#### 1. 函数名字符串
```lua
{
    type = "IconButton",
    icon = "play_arrow",
    onTap = "handlePlay",  -- 调用全局函数 handlePlay(event)
}

function handlePlay(event)
    print("Play button clicked")
    print("Event type:", event.type)  -- "pressed"
end
```

#### 2. 函数引用（暂未实现）
```lua
local function handlePlay(event)
    print("Play button clicked")
end

{
    type = "IconButton",
    icon = "play_arrow",
    onTap = handlePlay,  -- 直接传递函数引用
}
```

### 事件对象

所有事件处理函数接收一个 `event` 参数：

```lua
{
    type = "tap" | "doubleTap" | "longPress" | "pressed"
}
```

### 支持的事件

- `onTap` - 点击（InkWell, GestureDetector, IconButton）
- `onDoubleTap` - 双击（GestureDetector）
- `onLongPress` - 长按（GestureDetector）

---

## 播放状态 API

### context.playback

#### isPlaying()
返回当前是否正在播放。

```lua
local playing = context.playback.isPlaying()
```

#### isPaused()
返回当前是否暂停。

```lua
local paused = context.playback.isPaused()
```

#### position()
返回当前播放位置（秒）。

```lua
local pos = context.playback.position()  -- 30.5
```

#### duration()
返回当前曲目总时长（秒）。

```lua
local dur = context.playback.duration()  -- 180.0
```

#### progress()
返回播放进度（0.0 - 1.0）。

```lua
local prog = context.playback.progress()  -- 0.17
```

#### currentTrack()
返回当前曲目信息。

```lua
local track = context.playback.currentTrack()
if track then
    print(track.id)        -- "track_123"
    print(track.name)      -- "Song Title"
    print(track.artist)    -- "Artist Name"
    print(track.album)     -- "Album Name" (可选)
    print(track.coverUrl)  -- "https://..." (可选)
end
```

#### volume()
返回当前音量（0.0 - 1.0）。

```lua
local vol = context.playback.volume()  -- 0.8
```

---

## 音频数据 API

### context.audio

#### bass()
返回低音强度（0.0 - 1.0）。

```lua
local bass = context.audio.bass()
```

#### mid()
返回中音强度（0.0 - 1.0）。

```lua
local mid = context.audio.mid()
```

#### treble()
返回高音强度（0.0 - 1.0）。

```lua
local treble = context.audio.treble()
```

#### beat()
返回节拍检测结果（0.0 - 1.0）。

```lua
local beat = context.audio.beat()
if beat > 0.7 then
    print("Beat detected!")
end
```

#### spectrum()
返回频谱数据（数组）。

```lua
local spectrum = context.audio.spectrum()
for i = 1, #spectrum do
    print("Bin " .. i .. ": " .. spectrum[i])
end
```

#### waveform()
返回波形数据（数组）。

```lua
local waveform = context.audio.waveform()
for i = 1, #waveform do
    print("Sample " .. i .. ": " .. waveform[i])
end
```

---

## 系统信息 API

### context.system

#### screenWidth()
返回屏幕宽度（像素）。

```lua
local width = context.system.screenWidth()
```

#### screenHeight()
返回屏幕高度（像素）。

```lua
local height = context.system.screenHeight()
```

#### isDarkMode()
返回是否为深色模式。

```lua
local dark = context.system.isDarkMode()
```

#### platform()
返回平台名称。

```lua
local platform = context.system.platform()  -- "android" | "ios" | "windows" | "macos" | "linux"
```

---

## 渲染效果 API

### 粒子系统

#### context.createParticles()
创建粒子系统。

```lua
context.createParticles("particle_id", {
    maxCount = 100,
    emitRate = 10,
    lifetime = 2.0,
    initialVelocity = { x = 0, y = -50 },
    size = 4.0,
    color = 0xFF2196F3,
})
```

**配置选项**:
- `maxCount` (int): 最大粒子数
- `emitRate` (double): 每秒发射数量
- `lifetime` (double): 粒子生命周期（秒）
- `initialVelocity` (table): 初始速度 `{x, y}`
- `size` (double): 粒子大小
- `color` (int): 粒子颜色（ARGB）

#### 使用粒子层
```lua
{
    type = "ParticleLayer",
    particleId = "particle_id",
}
```

---

### 着色器效果

#### context.createShader()
创建着色器效果。

```lua
context.createShader("shader_id", {
    type = "gradient",  -- gradient|audio_reactive|ripple|nebula
    speed = 1.0,
    colors = { 0xFF2196F3, 0xFFE91E63 },
})
```

**着色器类型**:
- `gradient` - 渐变背景
- `audio_reactive` - 音频响应
- `ripple` - 水波纹
- `nebula` - 星云效果

#### 使用着色器效果
```lua
{
    type = "ShaderEffect",
    shaderId = "shader_id",
    child = { ... }
}
```

---

### 音频可视化

#### AudioVisualizer
音频可视化组件。

```lua
{
    type = "AudioVisualizer",
    style = "bars",  -- bars|circle|wave
    width = 320,
    height = 200,
    barCount = 64,
    color = 0xFF2196F3,
    opacity = 0.8,
}
```

---

## 生命周期钩子

### onLoad()
主题加载时调用（一次）。

```lua
function onLoad()
    print("Theme loaded")
    context.registerComponent("player_page", createPlayerPage)
end
```

### onUpdate(dt)
每帧调用（60 FPS）。

```lua
function onUpdate(dt)
    -- dt 是距离上次更新的时间（秒）
    -- 用于动画和实时更新
end
```

### onDispose()
主题卸载时调用（一次）。

```lua
function onDispose()
    print("Theme unloaded")
    -- 清理资源
end
```

### onPlaybackStateChanged(state)
播放状态改变时调用。

```lua
function onPlaybackStateChanged(state)
    print("Playback state:", state.isPlaying)
    print("Position:", state.position)
end
```

### onTrackChanged(track)
曲目改变时调用。

```lua
function onTrackChanged(track)
    print("Now playing:", track.name, "by", track.artist)
end
```

---

## 完整示例

```lua
-- 主题配置
local theme = {
    colors = {
        primary = 0xFF6C5CE7,
        background = 0xFF0A0A0A,
        surface = 0xFF1E1E1E,
        onSurface = 0xFFFFFFFF,
    },
    spacing = {
        sm = 8,
        md = 16,
        lg = 24,
    }
}

-- 生命周期
function onLoad()
    context.registerComponent("player_page", createPlayerPage)
    context.registerComponent("now_playing_bar", createNowPlayingBar)
    
    context.createParticles("bg_particles", {
        maxCount = 50,
        emitRate = 5,
        lifetime = 3.0,
        size = 3.0,
        color = theme.colors.primary,
    })
end

-- 组件构建器
function createPlayerPage(props)
    local track = props.track or {}
    local isPlaying = props.isPlaying or false
    
    return {
        type = "Stack",
        children = {
            -- 背景粒子
            {
                type = "ParticleLayer",
                particleId = "bg_particles",
            },
            
            -- 内容
            {
                type = "Column",
                mainAxisAlignment = "center",
                children = {
                    -- 封面
                    {
                        type = "ClipRRect",
                        borderRadius = 16,
                        child = {
                            type = "Container",
                            width = 300,
                            height = 300,
                            decoration = {
                                color = theme.colors.surface,
                            },
                            child = {
                                type = "Icon",
                                icon = "album",
                                size = 100,
                            }
                        }
                    },
                    
                    { type = "SizedBox", height = theme.spacing.lg },
                    
                    -- 曲目信息
                    {
                        type = "Text",
                        text = track.name or "No Track",
                        style = {
                            fontSize = 24,
                            fontWeight = "bold",
                            color = theme.colors.onSurface,
                        },
                        textAlign = "center",
                    },
                    
                    { type = "SizedBox", height = theme.spacing.md },
                    
                    -- 播放按钮
                    {
                        type = "IconButton",
                        icon = isPlaying and "pause_circle" or "play_circle",
                        size = 64,
                        color = theme.colors.primary,
                        onTap = "togglePlay",
                    }
                }
            }
        }
    }
end

-- 事件处理
function togglePlay(event)
    print("Toggle play/pause")
end
```

---

## 类型定义

### Track
```lua
{
    id = "track_123",
    name = "Song Title",
    artist = "Artist Name",
    album = "Album Name",        -- 可选
    coverUrl = "https://...",    -- 可选
    duration = 180,              -- 可选，秒
}
```

### PlaybackState
```lua
{
    isPlaying = true,
    position = 30.5,
    duration = 180.0,
    progress = 0.17,
    volume = 0.8,
}
```

### Color
ARGB 格式的 32 位整数：`0xAARRGGBB`

示例：
- `0xFFFFFFFF` - 白色
- `0xFF000000` - 黑色
- `0xFF2196F3` - 蓝色
- `0x80FF0000` - 半透明红色

---

## 最佳实践

### 1. 性能优化
- 避免在 `onUpdate()` 中进行复杂计算
- 缓存不变的 Widget 描述表
- 限制粒子系统的 `maxCount`

### 2. 错误处理
- 检查 `context.playback.currentTrack()` 是否为 `nil`
- 为可选属性提供默认值
- 使用 `pcall()` 包裹不安全的操作

### 3. 代码组织
- 将配置提取为全局表
- 拆分大组件为小函数
- 使用有意义的函数名

### 4. UI 一致性
- 统一间距和圆角半径
- 使用主题颜色方案
- 保持字体大小层级

---

## 故障排查

### 组件未显示
1. 检查组件 ID 是否正确
2. 确认 `onLoad()` 中已注册
3. 查看控制台错误日志

### 事件不触发
1. 确认回调函数名拼写正确
2. 检查函数是否定义在全局作用域
3. 验证 Widget 类型支持该事件

### 样式不生效
1. 检查颜色格式（0xAARRGGBB）
2. 确认属性名拼写正确
3. 验证数值类型（number vs string）

---

## 更新日志

### v1.0.0 (2026-09-30)
- ✅ 组件替换系统（24 个组件）
- ✅ Widget DSL（15+ 组件类型）
- ✅ Icon 映射表（155+ 图标）
- ✅ 事件回调系统
- ✅ 播放状态 API
- ✅ 音频数据 API
- ✅ 渲染效果 API
- ✅ 生命周期钩子

### 待实现
- ⏳ 函数引用回调（替代字符串名称）
- ⏳ 完整的原生组件桥接
- ⏳ 更多手势事件（拖动、缩放）
- ⏳ 动画 API
- ⏳ 本地存储 API
