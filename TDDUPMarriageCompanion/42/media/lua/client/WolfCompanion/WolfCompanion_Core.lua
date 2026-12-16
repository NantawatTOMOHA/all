-- polished: load banner removed

WolfCompanion = WolfCompanion or {}

WolfCompanion.members = WolfCompanion.members or {}
WolfCompanion.selected = WolfCompanion.selected or 1
WolfCompanion.pendingVisualInit = WolfCompanion.pendingVisualInit or {}
WolfCompanion.debug = false

WolfCompanion.Config = WolfCompanion.Config or {}

-- v32: apply defaults field-by-field. Build 42 loads client Lua files alphabetically,
-- so Commands.lua may create WolfCompanion.Config before Core.lua runs. The old
-- `Config = Config or { defaults }` pattern skipped these defaults when that happened,
-- causing Stay to call setBlockMovement(false) because stayBlocksMovement was nil.
local function WCCORE_default(key, value)
    if WolfCompanion.Config[key] == nil then
        WolfCompanion.Config[key] = value
    end
end

WCCORE_default("maxCreatedCompanions", 1)

-- Framework-ready build: this mod keeps spouse identity/relationship state only.
-- Movement/pathing/catch-up distances are left as legacy data for save compatibility;
-- no Lua pathing module consumes them in this build.
WCCORE_default("movingFollowDistance", 3.0)
WCCORE_default("movingRepathDistance", 2.0)
WCCORE_default("hardMaxDistance", 9.0)
WCCORE_default("idleGuardMinDistance", 1.25)
WCCORE_default("idleGuardMaxDistance", 1.75)
WCCORE_default("idleGuardPreferredDistance", 1.50)
WCCORE_default("idleTicksBeforeGuard", 60)
WCCORE_default("idleRepathCooldownTicks", 70)

-- Stay blocks movement to prevent obvious mirror drift.
WCCORE_default("stayBlocksMovement", true)

-- Follow unblocks movement; close mirrored movement is tolerated.
WCCORE_default("followBlocksMovement", false)

-- Keep inactive members in world.
WCCORE_default("keepInWorld", true)
WCCORE_default("keepInWorldMissingConfirmTicks", 20)
WCCORE_default("keepInWorldReaddCooldownTicks", 300)

-- Do not re-add a shell that the engine has already hard-killed.
WCCORE_default("disableKeepInWorldForDeadMembers", true)

-- Spouse control transfer and vehicle transfer prompts are removed.
WCCORE_default("vehicleSwitchPromptEnabled", false)
WCCORE_default("vehicleSwitchStoppedSpeedThreshold", 0.8)
WCCORE_default("controlSwitchingEnabled", false)

--------------------------------------------------
-- DEBUG
--------------------------------------------------

function WolfCompanion.log(msg)
    if WolfCompanion.debug then
        print("WolfCompanion: " .. tostring(msg))
    end
end

function WolfCompanion.safe(label, fn)
    local ok, a, b, c, d = pcall(fn)
    if not ok then
        print("WolfCompanion ERROR [" .. tostring(label) .. "]: " .. tostring(a))
        return false, nil
    end
    return true, a, b, c, d
end

function WolfCompanion.isActiveLocalPlayer(character)
    if not character then return false end

    if getSpecificPlayer then
        for i = 0, 3 do
            local player = getSpecificPlayer(i)
            if player and player == character then return true end
        end
    end

    if getPlayer then
        local player = getPlayer()
        if player and player == character then return true end
    end

    return false
end

function WolfCompanion.isInactiveCompanionMember(character)
    if not character then return false end
    if WolfCompanion.isActiveLocalPlayer and WolfCompanion.isActiveLocalPlayer(character) == true then return false end

    local md = character.getModData and character:getModData() or nil
    if not md then return false end

    -- v28eg: the live player is registered as the framework's "original player".
    -- After a player death/respawn, the old player shell can remain in WolfCompanion.members.
    -- It must never be treated as an inactive spouse/companion target.
    if md.wolfCompanionOriginalPlayer == true
            or md.tddupCompanionOriginalPlayer == true
            or tostring(md.wolfCompanionId or "") == "wolfcompanion_original_player" then
        return false
    end

    return md.wolfCompanionMember == true
