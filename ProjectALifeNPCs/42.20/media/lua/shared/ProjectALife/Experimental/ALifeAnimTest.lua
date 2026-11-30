require "ProjectALife/Records/ALifeCatalog"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Experimental/ALifeTestLabData"
require "ProjectALife/Experimental/ALifeTestLab"
require "ProjectALife/Experimental/ALifeAnimTestData"
require "ProjectALife/Anim/ALifeProneAnim"
require "ProjectALife/Admin/ALifeSpawnPlan"

ProjectALife = ProjectALife or {}

local T = {
    data = ProjectALife.AnimTestData,
    scope = nil,
    sweep = { sweep = true },
    marks = {},
    scopers = {},
    kinds = setmetatable({}, { __mode = "k" }),
    retired = true,
    tactDirty = false,
    versus = false,
    vsPlayer = false,
    metrics = { forced = 0, wrapped = 0, spawned = 0, refused = 0, enriched = 0, relations = 0 },
}
ProjectALife.AnimTest = T
T.mainIds = { ProjectALifeNPCs = true }

function T.rowOn()
    local experiments = ProjectALife.Experiments
    local features = experiments ~= nil and experiments.features or nil
    local row = type(features) == "table" and features[T.data.row] or nil
    return type(row) == "table" and row.enabled == true and experiments.animBlocked(T.data.row) ~= true
end

function T.active()
    if T.retired == true then return false end
    local lab = ProjectALife.TestLab
    if not T.rowOn() or ProjectALife.Catalog == nil or lab == nil or type(lab.devBuild) ~= "function" then return false end
    if lab.devBuild() == true then return true end
    return T.mainIds[ProjectALife.Catalog.MOD_ID] == true
end

function T.factionOf(spec)
    if type(spec) == "table" and type(spec.id) == "string" then return spec.id end
    return T.data.factionId
end

function T.specById(id)
    if type(id) ~= "string" then return nil end
    for _, spec in ipairs(T.data.specs) do
        if T.factionOf(spec) == id then return spec end
    end
    return nil
end

function T.specByKey(key)
    for _, spec in ipairs(T.data.specs) do
        if spec.key == key then return spec end
    end
    return nil
end

function T.profileId(index, spec)
    return T.factionOf(spec or T.data.specs[1]) .. "_" .. tostring(index)
end

function T.dataOf(shell)
    if type(shell) ~= "userdata" and type(shell) ~= "table" then return nil end
    if type(shell.getModData) ~= "function" then return nil end
    local ok, data = pcall(shell.getModData, shell)
    if ok and type(data) == "table" then return data end
    return nil
end

function T.isTest(shell)
    local data = T.dataOf(shell)
    return data ~= nil and T.specById(data.ProjectALifeFactionId) ~= nil
end

function T.member(shell)
    local data = T.dataOf(shell)
    if data == nil then return nil end
    local spec = T.specById(data.ProjectALifeFactionId)
    local id = data.ProjectALifeProfileId
    if spec == nil or type(id) ~= "string" then return nil end
    for index = 1, #spec.members do
        if T.profileId(index, spec) == id then return spec.members[index] end
    end
    return nil
end

function T.allows(name, base)
    local lab = ProjectALife.Experiments
    if lab ~= nil and type(lab.animBlocked) == "function" and lab.animBlocked(name) == true then return false end
    if T.data.global[name] == true and T.active() then
        T.metrics.forced = T.metrics.forced + 1
        return true
    end
    if T.scope ~= nil and T.data.forced[name] == true and T.active() and T.testScope() then
        T.metrics.forced = T.metrics.forced + 1
        return true
    end
    if T.scope ~= nil and T.scopeForces(name) then
        T.metrics.forced = T.metrics.forced + 1
        return true
    end
    return base(name)
end

function T.testScope()
    local scope = T.scope
    return scope == T.sweep or T.kinds[scope] == nil or T.kinds[scope] == "test"
