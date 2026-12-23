BridgeAmbient = BridgeAmbient or {}

BridgeAmbient.SEC = 60


BridgeAmbient.ENABLED = 1



BridgeAmbient.ON = {
    WEATHER = 1,
    DARK    = 1,
    HELI    = 1,
    ALARM   = 1,
}





BridgeAmbient.CFG = {
    CHECK          = 600,
    GAP            = 12,
    NEAR           = 20,
    LIGHTNING_DIST = 30,
    COMBAT_HOLD    = 15,
    DANGER         = 12,
    RAIN_ON        = 0.05,
    RAIN_OFF       = 0.02,
    RAIN_HEAVY     = 0.7,
    SNOW_ON        = 0.05,
    SNOW_OFF       = 0.02,
    FOG            = 0.4,
    WIND           = 0.5,
    CLOUD          = 0.6,
    HELI_WINDOW_MS = 120000,
    HELI_EVERY     = 600,
    ALARM_NEAR     = 40,
    ALARM_COOLDOWN = 10 * 60 * BridgeAmbient.SEC,
}





BridgeAmbient.EVENTS = {
    EvRainStart      = { slot = "AmbRainStart",    cooldown = 5 * 60,  cat = "WEATHER" },
    EvRainHeavy      = { slot = "AmbRainHeavy",    cooldown = 10 * 60, cat = "WEATHER" },
    EvRainStop       = { slot = "AmbRainStop",     cooldown = 5 * 60,  cat = "WEATHER" },
    EvRainInside     = { slot = "AmbRainInside",   cooldown = 12 * 60, cat = "WEATHER" },
    EvSnowStart      = { slot = "AmbSnowStart",    cooldown = 12 * 60, cat = "WEATHER" },
    EvBlizzard       = { slot = "AmbBlizzard",     cooldown = 12 * 60, cat = "WEATHER" },
    EvBlizzardInside = { slot = "AmbBlizzardIn",   cooldown = 12 * 60, cat = "WEATHER" },
    EvStorm          = { slot = "AmbStorm",        cooldown = 10 * 60, cat = "WEATHER" },
    EvStormInside    = { slot = "AmbStormInside",  cooldown = 10 * 60, cat = "WEATHER" },
    EvLightning      = { slot = "AmbLightning",    cooldown = 3 * 60,  cat = "WEATHER" },
    EvFog            = { slot = "AmbFog",          cooldown = 12 * 60, cat = "WEATHER" },
    EvWindy          = { slot = "AmbWindy",        cooldown = 15 * 60, cat = "WEATHER" },
    EvNightFalls     = { slot = "AmbNightFalls",   cooldown = 20 * 60, cat = "DARK" },
    EvDawn           = { slot = "AmbDawn",         cooldown = 20 * 60, cat = "DARK" },
    EvDarkOutTorch   = { slot = "AmbDarkOutTorch", cooldown = 10 * 60, cat = "DARK" },
    EvNeedLightOut   = { slot = "AmbNeedLightOut", cooldown = 15 * 60, cat = "DARK" },
    EvDarkRoomTorch  = { slot = "AmbDarkRoomTorch", cooldown = 12 * 60, cat = "DARK" },
    EvNeedLightIn    = { slot = "AmbNeedLightIn",  cooldown = 15 * 60, cat = "DARK" },
    EvLightOn        = { slot = "AmbLightOn",      cooldown = 10 * 60, cat = "DARK" },
    EvNoPowerIn      = { slot = "AmbNoPowerIn",    cooldown = 30 * 60, cat = "DARK" },
    EvHeli           = { slot = "Heli", cooldown = 600, cat = "HELI", urgent = true },
    EvCarAlarm       = { slot = "CarAlarm", cooldown = 0, cat = "ALARM", urgent = true },
    EvBuildingAlarm  = { slot = "BuildingAlarm", cooldown = 0, cat = "ALARM", urgent = true },
}

BridgeAmbient.prev = nil
BridgeAmbient.lastAny = -99999
BridgeAmbient.fightingAt = -99999
BridgeAmbient.info = "none"

BridgeAmbient._heliNextAt = 0

