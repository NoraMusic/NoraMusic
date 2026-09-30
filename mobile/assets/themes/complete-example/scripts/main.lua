-- NoraMusic 完整主题示例
-- 展示所有组件替换功能、Icon 映射和事件回调

print("🎨 Complete Theme Example Loading...")

-- ========== 全局配置 ==========

local theme = {
    name = "Complete Example Theme",
    version = "1.0.0",
    author = "NoraMusic",

    -- 颜色方案
    colors = {
        primary = 0xFF6C5CE7,
        secondary = 0xFFA29BFE,
        background = 0xFF0A0A0A,
        surface = 0xFF1E1E1E,
        onPrimary = 0xFFFFFFFF,
        onSurface = 0xFFFFFFFF,
        textSecondary = 0x99FFFFFF,
        accent = 0xFF00D9FF,
    },

    -- 尺寸
    spacing = {
        xs = 4,
        sm = 8,
        md = 16,
        lg = 24,
        xl = 32,
    },

    -- 圆角
    borderRadius = {
        sm = 4,
        md = 8,
        lg = 16,
        xl = 24,
    },
}

-- ========== 生命周期钩子 ==========

function onLoad()
    print("✅ Complete Theme Loaded")

    -- 注册所有自定义组件
    context.registerComponent("player_page", createPlayerPage)
    context.registerComponent("now_playing_bar", createNowPlayingBar)
    context.registerComponent("track_list_item", createTrackListItem)
    context.registerComponent("playlist_card", createPlaylistCard)
    context.registerComponent("mini_player", createMiniPlayer)

    print("🎨 Registered 5 custom components")

    -- 创建可视化效果
    context.createParticles("player_particles", {
        maxCount = 100,
        emitRate = 10,
        lifetime = 2.0,
        initialVelocity = { x = 0, y = -50 },
        size = 4.0,
        color = theme.colors.primary,
    })

    -- 创建着色器效果
    context.createShader("background_shader", {
        type = "nebula",
        speed = 0.5,
        colors = {
            theme.colors.primary,
            theme.colors.secondary,
            theme.colors.accent,
        },
    })

    print("🎨 Created visual effects")
end

function onUpdate(dt)
    -- 每帧更新（60 FPS）
    -- dt 是距离上次更新的时间（秒）
end

function onDispose()
    print("👋 Complete Theme Unloaded")
end

-- ========== 播放器页面 ==========

function createPlayerPage(props)
    local track = props.track or {
        name = "Unknown Track",
        artist = "Unknown Artist",
        album = "Unknown Album",
        coverUrl = nil,
    }

    local isPlaying = props.isPlaying or false
    local position = props.position or 0
    local duration = props.duration or 0
    local volume = props.volume or 1.0

    return {
        type = "Stack",
        children = {
            -- 动态背景着色器
            {
                type = "ShaderEffect",
                shaderId = "background_shader",
                child = {
                    type = "Container",
                    width = 9999,
                    height = 9999,
                }
            },

            -- 粒子效果层
            {
                type = "ParticleLayer",
                particleId = "player_particles",
            },

            -- 主内容
            {
                type = "Column",
                children = {
                    -- 顶部导航栏
                    createTopBar(),

                    { type = "Expanded", child = { type = "SizedBox" } },

                    -- 封面和可视化效果
                    createCoverSection(track),

                    { type = "SizedBox", height = theme.spacing.xl },

                    -- 曲目信息
                    createTrackInfo(track),

                    { type = "SizedBox", height = theme.spacing.lg },

                    -- 进度条
                    createProgressBar(position, duration),

                    { type = "SizedBox", height = theme.spacing.xl },

                    -- 播放控制
                    createPlaybackControls(isPlaying),

                    { type = "SizedBox", height = theme.spacing.lg },

                    -- 底部功能栏
                    createBottomBar(volume),

                    { type = "SizedBox", height = theme.spacing.md },
                }
            }
        }
    }
end

function createTopBar()
    return {
        type = "Padding",
        padding = { horizontal = theme.spacing.md, vertical = theme.spacing.sm },
        child = {
            type = "Row",
            mainAxisAlignment = "spaceBetween",
            children = {
                {
                    type = "IconButton",
                    icon = "keyboard_arrow_down",
                    size = 32,
                    color = theme.colors.onSurface,
                    onTap = "closePlayer",
                },
                {
                    type = "Row",
                    children = {
                        {
                            type = "IconButton",
                            icon = "share",
                            color = theme.colors.onSurface,
                            onTap = "shareTrack",
                        },
                        {
                            type = "IconButton",
                            icon = "more_vert",
                            color = theme.colors.onSurface,
                            onTap = "showMenu",
                        },
                    }
                }
            }
        }
    }
end

