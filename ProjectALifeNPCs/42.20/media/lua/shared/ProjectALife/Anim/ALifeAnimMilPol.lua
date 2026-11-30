require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Records/ALifeCatalog"
require "ProjectALife/Records/ALifeFactionSpawnRules"
require "ProjectALife/Experimental/ALifeAnimTest"
require "ProjectALife/Records/ALifeAnimMilPolData"
require "ProjectALife/Anim/ALifeHoldStyle"

ProjectALife = ProjectALife or {}

local MilPol = {
    data = ProjectALife.AnimMilPolData,
    cache = {},
    cacheFor = nil,
    marks = {},
    installed = false,
    metrics = { matched = 0, refused = 0, lowHeld = 0, drawHeld = 0, coverReload = 0 },
}
ProjectALife.AnimMilPol = MilPol

function MilPol.on()
    local experiments = ProjectALife.Experiments
    local features = experiments ~= nil and experiments.features or nil
    local row = type(features) == "table" and features[MilPol.data.row] or nil
    return type(row) == "table" and row.enabled == true and experiments.animBlocked(MilPol.data.row) ~= true
end

function MilPol.sole(row)
    local experiments = ProjectALife.Experiments
    local base = nil
    if experiments ~= nil then base = experiments.animTestBase or experiments.enabled end
    if type(base) ~= "function" or type(row) ~= "string" then return false end
    return base(row) ~= true
end

function MilPol.inScope()
    local test = ProjectALife.AnimTest
    local scope = test ~= nil and test.scope or nil
    return scope ~= nil and scope ~= test.sweep and test.kinds[scope] == MilPol.data.name
end

function MilPol.groupOfFaction(factionId)
    if type(factionId) ~= "string" or factionId == "" then return nil, false end
    local catalog, rules = ProjectALife.Catalog, ProjectALife.FactionSpawnRules
    if catalog == nil or type(catalog.faction) ~= "function" or rules == nil or type(rules.blocOf) ~= "function" then
        return nil, false
    end
    if MilPol.cacheFor ~= catalog.current then
        MilPol.cacheFor, MilPol.cache = catalog.current, {}
    end
    local cached = MilPol.cache[factionId]
    if cached ~= nil then
        if cached == false then return nil, true end
        return cached, true
    end
    local ok, faction = pcall(catalog.faction, factionId)
    if not ok or type(faction) ~= "table" then return nil, false end
    local bloc = rules.blocOf(faction)
    local group = bloc ~= nil and MilPol.data.blocs[tostring(bloc)] or nil
    MilPol.cache[factionId] = group or false
    return group, true
end

function MilPol.groupOf(shell)
    local test = ProjectALife.AnimTest
    local data = test ~= nil and test.dataOf(shell) or nil
    if data == nil then return nil end
    local group, known = MilPol.groupOfFaction(data.ProjectALifeFactionId)
    if known then return group end
    local base = data.ProjectALifeGaitBase
    if type(base) == "string" then return MilPol.data.gaitBases[base] end
    return nil
end

function MilPol.match(shell)
    if shell == nil then return false end
    if MilPol.groupOf(shell) ~= nil then
        MilPol.metrics.matched = MilPol.metrics.matched + 1
        return true
    end
    return false
end

function MilPol.low(shell)
    local test = ProjectALife.AnimTest
    local data = test ~= nil and test.dataOf(shell) or nil
    if data ~= nil and (data.ProjectALifeSneakActive == true or data.ProjectALifeStanceSneak == true) then return true end
    local lab = ProjectALife.AnimationLab
    local state = lab ~= nil and type(lab.states) == "table" and lab.states[shell] or nil
    if state ~= nil and state.safe == true and state.upright ~= true then return true end
    local knee = ProjectALife.CombatKnee
    if knee ~= nil and type(knee.active) == "function" and knee.active(shell) == true then return true end
    local lean = ProjectALife.CombatLean
    if lean ~= nil and type(lean.active) == "function" and lean.active(shell) == true then return true end
    return false
end

function MilPol.withheld(shell, kind)
    if shell == nil or not MilPol.on() then return false end
    local hold = ProjectALife.HoldStyle
    if not MilPol.sole(hold.data.kindRow[kind]) then return false end
    local why = nil
    if MilPol.data.hold[kind] ~= true then why = "draw" elseif MilPol.low(shell) then why = "low" end
    if why == nil or not MilPol.match(shell) then return false end
    if why == "draw" then
        MilPol.metrics.drawHeld = MilPol.metrics.drawHeld + 1
    else
        MilPol.metrics.lowHeld = MilPol.metrics.lowHeld + 1
    end
    return true
end

function MilPol.wrapHold()
    local hold = ProjectALife.HoldStyle
    local marks = MilPol.marks
    if type(hold) ~= "table" or marks.remap ~= nil or type(hold.remap) ~= "function" or type(hold.reloadId) ~= "function" then
        return false
    end
    local remap, reloadId = hold.remap, hold.reloadId
    marks.remap, marks.reloadId = remap, reloadId
    hold.remap = function(shell, id)
        local entry = hold.data.base[id]
        if entry ~= nil and MilPol.withheld(shell, entry.kind) then return id end
        return remap(shell, id)
    end
    hold.reloadId = function(shell, class, style)
        local picked, tag = reloadId(shell, class, style)
        if picked ~= nil and MilPol.data.noReloadTags[tag] == true and MilPol.inScope() and MilPol.sole("anim4_weapon") then
            MilPol.metrics.coverReload = MilPol.metrics.coverReload + 1
            return nil, tag
        end
        return picked, tag
    end
    return true
end

function MilPol.install()
    local test = ProjectALife.AnimTest
    if test == nil or type(test.scopers) ~= "table" then return false end
    local name = MilPol.data.name
    local known = false
    for index = 1, #test.scopers do
        if test.scopers[index].name == name then known = true end
    end
    if not known then
        test.scopers[#test.scopers + 1] = { name = name, forced = MilPol.data.forced, on = MilPol.on, match = MilPol.match }
    end
    MilPol.wrapHold()
    MilPol.installed = true
    return true
end

function MilPol.qaLine()
    local m = MilPol.metrics
    return "[ALIFE-QA] AnimMilPol: on=" .. tostring(MilPol.on()) .. " matched=" .. m.matched .. " lowHeld=" .. m.lowHeld
        .. " drawHeld=" .. m.drawHeld .. " coverReload=" .. m.coverReload
end

MilPol.install()

if type(Events) == "table" then
    if Events.OnGameBoot ~= nil then Events.OnGameBoot.Add(MilPol.install) end
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(MilPol.install) end
    if Events.OnServerStarted ~= nil then Events.OnServerStarted.Add(MilPol.install) end
end

return MilPol
