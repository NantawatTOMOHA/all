BridgeBreath = BridgeBreath or {}
local B = BridgeBreath

local RETRY_TICKS = 60
local BUSY_RETRY_TICKS = 10

local state = {
    body = nil,
    id = 0,
    tier = nil,
    nextAt = 0,
    failKey = nil,
    masked = false,
    maskAt = 0,
}

local function log(text)
    if BridgeLog ~= nil and BridgeLog.on() then
        print("[BridgeBreath] " .. tostring(text))
    end
end

local GAS_MASK_IDS = { "Gas_mask_breathing_sound", "B42_Gas_mask_breathing_sound" }
local gasMaskCache = nil

local function gasMaskActive()
    if gasMaskCache ~= nil then return gasMaskCache end
    local on = false
    pcall(function()
        local mods = getActivatedMods()
        if mods ~= nil then
            for i = 1, #GAS_MASK_IDS do
                local id = GAS_MASK_IDS[i]
                if mods:contains(id) or mods:contains("\\" .. id) then
                    on = true
                    return
                end
            end
        end
    end)
    gasMaskCache = on
    return on
end

local function gasMaskOptions()
    local api = rawget(_G, "PZAPI")
    if api == nil or api.ModOptions == nil then return nil end
    local opts = nil
    pcall(function() opts = api.ModOptions:getOptions("SoundControl") end)
    return opts
end

local function gasOption(opts, id, default)
    if opts == nil then return default end
    local v = nil
    pcall(function()
        local o = opts:getOption(id)
        if o == nil then return end
        if type(o.getValue) == "function" then v = o:getValue() end
        if v == nil then v = o.value end
    end)
    if type(v) == "boolean" then return v and 1 or 0 end
    if type(v) == "number" then return v end
    return default
end

local function wearsMask(body)
    if body == nil or not gasMaskActive() then return false end
    local worn = nil
    pcall(function() worn = body:getWornItems() end)
    if worn == nil then return false end
    local found = false
    pcall(function()
        local n = worn:size()
        for i = 0, n - 1 do
            local item = nil
            pcall(function() item = worn:getItemByIndex(i) end)
            if item ~= nil and instanceof(item, "Clothing") then
                local masked = false
                pcall(function() masked = item:hasFilter() == true or item:hasTank() == true end)
                if masked then
                    found = true
                    return
                end
            end
        end
    end)
    return found
end

local function clamp01(v)
    v = tonumber(v) or 0
    if v < 0 then return 0 end
    if v > 1 then return 1 end
    return v
end

local function ownerClient()
    if Bridge == nil or not Bridge.mp then return true end
    local owner, player = nil, nil
    pcall(function() owner = BridgeData.owner() end)
    pcall(function() player = getPlayer() end)
    return owner ~= nil and player ~= nil and owner == player
end

local function breathingVolume()
    local level = 3
    if BridgeData ~= nil and type(BridgeData.sandboxNumber) == "function" then
        pcall(function() level = BridgeData.sandboxNumber("BreathingVolume", 3, 1, 4) end)
    end
    level = math.floor(tonumber(level) or 3)
    if level == 1 then return 0 end
    if level == 2 then return 0.5 end
    if level == 4 then return 1.5 end
    return 1
end

local function stamina()
    local s = nil
    pcall(function() s = BridgeExercise.stamina() end)
    if type(s) ~= "number" then
        local f = 0
        pcall(function() f = tonumber(BridgeFight and BridgeFight.fatigue) or 0 end)
        s = 1 - f
    end
    return clamp01(s)
end

local function tierFor(s)
    local bf = rawget(_G, "BridgeFight")
    if bf ~= nil and type(bf.exhaustionLevel) == "function" then
        local ok, tier = pcall(bf.exhaustionLevel, s)
        if ok then return tier end
    end
    if s >= 0.75 then return 0 end
    if s > 0.50 then return 1 end
    if s > 0.25 then return 2 end
    if s > 0.10 then return 3 end
    return 4
end

local function intervalFor(tier)
    if tier == 1 then return 480 end
    if tier == 2 then return 360 end
    if tier == 3 then return 300 end
    return 120
end

local SOUND_GAIN = 0.6

local MASK_CLIP = { [0] = "mask_breath_1", [1] = "mask_breath_2", [2] = "mask_breath_3", [3] = "mask_breath_4", [4] = "mask_breath_5" }

local function maskInterval(intensity, dynamic)
    local base = 3.8
    if dynamic then
        if intensity >= 4 then
            base = 0.78
        else
            base = 3.8 - 1.3 * math.sqrt(intensity)
        end
    end
    return math.max(1, math.floor((base / 1.2) * 60))
