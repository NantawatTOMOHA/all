require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Night/ALifeNightLight"

ProjectALife = ProjectALife or {}

local NL = ProjectALife.NightLight
if NL.Loop ~= nil then return NL.Loop end

local Loop = {
    state = setmetatable({}, { __mode = "k" }),
    registers = setmetatable({}, { __mode = "k" }),
    props = setmetatable({}, { __mode = "k" }),
    list = {},
    cursor = 1,
    active = 0,
    passLit = 0,
    metrics = { cycles = 0, visited = 0, changed = 0, swaps = 0, restores = 0, props = 0 },
}
NL.Loop = Loop

function Loop.uidOf(shell)
    if shell == nil or type(shell.GetVariable) ~= "function" then return nil end
    local ok, uid = pcall(shell.GetVariable, shell, "ALifeUID")
    if ok and uid ~= nil and tostring(uid) ~= "" then return tostring(uid) end
    return nil
end

function Loop.recordOf(shell)
    local registry = ProjectALife.ActorRegistry
    local uid = Loop.uidOf(shell)
    if uid == nil or registry == nil or type(registry.read) ~= "function" then return nil end
    local ok, record = pcall(registry.read, uid)
    if ok and type(record) == "table" then return record end
    return nil
end

function Loop.audOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("audfix_a16_nlsweep") == true
end

function Loop.registerOf(shell)
    local cached = Loop.registers[shell]
    local stamp = 0
    if cached ~= nil and Loop.audOn() and type(getTimestampMs) == "function" then stamp = getTimestampMs() end
    if cached ~= nil and (stamp == 0 or stamp - (cached.at or 0) < 60000) then return cached.register, cached.memory end
    local record = Loop.recordOf(shell)
    if record == nil then return nil, nil end
    local roles = ProjectALife.DialogueRoles
    local register
    if roles ~= nil and type(roles.describe) == "function" then
        local ok, who = pcall(roles.describe, record, 0)
        if ok and type(who) == "table" then register = who.register end
    end
    local memory = type(record.memory) == "table" and record.memory or nil
    Loop.registers[shell] = { register = register or "", memory = memory,
        at = (Loop.audOn() and type(getTimestampMs) == "function") and getTimestampMs() or nil }
    return register, memory
end

function Loop.setVariable(shell, name, value)
    if shell == nil then return end
    if type(shell.SetVariable) == "function" then
        pcall(shell.SetVariable, shell, name, value)
    elseif type(shell.setVariable) == "function" then
        pcall(shell.setVariable, shell, name, value)
    end
end

function Loop.squareOf(shell)
    if type(shell.getSquare) ~= "function" then return nil end
    local ok, square = pcall(shell.getSquare, shell)
    if ok then return square end
    return nil
end

function Loop.contextOf(shell, data, on)
    local context = { indoors = false, indoorDark = false }
    local square = Loop.squareOf(shell)
    if square ~= nil and type(square.getRoom) == "function" then
        local ok, room = pcall(square.getRoom, square)
        context.indoors = ok and room ~= nil
    end
    if context.indoors then
        if on then
            context.indoorDark = true
        elseif type(square.getLightLevel) == "function" then
            local ok, level = pcall(square.getLightLevel, square, 0)
            context.indoorDark = ok and (tonumber(level) or 1) < NL.numbers.indoorDarkLevel
        end
    end
    if type(data) == "table" and data.ProjectALifeSneakActive == true then context.sneakingByChoice = true end
    if type(data) == "table" and data.ProjectALifeHiding == true then context.hiding = true end
    return context
end

function Loop.scanAlt(shell)
    local weapons = ProjectALife.Weapons
    if type(shell.getInventory) ~= "function" then return false end
    local ok, items = pcall(function() return shell:getInventory():getItems() end)
    if not ok or items == nil then return false end
    local allowed = weapons == nil or type(weapons.firearmsAllowed) ~= "function" or weapons.firearmsAllowed(shell)
    local longGun = NL.on("nightlight_longgun_alt") and weapons ~= nil and type(weapons.usableRanged) == "function"
    local other, usableLong = false, false
    for index = 0, items:size() - 1 do
        local item = items:get(index)
        if item ~= nil and type(item.IsWeapon) == "function" and item:IsWeapon() == true then
            local fullType = type(item.getFullType) == "function" and tostring(item:getFullType()) or ""
            local firearm = type(item.isAimedFirearm) == "function" and item:isAimedFirearm() == true
            if NL.itemTwoHanded(item) then
                if longGun and firearm and allowed and weapons.usableRanged(shell, item) == true then usableLong = true end
            elseif fullType ~= "Base.BareHands" and (not firearm or allowed) then
                if not longGun then return true end
                if firearm and weapons.usableRanged(shell, item) == true then return true end
                other = true
            end
        end
    end
    return other and not usableLong