function createCoverSection(track)
    return {
        type = "GestureDetector",
        onDoubleTap = "toggleFavorite",
        onLongPress = "showCoverMenu",
        child = {
            type = "Center",
            child = {
                type = "Stack",
                children = {
                    -- 封面
                    {
                        type = "ClipRRect",
                        borderRadius = theme.borderRadius.lg,
                        child = {
                            type = "Container",
                            width = 320,
                            height = 320,
                            decoration = {
                                color = theme.colors.surface,
                            },
                            child = track.coverUrl and {
                                type = "Image",
                                url = track.coverUrl,
                                fit = "cover",
                            } or {
                                type = "Icon",
                                icon = "album",
                                size = 100,
                                color = theme.colors.textSecondary,
                            }
                        }
                    },

                    -- 音频可视化叠加层
                    {
                        type = "AudioVisualizer",
                        style = "circle",
                        width = 320,
                        height = 320,
                        barCount = 64,
                        color = theme.colors.primary,
                        opacity = 0.3,
                    }
                }
            }
        }
    }
end

function createTrackInfo(track)
    return {
        type = "Padding",
        padding = { horizontal = theme.spacing.xl },
        child = {
            type = "Column",
            children = {
                {
                    type = "Text",
                    text = track.name,
                    style = {
                        fontSize = 28,
                        fontWeight = "bold",
                        color = theme.colors.onSurface,
                    },
                    textAlign = "center",
                    maxLines = 2,
                    overflow = "ellipsis",
                },
                { type = "SizedBox", height = theme.spacing.sm },
                {
                    type = "Text",
                    text = track.artist,
                    style = {
                        fontSize = 18,
                        color = theme.colors.textSecondary,
                    },
                    textAlign = "center",
                    maxLines = 1,
                    overflow = "ellipsis",
                },
                { type = "SizedBox", height = theme.spacing.xs },
                track.album and {
                    type = "Text",
                    text = track.album,
                    style = {
                        fontSize = 14,
                        color = theme.colors.textSecondary,
                    },
                    textAlign = "center",
                    maxLines = 1,
                    overflow = "ellipsis",
                } or { type = "SizedBox" }
            }
        }
    }
end

function createProgressBar(position, duration)
    return {
        type = "Padding",
        padding = { horizontal = theme.spacing.xl },
        child = {
            type = "Column",
            children = {
                {
                    type = "NativeComponent",
                    id = "ProgressBar",
                    props = {
                        position = position,
                        duration = duration,
                        color = theme.colors.primary,
                    }
                },
                { type = "SizedBox", height = theme.spacing.sm },
                {
                    type = "Row",
                    mainAxisAlignment = "spaceBetween",
                    children = {
                        {
                            type = "Text",
                            text = formatTime(position),
                            style = {
                                fontSize = 12,
                                color = theme.colors.textSecondary,
                            }
                        },
                        {
                            type = "Text",
                            text = formatTime(duration),
                            style = {
                                fontSize = 12,
                                color = theme.colors.textSecondary,
                            }
                        }
                    }
                }
            }
        }
    }
end

function createPlaybackControls(isPlaying)
    return {
        type = "Row",
        mainAxisAlignment = "spaceEvenly",
        children = {
            {
                type = "IconButton",
                icon = "shuffle",
                size = 28,
                color = theme.colors.textSecondary,
                onTap = "toggleShuffle",
            },
            {
                type = "IconButton",
                icon = "skip_previous",
                size = 36,
                color = theme.colors.onSurface,
                onTap = "previous",
            },
            {
                type = "Container",
                width = 72,
                height = 72,
                decoration = {
                    color = theme.colors.primary,
                    borderRadius = 36,
                },
                child = {
                    type = "IconButton",
                    icon = isPlaying and "pause" or "play_arrow",
                    size = 40,
                    color = theme.colors.onPrimary,
                    onTap = "togglePlay",
                }
            },
            {
                type = "IconButton",
                icon = "skip_next",
                size = 36,
                color = theme.colors.onSurface,
                onTap = "next",
            },
            {
                type = "IconButton",
                icon = "repeat",
                size = 28,
                color = theme.colors.textSecondary,
                onTap = "toggleRepeat",
            }
        }
    }
end

function createBottomBar(volume)
    return {
        type = "Padding",
        padding = { horizontal = theme.spacing.xl },
        child = {
            type = "Row",
            mainAxisAlignment = "spaceBetween",
            children = {
                {
                    type = "IconButton",
                    icon = "favorite_border",
                    color = theme.colors.onSurface,
                    onTap = "toggleFavorite",
                },
                {
                    type = "Row",
                    children = {
                        {
                            type = "IconButton",
                            icon = volume > 0.5 and "volume_up" or (volume > 0 and "volume_down" or "volume_off"),
                            color = theme.colors.onSurface,
                            onTap = "toggleMute",
                        },
                        {
                            type = "IconButton",
                            icon = "queue_music",
                            color = theme.colors.onSurface,
                            onTap = "showQueue",
                        },
                        {
                            type = "IconButton",
                            icon = "lyrics",
                            color = theme.colors.onSurface,
                            onTap = "toggleLyrics",
                        }
                    }
                }
            }
        }
    }
