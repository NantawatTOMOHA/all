require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Radio/ALifeRadio3"
require "ProjectALife/Radio/ALifeRadioRules"
require "ProjectALife/Radio/ALifeRadioChatter"
require "ProjectALife/Radio/ALifeRadioDirector"

ProjectALife = ProjectALife or {}

local Live = {
    memory = {},
    metrics = { checks = 0, aired = 0, busy = 0, unheard = 0, quiet = 0, tips = 0, bands = 0, nothing = 0, lastPick = "none" },
}
ProjectALife.RadioLive = Live

function Live.on(name) return ProjectALife.Radio3.on(name) end

function Live.reset()
    Live.memory = {}
    Live.metrics = { checks = 0, aired = 0, busy = 0, unheard = 0, quiet = 0, tips = 0, bands = 0, nothing = 0, lastPick = "none" }
end

function Live.mem(key, hours)
    local mem = Live.memory[key]
    if mem == nil then
        mem = { nextCheck = hours + 0.05, recent = {}, caps = "none", chatterAt = nil, bandFreq = nil }
        Live.memory[key] = mem
    end
    return mem
end

function Live.span(api)
    local n = ProjectALife.Radio3.numbers
    local low, high = n.chatterMinMinutes, n.chatterMaxMinutes
    return (low + api.random() * (high - low)) / 60
end

function Live.band(api, entry, mem)
    local freq = api.frequency()
    if mem.bandFreq == freq or type(api.band) ~= "function" then return false end
    if api.band(entry, { freq = freq }) ~= true then return false end
    mem.bandFreq = freq
    Live.metrics.bands = Live.metrics.bands + 1
    return true
end

function Live.tip(api, entry, caps, hours)
    local director = ProjectALife.RadioDirector
    local n = ProjectALife.Radio3.numbers
    local row = director.playerRow(entry.key)
    if type(api.card) ~= "function" or hours < 1 then return false end
    if hours - (tonumber(row.hintAt) or -1000) < 2 then return false end
    local reason
    if caps.receive == true and caps.retune ~= true then return false end
    if caps.reason == "no_radio" or caps.reason == "out_of_range" or caps.reason == "not_set" or caps.reason == "television" then
        if (tonumber(row.noRadioTips) or 0) >= n.tipMax then return false end
        if hours - (tonumber(row.noRadioAt) or -1000) < n.tipCooldownHours then return false end
        row.noRadioTips, row.noRadioAt = (tonumber(row.noRadioTips) or 0) + 1, hours
        reason = "tip_noradio"
    else
        if row.bandTip == true then return false end
        row.bandTip = true
        reason = "tip_band"
    end
    Live.metrics.tips = Live.metrics.tips + 1
    api.card(entry, { id = "tip", kind = "hint", reason = reason, freq = api.frequency() })
    return true
end

function Live.clock(api)
    if type(api.clock) == "function" then return api.clock() end
    return 12, "clear"
end

function Live.render(row)
    local rules = ProjectALife.RadioRules
    local out = {}
    for index, line in ipairs(row.lines) do
        out[index] = { name = rules.text(line.name), text = rules.text(line.text), color = line.color }
    end
    return out
end

