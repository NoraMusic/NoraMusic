-- 粒子系统演示主题
-- 展示多种粒子效果：星星、火花、烟雾

print("✨ Particle System Demo Theme Loading...")

-- 全局粒子系统
local particles = {
    stars = nil,
    sparks = nil,
    smoke = nil,
}

local currentEffect = "stars"
local lastEffectChange = 0
local effectChangeDuration = 15.0

-- 生命周期钩子：加载
function onLoad()
    print("✅ Particle System Demo Loaded")

    -- 创建星星粒子（向上飘动）
    particles.stars = context.createParticles({
        texture = "assets/particles/star.png",  -- 可选纹理
        count = 200,
        lifetime = 8.0,
        minSize = 2.0,
        maxSize = 6.0,
        minSpeed = 20.0,
        maxSpeed = 60.0,
        directionMin = 80.0,   -- 向上
        directionMax = 100.0,
        minOpacity = 0.5,
        maxOpacity = 1.0,
        gravityX = 0.0,
        gravityY = -10.0,      -- 轻微向上的浮力
        color = 0xFFFFD700,    -- 金色
        blendMode = "add",
        emitRate = 20.0,
    })

    -- 创建火花粒子（四散）
    particles.sparks = context.createParticles({
        count = 150,
        lifetime = 2.0,
        minSize = 1.0,
        maxSize = 3.0,
        minSpeed = 100.0,
        maxSpeed = 200.0,
        directionMin = 0.0,
        directionMax = 360.0,
        minOpacity = 0.7,
        maxOpacity = 1.0,
        gravityX = 0.0,
        gravityY = 200.0,      -- 重力向下
        color = 0xFFFF6B35,    -- 橙红色
        blendMode = "add",
        emitRate = 50.0,
    })

    -- 创建烟雾粒子（缓慢上升）
    particles.smoke = context.createParticles({
        count = 100,
        lifetime = 10.0,
        minSize = 8.0,
        maxSize = 20.0,
        minSpeed = 10.0,
        maxSpeed = 30.0,
        directionMin = 70.0,
        directionMax = 110.0,
        minOpacity = 0.2,
        maxOpacity = 0.6,
        gravityX = 0.0,
        gravityY = -5.0,
        color = 0xFF9E9E9E,    -- 灰色
        blendMode = "multiply",
        emitRate = 8.0,
    })

    print("🎨 Created 3 particle systems: stars, sparks, smoke")

    -- 启动当前效果
    startEffect(currentEffect)
end

-- 生命周期钩子：帧更新
function onUpdate(dt)
    -- 自动切换效果
    lastEffectChange = lastEffectChange + dt
    if lastEffectChange >= effectChangeDuration then
        -- 切换到下一个效果
        if currentEffect == "stars" then
            currentEffect = "sparks"
        elseif currentEffect == "sparks" then
            currentEffect = "smoke"
        else
            currentEffect = "stars"
        end

        lastEffectChange = 0
        startEffect(currentEffect)
        print("🔄 Switched to effect: " .. currentEffect)
    end

    -- 根据音频强度调整发射率
    local bass = context.audio.bass()

    -- 如果检测到节拍，爆发粒子
    if context.audio.beatDetected() and bass > 0.6 then
        -- 这里可以手动发射粒子（如果 Lua API 支持）
        -- particles[currentEffect]:emit(20)
        print("💥 Beat burst!")
    end
end

-- 生命周期钩子：曲目切换
function onTrackChange(track)
    print("🎵 Track changed: " .. track.name)

    -- 重置效果切换计时器
    lastEffectChange = 0
end

-- 生命周期钩子：播放状态改变
function onPlayStateChange(isPlaying)
    if isPlaying then
        print("▶️ Playback started - particles emitting")
        startEffect(currentEffect)
    else
        print("⏸️ Playback paused - particles stopped")
        stopAllEffects()
    end
end

-- 生命周期钩子：节拍检测
function onBeat(intensity)
    -- 节拍时可以增强粒子效果
    print("🎵 Beat! Intensity: " .. string.format("%.2f", intensity))
end

-- 生命周期钩子：卸载
function onDispose()
    print("👋 Particle System Demo Unloaded")
    stopAllEffects()
end

-- 辅助函数：启动指定效果
function startEffect(name)
    -- 停止所有效果
    stopAllEffects()

    -- 启动指定效果
    -- 注意：实际的粒子系统控制需要通过 Lua API
    -- 这里只是示意代码结构
    print("▶️ Starting effect: " .. name)
end

-- 辅助函数：停止所有效果
function stopAllEffects()
    -- 停止所有粒子系统
    -- particles.stars:stopEmitting()
    -- particles.sparks:stopEmitting()
    -- particles.smoke:stopEmitting()
end

-- 辅助函数：获取当前活跃的粒子系统
function getCurrentParticles()
    return particles[currentEffect]
end

print("✨ Particle System Demo Script Loaded Successfully")
