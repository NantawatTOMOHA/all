-- v0.1 #4: permanent outposts.
-- A-Life expires every outpost after its preset lifetime (2-30 game days),
-- deleting the garrison and props. Once a site has been manned we push
-- maxLifeHours out of reach, so it only falls through A-Life's own
-- garrison_dead rule: as its garrison lands (A-Life's "outpost_garrisoned"
-- event), and at the sweep for sites manned before we looked. A site still
-- waiting to be built or manned keeps
-- A-Life's lifetime: one nobody comes back to expires and gives its slots
-- back (0.4.6 made every site permanent as it was created, so a stale proposal
-- held one of A-Life's site slots, its city's and an outdoor one for good).
-- Scripted "fixedSite" presets (e.g. the bridge checkpoint) keep their
-- lifetime, since A-Life's clampLife would fight us over them anyway, and a
-- player base's hidden site is Residents' own.

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local Outposts = { PERMANENT_HOURS = 24 * 365 * 50, DEFAULT_LIFE_HOURS = 120, BASE_PRESET = "jimmy_player_base",
    metrics = { extended = 0, handedBack = 0 } }
J.Outposts = Outposts

local function enabled()
    return J.enabled("outposts")
end

local function presetOf(presetId)
    local presets = ProjectALife.OutpostPresets
    if presets == nil or type(presets.get) ~= "function" then return nil end
    local ok, preset = pcall(presets.get, presetId)
    return ok and type(preset) == "table" and preset or nil
end

local function fixedPreset(presetId)
    local preset = presetOf(presetId)
    return preset ~= nil and preset.fixedSite == true
end

-- Has its garrison ever landed? Garrisoned now, or seen garrisoned by an earlier sweep (jimmyManned), or A-Life's own
-- mark: it sets nextSquadHour when the last wave of a garrison lands and never clears it (OutpostDirector.garrison),
-- which tells for sites saved before we kept our mark. Not garrisonCount: Homes and A-Life's admin placing set that as
-- the site is made. A manned site that is "built" again (Homes' newcomers waiting for their wave, or a garrison a
-- restart didn't bring back) still counts.
function Outposts.manned(site)
    return site.state == "garrisoned" or site.jimmyManned == true or site.nextSquadHour ~= nil
end

-- A-Life's own lifetime for a site we made permanent: the one we saved, else the longest its type gets (A-Life rolls
-- between the preset's lifetime.minHours and maxHours). 0.4.6 saved none for the sites it made permanent as they were
-- created: Registry.create copies a fixed list of fields, so the one our wrap added was dropped.
function Outposts.ownLife(site)
    local saved = tonumber(site.jimmyOriginalMaxLifeHours)
    if saved ~= nil and saved < Outposts.PERMANENT_HOURS then return saved end
    local preset = presetOf(site.presetId)
    local lifetime = preset ~= nil and type(preset.lifetime) == "table" and preset.lifetime or nil
    return lifetime ~= nil and (tonumber(lifetime.maxHours) or tonumber(lifetime.minHours)) or Outposts.DEFAULT_LIFE_HOURS
end

-- A site Outposts may touch: live, not a fixed site, not a player base's hidden one.
local function ours(site)
    return type(site) == "table" and site.state ~= "expired" and site.presetId ~= Outposts.BASE_PRESET
        and not fixedPreset(site.presetId)
end

-- Make a manned site permanent, and mark it. True when its lifetime was extended now (the mark alone doesn't count).
local function keep(registry, site)
    local P = Outposts.PERMANENT_HOURS
    local life = tonumber(site.maxLifeHours) or 0
    if life >= P and site.jimmyManned == true then return false end
    local updated = registry.update(site.id, site.revision, function(s)
        if (tonumber(s.maxLifeHours) or 0) < P then
            s.jimmyOriginalMaxLifeHours = s.jimmyOriginalMaxLifeHours or s.maxLifeHours
            s.maxLifeHours = P
        end
        s.jimmyManned = true
    end)
    if updated == nil or life >= P then return false end
    J.log(string.format("outpost %s (%s) is manned: made permanent", tostring(site.id), tostring(site.presetId)))
    return true
end

-- Make every live, non-fixed site that has been manned permanent; one that hasn't, and was saved permanent by 0.4.6
-- or earlier, gets A-Life's lifetime back (once: after that it is below PERMANENT_HOURS). Safe to call repeatedly.
function Outposts.sweep()
    if not enabled() or not J.isAuthority() then return 0 end
    local registry = ProjectALife.OutpostRegistry
    if registry == nil or type(registry.list) ~= "function" or type(registry.update) ~= "function" then return 0 end
    local ok, sites = pcall(registry.list)
    if not ok or type(sites) ~= "table" then return 0 end
    local changed, handedBack = 0, 0
    for _, site in ipairs(sites) do
        if ours(site) then
            if Outposts.manned(site) then
                if keep(registry, site) then changed = changed + 1 end
            elseif (tonumber(site.maxLifeHours) or 0) >= Outposts.PERMANENT_HOURS then
                local own = Outposts.ownLife(site)
                if registry.update(site.id, site.revision, function(s) s.maxLifeHours = own end) ~= nil then
                    handedBack = handedBack + 1
                    J.log(string.format("outpost %s (%s, %s) was never manned: A-Life's lifetime again (%d h from when it was proposed)",
                        tostring(site.id), tostring(site.presetId), tostring(site.factionId), math.floor(own)))
                end
            end
        end
    end
    Outposts.metrics.extended = Outposts.metrics.extended + changed
    Outposts.metrics.handedBack = Outposts.metrics.handedBack + handedBack
    return changed, handedBack
end

-- A garrison's last wave has just landed (A-Life's "outpost_garrisoned"): make the site permanent now. Waiting for the
-- sweep left it on A-Life's lifetime for up to 10 game minutes, and A-Life tests that on every Director tick (about
-- 1.5 s): a site manned in the last minutes of its lifetime was expired, fresh garrison and all, before the sweep came.
function Outposts.garrisoned(siteId)
    if not enabled() or not J.isAuthority() then return false end
    local registry = ProjectALife.OutpostRegistry
    if registry == nil or type(registry.read) ~= "function" or type(registry.update) ~= "function" then return false end
    local site = registry.read(siteId)
    if not ours(site) or not Outposts.manned(site) or not keep(registry, site) then return false end
    Outposts.metrics.extended = Outposts.metrics.extended + 1
    return true