local function log(text) if BridgeLog ~= nil and BridgeLog.on() then print("[BridgeAmbient] " .. tostring(text)) end end

function BridgeAmbient.on()
    return BridgeAmbient.ENABLED == 1
end



local function combatNow()
    local fighting = false
    pcall(function()
        fighting = BridgeFight ~= nil and (BridgeFight.state ~= "idle" or BridgeFight.target ~= nil)
    end)
    if fighting then BridgeAmbient.fightingAt = Bridge.time end
    if BridgeAmbient.CFG.COMBAT_HOLD <= 0 then return fighting end
    return fighting or (Bridge.time - BridgeAmbient.fightingAt < BridgeAmbient.CFG.COMBAT_HOLD * BridgeAmbient.SEC)
end


local function dangerNear(red, body)
    local dist = BridgeAmbient.CFG.DANGER
    if dist <= 0 then return false end
    if Bridge ~= nil and type(Bridge.speechGapActive) == "function" and Bridge.speechGapActive("foot") then
        return false
    end
    local near = false
    local frame = nil
    pcall(function() if BridgeScan ~= nil then frame = BridgeScan.frame(body, red) end end)
    if frame ~= nil then
        local entries = frame.entries or {}
        for i = 1, #entries do
            local e = entries[i]
            if e.alive and not e.comp and not e.harm and e.seenP
                and e.dp < dist and math.abs(e.zp) < 1 then
                near = true
                break
            end
        end
        return near
    end
    pcall(function()
        local rx, ry = red:getX(), red:getY()
        local list = nil
        if BridgeZS ~= nil then list = BridgeZS.near(rx, ry, dist + 0.01, { tag = "ambient.danger" }) end
        if list == nil then list = getCell():getZombieList() end
        local rz = red:getZ()
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            if z ~= nil and z ~= body then
                local dx, dy = z:getX() - rx, z:getY() - ry
                if dx * dx + dy * dy < dist * dist and math.abs(z:getZ() - rz) < 1
                    and z:isAlive() and not z:getVariableBoolean(Bridge.BODY_VAR) and not BridgeData.harmless(z) then
                    local seen = true
                    pcall(function() seen = red:CanSee(z) end)
                    if seen then near = true break end
                end
            end
        end
    end)
    return near
end


local function blocked(red, body)
    if not BridgeAmbient.on() then return true end
    if BridgeTask ~= nil and BridgeTask.idleChatBlocked ~= nil and BridgeTask.idleChatBlocked() then return true end
    if Bridge.mode == "rest" then return true end
    if Bridge.quiet ~= nil and Bridge.quiet() then return true end
    if red == nil then return true end
    if combatNow() then return true end
    local busy = false
    pcall(function() busy = BridgeHeal ~= nil and BridgeHeal.active end)
    pcall(function() busy = busy or (BridgeWash ~= nil and BridgeWash.busy ~= nil and BridgeWash.busy()) end)
    pcall(function() busy = busy or red:isAsleep() end)
    pcall(function() busy = busy or red:getVehicle() ~= nil end)
    if busy then return true end
    return dangerNear(red, body)
end

local function edge(v, hi, lo, was)
    if was then return v > lo end
    return v > hi
end

local function place(red)
    local sq = nil
    pcall(function() sq = red:getCurrentSquare() end)
    if sq == nil then return "out", false end
    local out = true
    pcall(function() out = sq:isOutside() end)
    if out then return "out", false end
    local room = nil
    pcall(function() room = sq:getRoom() end)
    if room ~= nil then return "in", true end
    return "sheltered", true
end