end

local function maskVolume(intensity, dynamic)
    local opts = gasMaskOptions()
    local vol = gasOption(opts, "1", 100) / 100
    if dynamic then return vol * (0.3 + 0.2 * intensity) end
    return vol
end

local function maskPitch(intensity, dynamic)
    local opts = gasMaskOptions()
    local pitch = gasOption(opts, "2", 100) / 100
    if dynamic then return pitch + 0.01 * intensity end
    return pitch
end

local function aliasFor(body, tier, masked)
    if masked then
        local clip = MASK_CLIP[tier]
        if clip ~= nil then return clip end
    end
    local female = true
    pcall(function() female = body:isFemale() ~= false end)
    if female then return "NA_BreathFemale" end
    return "NA_BreathMale"
end

local function stop()
    if state.id ~= 0 and state.body ~= nil then
        local body, id = state.body, state.id
        pcall(function() body:getEmitter():stopSound(id) end)
        log("stop id=" .. tostring(id))
    end
    state.body, state.id, state.tier, state.nextAt, state.failKey = nil, 0, nil, 0, nil
    state.masked, state.maskAt = false, 0
end

function B.tick()
    local bridge = rawget(_G, "Bridge")
    if bridge == nil then return end

    if not ownerClient() then stop() return end
    if bridge.kind ~= "zombie" then stop() return end
    local breathVolume = breathingVolume()
    if breathVolume <= 0 then stop() return end

    local body = bridge.body
    if body == nil or not bridge.alive() then stop() return end

    local invisible, inVehicle = false, false
    pcall(function() invisible = body:isInvisible() == true end)
    pcall(function() inVehicle = body:getVehicle() ~= nil end)
    if invisible or inVehicle then stop() return end

    local emitter = nil
    pcall(function() emitter = body:getEmitter() end)
    if emitter == nil then stop() return end

    if state.body ~= body then
        stop()
        state.body = body
    end

    local now = tonumber(bridge.time) or 0

    if now - state.maskAt >= 60 then
        local masked = wearsMask(body)
        state.maskAt = now
        if masked ~= state.masked then
            state.masked = masked
            if state.id ~= 0 then
                local id = state.id
                pcall(function() body:getEmitter():stopSound(id) end)
                state.id = 0
            end
            state.nextAt = 0
            log(masked and "mask on" or "mask off")
        end
    end

    local s = stamina()
    local tier = tierFor(s)
    if not state.masked and tier == 0 then
        if state.id ~= 0 or state.tier ~= nil then stop() end
        return
    end
    if tier ~= state.tier then
        state.tier = tier
        log(string.format("stamina=%.0f tier=%d", s * 100, tier))
    end

    if now < state.nextAt then return end

    local alias = aliasFor(body, tier, state.masked)
    local playing = false
    pcall(function() playing = emitter:isPlaying(alias) == true end)
    if playing then
        state.nextAt = now + BUSY_RETRY_TICKS
        return
    end

    local dynamic = false
    local volume = SOUND_GAIN * breathVolume
    pcall(function() volume = getSoundManager():getSoundVolume() * SOUND_GAIN * breathVolume end)
    if state.masked then
        dynamic = gasOption(gasMaskOptions(), "3", 1) ~= 0
        volume = maskVolume(tier, dynamic)
    end

    local id = nil
    if BridgeSound ~= nil and type(BridgeSound.sfxAt) == "function" then
        pcall(function() id = BridgeSound.sfxAt(body, alias, volume) end)
    end
    if type(id) ~= "number" or id == 0 then
        state.nextAt = now + RETRY_TICKS
        if state.failKey ~= alias then
            state.failKey = alias
            log("play failed " .. tostring(alias))
        end
        return
    end

    if state.masked then
        local pitch = maskPitch(tier, dynamic)
        if type(emitter.setPitch) == "function" then
            pcall(function() emitter:setPitch(id, pitch) end)
        end
        if type(emitter.set3D) == "function" then
            pcall(function() emitter:set3D(id, true) end)
        end
    end

    state.id = id
    state.failKey = nil
    if state.masked then
        state.nextAt = now + maskInterval(tier, dynamic)
    else
        state.nextAt = now + intervalFor(tier)
    end
end

if type(Events) == "table" and Events.OnTick ~= nil then
    Events.OnTick.Add(function()
        pcall(function()
            if Bridge == nil or type(Bridge.every) ~= "function" then return end
            if not Bridge.every(5) then return end
            B.tick()
        end)
    end)
end

return B
