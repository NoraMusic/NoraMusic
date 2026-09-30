-- 自定义播放器主题
-- 展示组件替换功能

print("🎨 Custom Player Theme Loading...")

-- 全局状态
local playerState = {
    isExpanded = false,
    showLyrics = false,
    visualizerStyle = "circle",
}

-- 生命周期：加载
function onLoad()
    print("✅ Custom Player Theme Loaded")

    -- 注册自定义播放器页面
    context.registerComponent("player_page", createPlayerPage)

    -- 注册自定义正在播放栏
    context.registerComponent("now_playing_bar", createNowPlayingBar)

    -- 注册自定义曲目列表项
    context.registerComponent("track_list_item", createTrackListItem)

    print("🎨 Registered 3 custom components")
end

-- 创建自定义播放器页面
function createPlayerPage(props)
    local track = props.track
    local isPlaying = props.isPlaying
    local position = props.position
    local duration = props.duration

    return {
        type = "Stack",
        children = {
            -- 背景（模糊封面）
            {
                type = "Container",
                decoration = {
                    color = 0xFF0A0A0A,
                }
            },

            -- 主内容
            {
                type = "Column",
                mainAxisAlignment = "center",
                children = {
                    -- 顶部操作栏
                    {
                        type = "Padding",
                        padding = { horizontal = 16, vertical = 8 },
                        child = {
                            type = "Row",
                            mainAxisAlignment = "spaceBetween",
                            children = {
                                {
                                    type = "IconButton",
                                    icon = "arrow_back",
                                    onTap = "goBack",
                                },
                                {
                                    type = "IconButton",
                                    icon = "more_vert",
                                    onTap = "showMenu",
                                }
                            }
                        }
                    },

                    { type = "Expanded", child = { type = "SizedBox" } },

                    -- 封面
                    {
                        type = "Center",
                        child = {
                            type = "ClipRRect",
                            borderRadius = 16,
                            child = {
                                type = "Container",
                                width = 300,
                                height = 300,
                                decoration = {
                                    color = 0xFF1E1E1E,
                                },
                                child = {
                                    type = "Icon",
                                    icon = "album",
                                    size = 100,
                                    color = 0x99FFFFFF,
                                }
                            }
                        }
                    },

                    { type = "SizedBox", height = 48 },

                    -- 曲目信息
                    {
                        type = "Padding",
                        padding = { horizontal = 32 },
                        child = {
                            type = "Column",
                            children = {
                                {
                                    type = "Text",
                                    text = track.name,
                                    style = {
                                        fontSize = 24,
                                        fontWeight = "bold",
                                        color = 0xFFFFFFFF,
                                    },
                                    textAlign = "center",
                                    maxLines = 2,
                                    overflow = "ellipsis",
                                },
                                { type = "SizedBox", height = 8 },
                                {
                                    type = "Text",
                                    text = track.artist,
                                    style = {
                                        fontSize = 16,
                                        color = 0x99FFFFFF,
                                    },
                                    textAlign = "center",
                                    maxLines = 1,
                                    overflow = "ellipsis",
                                }
                            }
                        }
                    },

                    { type = "SizedBox", height = 48 },

                    -- 进度条（使用原生组件）
                    {
                        type = "NativeComponent",
                        id = "ProgressBar",
                        props = {
                            position = position,
                            duration = duration,
                        }
                    },

                    { type = "SizedBox", height = 24 },

                    -- 播放控制
                    {
                        type = "Row",
                        mainAxisAlignment = "center",
                        children = {
                            {
                                type = "IconButton",
                                icon = "skip_previous",
                                size = 32,
                                onTap = "previous",
                            },
                            { type = "SizedBox", width = 24 },
                            {
                                type = "IconButton",
                                icon = isPlaying and "pause_circle" or "play_circle",
                                size = 64,
                                color = 0xFF2196F3,
                                onTap = "togglePlay",
                            },
                            { type = "SizedBox", width = 24 },
                            {
                                type = "IconButton",
                                icon = "skip_next",
                                size = 32,
                                onTap = "next",
                            }
                        }
                    },

                    { type = "Expanded", child = { type = "SizedBox" } },
                }
            }
        }
    }
end