end

--------------------------------------------------
-- VISUAL INIT
--------------------------------------------------

function WolfCompanion.initVisual(character)
    if not character then return end

    -- Vanilla owns the current local player's render model. Companion visual
    -- repairs are for inactive spouse shells; resetting the active player's model
    -- can leave FBO/tree-occlusion render state stale in B42.
    if WolfCompanion.isActiveLocalPlayer and WolfCompanion.isActiveLocalPlayer(character) == true then return end

    if character.setSceneCulled then character:setSceneCulled(false) end
    if character.reloadOutfit then character:reloadOutfit() end

    if character.resetModelNextFrame then
        character:resetModelNextFrame()
    elseif character.resetModel then
        character:resetModel()
    end
end

--------------------------------------------------
-- HELPERS
--------------------------------------------------

function WolfCompanion.getLeader()
    return getSpecificPlayer(0)
end

function WolfCompanion.isValidCharacter(character)
    if not character then return false end

    -- HF62: a registered spouse is an engine/presentation shell.  Vanilla
    -- isDead()/getHealth()/BodyDamage are non-authoritative and must never
    -- evict the spouse from the companion roster.  TDDUP Medical/lifeState
    -- own incapacitation; engine death is handled as an isolation escape.
    local md = character.getModData and character:getModData() or nil
    if md and md.wolfCompanionMember == true then
        return true
    end

    if character.isDead then
        local ok, dead = WolfCompanion.safe("isDead", function()
            return character:isDead()
        end)
        if ok and dead == true then return false end
    end

    if character.getHealth then
        local ok, hp = WolfCompanion.safe("getHealth", function()
            return character:getHealth()
        end)
        if ok and tonumber(hp) and tonumber(hp) <= 0 then return false end
    end

    return true
end


function WolfCompanion.getFirstName(character)
    if not character then return "Companion" end

    local desc = character.getDescriptor and character:getDescriptor() or nil
    if desc and desc.getForename then
        local ok, first = WolfCompanion.safe("getForename", function()
            return desc:getForename()
        end)
        if ok and first and tostring(first) ~= "" then
            return tostring(first)
        end
    end

    if character.getFullName then
        local ok, name = WolfCompanion.safe("getFullName.first", function()
            return character:getFullName()
        end)
        if ok and name and tostring(name) ~= "" then
            local s = tostring(name)
            local first = string.match(s, "^(%S+)")
            if first and first ~= "" then return first end
        end
    end

    return "Companion"
end

function WolfCompanion.getCompanionDisplayName(character)
    -- Spoken/immersive dialogue should usually use first names.
    -- Debug logs and menus can still use getFullName when full identity is useful.
    if WolfCompanion.getFirstName then return WolfCompanion.getFirstName(character) end
    return WolfCompanion.getFullName and WolfCompanion.getFullName(character) or "Companion"
end

function WolfCompanion.getFullName(character)
    if not character then return "Companion" end

    if character.getFullName then
        local ok, name = WolfCompanion.safe("getFullName", function()
            return character:getFullName()
        end)
        if ok and name and tostring(name) ~= "" then return tostring(name) end
    end

    local desc = character.getDescriptor and character:getDescriptor() or nil
    if desc then
        local first = desc.getForename and desc:getForename() or "Wolf"
        local last = desc.getSurname and desc:getSurname() or "Companion"
        return tostring(first) .. " " .. tostring(last)
    end

    return "Companion"
end

function WolfCompanion.distance(a, b)
    if not a or not b then return 9999 end
    return IsoUtils.DistanceTo(a:getX(), a:getY(), b:getX(), b:getY())
end

function WolfCompanion.distanceXY(x1, y1, x2, y2)
    return IsoUtils.DistanceTo(x1, y1, x2, y2)
end

function WolfCompanion.manhattanSquareDistance(aSquare, bSquare)
    if not aSquare or not bSquare then return 9999 end
    return math.abs(aSquare:getX() - bSquare:getX()) + math.abs(aSquare:getY() - bSquare:getY())
end

function WolfCompanion.sameZ(a, b)
    if not a or not b then return false end
    return math.floor(a:getZ() or 0) == math.floor(b:getZ() or 0)