local function snapshot(red, body)
    local p = BridgeAmbient.prev
    local s = { place = "out", covered = false }
    s.place, s.covered = place(red)
    pcall(function()
        local c = getClimateManager()
        if c == nil then return end
        local rain = c:getPrecipitationIntensity()
        local snow = math.min(c:getSnowStrength(), 1)
        s.raining = edge(rain, BridgeAmbient.CFG.RAIN_ON, BridgeAmbient.CFG.RAIN_OFF, p and p.raining)
        s.snowing = edge(snow, BridgeAmbient.CFG.SNOW_ON, BridgeAmbient.CFG.SNOW_OFF, p and p.snowing)
        s.heavy = s.raining and rain > BridgeAmbient.CFG.RAIN_HEAVY
        s.foggy = edge(c:getFogIntensity(), BridgeAmbient.CFG.FOG, BridgeAmbient.CFG.FOG * 0.6, p and p.foggy)
        s.windy = edge(c:getWindPower(), BridgeAmbient.CFG.WIND, BridgeAmbient.CFG.WIND * 0.6, p and p.windy)
        s.cloudy = edge(c:getCloudIntensity(), BridgeAmbient.CFG.CLOUD, BridgeAmbient.CFG.CLOUD * 0.6, p and p.cloudy)
        local wp = nil
        pcall(function() wp = c:getWeatherPeriod() end)
        if wp ~= nil then
            local running, stage = false, -1
            pcall(function() running = wp:isRunning() end)
            pcall(function() if running then stage = wp:getCurrentStageID() end end)
            s.storm = running and stage == WeatherPeriod.STAGE_STORM
            s.blizzard = running and stage == WeatherPeriod.STAGE_BLIZZARD
        end
    end)
    local sq = nil
    pcall(function() sq = red:getCurrentSquare() end)
    if sq ~= nil then pcall(function() s.power = sq:haveElectricity() end) end
    s.torchOn = (math.min(1, red:getTorchStrength()) or 0) > BridgeTorchShared.CFG.TORCH
    local entry = nil
    if BridgeLight ~= nil and type(BridgeLight.at) == "function" then
        local ok, got = pcall(BridgeLight.at, body)
        if ok then entry = got end
    end
    if entry ~= nil then
        s.dark, s.inside = entry.dark == true, entry.inside ~= false
    else
        local dark, inside = nil, nil
        if BridgeTorch ~= nil and type(BridgeTorch.darkHere) == "function" then
            dark, inside = BridgeTorch.darkHere(body)
        end
        if dark == nil then
            local lvl = BridgeTorchShared.darkAt(body)
            local external, why = false, "none"
            if BridgeTorch ~= nil and type(BridgeTorch.externalLight) == "function" then
                local ok, e, w = pcall(BridgeTorch.externalLight, body, red)
                if ok then external, why = (e == true), (w or "none") end
            end
            dark = BridgeTorchShared.isDark(lvl, external, why)
            inside = (place(body) ~= "out")
        end
        s.dark, s.inside = dark, inside
    end
    pcall(function() s.night = getGameTime():isNight() end)
    pcall(function() s.car = red:getVehicle() ~= nil end)
    return s
end

local function say(event)
    local e = BridgeAmbient.EVENTS[event]
    if e == nil then return false end
    if e.cat ~= nil and BridgeAmbient.ON[e.cat] ~= 1 then return false end
    local kind = e.cat == "HELI" and "heli" or "ambient"
    local said = false
    local urgency = e.urgent and true or "soft"
    pcall(function() said = BridgeMoments.say(event, e.cooldown * BridgeAmbient.SEC, urgency, e.slot, kind) == true end)
    if said then
        BridgeAmbient.lastAny = Bridge.time
        BridgeAmbient.info = event
    end
    return said
end

local function fire(list)
    for i = 1, #list do
        if say(list[i]) then return true end
    end
    return false
end

local function heliOverhead(red)
    local seen = false
    if red == nil then return false end
    pcall(function()
        local events = red:getMusicIntensityEvents()
        if events == nil then return end
        local ev = events:findEventById("HelicopterOverhead")
        if ev == nil then return end
        seen = (tonumber(ev:getElapsedTime()) or 0) < BridgeAmbient.CFG.HELI_WINDOW_MS
    end)
    return seen == true
end

BridgeAmbient.heliOverhead = heliOverhead

local function nearPlayer(red, body)
    local near = false
    pcall(function()
        local dx, dy = red:getX() - body:getX(), red:getY() - body:getY()
        near = dx * dx + dy * dy <= BridgeAmbient.CFG.NEAR * BridgeAmbient.CFG.NEAR
            and math.abs(red:getZ() - body:getZ()) < 1
    end)
    return near
end