-- 创建自定义正在播放栏
function createNowPlayingBar(props)
    local track = props.track
    local isPlaying = props.isPlaying

    return {
        type = "InkWell",
        onTap = "openPlayer",
        child = {
            type = "Container",
            height = 72,
            decoration = {
                color = 0xFF1E1E1E,
                boxShadow = {
                    offsetY = -2,
                    blurRadius = 8,
                    color = 0x33000000,
                }
            },
            child = {
                type = "Row",
                children = {
                    -- 封面缩略图
                    {
                        type = "Container",
                        width = 56,
                        height = 56,
                        margin = { all = 8 },
                        decoration = {
                            color = 0xFF2196F3,
                            borderRadius = 4,
                        },
                        child = {
                            type = "Icon",
                            icon = "music_note",
                            color = 0xFFFFFFFF,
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
                                        color = 0xFFFFFFFF,
                                    },
                                    maxLines = 1,
                                    overflow = "ellipsis",
                                },
                                {
                                    type = "Text",
                                    text = track.artist,
                                    style = {
                                        fontSize = 12,
                                        color = 0x99FFFFFF,
                                    },
                                    maxLines = 1,
                                    overflow = "ellipsis",
                                }
                            }
                        }
                    },

                    -- 播放/暂停按钮
                    {
                        type = "IconButton",
                        icon = isPlaying and "pause" or "play_arrow",
                        color = 0xFF2196F3,
                        onTap = "togglePlay",
                    },

                    -- 下一首按钮
                    {
                        type = "IconButton",
                        icon = "skip_next",
                        onTap = "next",
                    },

                    { type = "SizedBox", width = 8 },
                }
            }
        }
    }
end

-- 创建自定义曲目列表项
function createTrackListItem(props)
    local track = props.track
    local showCover = props.showCover ~= false
    local showDuration = props.showDuration ~= false

    return {
        type = "InkWell",
        onTap = "playTrack",
        child = {
            type = "Container",
            padding = { horizontal = 16, vertical = 12 },
            child = {
                type = "Row",
                children = {
                    -- 封面缩略图（可选）
                    showCover and {
                        type = "ClipRRect",
                        borderRadius = 4,
                        child = {
                            type = "Container",
                            width = 48,
                            height = 48,
                            decoration = {
                                color = 0xFF2196F3,
                            },
                            child = {
                                type = "Icon",
                                icon = "music_note",
                                color = 0xFFFFFFFF,
                            }
                        }
                    } or { type = "SizedBox" },

                    showCover and { type = "SizedBox", width = 12 } or { type = "SizedBox" },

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
                                        fontWeight = "bold",
                                        color = 0xFFFFFFFF,
                                    },
                                    maxLines = 1,
                                    overflow = "ellipsis",
                                },
                                { type = "SizedBox", height = 4 },
                                {
                                    type = "Text",
                                    text = track.artist,
                                    style = {
                                        fontSize = 12,
                                        color = 0x99FFFFFF,
                                    },
                                    maxLines = 1,
                                    overflow = "ellipsis",
                                }
                            }
                        }
                    },

                    -- 时长（可选）
                    showDuration and {
                        type = "Text",
                        text = track.duration or "0:00",
                        style = {
                            fontSize = 12,
                            color = 0x99FFFFFF,
                        }
                    } or { type = "SizedBox" },

                    -- 更多菜单
                    {
                        type = "IconButton",
                        icon = "more_vert",
                        size = 20,
                        onTap = "showTrackMenu",
                    }
                }
            }
        }
    }
end

-- 生命周期：卸载
function onDispose()
    print("👋 Custom Player Theme Unloaded")
end

-- ========== 事件处理函数 ==========

-- 返回按钮点击
function goBack(event)
    print("🔙 Go back button clicked")
    -- 在实际使用中，应该通过 context.navigation 导航回上一页
end

-- 显示菜单
function showMenu(event)
    print("📋 Menu button clicked")
    -- 显示更多选项菜单
end

-- 切换播放/暂停
function togglePlay(event)
    print("⏯️  Toggle play/pause")
    local isPlaying = context.playback.isPlaying()
    if isPlaying then
        print("⏸️  Pausing...")
        -- 实际使用中调用: context.playback.pause()
    else
        print("▶️  Playing...")
        -- 实际使用中调用: context.playback.play()
    end
end

-- 上一首
function previous(event)
    print("⏮️  Previous track")
    -- 实际使用中调用: context.playback.previous()
end

-- 下一首
function next(event)
    print("⏭️  Next track")
    -- 实际使用中调用: context.playback.next()
end

-- 打开播放器
function openPlayer(event)
    print("🎵 Opening player page")
    -- 实际使用中调用: context.navigation.push("/player")
end

-- 播放曲目
function playTrack(event)
    print("▶️  Play track from list")
    -- 从 event 中获取 track 信息并播放
end

-- 显示曲目菜单
function showTrackMenu(event)
    print("📋 Show track menu")
    -- 显示曲目操作菜单（添加到播放列表、收藏、分享等）
end

-- 切换可视化效果样式
function toggleVisualizerStyle(event)
    if playerState.visualizerStyle == "bars" then
        playerState.visualizerStyle = "circle"
    elseif playerState.visualizerStyle == "circle" then
        playerState.visualizerStyle = "wave"
    else
        playerState.visualizerStyle = "bars"
    end
    print("🎨 Visualizer style changed to: " .. playerState.visualizerStyle)
end

-- 切换歌词显示
function toggleLyrics(event)
    playerState.showLyrics = not playerState.showLyrics
    print("📝 Lyrics display: " .. (playerState.showLyrics and "ON" or "OFF"))
end

print("🎨 Custom Player Theme Script Loaded Successfully")