end

function T.scopeForces(name)
    local scope = T.scope
    local kind = scope == T.sweep and "sweep" or T.kinds[scope]
    if kind == nil or kind == "test" then return false end
    for index = 1, #T.scopers do
        local scoper = T.scopers[index]
        if (kind == "sweep" or kind == scoper.name) and scoper.forced[name] == true and scoper.on() then return true end
    end
    return false
end

function T.anyScoperOn()
    for index = 1, #T.scopers do
        if T.scopers[index].on() then return true end
    end
    return false
end

function T.scopersOnly()
    if T.active() or not T.anyScoperOn() then return false end
    local experiments = ProjectALife.Experiments
    local drivers = ProjectALife.AnimDrivers
    local base = experiments ~= nil and experiments.animTestBase or nil
    if type(base) ~= "function" or drivers == nil or type(drivers.order) ~= "table" then return false end
    if base("anim4_dry") == true then return false end
    for index = 1, #drivers.order do
        local reg = drivers.regs[drivers.order[index]]
        if reg ~= nil and base(reg.row) == true then return false end
    end
    return true
end

function T.installGate()
    local experiments = ProjectALife.Experiments
    if experiments == nil or type(experiments.enabled) ~= "function" or experiments.animTestBase ~= nil then return false end
    experiments.animTestBase = experiments.enabled
    experiments.enabled = function(name)
        return T.allows(name, experiments.animTestBase)
    end
    return true
end

function T.enter(shell)
    local prev = T.scope
    T.scope = nil
    if T.retired ~= true and T.isTest(shell) then
        T.kinds[shell] = "test"
        T.scope = shell
    elseif shell ~= nil then
        for index = 1, #T.scopers do
            local scoper = T.scopers[index]
            if scoper.on() and scoper.match(shell) then
                T.kinds[shell] = scoper.name
                T.scope = shell
                break
            end
        end
    end
    return prev
end

function T.wrap(mod, name, tact)
    if type(mod) ~= "table" or type(mod[name]) ~= "function" then return false end
    local marks = T.marks[mod]
    if marks == nil then
        marks = {}
        T.marks[mod] = marks
    end
    if marks[name] ~= nil then return false end
    local orig = mod[name]
    marks[name] = orig
    mod[name] = function(shell, ...)
        local prev = T.enter(shell)
        if tact ~= nil and (T.scope ~= nil or T.tactDirty) then
            tact.onAt = -100000
            T.tactDirty = T.scope ~= nil
        end
        local r1, r2, r3, r4 = orig(shell, ...)
        T.scope = prev
        return r1, r2, r3, r4
    end
    T.metrics.wrapped = T.metrics.wrapped + 1
    return true
end

function T.wrapAll(mod, names, tact)
    if type(mod) ~= "table" then return 0 end
    local count = 0
    for index = 1, #names do
        if T.wrap(mod, names[index], tact) then count = count + 1 end
    end
    return count
end

function T.wrapGroups(mod)
    if type(mod) ~= "table" then return false end
    local marks = T.marks[mod] or {}
    T.marks[mod] = marks
    if marks.groupOf ~= nil or type(mod.groupOf) ~= "function" then return false end
    local orig = mod.groupOf
    marks.groupOf = orig
    mod.groupOf = function(uid, now)
        local row = T.scope ~= nil and T.member(T.scope) or nil
        if row ~= nil and type(row.group) == "string" then return row.group end
        return orig(uid, now)
    end
    return true
end

function T.wrapKinds(mod)
    if type(mod) ~= "table" then return false end
    local marks = T.marks[mod] or {}
    T.marks[mod] = marks
    if marks.kindOf ~= nil or type(mod.kindOf) ~= "function" then return false end
    local orig = mod.kindOf
    marks.kindOf = orig
    mod.kindOf = function(factionId)
        local row = T.scope ~= nil and T.member(T.scope) or nil
        if row ~= nil and type(row.gait) == "string" then return row.gait end
        return orig(factionId)
    end
    return true
