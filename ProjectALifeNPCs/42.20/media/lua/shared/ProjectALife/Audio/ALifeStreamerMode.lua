require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

local Streamer = { modeKey = "streamerMode", askKey = "streamerAsk", metrics = { blocked = 0, set = 0 } }
ProjectALife.StreamerMode = Streamer

Streamer.tracks = {
    ALifeHeli_FlybyMusic1 = { class = "copyrighted", gate = true },
    ALifeHeli_FlybyMusic2 = { class = "copyrighted", gate = true },
    ALifeHeli_FlybyMusic3 = { class = "copyrighted", gate = true },
    ALifeHeli_FlybyMusic4 = { class = "copyrighted", gate = true },
    ALifeHeli_FlybyMusic5 = { class = "copyrighted", gate = true },
    ALifeHeli_FlybyMusic6 = { class = "copyrighted", gate = true },
    ALifeEndingMusic = { class = "unverified", gate = true },
    ALifeEndingMusicRide = { class = "unverified", gate = true },
}

function Streamer.rowOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("streamer_mode") == true
end

function Streamer.prefs()
    local prefs = ProjectALife.UI2Prefs
    if type(prefs) ~= "table" or type(prefs.get) ~= "function" then return nil end
    return prefs
end

function Streamer.on()
    if not Streamer.rowOn() then return false end
    local prefs = Streamer.prefs()
    return prefs ~= nil and prefs.get(Streamer.modeKey) == "on"
end

function Streamer.gated(name)
    local entry = type(name) == "string" and Streamer.tracks[name] or nil
    return entry ~= nil and entry.gate == true
end

function Streamer.blocks(name)
    if not Streamer.gated(name) or not Streamer.on() then return false end
    Streamer.metrics.blocked = Streamer.metrics.blocked + 1
    return true
end

function Streamer.resolve(name)
    if not Streamer.blocks(name) then return name end
    local alt = Streamer.tracks[name].alt
    if alt ~= nil and not Streamer.gated(alt) then return alt end
    return nil
end

function Streamer.write(key, value)
    local prefs = Streamer.prefs()
    if prefs == nil or type(prefs.row) ~= "function" or type(prefs.save) ~= "function" then return false end
    local row = prefs.row(key)
    if row == nil then return false end
    local allowed = false
    for _, v in ipairs(row.values) do if v == value then allowed = true end end
    if not allowed then return false end
    if type(prefs.load) == "function" then prefs.load() end
    prefs.values[key] = value
    prefs.save()
    return true
end

function Streamer.setOn(on)
    if not Streamer.write(Streamer.modeKey, on == true and "on" or "off") then return false end
    Streamer.metrics.set = Streamer.metrics.set + 1
    return true
end

function Streamer.answered()
    local prefs = Streamer.prefs()
    return prefs ~= nil and prefs.get(Streamer.askKey) == "answered"
end

function Streamer.markAnswered()
    return Streamer.write(Streamer.askKey, "answered")
end

function Streamer.qaLine()
    return string.format("[ALIFE-QA] StreamerMode row=%s on=%s answered=%s blocked=%d",
        tostring(Streamer.rowOn()), tostring(Streamer.on()), tostring(Streamer.answered()), Streamer.metrics.blocked)
end

return Streamer