end

function Loop.altChanged(shell, data, state)
    if not NL.on("nightlight_longgun_alt") or data.ProjectALifeLightAlt == (state.alt or nil) then return end
    data.ProjectALifeLightAlt = state.alt or nil
    if state.alt then
        if Loop.twoHandActive(data) then state.restoreType = data.ProjectALifeActiveWeaponType end
        if Loop.reselect(shell, nil) then Loop.metrics.swaps = Loop.metrics.swaps + 1 end
    elseif Loop.reselect(shell, state.restoreType) then
        state.restoreType = nil
        Loop.metrics.restores = Loop.metrics.restores + 1
    end
end

function Loop.reselect(shell, restoreType)
    local weapons = ProjectALife.Weapons
    if weapons == nil or type(weapons.current) ~= "function" or type(weapons.select) ~= "function" then return false end
    local pick = nil
    if restoreType ~= nil then
        local ok, items = pcall(function() return shell:getInventory():getItems() end)
        if ok and items ~= nil then
            for index = 0, items:size() - 1 do
                local item = items:get(index)
                if item ~= nil and type(item.getFullType) == "function" and tostring(item:getFullType()) == restoreType then
                    pick = item
                    break
                end
            end
        end
    end
    if pick == nil then
        local ok, current = pcall(weapons.current, shell)
        if ok then pick = current end
    end
    if pick == nil then return false end
    local ok = pcall(weapons.select, shell, pick)
    if not ok then return false end
    local animations = ProjectALife.Animations
    if animations ~= nil and type(animations.refreshWeapon) == "function" then
        local held = type(animations.weaponIsHeld) == "function" and animations.weaponIsHeld(shell) or false
        pcall(animations.refreshWeapon, shell, held)
    end
    return true
end

function Loop.hold(shell, kind, on)
    if type(shell.setSecondaryHandItem) ~= "function" or type(instanceItem) ~= "function" then return end
    local prop = Loop.props[shell]
    if not on then
        if prop ~= nil then
            if type(shell.getSecondaryHandItem) == "function" and shell:getSecondaryHandItem() == prop.item then
                pcall(shell.setSecondaryHandItem, shell, nil)
            end
            Loop.props[shell] = nil
        end
        return
    end
    if prop ~= nil and prop.kind == kind then
        if type(shell.getSecondaryHandItem) ~= "function" or shell:getSecondaryHandItem() == prop.item then return end
        Loop.props[shell] = nil
        prop = nil
    end
    if type(shell.getSecondaryHandItem) == "function" and shell:getSecondaryHandItem() ~= nil
            and (prop == nil or shell:getSecondaryHandItem() ~= prop.item) then return end
    local fullType = kind == "lighter" and "Base.Lighter" or "Base.HandTorch"
    local ok, item = pcall(instanceItem, fullType)
    if not ok or item == nil then return end
    pcall(shell.setSecondaryHandItem, shell, item)
    Loop.props[shell] = { item = item, kind = kind }
    Loop.metrics.props = Loop.metrics.props + 1
end

function Loop.twoHandActive(data)
    if type(data) ~= "table" then return false end
    local animations = ProjectALife.Animations
    local class = animations ~= nil and animations.weaponClassOf(data) or data.ProjectALifeWeaponClass
    return class == "rifle" or class == "spear"
end

