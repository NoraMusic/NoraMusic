-- ============================================================
-- Neon Pulse Theme - 赛博朋克风格音乐主题
-- ============================================================
-- 特点：
-- - 霓虹灯风格配色
-- - 动态音频可视化
-- - 赛博朋克科技感
-- - 60 FPS 流畅动画
-- ============================================================

-- ========== 主题配置 ==========

local theme = {
  -- 配色方案（十进制表示）
  colors = {
    -- 背景色（深黑色）
    background = 4264487,     -- 0xFF0A0E27
    surface = 4264758074,     -- 0xFF1A1F3A

    -- 霓虹色
    neonPink = 4294901870,    -- 0xFFFF006E 霓虹粉
    neonCyan = 4278255615,    -- 0xFF00F5FF 霓虹青
    neonPurple = 4289396735,  -- 0xFFBB00FF 霓虹紫
    neonYellow = 4294901504,  -- 0xFFFBFF00 霓虹黄

    -- 文本色
    textPrimary = 4294967295,   -- 0xFFFFFFFF
    textSecondary = 4289967280, -- 0xFFB0B0B0
    textTertiary = 4285952112,  -- 0xFF707070

    -- 强调色
    accent = 4294901870,      -- 0xFFFF006E
    accentDim = 2155905134,   -- 0x80FF006E
  },

  -- 动画状态
  animation = {
    time = 0.0,
    pulsePhase = 0.0,
    beatScale = 1.0,
  },

  -- 音频响应参数
  audio = {
    beatThreshold = 0.6,
    lastBeat = 0.0,
  },
}

-- ========== 辅助函数 ==========

-- 颜色插值
local function lerpColor(color1, color2, t)
  local a1 = bit32.band(bit32.rshift(color1, 24), 0xFF)
  local r1 = bit32.band(bit32.rshift(color1, 16), 0xFF)
  local g1 = bit32.band(bit32.rshift(color1, 8), 0xFF)
  local b1 = bit32.band(color1, 0xFF)

  local a2 = bit32.band(bit32.rshift(color2, 24), 0xFF)
  local r2 = bit32.band(bit32.rshift(color2, 16), 0xFF)
  local g2 = bit32.band(bit32.rshift(color2, 8), 0xFF)
  local b2 = bit32.band(color2, 0xFF)

  local a = math.floor(a1 + (a2 - a1) * t)
  local r = math.floor(r1 + (r2 - r1) * t)
  local g = math.floor(g1 + (g2 - g1) * t)
  local b = math.floor(b1 + (b2 - b1) * t)

  return bit32.bor(
    bit32.lshift(a, 24),
    bit32.lshift(r, 16),
    bit32.lshift(g, 8),
    b
  )
end

-- 平滑插值
local function lerp(a, b, t)
  return a + (b - a) * t
end

-- 创建霓虹光晕效果
local function createNeonGlow(color, intensity)
  return {
    type = 'Container',
    decoration = {
      boxShadow = {
        {
          color = color,
          blurRadius = 20 * intensity,
          spreadRadius = 2 * intensity,
        },
        {
          color = color,
          blurRadius = 40 * intensity,
          spreadRadius = 5 * intensity,
        },
      },
    },
  }
end

-- ========== 生命周期函数 ==========

function onInit()
  print('🎨 Neon Pulse theme initialized')
  theme.animation.time = 0.0
end

function onUpdate(dt)
  -- 更新动画时间
  theme.animation.time = theme.animation.time + dt
  theme.animation.pulsePhase = (theme.animation.pulsePhase + dt * 2.0) % (math.pi * 2)

  -- 检测节拍
  if audio.beatDetected then
    theme.audio.lastBeat = theme.animation.time
    theme.animation.beatScale = 1.3
  end

  -- 节拍缩放回弹
  if theme.animation.beatScale > 1.0 then
    theme.animation.beatScale = lerp(theme.animation.beatScale, 1.0, dt * 8.0)
  end
end

function onDispose()
  print('👋 Neon Pulse theme disposed')
end

-- ========== 播放器页面 ==========

