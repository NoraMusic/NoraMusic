-- 音频可视化演示主题
-- 展示三种可视化样式：bars, circle, wave

print("🎵 Audio Visualizer Demo Theme Loading...")

-- 全局变量
local visualizers = {}
local currentStyle = 1
local styles = {"bars", "circle", "wave"}
local lastStyleChange = 0
local styleChangeDuration = 10.0 -- 每 10 秒切换一次

-- 生命周期钩子：加载
function onLoad()
    print("✅ Audio Visualizer Demo Loaded")

    -- 创建三种可视化器
    visualizers.bars = context.createVisualizer("bars", {
        color = 0xFF2196F3,           -- 蓝色
        secondaryColor = 0xFF00BCD4,  -- 青色
        barWidth = 4.0,
        barCount = 64,
        smoothing = 0.7,
        showPeaks = true,
        mirror = true,
    })

    visualizers.circle = context.createVisualizer("circle", {
        color = 0xFFE91E63,           -- 粉色
        secondaryColor = 0xFF9C27B0,  -- 紫色
        barWidth = 3.0,
        barCount = 128,
        smoothing = 0.8,
        strokeWidth = 2.0,
    })

    visualizers.wave = context.createVisualizer("wave", {
        color = 0xFF4CAF50,           -- 绿色
        secondaryColor = 0xFF8BC34A,  -- 浅绿
        strokeWidth = 3.0,
        mirror = true,
        smoothing = 0.75,
    })

    print("🎨 Created 3 visualizers: bars, circle, wave")
end

-- 生命周期钩子：帧更新
function onUpdate(dt)
    -- 自动切换样式
    lastStyleChange = lastStyleChange + dt
    if lastStyleChange >= styleChangeDuration then
        currentStyle = currentStyle + 1
        if currentStyle > #styles then
            currentStyle = 1
        end
        lastStyleChange = 0
        print("🔄 Switched to style: " .. styles[currentStyle])
    end

    -- 读取音频数据用于调试
    local bass = context.audio.bass()
    local mid = context.audio.mid()
    local treble = context.audio.treble()

    -- 节拍检测
    if context.audio.beatDetected() then
        print("💥 Beat detected! Bass: " .. string.format("%.2f", bass))
    end
end

-- 生命周期钩子：曲目切换
function onTrackChange(track)
    print("🎵 Track changed: " .. track.name .. " - " .. track.artist)

    -- 重置样式切换计时器
    lastStyleChange = 0
    currentStyle = 1
end

-- 生命周期钩子：播放状态改变
function onPlayStateChange(isPlaying)
    if isPlaying then
        print("▶️ Playback started")
    else
        print("⏸️ Playback paused")
    end
end

-- 生命周期钩子：节拍检测
function onBeat(intensity)
    print("🎵 Beat! Intensity: " .. string.format("%.2f", intensity))
end

-- 生命周期钩子：卸载
function onDispose()
    print("👋 Audio Visualizer Demo Unloaded")
end

-- 辅助函数：获取当前可视化器
function getCurrentVisualizer()
    local style = styles[currentStyle]
    return visualizers[style]
end

-- 辅助函数：获取频谱数据
function getSpectrumData()
    return context.audio.getSpectrum(64)
end

-- 辅助函数：获取指定频率范围的平均值
function getFrequencyAverage(freqStart, freqEnd)
    return context.audio.averageInRange(freqStart, freqEnd)
end

print("🎵 Audio Visualizer Demo Script Loaded Successfully")