end

-- ========== 正在播放栏 ==========

function createNowPlayingBar(props)
    local track = props.track or { name = "No track", artist = "Unknown" }
    local isPlaying = props.isPlaying or false
    local progress = props.progress or 0

    return {
        type = "InkWell",
        onTap = "openPlayer",
        child = {
            type = "Container",
            height = 72,
            decoration = {
                color = theme.colors.surface,
            },
            child = {
                type = "Stack",
                children = {
                    -- 进度指示器
                    {
                        type = "Container",
                        height = 2,
                        decoration = {
                            gradient = {
                                type = "linear",
                                colors = { theme.colors.primary, theme.colors.accent },
                            }
                        }
                    },

                    -- 内容
                    {
                        type = "Row",
                        children = {
                            -- 封面
                            {
                                type = "Container",
                                width = 56,
                                height = 56,
                                margin = { all = theme.spacing.sm },
                                decoration = {
                                    color = theme.colors.primary,
                                    borderRadius = theme.borderRadius.sm,
                                },
                                child = {
                                    type = "Icon",
                                    icon = "music_note",
                                    color = theme.colors.onPrimary,
                                }
                            },

                            -- 曲目信息
                            {
                                type = "Expanded",
                                child = {
                                    type = "Column",
                                    mainAxisAlignment = "center",
                                    crossAxisAlignment = "start",
                                    children = {
                                        {
                                            type = "Text",
                                            text = track.name,
                                            style = {
                                                fontSize = 14,
                                                fontWeight = "bold",
                                                color = theme.colors.onSurface,
                                            },
                                            maxLines = 1,
                                            overflow = "ellipsis",
                                        },
                                        { type = "SizedBox", height = 2 },
                                        {
                                            type = "Text",
                                            text = track.artist,
                                            style = {
                                                fontSize = 12,
                                                color = theme.colors.textSecondary,
                                            },
                                            maxLines = 1,
                                            overflow = "ellipsis",
                                        }
                                    }
                                }
                            },

                            -- 控制按钮
                            {
                                type = "IconButton",
                                icon = isPlaying and "pause" or "play_arrow",
                                color = theme.colors.primary,
                                onTap = "togglePlay",
                            },
                            {
                                type = "IconButton",
                                icon = "skip_next",
                                color = theme.colors.onSurface,
                                onTap = "next",
                            },
                            { type = "SizedBox", width = theme.spacing.sm },
                        }
                    }
                }
            }
        }
    }
end

-- ========== 曲目列表项 ==========

function createTrackListItem(props)
    local track = props.track or { name = "Unknown", artist = "Unknown" }
    local index = props.index or 0
    local isPlaying = props.isPlaying or false
    local showIndex = props.showIndex ~= false

    return {
        type = "InkWell",
        onTap = "playTrack",
        onLongPress = "showTrackMenu",
        child = {
            type = "Container",
            padding = { horizontal = theme.spacing.md, vertical = theme.spacing.sm },
            child = {
                type = "Row",
                children = {
                    -- 索引或播放指示器
                    {
                        type = "Container",
                        width = 48,
                        height = 48,
                        child = isPlaying and {
                            type = "Icon",
                            icon = "equalizer",
                            color = theme.colors.primary,
                        } or (showIndex and {
                            type = "Center",
                            child = {
                                type = "Text",
                                text = tostring(index + 1),
                                style = {
                                    fontSize = 16,
                                    color = theme.colors.textSecondary,
                                }
                            }
                        } or {
                            type = "Icon",
                            icon = "music_note",
                            color = theme.colors.textSecondary,
                        })
                    },

                    { type = "SizedBox", width = theme.spacing.sm },

                    -- 曲目信息
                    {
                        type = "Expanded",
                        child = {
                            type = "Column",
                            crossAxisAlignment = "start",
                            mainAxisAlignment = "center",
                            children = {
                                {
                                    type = "Text",
                                    text = track.name,
                                    style = {
                                        fontSize = 14,
                                        fontWeight = isPlaying and "bold" or "normal",
                                        color = isPlaying and theme.colors.primary or theme.colors.onSurface,
                                    },
                                    maxLines = 1,
                                    overflow = "ellipsis",
                                },
                                { type = "SizedBox", height = 2 },
                                {
                                    type = "Text",
                                    text = track.artist,
                                    style = {
                                        fontSize = 12,
                                        color = theme.colors.textSecondary,
                                    },
                                    maxLines = 1,
                                    overflow = "ellipsis",
                                }
                            }
                        }
                    },

                    -- 更多按钮
                    {
                        type = "IconButton",
                        icon = "more_vert",
                        size = 20,
                        color = theme.colors.textSecondary,
                        onTap = "showTrackMenu",
                    }
                }
            }
        }
    }
