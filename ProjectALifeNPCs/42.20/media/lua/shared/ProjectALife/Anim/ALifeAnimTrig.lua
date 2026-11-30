require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Shells/ALifeAnimations"
require "ProjectALife/Anim/ALifeAnimVars"
require "ProjectALife/Anim/ALifeAnimManifest"
require "ProjectALife/Core/ALifeDiagGate"

ProjectALife = ProjectALife or {}

local Trig = {
    fams = {},
    order = { "hold", "gait", "cover", "look", "hurt", "death", "dying", "tact", "gesture", "signal", "prone", "trav",
        "weapon", "core" },
    rowFam = { anim4_hold = "hold", anim4_gait = "gait", anim4_cover = "cover", anim4_look = "look", anim4_hurt = "hurt",
        anim4_death = "death", anim4_dying = "dying", anim4_tact = "tact", anim4_gesture = "gesture",
        anim4_signal = "signal", anim4_prone = "prone", anim4_trav = "trav", anim4_weapon = "weapon", anim4_core = "core",
        anim4_styles = "core" },
    varFam = { ALifeHoldStyle = "hold", ALifeA4Hold = "hold", ALifeHoldVar = "hold", ALifeFiring = "hold",
        ALifeGait = "gait", ALifeGaitBase = "gait", ALifeA4Gait = "gait", ALifeCover = "cover", ALifeCoverSide = "cover",
        ALifeCoverFire = "cover", ALifeSuppressed = "cover", ALifeLook = "look", ALifeLookX = "look", ALifeLookY = "look",
        ALifeHitDir = "hurt", ALifeHitPart = "hurt", ALifeHitSide = "hurt", ALifeDeathStyle = "death",
        ALifeProneT = "prone", ALifeSignal = "signal", ALifeA4Tact = "tact", ALifeYield = "tact", ALifeA4Trav = "trav",
        ALifeLand = "trav", ALifeStyle = "core" },
    memberVars = { "ALifeHoldStyle", "ALifeGait", "ALifeStyle", "ALifeCover", "ALifeLook", "ALifeSuppressed",
        "ALifeCombatAssetPreview", "ALifeA4Hold", "ALifeA4Gait" },
    modules = { { "AnimDrivers", "drivers" }, { "AnimVars", "vars" }, { "AnimManifest", "manifest" },
        { "AnimTest", "test" }, { "CoverAnim", "cover" }, { "LookAnim", "look" }, { "HurtAnim", "hurt" },
        { "HoldAnim", "hold" }, { "GaitStyle", "gait" }, { "TactAnim", "tact" }, { "TactPlay", "tactplay" },
        { "TalkPose", "gesture" }, { "SquadSignal", "signal" }, { "ProneAnim", "prone" }, { "AnimAimGate", "aimgate" } },
    marks = {},
    installed = {},
    maxMembers = 30,
    metrics = { applies = 0, counted = 0, members = 0 },
}
ProjectALife.AnimTrig = Trig

function Trig.rowOn(name)
    local experiments = ProjectALife.Experiments
    if experiments == nil then return false end
    local base = experiments.animTestBase or experiments.enabled
    return type(base) == "function" and base(name) == true
end

function Trig.fam(name)
    local entry = Trig.fams[name]
    if entry == nil then
        entry = { run = 0, att = 0, play = 0, vars = 0, ref = {} }
        Trig.fams[name] = entry
    end
    return entry
end

function Trig.count(name, field)
    if name == nil or not (ProjectALife.DiagGate == nil or ProjectALife.DiagGate.on() == true) then return end
    local entry = Trig.fam(name)
    entry[field] = entry[field] + 1
    Trig.metrics.counted = Trig.metrics.counted + 1
end

function Trig.refuse(name, reason)
    if name == nil or not (ProjectALife.DiagGate == nil or ProjectALife.DiagGate.on() == true) then return end
    local entry = Trig.fam(name)
    local key = tostring(reason or "refused")
    entry.ref[key] = (entry.ref[key] or 0) + 1
end

function Trig.famOfId(id)
    if type(id) ~= "string" then return nil end
    local head = string.sub(id, 1, 3)
    if head == "a4h" then return "hurt" end
    if head == "a4t" then return "gesture" end
    if string.sub(id, 1, 2) ~= "a4" then return nil end
    local row = ProjectALife.AnimManifest.row(id)
    if row == nil then return "core" end
    return Trig.rowFam[row.row] or "core"
end

function Trig.isTest(shell)
    local test = ProjectALife.AnimTest
    return test ~= nil and type(test.isTest) == "function" and shell ~= nil and test.isTest(shell) == true
end

function Trig.onApply(shell, id, ok, reason)
    if not (ProjectALife.DiagGate == nil or ProjectALife.DiagGate.on() == true) then return end
    local name = Trig.famOfId(id)
    if name == nil then return end
    Trig.metrics.applies = Trig.metrics.applies + 1
    Trig.count(name, "att")
    if ok == true then
        Trig.count(name, "play")
    else
        Trig.refuse(name, reason or "apply_refused")
    end
end

function Trig.wrapApply()
    local animations = ProjectALife.Animations
    if Trig.marks.apply ~= nil or animations == nil or type(animations.apply) ~= "function" then return false end
    local base = animations.apply
    Trig.marks.apply = base
    animations.apply = function(shell, id, a, b, c)
        local r1, r2, r3 = base(shell, id, a, b, c)
        Trig.onApply(shell, id, r1, r2)
        return r1, r2, r3
    end
    return true