end

-- The readout: what A-Life's Director did with outposts this session, from its own events (read only). Proposals it
-- refused say only why (Director.tick has no site or player by then), so a refusal keeps its reason and when.
local R = { EVENTS = { outpost_proposed = "proposed", outpost_propose_refused = "refused", outpost_building = "building",
    outpost_built = "built", outpost_garrisoned = "garrisoned", outpost_expired = "expired" },
    ORDER = { "proposed", "refused", "building", "built", "garrisoned", "expired" },
    KEEP_REFUSALS = 5, LOG_EVERY_HOURS = 0.5 }
Outposts.readout = R

function R.reset()
    R.counts, R.refusedBy, R.expiredBy, R.refusals, R.changed, R.lastCheck = {}, {}, {}, {}, false, nil
end
R.reset()

local function bump(t, key) t[key] = (t[key] or 0) + 1 end

function R.count(category, fields)
    local kind = R.EVENTS[category]
    if kind == nil then return false end
    bump(R.counts, kind)
    local reason = type(fields) == "table" and fields.reason ~= nil and tostring(fields.reason) or "unknown"
    if kind == "refused" then
        bump(R.refusedBy, reason)
        table.insert(R.refusals, { reason = reason, hours = J.worldHours() })
        while #R.refusals > R.KEEP_REFUSALS do table.remove(R.refusals, 1) end
    elseif kind == "expired" then
        bump(R.expiredBy, reason)
    end
    R.changed = true
    return true
end

