-- Ruins: when an outpost falls, what it built stays standing.
-- A-Life removes every object in site.props when a site expires (garrison_dead,
-- 24 game hours after the last member dies). While a garrison is dying we move
-- site.props into our own store, so A-Life finds nothing to remove; if the
-- outpost is saved (joiners, returning expedition) we put them back. When it
-- falls, the spot is recorded as a ruin: fences, barricades, crates (with their
-- loot) and walls remain, and Homes prefers ruins for new homes and annexes.
-- Admin deletions and A-Life rebuilds still clean up as before.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Ruins"
local J = ProjectALifeJimmy
local S = J.RuinsService

local R = { ready = false, metrics = { stashed = 0, restored = 0, fell = 0 } }
J.Ruins = R

local function enabled() return R.ready and J.enabled("ruins") end

local function copy(value, depth)
    if type(value) ~= "table" or (depth or 0) > 8 then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = copy(v, (depth or 0) + 1) end
    return out
end

local function classOf(presetId)
    local presets = ProjectALife and ProjectALife.OutpostPresets
    local ok, preset = false, nil
    if presets and type(presets.get) == "function" then ok, preset = pcall(presets.get, presetId) end
    return ok and type(preset) == "table" and preset.class or nil
end

function R.tick(hours)
    local sites = ProjectALife and ProjectALife.OutpostRegistry
    if sites == nil or type(sites.list) ~= "function" or type(sites.update) ~= "function" then return end
    local data = S.data()
    local ok, list = pcall(sites.list)
    for _, site in ipairs(ok and type(list) == "table" and list or {}) do
        local stash = data.stashed[site.id]
        local dying = site.state == "garrisoned" and site.garrisonDeadHours ~= nil
        if dying and stash == nil and type(site.props) == "table" and #site.props > 0 then
            local props = copy(site.props)
            if sites.update(site.id, site.revision, function(s)
                s.jimmyPropCount = s.propCount
                s.props = {}
                s.propCount = 0
            end) ~= nil then
                data.stashed[site.id] = props
                R.metrics.stashed = R.metrics.stashed + 1
                J.log(string.format("ruins: outpost %s (%s) is dying; what it built will stay standing", tostring(site.id), tostring(site.presetId)))
            end
        elseif stash ~= nil and site.state ~= "expired" and site.garrisonDeadHours == nil then
            if sites.update(site.id, site.revision, function(s)
                s.props = type(s.props) == "table" and s.props or {}
                for _, prop in ipairs(stash) do s.props[#s.props + 1] = prop end
                s.propCount = #s.props
                s.jimmyPropCount = nil
            end) ~= nil then
                data.stashed[site.id] = nil
                R.metrics.restored = R.metrics.restored + 1
                J.log(string.format("ruins: outpost %s recovered; its build is its own again", tostring(site.id)))
            end
        elseif site.state == "expired" and stash ~= nil and data.ruins[site.id] == nil then
            data.ruins[site.id] = { x = site.x, y = site.y, bounds = copy(site.bounds), presetId = site.presetId,
                class = classOf(site.presetId), factionId = site.factionId, stage = data.stage[site.id] or 0,
                fellHours = tonumber(site.expiredHours) or hours, reason = site.expiredReason, props = stash }
            data.stashed[site.id] = nil
            R.metrics.fell = R.metrics.fell + 1
            J.log(string.format("ruins: outpost %s (%s, %s) fell; ruins remain at %d,%d", tostring(site.id),
                tostring(site.presetId), tostring(site.factionId), math.floor(tonumber(site.x) or 0), math.floor(tonumber(site.y) or 0)))
            J.emit("outpostFell", { siteId = site.id, x = site.x, y = site.y, presetId = site.presetId })
        end
    end
end

J.feature{
    id = "ruins", option = "Ruins_Keep", default = true,
    diag = function(delta, side)
        if side ~= "world" then return nil end
        local n = 0
        for _ in pairs(S.data().ruins) do n = n + 1 end
        return { ruins = n, ruins_fell = delta("ruins_fell", R.metrics.fell) }
    end,
    status = function(ctx)
        local lines = {}
        local total, claimed = 0, 0
        for _, ruin in pairs(S.data().ruins) do
            total = total + 1
            if ruin.claimedBy then claimed = claimed + 1 end
        end
        lines[1] = J.t("IGUI_ALJ_Ruins_Status", enabled() and J.t("IGUI_ALJ_Status_On") or J.t("IGUI_ALJ_Status_Off", "Ruins_Keep"),
            total, claimed, R.metrics.fell, R.metrics.restored)
        for id, ruin in pairs(S.data().ruins) do
            if #lines < 8 then
                lines[#lines + 1] = J.t("IGUI_ALJ_Ruins_Line", id, tostring(ruin.presetId),
                    string.format("%d,%d", math.floor(tonumber(ruin.x) or 0), math.floor(tonumber(ruin.y) or 0)),
                    ruin.claimedBy and J.t("IGUI_ALJ_Ruins_NowHeld", ruin.claimedBy) or "")
            end
        end
        return { title = J.t("IGUI_ALJ_Ruins_Title"), adminOnly = true, order = 74, lines = lines }
    end,
}

if Events ~= nil then
    if Events.OnInitGlobalModData then Events.OnInitGlobalModData.Add(function() R.ready = true end) end
    if Events.EveryTenMinutes then
        Events.EveryTenMinutes.Add(function()
            if not enabled() or not J.isAuthority() then return end
            local ok, err = pcall(R.tick, J.worldHours())
            if not ok then J.log("ruins tick failed: " .. tostring(err)) end
        end)
    end
end

return R