local function canSpeak(cat, red, body, near)
    if BridgeAmbient.ENABLED ~= 1 then return false end
    if BridgeAmbient.ON[cat] ~= 1 then return false end
    if red == nil or body == nil then return false end
    if not near then return false end
    if Bridge.mode == "rest" then return false end
    if BridgeFastForward ~= nil and BridgeFastForward.active() then return false end
    if Bridge ~= nil then
        if type(Bridge.speechContext) == "function" and Bridge.speechContext() == "car" then return false end
        if type(Bridge.speechInCombat) == "function" and Bridge.speechInCombat() then return false end
        if type(Bridge.speechGapActive) == "function" and Bridge.speechGapActive("foot") then return false end
    end
    local asleep = false
    pcall(function() asleep = red:isAsleep() == true end)
    return not asleep
end

local function heliCanSpeak(red, body, near)
    return canSpeak("HELI", red, body, near)
end

local function heliTick(red, body, near)
    if BridgeAmbient._heliNextAt == nil then BridgeAmbient._heliNextAt = 0 end
    local cool = BridgeMoments ~= nil and BridgeMoments.cool and (BridgeMoments.cool["Heli"] or 0) or 0
    if (Bridge.time or 0) < cool then return false end
    if (Bridge.time or 0) < BridgeAmbient._heliNextAt then return false end
    BridgeAmbient._heliNextAt = (Bridge.time or 0) + BridgeAmbient.CFG.HELI_EVERY
    if not heliCanSpeak(red, body, near) then return false end
    if not heliOverhead(red) then return false end
    if say("EvHeli") then
        BridgeAmbient._heliNextAt = BridgeMoments.cool["Heli"] or ((Bridge.time or 0) + BridgeAmbient.CFG.HELI_EVERY)
        log("heli EvHeli")
        return true
    end
    return false
end

local function weatherReadyAt()
    local at = math.huge
    if BridgeMoments == nil or BridgeMoments.cool == nil then return 0 end
    for _, e in pairs(BridgeAmbient.EVENTS) do
        if e.cat ~= "HELI" and (e.cat == nil or BridgeAmbient.ON[e.cat] == 1) then
            local t = BridgeMoments.cool[e.slot] or 0
            if t < at then at = t end
        end
    end
    return at
end