end

function WolfCompanion.getInactiveMember()
    for i = 1, #WolfCompanion.members do
        local member = WolfCompanion.members[i]
        if member and WolfCompanion.isInactiveCompanionMember and WolfCompanion.isInactiveCompanionMember(member) == true and WolfCompanion.isValidCharacter(member) then
            return member, i
        end
    end

    return nil, nil
end

function WolfCompanion.countCreatedCompanions()
    local count = 0

    for i = 1, #WolfCompanion.members do
        local member = WolfCompanion.members[i]
        if member then
            local md = member:getModData()
            if md and md.wolfCompanionOriginalPlayer ~= true
                    and md.tddupCompanionOriginalPlayer ~= true
                    and tostring(md.wolfCompanionId or "") ~= "wolfcompanion_original_player" then
                count = count + 1
            end
        end
    end

    return count
end

--------------------------------------------------
-- REGISTER MEMBER
--------------------------------------------------

function WolfCompanion.registerMember(character)
    if not character then return nil end

    for i = 1, #WolfCompanion.members do
        if WolfCompanion.members[i] == character then
            return i
        end
    end

    table.insert(WolfCompanion.members, character)
    WolfCompanion.initVisual(character)

    local md = character:getModData()
    md.wolfCompanionMember = true

    -- v26 compatibility: every member needs a stable command/debug identity.
    if not md.wolfCompanionId then
        if md.wolfCompanionOriginalPlayer == true then
            md.wolfCompanionId = "wolfcompanion_original_player"
        else
            md.wolfCompanionId = "wolfcompanion_live_" .. tostring(#WolfCompanion.members)
        end
    end

    md.eventQueued = md.eventQueued or {}
    md.eventQueued["walk"] = false
    md.roamFollow = nil
    md.roamSquare = nil

    WolfCompanion.log("registered member " .. tostring(#WolfCompanion.members) .. ": " .. WolfCompanion.getFullName(character))
    return #WolfCompanion.members
end

--------------------------------------------------
-- VEHICLE SAFETY
--------------------------------------------------

-- v60/v27b: Build 42 vehicle seating can temporarily make an IsoPlayer
-- report as not existing in the moving-object world while still being a
-- valid vehicle occupant. Re-adding that character as a moving object can
-- break the seat/render/camera relationship, causing invisible passengers
-- or apparent ejection during old control-transfer tests.
--
-- Framework-ready build: vehicle seating is only guarded against unsafe re-adds.
-- Passenger loading, vehicle prompts, and seat/control transfer are not owned here.
function WolfCompanion.getVehicleSafe(character)
    if not character then return nil end

    local ok, vehicle = pcall(function()
        if character.getVehicle then
            return character:getVehicle()
        end
        return nil
    end)

    if ok == true then
        return vehicle
    end

    return nil
end

function WolfCompanion.isInVehicle(character)
    return WolfCompanion.getVehicleSafe(character) ~= nil
end

function WolfCompanion.getVehicleSwitchVehicle(a, b)
    return nil
end

function WolfCompanion.getVehicleSpeedKmh(vehicle)
    if not vehicle then return 0 end

    local ok, speed = pcall(function()
        if vehicle.getCurrentSpeedKmHour then
            return vehicle:getCurrentSpeedKmHour()
        end
        return 0
    end)

    if ok == true and tonumber(speed) then
        return tonumber(speed)
    end

    return 0
end

function WolfCompanion.vehicleIsMoving(vehicle)
    return false
end

function WolfCompanion.vehicleEngineRunning(vehicle)
    return false
end

function WolfCompanion.vehicleSwitchBlocked(a, b)
    return true
end

function WolfCompanion.vehicleSwitchPromptNeeded(a, b)
    return false
end

function WolfCompanion.onVehicleSwitchPromptResult(target, button)
    WolfCompanion._vehicleSwitchPromptOpen = false
    return false
end

function WolfCompanion.promptVehicleSwitch(member)
    return false
end

function WolfCompanion.findMemberIndex(member)
    if not member or not WolfCompanion.members then return nil end
    for i = 1, #WolfCompanion.members do
        if WolfCompanion.members[i] == member then return i end
    end
    return nil
end

--------------------------------------------------
-- KEEP CHARACTER IN WORLD
--------------------------------------------------

function WolfCompanion.keepInWorld(character)
    if not character then return end
    if WolfCompanion.Config.keepInWorld ~= true then return end
    if WolfCompanion.FrameworkBridge and WolfCompanion.FrameworkBridge.frameworkOwnsBody and WolfCompanion.FrameworkBridge.frameworkOwnsBody(character) == true then return end

    -- The local player body is owned by vanilla. Re-adding it as a moving object
    -- during a brief collision/render transition can stack physics bodies.
    if WolfCompanion.isActiveLocalPlayer and WolfCompanion.isActiveLocalPlayer(character) == true then return end

    -- v60/v27b: never force-add a seated vehicle occupant back as a moving
    -- world object. Vehicle seating owns that character until they exit.
    local mdVehicle = character.getModData and character:getModData() or nil
    if WolfCompanion.isInVehicle and WolfCompanion.isInVehicle(character) == true then
        if mdVehicle and mdVehicle.wolfCompanionVehicleKeepInWorldLogged ~= true then
            mdVehicle.wolfCompanionVehicleKeepInWorldLogged = true
            WolfCompanion.log("keepInWorld skipped for vehicle occupant " .. tostring(WolfCompanion.getFullName and WolfCompanion.getFullName(character) or character))
        end
        return
    elseif mdVehicle then
        mdVehicle.wolfCompanionVehicleKeepInWorldLogged = nil
    end

    -- v36: if vanilla has already created a corpse/zombie/death state, do not
    -- re-add the old IsoPlayer body. Re-adding a hard-dead member can create the
    -- duplicate/naked-body style corruption we saw during real-damage testing.
    if WolfCompanion.Config.disableKeepInWorldForDeadMembers ~= false then
        if character.isDead then
            local ok, dead = WolfCompanion.safe("keepInWorld.isDead", function()
                return character:isDead()
            end)
            if ok and dead == true then return end
        end
    end

    if character:getSquare() ~= nil then
        local md = character.getModData and character:getModData() or nil
        if character.isExistInTheWorld and not character:isExistInTheWorld() then
            if md and md.wolfCompanionVanillaDeathSuspected == true then
                return
            end

            local now = tonumber(WolfCompanion._coreTick or 0) or 0
            if md then
                md.wolfCompanionKeepInWorldMissingTicks = (tonumber(md.wolfCompanionKeepInWorldMissingTicks or 0) or 0) + 1
                local confirmTicks = tonumber(WolfCompanion.Config.keepInWorldMissingConfirmTicks or 20) or 20
                if md.wolfCompanionKeepInWorldMissingTicks < confirmTicks then
                    return
                end

                local lastAdd = tonumber(md.wolfCompanionKeepInWorldLastAddTick or -999999) or -999999
                local cooldown = tonumber(WolfCompanion.Config.keepInWorldReaddCooldownTicks or 300) or 300
                if now - lastAdd < cooldown then
                    return
                end
                md.wolfCompanionKeepInWorldLastAddTick = now
            end

            getWorld():getCell():addMovingObject(character)
            WolfCompanion.initVisual(character)
            if WolfCompanion.pulseTransitionVisibility then
                WolfCompanion.pulseTransitionVisibility(character, "keep_in_world_readd", 45, false, true)
            end
            WolfCompanion.log("re-added character to world")
        elseif md then
            md.wolfCompanionKeepInWorldMissingTicks = 0
        end
    end
end

function WolfCompanion.getOtherPlayableMember(character)
    if not WolfCompanion.members then return nil end
    for i = 1, #WolfCompanion.members do
        local other = WolfCompanion.members[i]
        if other and other ~= character and WolfCompanion.isValidCharacter(other) then
            return other, i
        end
    end
    return nil, nil
end

function WolfCompanion.onPlayerDeath(player)
    if not player or not player.getModData then return end
    local md = player:getModData()
    if not md or md.wolfCompanionMember ~= true then return end

    -- Framework-ready build: do not transfer local-player control from this mod.
    WolfCompanion.log("WARNING: vanilla death event reached Wolf Companion member " .. WolfCompanion.getFullName(player) .. "; control transfer is disabled")
end

if Events and Events.OnPlayerDeath and WolfCompanion._v36PlayerDeathHooked ~= true then
    Events.OnPlayerDeath.Add(WolfCompanion.onPlayerDeath)
    WolfCompanion._v36PlayerDeathHooked = true
end

--------------------------------------------------
-- CONTROL TRANSFER REMOVED
--------------------------------------------------

function WolfCompanion.switchTo(member)
    -- Framework-ready build: local-player ownership is never transferred here.
    -- Our NPC framework may read WolfCompanion.members/modData and own AI bodies.
    return false
end

function WolfCompanion.switchToIndex(index)
    return false
end

function WolfCompanion.cycleNext()
    return false
end

function WolfCompanion.onKeyPressed(key)
    return false
end

--------------------------------------------------
-- TICK
--------------------------------------------------

function WolfCompanion.onTick(ticks)
    local perf = rawget(_G, "WolfBondPerf")
    if perf and perf.Count then perf.Count("legacyWolfCompanion.OnTick.invoke", 1) end
    WolfCompanion._coreTick = tonumber(ticks or 0) or ((tonumber(WolfCompanion._coreTick or 0) or 0) + 1)
    local player = getSpecificPlayer(0)

    local passiveSuspended = false
    if TDDUPCompanionCore and TDDUPCompanionCore.IsPassiveOrderSuspended then
        passiveSuspended = TDDUPCompanionCore.IsPassiveOrderSuspended() == true
    end

    if perf and perf.Units then perf.Units("legacyWolfCompanion.memberVisits", #WolfCompanion.members) end
    for i = 1, #WolfCompanion.members do
        local member = WolfCompanion.members[i]
        local memberSuspended = TDDUPCompanionCore
            and TDDUPCompanionCore.IsPassiveOrderSuspended
            and TDDUPCompanionCore.IsPassiveOrderSuspended(member) == true
        if member and memberSuspended ~= true then WolfCompanion.keepInWorld(member) end
    end

    -- M51P1: passive Stay/Relax bodies are snapshot-frozen offscreen.
    -- CombatCore owns the cheap distance wake check; Marriage does no background
    -- command/duo maintenance while the spouse is suspended.
    if passiveSuspended == true then return end
    if perf and perf.Active then perf.Active("legacyWolfCompanion.OnTick.active", 1) end

    -- v37: process Help Up stand/restore directly from Core.OnTick instead of
    -- relying only on the updateDuoTick wrapper chain. This prevents the
    -- post-help body from lingering in vanilla mirror-input mode.
    if WolfCompanion.updatePostHelpRecoveryTick then
        WolfCompanion.safe("updatePostHelpRecoveryTick", function()
            WolfCompanion.updatePostHelpRecoveryTick()
        end)
    end

    if WolfCompanion.updateCommands then
        WolfCompanion.safe("updateCommands", function()
            WolfCompanion.updateCommands()
        end)
    end

    if WolfCompanion.updateDuoTick then
        WolfCompanion.safe("updateDuoTick", function()
            WolfCompanion.updateDuoTick()
        end)
    end
end

Events.OnTick.Add(WolfCompanion.onTick)

--------------------------------------------------
-- GAME START
--------------------------------------------------

WolfCompanion.onGameStart = function()
    WolfCompanion.log("Game Started")

    local player = getSpecificPlayer(0)
    if not player then return end

    local md = player:getModData()
    md.wolfCompanionOriginalPlayer = true
    md.wolfCompanionMember = true
    md.wolfCompanionId = md.wolfCompanionId or "wolfcompanion_original_player"

    WolfCompanion.registerMember(player)

    if WolfCompanion.restoreRoster then
        WolfCompanion.restoreRoster()
    end

    if WolfCompanion.pulseTransitionVisibility then
        WolfCompanion.pulseTransitionVisibility(player, "game_start_visibility_seed", 60, true, false)
    end

    WolfCompanion.selected = 1
    WolfCompanion.log("member count = " .. tostring(#WolfCompanion.members))
end

Events.OnGameStart.Add(WolfCompanion.onGameStart)