registerComponent('player_page', function(props)
  local bassEnergy = audio.bass or 0.0
  local midEnergy = audio.mid or 0.0
  local trebleEnergy = audio.treble or 0.0

  -- 霓虹色彩根据音频变化
  local glowIntensity = 0.5 + bassEnergy * 0.5
  local accentColor = lerpColor(
    theme.colors.neonPink,
    theme.colors.neonCyan,
    math.sin(theme.animation.pulsePhase) * 0.5 + 0.5
  )

  return {
    type = 'Container',
    decoration = {
      gradient = {
        type = 'linear',
        begin = 'topLeft',
        end = 'bottomRight',
        colors = {
          theme.colors.background,
          theme.colors.surface,
          theme.colors.background,
        },
      },
    },
    child = {
      type = 'Column',
      mainAxisAlignment = 'center',
      children = {
        -- 专辑封面区域
        {
          type = 'Container',
          width = 300 * theme.animation.beatScale,
          height = 300 * theme.animation.beatScale,
          margin = { all = 40 },
          decoration = {
            borderRadius = { all = 20 },
            boxShadow = {
              {
                color = accentColor,
                blurRadius = 40 * glowIntensity,
                spreadRadius = 10 * glowIntensity,
              },
              {
                color = theme.colors.neonPurple,
                blurRadius = 60 * glowIntensity,
                spreadRadius = 20 * glowIntensity,
              },
            },
          },
          child = {
            type = 'NativeComponent',
            componentId = 'AlbumArt',
          },
        },

        -- 音频可视化器
        {
          type = 'Container',
          width = 350,
          height = 100,
          margin = { vertical = 20 },
          child = {
            type = 'AudioVisualizer',
            style = 'bars',
            barCount = 32,
            barColor = accentColor,
            barWidth = 8,
            barSpacing = 2,
            smoothing = 0.7,
          },
        },

        -- 歌曲信息
        {
          type = 'Column',
          children = {
            {
              type = 'Text',
              text = playback.currentTrack.title or 'Unknown',
              style = {
                fontSize = 24,
                fontWeight = 'bold',
                color = theme.colors.textPrimary,
                shadows = {
                  {
                    color = accentColor,
                    blurRadius = 10,
                  },
                },
              },
            },
            {
              type = 'SizedBox',
              height = 8,
            },
            {
              type = 'Text',
              text = playback.currentTrack.artist or 'Unknown Artist',
              style = {
                fontSize = 16,
                color = theme.colors.textSecondary,
              },
            },
          },
        },

        -- 进度条
        {
          type = 'Container',
          width = 350,
          margin = { vertical = 30, horizontal = 20 },
          child = {
            type = 'Column',
            children = {
              {
                type = 'Container',
                height = 4,
                decoration = {
                  borderRadius = { all = 2 },
                  color = theme.colors.surface,
                },
                child = {
                  type = 'FractionallySizedBox',
                  widthFactor = playback.position / math.max(playback.duration, 1),
                  alignment = 'centerLeft',
                  child = {
                    type = 'Container',
                    decoration = {
                      borderRadius = { all = 2 },
                      gradient = {
                        type = 'linear',
                        colors = {
                          theme.colors.neonCyan,
                          theme.colors.neonPink,
                        },
                      },
                      boxShadow = {
                        {
                          color = theme.colors.neonCyan,
                          blurRadius = 10,
                        },
                      },
                    },
                  },
                },
              },
              {
                type = 'SizedBox',
                height = 8,
              },
              {
                type = 'Row',
                mainAxisAlignment = 'spaceBetween',
                children = {
                  {
                    type = 'Text',
                    text = formatTime(playback.position),
                    style = {
                      fontSize = 12,
                      color = theme.colors.textTertiary,
                    },
                  },
                  {
                    type = 'Text',
                    text = formatTime(playback.duration),
                    style = {
                      fontSize = 12,
                      color = theme.colors.textTertiary,
                    },
                  },
                },
              },
            },
          },
        },

        -- 控制按钮
        {
          type = 'Row',
          mainAxisAlignment = 'center',
          children = {
            createControlButton('skip_previous', theme.colors.textSecondary, 32),
            { type = 'SizedBox', width = 20 },
            createPlayPauseButton(accentColor),
            { type = 'SizedBox', width = 20 },
            createControlButton('skip_next', theme.colors.textSecondary, 32),
          },
        },
      },
    },
  }
end)

-- ========== 正在播放栏 ==========

registerComponent('now_playing_bar', function(props)
  local pulseValue = math.sin(theme.animation.pulsePhase) * 0.5 + 0.5
  local glowColor = lerpColor(theme.colors.neonPink, theme.colors.neonCyan, pulseValue)

  return {
    type = 'Container',
    height = 70,
    decoration = {
      color = theme.colors.surface,
      boxShadow = {
        {
          color = glowColor,
          blurRadius = 20,
          offset = { dx = 0, dy = -2 },
        },
      },
    },
    padding = { horizontal = 16, vertical = 8 },
    child = {
      type = 'Row',
      children = {
        -- 小专辑封面
        {
          type = 'Container',
          width = 50,
          height = 50,
          decoration = {
            borderRadius = { all = 8 },
            boxShadow = {
              {
                color = glowColor,
                blurRadius = 10,
              },
            },
          },
          child = {
            type = 'NativeComponent',
            componentId = 'AlbumArt',
          },
        },

        { type = 'SizedBox', width = 12 },

        -- 歌曲信息
        {
          type = 'Expanded',
          child = {
            type = 'Column',
            crossAxisAlignment = 'start',
            mainAxisAlignment = 'center',
            children = {
              {
                type = 'Text',
                text = playback.currentTrack.title or 'Unknown',
                maxLines = 1,
                overflow = 'ellipsis',
                style = {
                  fontSize = 14,
                  fontWeight = 'bold',
                  color = theme.colors.textPrimary,
                },
              },
              {
                type = 'Text',
                text = playback.currentTrack.artist or 'Unknown Artist',
                maxLines = 1,
                overflow = 'ellipsis',
                style = {
                  fontSize = 12,
                  color = theme.colors.textSecondary,
                },
              },
            },
          },
        },

        -- 迷你可视化器
        {
          type = 'Container',
          width = 60,
          height = 40,
          child = {
            type = 'AudioVisualizer',
            style = 'bars',
            barCount = 8,
            barColor = glowColor,
            barWidth = 4,
            barSpacing = 2,
          },
        },

        { type = 'SizedBox', width = 12 },

        -- 播放按钮
        createSmallPlayButton(glowColor),
      },
    },
  }
end)