function BridgeAmbient.update(body)
    if body == nil then return end
    if not BridgeAmbient.on() then return end
    if not Bridge.every(BridgeAmbient.CFG.CHECK) then return end
    if not Bridge.alive() then return end
    local red = BridgeData.owner()
    if red == nil then return end
    local asleep = false
    pcall(function() asleep = red:isAsleep() == true end)
    if Bridge.mode == "rest"
        or (BridgeFastForward ~= nil and BridgeFastForward.active())
        or asleep then
        BridgeAmbient.prev = nil
        return
    end

    if Bridge.quiet ~= nil and Bridge.quiet() then
        BridgeAmbient.prev = nil
        return
    end

    local near = nearPlayer(red, body)

    heliTick(red, body, near)

    local s = snapshot(red, body)
    local p = BridgeAmbient.prev
    BridgeAmbient.prev = s
    if p == nil then return end
    if (Bridge.time or 0) < weatherReadyAt() then return end

    if blocked(red, body) then return end
    if not near then return end

    local inside = s.inside
    local covered = s.covered
    local list = {}



    local herLight = false
    pcall(function()
        if BridgeTorchShared ~= nil and type(BridgeTorchShared.findTorch) == "function" then
            herLight = BridgeTorchShared.findTorch(body) ~= nil
        end
    end)

    if s.blizzard and not (p.blizzard) then list[#list + 1] = covered and "EvBlizzardInside" or "EvBlizzard" end
    if s.storm and not (p.storm) then list[#list + 1] = covered and "EvStormInside" or "EvStorm" end
    if s.raining and not (p.raining) then list[#list + 1] = covered and "EvRainInside" or "EvRainStart" end
    if s.raining and s.heavy and not (p.heavy) then list[#list + 1] = "EvRainHeavy" end
    if not s.raining and p.raining then list[#list + 1] = "EvRainStop" end
    if s.snowing and not (p.snowing) then list[#list + 1] = "EvSnowStart" end
    if s.foggy and not (p.foggy) and not covered then list[#list + 1] = "EvFog" end
    if s.windy and not (p.windy) then list[#list + 1] = "EvWindy" end

    if s.night and not (p.night) then list[#list + 1] = "EvNightFalls" end
    if not s.night and p.night then list[#list + 1] = "EvDawn" end
    if s.torchOn and not (p.torchOn) and p.dark then list[#list + 1] = "EvLightOn" end
    if s.dark and not (p.dark) then
        if s.torchOn or herLight then


            list[#list + 1] = inside and "EvDarkRoomTorch" or "EvDarkOutTorch"
        else
            list[#list + 1] = inside and "EvNeedLightIn" or "EvNeedLightOut"
        end
    end
    if inside and s.night and s.power == false and p.power ~= false then list[#list + 1] = "EvNoPowerIn" end

    if fire(list) then log(BridgeAmbient.info .. " (" .. tostring(s.place) .. ")") end
end

Events.OnThunderEvent.Add(function(x, y, strike, light, rumble)
    if not light then return end
    if not Bridge.alive() then return end
    local red = BridgeData.owner()
    local body = Bridge.body
    if red == nil or body == nil then return end
    if blocked(red, body) then return end
    local dx, dy = x - red:getX(), y - red:getY()
    if dx * dx + dy * dy > BridgeAmbient.CFG.LIGHTNING_DIST * BridgeAmbient.CFG.LIGHTNING_DIST then return end
    local bx, by = x - body:getX(), y - body:getY()
    if bx * bx + by * by > BridgeAmbient.CFG.NEAR * BridgeAmbient.CFG.NEAR then return end
    say("EvLightning")
end)

function BridgeAmbient.heliReset()
    BridgeAmbient._heliNextAt = 0
end

if not BridgeAmbient._heliHooked then
    BridgeAmbient._heliHooked = true
    Events.OnGameStart.Add(function() pcall(BridgeAmbient.heliReset) end)
end

local function isA(obj, cls)
    if type(instanceof) ~= "function" then return false end
    local ok, yes = pcall(instanceof, obj, cls)
    return ok and yes == true
end

local function alarmKind(radius, volume, source)
    if radius == 150 and volume == 150 then return "car" end
    if radius == 600 and volume == 600 and source ~= nil
            and not isA(source, "IsoMovingObject")
            and not isA(source, "IsoGameCharacter") then
        return "building"
    end
    return nil
end

BridgeAmbient.alarmSeen = BridgeAmbient.alarmSeen or {}

local function alarmKey(kind, x, y)
    return kind .. ":" .. math.floor(x / 8) .. "," .. math.floor(y / 8)
end

local function onWorldSoundAlarm(x, y, z, radius, volume, source)
    if Bridge == nil or not Bridge.alive() then return end
    if not BridgeAmbient.on() or BridgeAmbient.ON.ALARM ~= 1 then return end
    local kind = alarmKind(radius, volume, source)
    if kind == nil then return end
    local red = BridgeData.owner()
    local body = Bridge.body
    if red == nil or body == nil then return end
    local dx, dy = x - body:getX(), y - body:getY()
    if dx * dx + dy * dy > BridgeAmbient.CFG.ALARM_NEAR * BridgeAmbient.CFG.ALARM_NEAR then return end
    if math.abs(z - body:getZ()) >= 1 then return end
    if not canSpeak("ALARM", red, body, nearPlayer(red, body)) then return end
    local now = Bridge.time
    for key, at in pairs(BridgeAmbient.alarmSeen) do
        if at <= now then BridgeAmbient.alarmSeen[key] = nil end
    end
    local key = alarmKey(kind, x, y)
    if BridgeAmbient.alarmSeen[key] ~= nil then return end
    local event = kind == "car" and "EvCarAlarm" or "EvBuildingAlarm"
    if say(event) then
        BridgeAmbient.alarmSeen[key] = now + BridgeAmbient.CFG.ALARM_COOLDOWN
        log("alarm " .. kind .. " at " .. tostring(x) .. "," .. tostring(y))
    end
end

if not BridgeAmbient._alarmHooked then
    BridgeAmbient._alarmHooked = true
    Events.OnWorldSound.Add(onWorldSoundAlarm)
end

log("loaded")