end

function T.installShared()
    local P = ProjectALife
    T.wrapAll(P.AnimVars, { "set", "hold", "clear", "receive", "capture" })
    T.wrapAll(P.AnimStyle, { "index", "pick", "stamp", "receiveGait" })
    T.wrapAll(P.HurtAnim, { "react", "nearMiss", "step" })
    T.wrapAll(P.HoldStyle, { "remap", "variantFor", "styleOf" })
    T.wrapGroups(P.HoldStyle)
    T.wrapAll(P.TactAnim, { "backstep", "swallow", "step" }, P.TactAnim)
    T.wrapAll(P.ProneAnim, { "note" })
    return true
end

function T.view(spec)
    return { category = T.data.category, defaults = T.data.defaults, members = T.data.members, specs = { spec } }
end

function T.playerWord(spec)
    if T.vsPlayer then return "hostile" end
    return spec.player
end

function T.applyRelations(loaded)
    local factions = type(loaded) == "table" and loaded.factions or nil
    if type(factions) ~= "table" then return 0 end
    local word = "neutral"
    if T.versus then word = "hostile" end
    local count = 0
    for _, spec in ipairs(T.data.specs) do
        local faction = factions[T.factionOf(spec)]
        if type(faction) == "table" then
            if type(faction.relations) ~= "table" then faction.relations = {} end
            for _, other in ipairs(T.data.specs) do
                if other ~= spec then faction.relations[T.factionOf(other)] = word end
            end
            faction.relations.player = T.playerWord(spec)
            count = count + 1
        end
    end
    return count
end

function T.shippedOf(kind)
    local catalog = ProjectALife.Catalog
    local shipped = catalog ~= nil and catalog.shipped or nil
    local pool = type(shipped) == "table" and shipped[kind] or nil
    if type(pool) == "table" then return pool end
    return {}
end

function T.sourceView(loaded)
    local pool = T.shippedOf("npcs")
    local npcs = setmetatable({}, { __index = function(_, key) return loaded.npcs[key] or pool[key] end })
    return { factions = loaded.factions, npcs = npcs }
end

