-- NoraMusic Lua Theme Script Example
-- 演示如何使用 Theme API 创建响应式主题效果

-- ========== 全局变量 ==========

-- 粒子系统（将在 onLoad 中初始化）
local particles = nil

-- 动画状态
local animationTime = 0
local beatIntensity = 0
local lastBeatTime = 0

-- ========== 生命周期钩子 ==========

-- 主题加载完成时调用
function onLoad()
    print("🎨 Lua theme loaded!")
    print("📱 Screen: " .. context.system.screenWidth() .. "x" .. context.system.screenHeight())
    print("🌓 Dark mode: " .. tostring(context.system.isDarkMode()))

    -- TODO: 初始化粒子系统（Phase 3）
    -- particles = context.createParticles({
    --     count = 100,
    --     texture = "assets/sprites/star.png"
    -- })
end

-- 每帧更新时调用
function onUpdate(dt)
    animationTime = animationTime + dt

    -- 节拍淡出效果
    if beatIntensity > 0 then
        beatIntensity = beatIntensity - dt * 2.0
        if beatIntensity < 0 then
            beatIntensity = 0
        end
    end

    -- 获取音频数据
    local bass = context.audio.bass()
    local mid = context.audio.mid()
    local treble = context.audio.treble()

    -- 调试输出（每秒一次）
    if math.floor(animationTime) ~= math.floor(animationTime - dt) then
        if context.playback.isPlaying() then
            local track = context.playback.currentTrack()
            if track ~= nil then
                print(string.format(
                    "🎵 %s - %s | Bass: %.2f, Mid: %.2f, Treble: %.2f",
                    track.name, track.artist, bass, mid, treble
                ))
            end
        end
    end

    -- TODO: 更新粒子系统（Phase 3）
    -- if particles ~= nil then
    --     particles:update(dt)
    --
    --     -- 根据低音控制粒子发射
    --     if bass > 0.5 then
    --         particles:emit(math.floor(bass * 20))
    --     end
    -- end
end

-- 曲目切换时调用
function onTrackChange(track)
    print("🎵 Track changed:")
    print("   Name: " .. track.name)
    print("   Artist: " .. track.artist)
    if track.album ~= nil then
        print("   Album: " .. track.album)
    end

    -- 重置动画状态
    animationTime = 0
    beatIntensity = 1.0

    -- TODO: 根据封面颜色调整主题（Phase 3）
    -- if track.coverGradient ~= nil then
    --     local primaryColor = track.coverGradient[1]
    --     particles:setColor(primaryColor)
    -- end
end

-- 播放状态改变时调用
function onPlayStateChange(isPlaying)
    if isPlaying then
        print("▶️  Playing")
        -- TODO: 启动粒子发射
        -- if particles ~= nil then
        --     particles:startEmitting()
        -- end
    else
        print("⏸️  Paused")
        -- TODO: 停止粒子发射
        -- if particles ~= nil then
        --     particles:stopEmitting()
        -- end
    end
end

-- 节拍检测到时调用
function onBeat(intensity)
    local now = context.system.elapsedTime()
    local timeSinceLastBeat = now - lastBeatTime

    -- 防止过于频繁的节拍检测
    if timeSinceLastBeat > 0.2 then
        print(string.format("💓 Beat detected! Intensity: %.2f", intensity))
        beatIntensity = intensity
        lastBeatTime = now

        -- TODO: 触发节拍响应效果
        -- if particles ~= nil then
        --     particles:emit(math.floor(intensity * 50))
        -- end
    end
end

-- 主题卸载时调用
function onDispose()
    print("👋 Lua theme disposed")

    -- 清理资源
    particles = nil
end

-- ========== 辅助函数 ==========

-- 线性插值
function lerp(a, b, t)
    return a + (b - a) * t
end

-- 限制值在范围内
function clamp(value, min, max)
    if value < min then return min end
    if value > max then return max end
    return value
end

-- 平滑步进
function smoothstep(edge0, edge1, x)
    local t = clamp((x - edge0) / (edge1 - edge0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)
end

-- ========== 示例：频谱分析 ==========

-- 获取特定频段的平均能量
function getFrequencyBandEnergy(bandName)
    if bandName == "bass" then
        return context.audio.averageInRange(20, 250)
    elseif bandName == "mid" then
        return context.audio.averageInRange(250, 4000)
    elseif bandName == "treble" then
        return context.audio.averageInRange(4000, 20000)
    else
        return 0.0
    end
end

-- 获取完整频谱
function getFullSpectrum(size)
    size = size or 512
    return context.audio.getSpectrum(size)
end

-- ========== 示例：响应式颜色 ==========

-- 根据音频能量计算颜色强度
function getAudioColorIntensity()
    local bass = context.audio.bass()
    local mid = context.audio.mid()
    local treble = context.audio.treble()

    -- 混合三个频段
    return (bass * 0.5 + mid * 0.3 + treble * 0.2)
end

-- ========== 初始化消息 ==========

print("✅ Lua theme script loaded successfully")
print("📚 Available API:")
print("   - context.playback (播放状态)")
print("   - context.audio (音频数据)")
print("   - context.system (系统信息)")
print("📖 Available hooks:")
print("   - onLoad()")
print("   - onUpdate(dt)")
print("   - onTrackChange(track)")
print("   - onPlayStateChange(isPlaying)")
print("   - onBeat(intensity)")
print("   - onDispose()")
