require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

local Vars = {
    defs = {},
    order = {},
    written = setmetatable({}, { __mode = "k" }),
    events = setmetatable({}, { __mode = "k" }),
    refreshMs = 5000,
    maxWire = 12,
    maxWireLength = 320,
    metrics = { writes = 0, skips = 0, refreshes = 0, holds = 0, cleared = 0, received = 0,
        refused = 0, dryWrites = 0, expired = 0, captured = 0 },
}
ProjectALife.AnimVars = Vars

local SCOPES = { dyn = true, static = true, event = true }
local nameCache = nil

function Vars.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("anim4_core") == true
end

function Vars.dry()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("anim4_dry") == true
end

function Vars.nowMs()
    if type(getTimestampMs) == "function" then return tonumber(getTimestampMs()) or 0 end
    return 0
end

function Vars.define(name, def)
    if type(name) ~= "string" or string.find(name, "^ALife[A-Za-z0-9]+$") == nil or #name > 32 then return false end
    if type(def) ~= "table" or SCOPES[def.scope] ~= true then return false end
    if Vars.defs[name] ~= nil then return false end
    local row = { scope = def.scope, ttlMs = tonumber(def.ttlMs), default = def.default or "",
        bool = def.bool == true, range = def.range, pattern = def.pattern, maxLen = def.maxLen or 24 }
    if type(def.values) == "table" then
        row.values = {}
        for index = 1, #def.values do row.values[def.values[index]] = true end
    end
    if row.values == nil and row.range == nil and row.pattern == nil and row.bool ~= true then return false end
    if row.scope == "event" and (row.ttlMs == nil or row.ttlMs < 100) then return false end
    Vars.defs[name] = row
    Vars.order[#Vars.order + 1] = name
    nameCache = nil
    Vars.dynCache = nil
    return true
end

function Vars.names()
    if nameCache == nil then
        nameCache = {}
        for index = 1, #Vars.order do nameCache[index] = Vars.order[index] end
    end
    return nameCache
end

function Vars.valid(name, value)
    local def = Vars.defs[name]
    if def == nil then return nil end
    if def.bool == true then
        if value == true or value == "true" then return "true" end
        if value == false or value == "false" then return "false" end
        return nil
    end
    if type(value) == "number" then
        if value ~= value or value == math.huge or value == -math.huge then return nil end
        if def.range == nil then return nil end
        if value < def.range[1] or value > def.range[2] then return nil end
        local text = string.format("%.3f", value)
        text = string.gsub(text, "0+$", "")
        text = string.gsub(text, "%.$", "")
        return text
    end
    if type(value) ~= "string" or #value > def.maxLen then return nil end
    if def.values ~= nil then
        if def.values[value] == true then return value end
        return nil
    end
    if def.range ~= nil then
        local number = tonumber(value)
        if number == nil then return nil end
        return Vars.valid(name, number)
    end
    if def.pattern ~= nil and string.find(value, def.pattern) ~= nil then return value end
    return nil
end

function Vars.state(shell, create)
    local st = Vars.written[shell]
    if st == nil and create == true then
        st = { rev = 0, wire = nil, wireRev = -1, hold = {}, at = {}, dirty = 0 }
        Vars.written[shell] = st
    end
    return st
end

function Vars.write(shell, st, name, text, now)
    if type(shell.SetVariable) ~= "function" then return false end
    shell:SetVariable(name, text)
    st[name] = text
    st.at[name] = now
    Vars.metrics.writes = Vars.metrics.writes + 1
    return true
end

function Vars.set(shell, name, value, opts)
    if shell == nil then return false end
    local def = Vars.defs[name]
    if def == nil then return false end
    local on = Vars.on()
    local dry = on ~= true and Vars.dry()
    if on ~= true and dry ~= true then return false end
    local text = Vars.valid(name, value)
    if text == nil then
        Vars.metrics.refused = Vars.metrics.refused + 1
        return false
    end
    local now = type(opts) == "table" and opts.now or Vars.nowMs()
    local st = Vars.state(shell, true)
    local current = st[name]
    if current == text and now - (st.at[name] or 0) < Vars.refreshMs then
        Vars.metrics.skips = Vars.metrics.skips + 1
        return false
    end
    if dry then
        Vars.metrics.dryWrites = Vars.metrics.dryWrites + 1
        return false
    end
    if current == text then
        Vars.metrics.refreshes = Vars.metrics.refreshes + 1
    else
        st.rev = st.rev + 1
    end
    if not Vars.write(shell, st, name, text, now) then return false end
    if def.scope == "event" then
        local list = Vars.events[shell]
        if list == nil then
            list = {}
            Vars.events[shell] = list
        end
        list[name] = now + def.ttlMs
    end
    return true
end

function Vars.get(shell, name)
    local st = Vars.written[shell]
    return st ~= nil and st[name] or nil
end

function Vars.hold(shell, name, value, minMs, now)
    if shell == nil then return false end
    now = now or Vars.nowMs()
    local st = Vars.state(shell, true)
    local text = Vars.valid(name, value)
    if text == nil then return false end
    local current = st[name]
    local until_ = st.hold[name]
    if current ~= nil and current ~= text and until_ ~= nil and now < until_ then
        Vars.metrics.holds = Vars.metrics.holds + 1
        return false
    end
    if current ~= text then st.hold[name] = now + (tonumber(minMs) or 0) end
    return Vars.set(shell, name, text, { now = now })
end

function Vars.clearOne(shell, st, name, now, force)
    local def = Vars.defs[name]
    if def == nil or st[name] == nil then return false end
    local was = st[name]
    st[name] = nil
    st.at[name] = nil
    st.hold[name] = nil
    if was ~= def.default then st.rev = st.rev + 1 end
    if (force == true or Vars.on()) and type(shell.SetVariable) == "function" then
        shell:SetVariable(name, def.default)
    end
    Vars.metrics.cleared = Vars.metrics.cleared + 1
    return true
end

function Vars.dynNames()
    if Vars.dynCache == nil then
        Vars.dynCache = {}
        for index = 1, #Vars.order do
            if Vars.defs[Vars.order[index]].scope ~= "static" then Vars.dynCache[#Vars.dynCache + 1] = Vars.order[index] end
        end
    end
    return Vars.dynCache
end

function Vars.clear(shell, names, force)
    local st = Vars.written[shell]
    if st == nil then return 0 end
    local count = 0
    local list = names or Vars.order
    for index = 1, #list do
        if Vars.clearOne(shell, st, list[index], 0, force) then count = count + 1 end
    end
    local events = Vars.events[shell]
    if events ~= nil and names == nil then Vars.events[shell] = nil end
    return count
end

function Vars.sweep(now)
    now = now or Vars.nowMs()
    local count = 0
    for shell, list in pairs(Vars.events) do
        local st = Vars.written[shell]
        local live = 0
        for name, deadline in pairs(list) do
            if now >= deadline then
                list[name] = nil
                if st ~= nil then Vars.clearOne(shell, st, name, now) end
                count = count + 1
            else
                live = live + 1
            end
        end
        if live == 0 then Vars.events[shell] = nil end
    end
    Vars.metrics.expired = Vars.metrics.expired + count
    return count
end

function Vars.rev(shell)
    local st = Vars.written[shell]
    return st ~= nil and st.rev or 0
end

function Vars.capture(shell)
    local st = Vars.written[shell]
    if st == nil then return nil end
    if st.wireRev == st.rev then return st.wire end
    local parts, count = {}, 0
    for index = 1, #Vars.order do
        local name = Vars.order[index]
        local def = Vars.defs[name]
        local value = st[name]
        if def.scope ~= "static" and value ~= nil and value ~= def.default and count < Vars.maxWire then
            count = count + 1
            parts[count] = name .. "=" .. value
        end
    end
    st.wire = count > 0 and table.concat(parts, "|") or nil
    st.wireRev = st.rev
    Vars.metrics.captured = Vars.metrics.captured + 1
    return st.wire
end

Vars.scratch = {}

function Vars.parse(wire, out)
    if type(wire) ~= "string" or wire == "" or #wire > Vars.maxWireLength then return nil end
    local count = 0
    for name, value in string.gmatch(wire, "([A-Za-z0-9]+)=([^|]*)") do
        count = count + 1
        if count > Vars.maxWire then return nil end
        local def = Vars.defs[name]
        if def == nil or def.scope == "static" then return nil end
        local text = Vars.valid(name, value)
        if text == nil or out[name] ~= nil then return nil end
        out[name] = text
    end
    if count == 0 then return nil end
    return count
end

function Vars.validWire(wire)
    if wire == nil then return true end
    local scratch = {}
    return Vars.parse(wire, scratch) ~= nil
end

function Vars.receive(shell, wire)
    if shell == nil then return false end
    local st = Vars.written[shell]
    if wire == nil and st == nil then return false end
    local want = Vars.scratch
    for key in pairs(want) do want[key] = nil end
    if wire ~= nil and Vars.parse(wire, want) == nil then
        Vars.metrics.refused = Vars.metrics.refused + 1
        return false
    end
    st = Vars.state(shell, true)
    local now = Vars.nowMs()
    for index = 1, #Vars.order do
        local name = Vars.order[index]
        local def = Vars.defs[name]
        if def.scope ~= "static" then
            local text = want[name]
            if text ~= nil then
                if st[name] ~= text then
                    st.rev = st.rev + 1
                    Vars.write(shell, st, name, text, now)
                end
            elseif st[name] ~= nil then
                Vars.clearOne(shell, st, name, now, true)
            end
        end
    end
    Vars.metrics.received = Vars.metrics.received + 1
    return true
end

function Vars.qaLine()
    local m = Vars.metrics
    return "[ALIFE-QA] AnimVars: on=" .. tostring(Vars.on()) .. " dry=" .. tostring(Vars.dry())
        .. " names=" .. #Vars.order .. " writes=" .. m.writes .. " skips=" .. m.skips
        .. " refreshes=" .. m.refreshes .. " dryWrites=" .. m.dryWrites .. " holds=" .. m.holds
        .. " expired=" .. m.expired .. " received=" .. m.received .. " refused=" .. m.refused
end

local DEFS = {
    ALifeStyle = { scope = "static", values = { "1", "2", "3", "4", "5" } },
    ALifeGaitBase = { scope = "static", values = { "law", "mil", "crim", "civ", "survivor", "neutral" } },
    ALifeA4Gait = { scope = "static", bool = true },
    ALifeA4Mask = { scope = "static", bool = true },
    ALifeA4Root = { scope = "static", bool = true },
    ALifeGait = { scope = "dyn", values = { "law", "mil", "crim", "civ", "survivor", "neutral", "tired", "hurt", "scared", "exhausted" } },
    ALifeHurtPart = { scope = "dyn", values = { "arm", "gut", "leg", "head" } },
    ALifeHurtSide = { scope = "dyn", values = { "l", "r" } },
    ALifeHoldStyle = { scope = "dyn", values = { "canted", "lowready", "highready", "gangster", "relaxed", "tactical", "alert", "patient" } },
    ALifeCover = { scope = "dyn", values = { "low", "high", "fence", "corner" } },
    ALifeCoverSide = { scope = "dyn", values = { "over", "left", "right" } },
    ALifeCoverFire = { scope = "dyn", values = { "peek", "blind" } },
    ALifeLook = { scope = "dyn", pattern = "^[a-z_]+$" },
    ALifeLookX = { scope = "dyn", range = { -1, 1 }, default = "0" },
    ALifeLookY = { scope = "dyn", range = { -1, 1 }, default = "0" },
    ALifeSuppressed = { scope = "dyn", values = { "pinned", "ducked" } },
    ALifeDeathStyle = { scope = "dyn", pattern = "^[a-z_]+$" },
    ALifeSignal = { scope = "event", values = { "advance", "cease", "clear", "enemy", "halt", "hold", "regroup" }, ttlMs = 4000 },
    ALifeHitDir = { scope = "event", values = { "front", "back", "left", "right" }, ttlMs = 900 },
    ALifeHitPart = { scope = "event", values = { "head", "arm", "gut", "leg", "chest" }, ttlMs = 900 },
    ALifeHitSide = { scope = "event", values = { "l", "r" }, ttlMs = 900 },
    ALifeVault = { scope = "event", values = { "long", "short", "low", "window" }, ttlMs = 3000 },
    ALifeA4Hold = { scope = "static", bool = true },
    ALifeHoldVar = { scope = "event", values = { "a", "b", "c" }, ttlMs = 6000 },
    ALifeFiring = { scope = "event", bool = true, ttlMs = 300 },
    ALifeA4Tact = { scope = "static", bool = true },
    ALifeStrafeDir = { scope = "dyn", values = { "back", "left", "right" } },
    ALifeFireBeat = { scope = "event", values = { "a", "b" }, ttlMs = 400 },
    ALifeTalkIdle = { scope = "dyn", values = { "nervous", "holster" } },
    ALifeA4Trav = { scope = "static", bool = true },
    ALifeLand = { scope = "event", values = { "roll" }, ttlMs = 1500 },
    ALifeYield = { scope = "dyn", values = { "kneel", "walk" } },
}
local DEF_ORDER = { "ALifeStyle", "ALifeGaitBase", "ALifeA4Gait", "ALifeA4Mask", "ALifeA4Root", "ALifeGait",
    "ALifeHurtPart", "ALifeHurtSide", "ALifeHoldStyle", "ALifeCover", "ALifeCoverSide", "ALifeCoverFire",
    "ALifeLook", "ALifeLookX", "ALifeLookY", "ALifeSuppressed", "ALifeDeathStyle", "ALifeSignal", "ALifeHitDir", "ALifeHitPart", "ALifeHitSide", "ALifeVault",
    "ALifeA4Hold", "ALifeHoldVar", "ALifeFiring", "ALifeA4Tact", "ALifeStrafeDir", "ALifeFireBeat", "ALifeTalkIdle", "ALifeA4Trav", "ALifeLand", "ALifeYield" }
for index = 1, #DEF_ORDER do Vars.define(DEF_ORDER[index], DEFS[DEF_ORDER[index]]) end

return Vars