end

-- ========== 播放列表卡片 ==========

function createPlaylistCard(props)
    local playlist = props.playlist or { name = "Unknown Playlist", trackCount = 0 }

    return {
        type = "InkWell",
        onTap = "openPlaylist",
        child = {
            type = "Container",
            width = 160,
            child = {
                type = "Column",
                crossAxisAlignment = "start",
                children = {
                    -- 封面
                    {
                        type = "ClipRRect",
                        borderRadius = theme.borderRadius.md,
                        child = {
                            type = "Container",
                            width = 160,
                            height = 160,
                            decoration = {
                                gradient = {
                                    type = "linear",
                                    colors = { theme.colors.primary, theme.colors.secondary },
                                    begin = "topLeft",
                                    end = "bottomRight",
                                }
                            },
                            child = {
                                type = "Icon",
                                icon = "library_music",
                                size = 64,
                                color = theme.colors.onPrimary,
                            }
                        }
                    },

                    { type = "SizedBox", height = theme.spacing.sm },

                    -- 名称
                    {
                        type = "Text",
                        text = playlist.name,
                        style = {
                            fontSize = 14,
                            fontWeight = "bold",
                            color = theme.colors.onSurface,
                        },
                        maxLines = 2,
                        overflow = "ellipsis",
                    },

                    { type = "SizedBox", height = 2 },

                    -- 曲目数量
                    {
                        type = "Text",
                        text = playlist.trackCount .. " tracks",
                        style = {
                            fontSize = 12,
                            color = theme.colors.textSecondary,
                        }
                    }
                }
            }
        }
    }
end

-- ========== 迷你播放器 ==========

function createMiniPlayer(props)
    local track = props.track or { name = "No track" }
    local isPlaying = props.isPlaying or false

    return {
        type = "Container",
        height = 56,
        padding = { horizontal = theme.spacing.md },
        decoration = {
            color = theme.colors.surface,
            borderRadius = theme.borderRadius.lg,
        },
        child = {
            type = "Row",
            mainAxisAlignment = "spaceBetween",
            children = {
                {
                    type = "Expanded",
                    child = {
                        type = "InkWell",
                        onTap = "openPlayer",
                        child = {
                            type = "Text",
                            text = track.name,
                            style = {
                                fontSize = 14,
                                color = theme.colors.onSurface,
                            },
                            maxLines = 1,
                            overflow = "ellipsis",
                        }
                    }
                },
                {
                    type = "Row",
                    children = {
                        {
                            type = "IconButton",
                            icon = isPlaying and "pause" or "play_arrow",
                            size = 24,
                            color = theme.colors.primary,
                            onTap = "togglePlay",
                        },
                        {
                            type = "IconButton",
                            icon = "skip_next",
                            size = 24,
                            color = theme.colors.onSurface,
                            onTap = "next",
                        }
                    }
                }
            }
        }
    }
end

-- ========== 工具函数 ==========

function formatTime(seconds)
    local mins = math.floor(seconds / 60)
    local secs = math.floor(seconds % 60)
    return string.format("%d:%02d", mins, secs)
end

-- ========== 事件处理函数 ==========

function closePlayer(event)
    print("🔽 Close player")
end

function shareTrack(event)
    print("📤 Share track")
end

function showMenu(event)
    print("📋 Show menu")
end

function toggleFavorite(event)
    print("❤️  Toggle favorite")
end

function showCoverMenu(event)
    print("🖼️  Show cover menu")
end

function togglePlay(event)
    print("⏯️  Toggle play/pause")
end

function previous(event)
    print("⏮️  Previous track")
end

function next(event)
    print("⏭️  Next track")
end

function toggleShuffle(event)
    print("🔀 Toggle shuffle")
end

function toggleRepeat(event)
    print("🔁 Toggle repeat")
end

function toggleMute(event)
    print("🔇 Toggle mute")
end

function showQueue(event)
    print("📝 Show queue")
end

function toggleLyrics(event)
    print("🎤 Toggle lyrics")
end

function openPlayer(event)
    print("🎵 Open player")
end

function playTrack(event)
    print("▶️  Play track")
end

function showTrackMenu(event)
    print("📋 Show track menu")
end

function openPlaylist(event)
    print("📁 Open playlist")
end

print("🎨 Complete Theme Example Loaded Successfully")