function Live.chatter(api, entry, caps, hours, mem)
    if type(api.airIdle) ~= "function" then return false end
    local hour, weather = Live.clock(api)
    local row = ProjectALife.RadioChatter.pick({ day = math.floor(hours / 24), hour = hour, weather = weather }, api.random(), mem.recent)
    if row == nil then
        Live.metrics.nothing = Live.metrics.nothing + 1
        return false
    end
    local fake = { id = "chatter_" .. row.id, def = { cast = {} } }
    if api.airIdle(fake, Live.render(row)) ~= true then
        Live.metrics.busy = Live.metrics.busy + 1
        return false
    end
    mem.recent[#mem.recent + 1] = row.id
    while #mem.recent > ProjectALife.Radio3.numbers.chatterRecent do table.remove(mem.recent, 1) end
    Live.metrics.aired = Live.metrics.aired + 1
    Live.metrics.lastPick = row.id
    mem.chatterAt = hours
    return true
end

function Live.check(entry, hours, now, mem)
    local director = ProjectALife.RadioDirector
    local api = director.api()
    local rules = ProjectALife.RadioRules
    local n = ProjectALife.Radio3.numbers
    Live.metrics.checks = Live.metrics.checks + 1
    mem.nextCheck = hours + n.chatterRetryMinutes / 60
    local ending = ProjectALife.EndingDirector
    if ending ~= nil and ending.quiet() then
        Live.metrics.quiet = Live.metrics.quiet + 1
        return false
    end
    if Live.on("radio3_preset") then Live.band(api, entry, mem) end
    local caps = rules.best(api.deviceFacts(entry.player), director.frequency())
    mem.caps = caps.reason .. (caps.retune and "+retune" or "")
    mem.receive = caps.receive == true
    if Live.on("radio3_tips") then Live.tip(api, entry, caps, hours) end
    if not Live.on("radio3_chatter") or director.live[entry.key] ~= nil then return false end
    if caps.receive ~= true or caps.retune == true then
        Live.metrics.unheard = Live.metrics.unheard + 1
        return false
    end
    if Live.chatter(api, entry, caps, hours, mem) then mem.nextCheck = hours + Live.span(api) end
    return true
end

function Live.step(entry, hours, now)
    if not Live.on("radio3_chatter") and not Live.on("radio3_tips") and not Live.on("radio3_preset") then return false end
    local mem = Live.mem(entry.key, hours)
    if hours < mem.nextCheck then return false end
    return Live.check(entry, hours, now, mem)
end

function Live.whenText(hours, at)
    if at == nil then return "never" end
    local delta = at - hours
    return string.format("%s%.1fh (day %.1f)", delta >= 0 and "in " or "", delta >= 0 and delta or -delta, at / 24) .. (delta < 0 and " ago" or "")
end

function Live.statusText(entry)
    local director = ProjectALife.RadioDirector
    local api = director.api()
    local hours = api.hours()
    local row = director.playerRow(entry.key)
    local mem = Live.mem(entry.key, hours)
    local rules = ProjectALife.RadioRules
    local caps = rules.best(api.deviceFacts(entry.player), director.frequency())
    local parts = {}
    parts[#parts + 1] = "band " .. ProjectALife.Radio3.mhz(director.frequency()) .. " MHz"
    parts[#parts + 1] = "now day " .. string.format("%.1f", hours / 24)
    parts[#parts + 1] = "next call " .. Live.whenText(hours, tonumber(row.nextDue))
    parts[#parts + 1] = "last roll " .. (row.lastAt ~= nil and (Live.whenText(hours, tonumber(row.lastAt)) .. " " .. tostring(row.lastWhy)) or "none yet")
    parts[#parts + 1] = "your radio: " .. (caps.receive and "hears" or "does not hear") .. " (" .. tostring(caps.reason)
        .. (caps.retune and ", would be retuned" or "") .. (caps.where ~= nil and (", " .. tostring(caps.where)) or "") .. ")"
    parts[#parts + 1] = "live " .. (director.live[entry.key] ~= nil and director.live[entry.key].id or "none")
    parts[#parts + 1] = "chatter " .. (mem.chatterAt ~= nil and Live.whenText(hours, mem.chatterAt) or "none yet") .. " next " .. Live.whenText(hours, mem.nextCheck)
    return table.concat(parts, ", ")
end

function Live.qaText()
    local m = Live.metrics
    return " Live{checks=" .. tostring(m.checks) .. " chatter=" .. tostring(m.aired) .. " busy=" .. tostring(m.busy) .. " unheard=" .. tostring(m.unheard)
        .. " quiet=" .. tostring(m.quiet) .. " tips=" .. tostring(m.tips) .. " bands=" .. tostring(m.bands) .. " last=" .. tostring(m.lastPick) .. "}"
end

function Live.chatterNow(player)
    local director = ProjectALife.RadioDirector
    local api = director.api()
    local entry = api.entryFor(player)
    if entry == nil then return false, "no_player" end
    local hours = api.hours()
    local mem = Live.mem(entry.key, hours)
    local caps = ProjectALife.RadioRules.best(api.deviceFacts(entry.player), director.frequency())
    if Live.chatter(api, entry, caps, hours, mem) then return true, Live.metrics.lastPick end
    return false, "channel_busy_or_no_line"
end

return Live
