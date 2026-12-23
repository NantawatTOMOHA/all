BridgeDayLog = BridgeDayLog or {}

local function dayNow()
    local d = 0
    pcall(function() d = getGameTime():getDay() end)
    d = tonumber(d)
    if d == nil or d ~= d then d = 0 end
    return math.floor(d)
end

local function dayRecord(day)
    local days = BridgeData.daysOf(Bridge.store)
    local key = tostring(day)
    local rec = days[key]
    if type(rec) ~= "table" then
        rec = { jobs = {}, kills = 0, loot = 0, deposit = 0, places = 0, home = 0, sleep = 0, care = 0, gifts = 0 }
        days[key] = rec
        local n = 0
        for _ in pairs(days) do n = n + 1 end
        while n > BridgeData.DAY_MAX do
            local oldestKey, oldestDay = nil, nil
            for k in pairs(days) do
                local d = tonumber(k) or 0
                if oldestDay == nil or d < oldestDay then oldestKey, oldestDay = k, d end
            end
            if oldestKey == nil or oldestKey == key then break end
            days[oldestKey] = nil
            n = n - 1
        end
    end
    if type(rec.jobs) ~= "table" then rec.jobs = {} end
    return rec
end

function BridgeDayLog.count(kind, text)
    if Bridge == nil or Bridge.store == nil then return end
    local day = dayNow()
    if Bridge.dayKey == nil then Bridge.dayKey = day end
    local rec = dayRecord(day)
    Bridge.dayAcc = rec
    local s = tostring(text or "")
    if kind == "job_end" or kind == "chore_end" then
        local name = string.match(s, "^([%w_]+)") or kind
        local done = tonumber(string.match(s, "done (%d+)")) or 0
        local fail = tonumber(string.match(s, "fail (%d+)")) or 0
        local n = done + fail
        if n <= 0 then n = 1 end
        rec.jobs[name] = (tonumber(rec.jobs[name]) or 0) + n
    elseif kind == "loot" then
        local n = tonumber(string.match(s, "(%d+) items")) or 1
        rec.loot = rec.loot + n
    elseif kind == "deposit" then
        local n = tonumber(string.match(s, "(%d+) items")) or 1
        rec.deposit = rec.deposit + n
    elseif kind == "fight_end" then
        local n = tonumber(string.match(s, "kills (%d+)")) or 0
        rec.kills = rec.kills + n
    elseif kind == "kills" then
        local n = tonumber(s) or 0
        if n > rec.kills then rec.kills = n end
    elseif kind == "place" or kind == "city" then
        rec.places = rec.places + 1
    elseif kind == "home" or kind == "home_set" then
        rec.home = rec.home + 1
    elseif kind == "sleep" then
        rec.sleep = rec.sleep + 1
    elseif kind == "heal" or kind == "meet" then
        rec.care = rec.care + 1
    elseif kind == "gift" then
        rec.care = rec.care + 1
        rec.gifts = rec.gifts + 1
    end
end

function BridgeDayLog.summary(key)
    if Bridge == nil or Bridge.store == nil then return "Day " .. tostring(key) .. ": quiet" end
    local days = BridgeData.daysOf(Bridge.store)
    local rec = days[key]
    if type(rec) ~= "table" then return "Day " .. tostring(key) .. ": quiet" end
    local parts = {}
    local jobN = 0
    local names = {}
    local jobs = type(rec.jobs) == "table" and rec.jobs or {}
    for kind, n in pairs(jobs) do
        jobN = jobN + (tonumber(n) or 0)
        names[#names + 1] = tostring(kind)
    end
    table.sort(names)
    if jobN > 0 then parts[#parts + 1] = "jobs " .. tostring(jobN) .. " (" .. table.concat(names, ",") .. ")" end
    if (tonumber(rec.kills) or 0) > 0 then parts[#parts + 1] = "kills " .. tostring(rec.kills) end
    if (tonumber(rec.loot) or 0) > 0 then parts[#parts + 1] = "loot " .. tostring(rec.loot) end
    if (tonumber(rec.deposit) or 0) > 0 then parts[#parts + 1] = "stored " .. tostring(rec.deposit) end
    if (tonumber(rec.places) or 0) > 0 then parts[#parts + 1] = "places " .. tostring(rec.places) end
    if (tonumber(rec.home) or 0) > 0 then parts[#parts + 1] = "home" end
    if (tonumber(rec.sleep) or 0) > 0 then parts[#parts + 1] = "slept" end
    if (tonumber(rec.care) or 0) > 0 then parts[#parts + 1] = "care " .. tostring(rec.care) end
    if (tonumber(rec.gifts) or 0) > 0 then parts[#parts + 1] = "gifts " .. tostring(rec.gifts) end
    if #parts == 0 then parts[#parts + 1] = "quiet" end
    return "Day " .. tostring(key) .. ": " .. table.concat(parts, ", ")
end

function BridgeDayLog.init(store)
    if type(store) ~= "table" then return end
    BridgeData.daysOf(store)
    BridgeData.jobsOf(store)
    BridgeData.firstsOf(store)
end

function BridgeDayLog.rollover()
    if Bridge == nil or Bridge.store == nil then return end
    local day = dayNow()
    if Bridge.dayKey == nil then
        Bridge.dayKey = day
        return
    end
    if day == Bridge.dayKey then return end
    local oldKey = tostring(Bridge.dayKey)
    Bridge.dayKey = day
    Bridge.dayAcc = nil
    Bridge.noteEvent("day_summary", BridgeDayLog.summary(oldKey))
    if Bridge.mp then
        pcall(function()
            sendClientCommand(BridgeData.owner(), "Bridge", "state", { days = BridgeData.cleanDays(Bridge.store.days) })
        end)
    end
end