-- ========== 歌单卡片 ==========

registerComponent('playlist_card', function(props)
  local pulseValue = math.sin(theme.animation.time * 2) * 0.3 + 0.7

  return {
    type = 'Container',
    margin = { all = 8 },
    decoration = {
      borderRadius = { all = 16 },
      color = theme.colors.surface,
      border = {
        color = theme.colors.neonCyan,
        width = 1,
      },
      boxShadow = {
        {
          color = theme.colors.neonCyan,
          blurRadius = 15 * pulseValue,
          spreadRadius = 2 * pulseValue,
        },
      },
    },
    child = {
      type = 'Column',
      children = {
        -- 封面图
        {
          type = 'Container',
          height = 180,
          decoration = {
            borderRadius = { topLeft = 16, topRight = 16 },
          },
          child = {
            type = 'NativeComponent',
            componentId = 'PlaylistCover',
            props = props,
          },
        },

        -- 信息区
        {
          type = 'Padding',
          padding = { all = 16 },
          child = {
            type = 'Column',
            crossAxisAlignment = 'start',
            children = {
              {
                type = 'Text',
                text = props.name or 'Playlist',
                maxLines = 1,
                overflow = 'ellipsis',
                style = {
                  fontSize = 16,
                  fontWeight = 'bold',
                  color = theme.colors.textPrimary,
                },
              },
              {
                type = 'SizedBox',
                height = 4,
              },
              {
                type = 'Text',
                text = (props.trackCount or 0) .. ' songs',
                style = {
                  fontSize = 12,
                  color = theme.colors.textSecondary,
                },
              },
            },
          },
        },
      },
    },
  }
end)

-- ========== 辅助UI组件 ==========

function createControlButton(icon, color, size)
  return {
    type = 'InkWell',
    onTap = 'handleControlButton_' .. icon,
    child = {
      type = 'Container',
      width = size + 16,
      height = size + 16,
      decoration = {
        shape = 'circle',
        color = theme.colors.surface,
      },
      child = {
        type = 'Icon',
        icon = icon,
        size = size,
        color = color,
      },
    },
  }
end

function createPlayPauseButton(color)
  local icon = playback.isPlaying and 'pause' or 'play_arrow'
  local size = 48

  return {
    type = 'InkWell',
    onTap = 'handlePlayPause',
    child = {
      type = 'Container',
        width = size + 24,
        height = size + 24,
        decoration = {
          shape = 'circle',
          gradient = {
            type = 'linear',
            colors = {
              theme.colors.neonPink,
              theme.colors.neonPurple,
            },
          },
          boxShadow = {
            {
              color = color,
              blurRadius = 20,
              spreadRadius = 5,
            },
          },
        },
        child = {
          type = 'Icon',
          icon = icon,
          size = size,
          color = theme.colors.textPrimary,
        },
      },
  }
end

function createSmallPlayButton(color)
  local icon = playback.isPlaying and 'pause' or 'play_arrow'

  return {
    type = 'InkWell',
    onTap = 'handlePlayPause',
    child = {
      type = 'Container',
        width = 40,
        height = 40,
        decoration = {
          shape = 'circle',
          color = color,
          boxShadow = {
            {
              color = color,
              blurRadius = 10,
            },
          },
        },
        child = {
          type = 'Icon',
          icon = icon,
          size = 24,
          color = theme.colors.textPrimary,
        },
      },
  }
end

-- ========== 事件处理器 ==========

function handlePlayPause()
  if playback.isPlaying then
    playback.pause()
  else
    playback.play()
  end
end

function handleControlButton_skip_previous()
  playback.skipToPrevious()
end

function handleControlButton_skip_next()
  playback.skipToNext()
end

-- ========== 工具函数 ==========

function formatTime(seconds)
  local mins = math.floor(seconds / 60)
  local secs = math.floor(seconds % 60)
  return string.format('%d:%02d', mins, secs)
end

print('✨ Neon Pulse theme loaded successfully')
