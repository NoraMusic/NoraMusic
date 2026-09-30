-- 宇宙终极主题
-- 综合展示：音频可视化 + 粒子系统 + Shader 效果

print("🌌 Cosmic Ultimate Theme Loading...")

-- 全局对象
local effects = {
    shader = nil,
    particles = nil,
    visualizer = nil,
}

local audioState = {
    lastBass = 0,
    lastBeat = 0,
    beatCount = 0,
}

-- 生命周期钩子：加载
function onLoad()
    print("✅ Cosmic Ultimate Theme Loaded")

    -- 创建星云背景 Shader
    effects.shader = context.createShader("shaders/nebula.frag")
    print("🎨 Created nebula shader")

    -- 创建星星粒子系统
    effects.particles = context.createParticles({
        count = 300,
        lifetime = 12.0,
        minSize = 1.0,
        maxSize = 4.0,
        minSpeed = 5.0,
        maxSpeed = 30.0,
        directionMin = 0.0,
        directionMax = 360.0,
        minOpacity = 0.3,
        maxOpacity = 1.0,
        gravityX = 0.0,
        gravityY = 0.0,
        color = 0xFFFFFFFF,    -- 白色
        blendMode = "add",
        emitRate = 15.0,
    })
    print("✨ Created star particle system")

    -- 创建圆形音频可视化
    effects.visualizer = context.createVisualizer("circle", {
        color = 0xFF00BCD4,           -- 青色
        secondaryColor = 0xFF2196F3,  -- 蓝色
        barWidth = 2.0,
        barCount = 128,
        smoothing = 0.8,
        strokeWidth = 2.0,
    })
    print("🎵 Created circle audio visualizer")

    print("🌟 All effects initialized successfully")
end

-- 生命周期钩子：帧更新
function onUpdate(dt)
    -- 读取音频数据
    local bass = context.audio.bass()
    local mid = context.audio.mid()
    local treble = context.audio.treble()
    local volume = context.audio.volume()

    -- 更新 Shader 参数（如果支持）
    -- effects.shader:setFloat("uBass", bass)
    -- effects.shader:setFloat("uMid", mid)
    -- effects.shader:setFloat("uTreble", treble)

    -- 根据音频强度调整粒子发射率
    local audioIntensity = bass * 0.5 + mid * 0.3 + treble * 0.2

    -- 检测节拍
    if context.audio.beatDetected() then
        audioState.beatCount = audioState.beatCount + 1
        audioState.lastBeat = context.system.elapsedTime()

        -- 节拍时爆发粒子（如果 API 支持）
        -- effects.particles:emit(30)

        print(string.format("💥 Beat #%d detected! Intensity: %.2f",
            audioState.beatCount, audioIntensity))
    end

    -- 更新音频状态
    audioState.lastBass = bass
end

-- 生命周期钩子：曲目切换
function onTrackChange(track)
    print("🎵 Track changed:")
    print("   Title: " .. track.name)
    print("   Artist: " .. track.artist)
    print("   Album: " .. track.album)

    -- 重置节拍计数
    audioState.beatCount = 0
end

-- 生命周期钩子：播放状态改变
function onPlayStateChange(isPlaying)
    if isPlaying then
        print("▶️ Playback started")
        -- 启动粒子发射（如果 API 支持）
        -- effects.particles:startEmitting()
    else
        print("⏸️ Playback paused")
        -- 停止粒子发射（如果 API 支持）
        -- effects.particles:stopEmitting()
    end
end

-- 生命周期钩子：节拍检测
function onBeat(intensity)
    -- 节拍响应逻辑
    local timeSinceLastBeat = context.system.elapsedTime() - audioState.lastBeat

    print(string.format("🎵 Beat! Intensity: %.2f, Time since last: %.2fs",
        intensity, timeSinceLastBeat))

    -- 估算 BPM（如果连续节拍）
    if timeSinceLastBeat > 0.3 and timeSinceLastBeat < 2.0 then
        local bpm = 60.0 / timeSinceLastBeat
        print(string.format("   Estimated BPM: %.1f", bpm))
    end
end

-- 生命周期钩子：卸载
function onDispose()
    print("👋 Cosmic Ultimate Theme Unloaded")
    print(string.format("   Total beats detected: %d", audioState.beatCount))

    -- 清理资源（如果 API 支持）
    -- effects.particles:clear()
    -- effects.shader:dispose()
end

-- 辅助函数：获取音频强度分类
function getAudioIntensityLevel()
    local bass = context.audio.bass()
    local mid = context.audio.mid()
    local treble = context.audio.treble()

    local total = bass + mid + treble

    if total < 0.3 then
        return "quiet"
    elseif total < 0.6 then
        return "moderate"
    elseif total < 0.9 then
        return "loud"
    else
        return "extreme"
    end
end

-- 辅助函数：获取主导频段
function getDominantFrequency()
    local bass = context.audio.bass()
    local mid = context.audio.mid()
    local treble = context.audio.treble()

    if bass > mid and bass > treble then
        return "bass"
    elseif mid > bass and mid > treble then
        return "mid"
    else
        return "treble"
    end
end

-- 辅助函数：获取系统信息
function printSystemInfo()
    print("📱 System Information:")
    print("   Screen: " .. context.system.screenWidth() .. "x" .. context.system.screenHeight())
    print("   Dark Mode: " .. tostring(context.system.isDarkMode()))
    print("   Mobile: " .. tostring(context.system.isMobile()))
    print("   Locale: " .. context.system.locale())
end

-- 初始化时打印系统信息
printSystemInfo()

print("🌌 Cosmic Ultimate Theme Script Loaded Successfully")