-- "a=2 b=1", by count then name (a pass per count, so Kahlua's unstable sort can't swap equal ones).
function R.byReason(t)
    local names = {}
    for name in pairs(t) do names[#names + 1] = name end
    table.sort(names)
    local out, top = {}, 0
    for _, name in ipairs(names) do if t[name] > top then top = t[name] end end
    for n = top, 1, -1 do
        for _, name in ipairs(names) do if t[name] == n then out[#out + 1] = name .. "=" .. n end end
    end
    return table.concat(out, " ")
end

function R.summary()
    local parts = {}
    for _, kind in ipairs(R.ORDER) do parts[#parts + 1] = kind .. "=" .. (R.counts[kind] or 0) end
    local text = "outposts this session: " .. table.concat(parts, " ")
    local refused, expired = R.byReason(R.refusedBy), R.byReason(R.expiredBy)
    if refused ~= "" then text = text .. " | refused: " .. refused end
    if expired ~= "" then text = text .. " | expired: " .. expired end
    return text
end

-- Every 30 game minutes, one log line if anything was counted since the last one.
function R.tick(hours)
    if R.lastCheck == nil or hours < R.lastCheck then R.lastCheck = hours return false end
    if hours - R.lastCheck < R.LOG_EVERY_HOURS then return false end
    R.lastCheck = hours
    if not R.changed then return false end
    R.changed = false
    J.log(R.summary())
    return true
end

function R.lines()
    local c, lines = R.counts, {}
    lines[1] = J.t("IGUI_ALJ_Outposts_Readout", tostring(c.proposed or 0), tostring(c.refused or 0), tostring(c.building or 0),
        tostring(c.built or 0), tostring(c.garrisoned or 0), tostring(c.expired or 0))
    local refused, expired = R.byReason(R.refusedBy), R.byReason(R.expiredBy)
    if refused ~= "" then lines[#lines + 1] = J.t("IGUI_ALJ_Outposts_RefusedBy", refused) end
    if expired ~= "" then lines[#lines + 1] = J.t("IGUI_ALJ_Outposts_ExpiredBy", expired) end
    local now = J.worldHours()
    for i = #R.refusals, 1, -1 do
        local row = R.refusals[i]
        lines[#lines + 1] = J.t("IGUI_ALJ_Outposts_Refusal", string.format("%.1f", math.max(0, now - row.hours)), row.reason)
    end
    return lines
end

J.feature{
    id = "outposts", option = "Outposts_Permanent",
    install = function()
        -- OutpostDirector.garrison writes the site ("garrisoned") and then says so through Telemetry.emit, read off the
        -- table at each call: the one place A-Life mans a site. Without the hook the sweep still does it, late.
        J.wrap("outposts", "ProjectALife.Telemetry", "emit", function(original)
            return function(category, fields, ...)
                pcall(R.count, category, fields)
                if category == "outpost_garrisoned" and type(fields) == "table" and fields.site ~= nil then
                    local ok, err = pcall(Outposts.garrisoned, fields.site)
                    if not ok then J.log("outposts: " .. tostring(fields.site) .. " not made permanent as it was manned: " .. tostring(err)) end
                end
                return original(category, fields, ...)
            end
        end)
    end,
    diag = function(delta, side)
        if side ~= "world" then return nil end
        local out = {}
        for _, kind in ipairs(R.ORDER) do out["outposts_" .. kind] = delta("outposts_" .. kind, R.counts[kind] or 0) end
        return out
    end,
    status = function(ctx)
        local lines = { J.t("IGUI_ALJ_Outposts_Status", tostring(Outposts.metrics.extended), tostring(Outposts.metrics.handedBack)) }
        for _, line in ipairs(R.lines()) do lines[#lines + 1] = line end
        return { title = J.t("IGUI_ALJ_Outposts_Title"), adminOnly = true, order = 70, lines = lines }
    end,
}

if Events ~= nil then
    local function sweep() pcall(Outposts.sweep) end
    if Events.OnServerStarted then Events.OnServerStarted.Add(sweep) end
    if Events.OnGameStart then Events.OnGameStart.Add(sweep) end
    if Events.EveryTenMinutes then
        Events.EveryTenMinutes.Add(sweep)
        Events.EveryTenMinutes.Add(function()
            if J.isAuthority() then pcall(R.tick, J.worldHours()) end
        end)
    end
end

return Outposts