function Loop.apply(shell, factor, now)
    local data = shell:getModData()
    if type(data) ~= "table" or data.ProjectALifeCompanionLight == true then return end
    local register, memory = Loop.registerOf(shell)
    local kind = NL.kindFor(register, memory)
    local state = Loop.state[shell]
    if state == nil then state = { on = nil, want = false, kind = kind }; Loop.state[shell] = state end
    local nightRule = NL.on("nightlight_flashlight_rule")
    local want = false
    if nightRule and kind ~= "none" then
        if type(memory) == "table" and memory.nightvision == true then
            kind = "none"
        else
            want = NL.wantsLight(kind, factor, Loop.contextOf(shell, data, state.want))
        end
    end
    if want and (state.altAt == nil or now - state.altAt > NL.numbers.altSeconds * 1000) then
        state.alt = Loop.scanAlt(shell)
        state.altAt = now
    end
    if want and state.want == want and state.kind == kind then Loop.altChanged(shell, data, state) end
    local on = want
    if want and not state.alt and Loop.twoHandActive(data) and data.ProjectALifeWeaponHeld == true then on = false end
    if state.want ~= want or state.kind ~= kind then
        local previous = state.want
        state.want, state.kind = want, kind
        data.ProjectALifeLightWant = want or nil
        data.ProjectALifeLightAlt = (want and state.alt) or nil
        if want and not previous and state.alt and Loop.twoHandActive(data) then
            state.restoreType = data.ProjectALifeActiveWeaponType
        end
        if want and state.alt and Loop.reselect(shell, nil) then
            Loop.metrics.swaps = Loop.metrics.swaps + 1
        elseif not want and previous and Loop.reselect(shell, state.restoreType) then
            state.restoreType = nil
            Loop.metrics.restores = Loop.metrics.restores + 1
        end
    end
    if state.on ~= on then
        state.on = on
        Loop.metrics.changed = Loop.metrics.changed + 1
        Loop.setVariable(shell, "ALifeLight", on and kind or "off")
        data.ProjectALifeLightKind = on and kind or nil
        data.ProjectALifeFlashlight = on or nil
        Loop.hold(shell, kind, on)
    elseif on then
        Loop.hold(shell, kind, true)
    end
    return on
end

function Loop.rebuild()
    local fence = ProjectALife.AIFence
    local list = Loop.list
    for index = #list, 1, -1 do list[index] = nil end
    if fence == nil or type(fence.owned) ~= "table" then return end
    for shell in pairs(fence.owned) do list[#list + 1] = shell end
    Loop.cursor = 1
    if Loop.audOn() then Loop.sweep(fence) end
end

function Loop.sweep(fence)
    local stale = {}
    local maps = { Loop.state, Loop.registers, Loop.props }
    for index = 1, #maps do
        for shell in pairs(maps[index]) do
            if fence.owned[shell] ~= true then stale[#stale + 1] = { maps[index], shell } end
        end
    end
    for index = 1, #stale do stale[index][1][stale[index][2]] = nil end
    Loop.metrics.swept = (Loop.metrics.swept or 0) + #stale
end

function Loop.tick()
    if not NL.on("nightlight_flashlight_rule") then return end
    local factor = NL.nightFactor(NL.hourNow())
    if factor <= 0 and Loop.active <= 0 then return end
    local fence = ProjectALife.AIFence
    if fence == nil then return end
    local now = type(getTimestampMs) == "function" and getTimestampMs() or 0
    if Loop.cursor > #Loop.list then
        Loop.rebuild()
        Loop.metrics.cycles = Loop.metrics.cycles + 1
        NL.pruneGroups(now)
        Loop.active = Loop.passLit > 0 and 1 or 0
        Loop.passLit = 0
        if #Loop.list == 0 or (factor <= 0 and Loop.active == 0) then return end
    end
    local budget = NL.numbers.perCycle
    while budget > 0 and Loop.cursor <= #Loop.list do
        local shell = Loop.list[Loop.cursor]
        Loop.cursor = Loop.cursor + 1
        budget = budget - 1
        if shell ~= nil and fence.owned[shell] and type(shell.isDead) == "function" and shell:isDead() ~= true
                and (type(fence.drivesBody) ~= "function" or fence.drivesBody(shell)) then
            Loop.metrics.visited = Loop.metrics.visited + 1
            if Loop.apply(shell, factor, now) then Loop.passLit = Loop.passLit + 1 end
        end
    end
end

if type(Events) == "table" and Events.OnTick ~= nil then
    if ProjectALife.Handlers ~= nil then
        ProjectALife.Handlers.add("OnTick", "ALifeNightLightLoop", Loop.tick, { every = NL.numbers.cadenceTicks })
    else
        Events.OnTick.Add(Loop.tick)
    end
end

return Loop
