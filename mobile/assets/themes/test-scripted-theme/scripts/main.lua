-- 测试脚本：验证 Phase 2 脚本系统集成
-- 这个脚本会在各个生命周期钩子中打印日志

print("✅ Lua script loaded successfully!")

-- ========== 生命周期钩子 ==========

function onLoad()
    print("🎬 [onLoad] Theme loaded")
    print("   Theme ID: " .. context.themeId())
    print("   Theme Version: " .. context.themeVersion())
end

function onUpdate(deltaTime)
    -- 每帧调用，避免过多日志，只在特定条件下打印
    local time = context.system.currentTimeSeconds()
    if time % 5.0 < deltaTime then  -- 大约每5秒打印一次
        print("⏱️  [onUpdate] Delta: " .. string.format("%.3f", deltaTime) .. "s")

        -- 测试 playback API
        if context.playback.isPlaying() then
            local pos = context.playback.position()
            local dur = context.playback.duration()
            local progress = context.playback.progress()
            print("   Playing: " .. string.format("%.1f", pos) .. "/" .. string.format("%.1f", dur) .. " (" .. string.format("%.1f", progress * 100) .. "%)")
        else
            print("   Playback: paused or stopped")
        end

        -- 测试 audio API
        local bass = context.audio.bass()
        local mid = context.audio.mid()
        local treble = context.audio.treble()
        print("   Audio: bass=" .. string.format("%.2f", bass) .. " mid=" .. string.format("%.2f", mid) .. " treble=" .. string.format("%.2f", treble))

        -- 测试 system API
        local hour = context.system.currentHour()
        local minute = context.system.currentMinute()
        print("   Time: " .. string.format("%02d:%02d", hour, minute))
    end
end

function onTrackChange(track)
    if track then
        print("🎵 [onTrackChange] New track:")
        print("   ID: " .. track.id)
        print("   Name: " .. track.name)
        print("   Artist: " .. track.artist)
        if track.album then
            print("   Album: " .. track.album)
        end
    else
        print("🎵 [onTrackChange] No track")
    end
end

function onPlayStateChange(isPlaying)
    if isPlaying then
        print("▶️  [onPlayStateChange] Started playing")
    else
        print("⏸️  [onPlayStateChange] Paused/Stopped")
    end
end

function onBeat(beatInfo)
    print("🥁 [onBeat] Beat detected!")
    print("   Energy: " .. string.format("%.2f", beatInfo.energy))
    if beatInfo.bpm then
        print("   BPM: " .. string.format("%.1f", beatInfo.bpm))
    end
end

function onDispose()
    print("👋 [onDispose] Theme unloading")
end

print("✅ All lifecycle hooks registered!")