end

function Trig.wrapVars()
    local vars = ProjectALife.AnimVars
    if Trig.marks.write ~= nil or vars == nil or type(vars.write) ~= "function" then return false end
    local base = vars.write
    Trig.marks.write = base
    vars.write = function(shell, st, name, text, now)
        local ok = base(shell, st, name, text, now)
        if ok == true then Trig.count(Trig.varFam[name], "vars") end
        return ok
    end
    return true
end

function Trig.install()
    if not Trig.rowOn("animtrig_diag") or not (ProjectALife.DiagGate == nil or ProjectALife.DiagGate.on() == true) then return false end
    Trig.wrapApply()
    Trig.wrapVars()
    Trig.installed.shared = true
    return true
end

function Trig.flat(map)
    local parts = {}
    for key, value in pairs(map) do parts[#parts + 1] = tostring(key) .. ":" .. tostring(value) end
    table.sort(parts)
    if #parts == 0 then return "-" end
    return table.concat(parts, ",")
end

function Trig.famLine(name)
    local entry = Trig.fams[name]
    if entry == nil then return name .. " run=0 att=0 play=0 vars=0 ref=-" end
    return name .. " run=" .. entry.run .. " att=" .. entry.att .. " play=" .. entry.play .. " vars=" .. entry.vars
        .. " ref=" .. Trig.flat(entry.ref)
end

function Trig.read(shell, name)
    local value
    pcall(function() value = shell:getVariableString(name) end)
    if value == nil or value == "" then return "-" end
    return tostring(value)
end

function Trig.memberLine(uid, shell)
    local data
    pcall(function() data = shell:getModData() end)
    if type(data) ~= "table" then return nil end
    local bump = "-"
    pcall(function() bump = tostring(shell:getBumpType() or "-") end)
    if bump == "" then bump = "-" end
    local animations = ProjectALife.Animations
    local parts = { string.sub(tostring(uid), -10), "fac=" .. tostring(data.ProjectALifeFactionId),
        "wc=" .. tostring(data.ProjectALifeWeaponClass or "-"), "ph=" .. tostring(data.ProjectALifeCombatPhase or "-"),
        "cur=" .. tostring(animations.current[shell] or "-"), "BumpType=" .. bump }
    for index = 1, #Trig.memberVars do
        local name = Trig.memberVars[index]
        parts[#parts + 1] = name .. "=" .. Trig.read(shell, name)
    end
    local combat = ProjectALife.Combat
    if combat ~= nil and type(combat.atCover) == "function" then
        local ok, yes = pcall(combat.atCover, shell)
        parts[#parts + 1] = "atCover=" .. tostring(ok and yes == true)
    end
    local test = ProjectALife.AnimTest
    if test ~= nil and type(test.member) == "function" then
        local row = test.member(shell)
        parts[#parts + 1] = "member=" .. tostring(row ~= nil)
    end
    return table.concat(parts, " ")
end

function Trig.members(add)
    local watchdog = ProjectALife.Watchdog
    if watchdog == nil or type(watchdog.bindings) ~= "table" then
        add("anim4_member", "no_watchdog")
        return 0
    end
    local count = 0
    for uid, binding in pairs(watchdog.bindings) do
        local shell = type(binding) == "table" and binding.shell or nil
        if count < Trig.maxMembers and shell ~= nil and Trig.isTest(shell) then
            local line = Trig.memberLine(uid, shell)
            if line ~= nil then
                count = count + 1
                add("anim4_member", line)
            end
        end
    end
    Trig.metrics.members = count
    if count == 0 then add("anim4_member", "none") end
    return count
end

function Trig.lines(add)
    if not Trig.rowOn("animtrig_diag") then return 0 end
    local rows = {}
    for _, name in ipairs({ "anim4_core", "anim4_testfaction", "anim4_mask", "anim4_dry", "animtrig_cover",
            "animtrig_scope", "animfix_aimwins" }) do
        rows[#rows + 1] = name .. "=" .. (Trig.rowOn(name) and "1" or "0")
    end
    add("anim4_rows", table.concat(rows, " ") .. " installed=" .. Trig.flat(Trig.installed))
    for index = 1, #Trig.order do add("anim4_fam", Trig.famLine(Trig.order[index])) end
    for index = 1, #Trig.modules do
        local row = Trig.modules[index]
        local module = ProjectALife[row[1]]
        if type(module) == "table" and type(module.qaLine) == "function" then
            local ok, line = pcall(module.qaLine)
            if ok and type(line) == "string" then
                add("anim4_qa_" .. row[2], (string.gsub(string.sub(line, 1, 700), "%c", " ")))
            end
        end
    end
    Trig.members(add)
    return #Trig.order
end

function Trig.reset()
    Trig.fams = {}
    Trig.metrics = { applies = 0, counted = 0, members = 0 }
end

Trig.install()

if ProjectALife.DiagGate ~= nil then ProjectALife.DiagGate.listen(Trig.install) end

if type(Events) == "table" and Events.OnGameStart ~= nil then Events.OnGameStart.Add(Trig.install) end

return Trig