function T.buildSpec(loaded, spec, lab)
    local id = T.factionOf(spec)
    if loaded.factions[id] ~= nil then return 0 end
    local source = loaded.factions[spec.base] or T.shippedOf("factions")[spec.base]
    if source == nil then return 0 end
    local view = T.view(spec)
    local faction = lab.buildFaction(spec, source, nil, view)
    faction.id = id
    faction.relations.player = T.playerWord(spec)
    local profiles = {}
    for index, row in ipairs(spec.members) do
        local profile = lab.buildProfile(spec, faction, row, index, T.sourceView(loaded), view)
        if profile ~= nil then
            profile.id = T.profileId(index, spec)
            profiles[#profiles + 1] = profile
        end
    end
    if #profiles == 0 then return 0 end
    loaded.factions[faction.id] = faction
    loaded.factionOrder[#loaded.factionOrder + 1] = faction
    for _, profile in ipairs(profiles) do
        loaded.npcs[profile.id] = profile
        loaded.npcOrder[#loaded.npcOrder + 1] = profile
    end
    return #profiles
end

function T.enrich(loaded)
    if not T.active() or type(loaded) ~= "table" or type(loaded.factions) ~= "table" then return false end
    local lab = ProjectALife.TestLab
    if lab == nil then return false end
    local built = 0
    for _, spec in ipairs(T.data.specs) do built = built + T.buildSpec(loaded, spec, lab) end
    T.applyRelations(loaded)
    if built > 0 then T.metrics.enriched = built end
    return loaded.factions[T.data.factionId] ~= nil
end

function T.setHostile(versus, player)
    T.versus = versus == true
    T.vsPlayer = player == true
    T.metrics.relations = T.metrics.relations + 1
    local catalog = ProjectALife.Catalog
    if catalog == nil or type(catalog.current) ~= "table" then return 0 end
    return T.applyRelations(catalog.current)
end

function T.installCatalog()
    local Catalog = ProjectALife.Catalog
    if T.catalogInstalled or Catalog == nil or not T.active() then return false end
    for _, name in ipairs({ "load", "loadFromText" }) do
        local original = Catalog[name]
        if type(original) == "function" then
            Catalog[name] = function(a, b)
                local loaded, reason = original(a, b)
                if loaded ~= nil then T.enrich(loaded) end
                return loaded, reason
            end
        end
    end
    if Catalog.current ~= nil then T.enrich(Catalog.current) end
    T.catalogInstalled = true
    return true
end

function T.roster(spec)
    local roster = {}
    spec = spec or T.data.specs[1]
    for index = 1, #spec.members do roster[#roster + 1] = { id = T.profileId(index, spec), count = 1 } end
    return roster
end

function T.spawnSpec(mode, target, spec, heading, distance)
    local plan = ProjectALife.SpawnPlan
    if plan == nil or type(plan.defaultSpec) ~= "function" then return nil end
    spec = spec or T.data.specs[1]
    local result = plan.defaultSpec()
    result.kind, result.roster, result.count = "roster", T.roster(spec), #spec.members
    result.stance, result.mode = "profile", mode or spec.mode
    if T.vsPlayer then result.stance = "hostile" end
    if type(target) == "table" and target.x ~= nil then
        result.where, result.x, result.y, result.z = "coords", target.x, target.y, target.z or 0
    else
        result.where, result.distance, result.heading = "player", distance or T.data.distance, heading or "ahead"
    end
    return plan.normalize(result)
end

function T.arenaSpecs(mode)
    local list = {}
    for _, spec in ipairs(T.data.specs) do
        local heading = T.data.arena[spec.key]
        if heading ~= nil then
            local made = T.spawnSpec(mode, nil, spec, heading, T.data.arenaDistance)
            if made ~= nil then list[#list + 1] = made end
        end
    end
    return list
end

function T.presetOf(spec)
    if type(spec.presetId) == "string" then return spec.presetId end
    return T.data.presetId
end

function T.registerPreset()
    local plan = ProjectALife.SpawnPlan
    if plan == nil or type(plan.QUICK) ~= "table" or not T.active() then return false end
    local added = 0
    for _, spec in ipairs(T.data.specs) do
        local id = T.presetOf(spec)
        local known = false
        for _, row in ipairs(plan.QUICK) do
            if row.id == id then known = true end
        end
        if not known then
            local own = spec
            plan.QUICK[#plan.QUICK + 1] = {
                id = id, label = own.name, tip = own.about,
                make = function(target)
                    local made = T.spawnSpec(own.mode, nil, own)
                    if made == nil then return end
                    for field, value in pairs(made) do target[field] = value end
                    target.adv = {}
                end,
            }
            added = added + 1
        end
    end
    return added > 0
end

function T.install()
    T.installGate()
    T.installShared()
    if T.active() then
        T.installCatalog()
        T.registerPreset()
    end
    return true
end

function T.qaLine()
    return "[ALIFE-QA] AnimTest: active=" .. tostring(T.active()) .. " wrapped=" .. T.metrics.wrapped
        .. " forced=" .. T.metrics.forced .. " members=" .. T.metrics.enriched
        .. " spawned=" .. T.metrics.spawned .. " refused=" .. T.metrics.refused
        .. " squads=" .. #T.data.specs .. " versus=" .. tostring(T.versus) .. " vsPlayer=" .. tostring(T.vsPlayer)
end

T.install()

if type(Events) == "table" then
    if Events.OnGameBoot ~= nil then Events.OnGameBoot.Add(T.install) end
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(T.install) end
    if Events.OnServerStarted ~= nil then Events.OnServerStarted.Add(T.install) end
end

return T
