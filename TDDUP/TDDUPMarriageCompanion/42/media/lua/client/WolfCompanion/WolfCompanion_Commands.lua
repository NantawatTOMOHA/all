-- polished: load banner removed

WolfCompanion = WolfCompanion or {}
WolfCompanion.Config = WolfCompanion.Config or {}
WolfCompanion.commands = WolfCompanion.commands or {}

-- v32: Commands.lua can load before Core.lua. Defaults used with `== true`
-- must be initialized here too, or Stay will accidentally call setBlockMovement(false).
if WolfCompanion.Config.stayBlocksMovement == nil then WolfCompanion.Config.stayBlocksMovement = true end
if WolfCompanion.Config.followBlocksMovement == nil then WolfCompanion.Config.followBlocksMovement = false end
if WolfCompanion.Config.keepInWorld == nil then WolfCompanion.Config.keepInWorld = true end
WolfCompanion.Config.stayAnchorCorrectionEnabled = false -- Framework-ready: no Lua anchor snapping or teleport correction
WolfCompanion.Config.stayAnchorSnapDistance = WolfCompanion.Config.stayAnchorSnapDistance or 1.25
WolfCompanion.Config.stayAnchorSnapCooldownTicks = WolfCompanion.Config.stayAnchorSnapCooldownTicks or 90
WolfCompanion.Config.stayAnchorMaxSnapDistance = WolfCompanion.Config.stayAnchorMaxSnapDistance or 5.0
WolfCompanion.Config.stayDebug = WolfCompanion.Config.stayDebug == true
WolfCompanion.Config.stayAnchorSnapWhileLeaderMoving = WolfCompanion.Config.stayAnchorSnapWhileLeaderMoving == true


local function WCMD_safeCall(label, fn)
    local ok, err = pcall(fn)
    if not ok and WolfCompanion and WolfCompanion.log then
        WolfCompanion.log("safeCall failed " .. tostring(label) .. ": " .. tostring(err))
    end
    return ok
end

local function WCMD_frameworkOwnsBody(character)
    return WolfCompanion
        and WolfCompanion.FrameworkBridge
        and WolfCompanion.FrameworkBridge.frameworkOwnsBody
        and WolfCompanion.FrameworkBridge.frameworkOwnsBody(character) == true
end

local function WCMD_setHardMovementLock(character, locked)
    if WolfCompanion and WolfCompanion.FrameworkBridge and WolfCompanion.FrameworkBridge.frameworkOwnsBody and WolfCompanion.FrameworkBridge.frameworkOwnsBody(character) == true then return end
    if not character then return end
    locked = locked == true

    -- Build 42.17: setBlockMovement alone can still allow inactive IsoPlayer drift/mirror edge cases.
    -- setIgnoreMovement is a stronger IsoGameCharacter movement-input ignore flag when available.
    if not WCMD_frameworkOwnsBody(character) and character.setBlockMovement then
        WCMD_safeCall("setBlockMovement", function() character:setBlockMovement(locked) end)
    end
    if not WCMD_frameworkOwnsBody(character) and character.setIgnoreMovement then
        WCMD_safeCall("setIgnoreMovement", function() character:setIgnoreMovement(locked) end)
    end
    if locked then
        if character.setAutoWalk then WCMD_safeCall("setAutoWalk.false", function() character:setAutoWalk(false) end) end
        if character.setMoving then WCMD_safeCall("setMoving.false", function() character:setMoving(false) end) end
        if character.setRunning then WCMD_safeCall("setRunning.false", function() character:setRunning(false) end) end
        if character.setSprinting then WCMD_safeCall("setSprinting.false", function() character:setSprinting(false) end) end
        if character.setMoveDelta then WCMD_safeCall("setMoveDelta.0", function() character:setMoveDelta(0.0) end) end
        if not WCMD_frameworkOwnsBody(character) and character.StopAllActionQueue then WCMD_safeCall("StopAllActionQueue", function() character:StopAllActionQueue() end) end
    end
end

WolfCompanion.setHardMovementLock = WCMD_setHardMovementLock

local function WCMD_clearLegacyRelaxState(character)
    if not character or not character.getModData then return end
    local md = character:getModData()
    if not md then return end
    md.wolfCompanionRelaxActive = false
    md.wolfCompanionRelax = nil
    md.wolfCompanionRelaxAnchorBuilding = nil
    md.wolfCompanionRelaxDefenseTicks = nil
    md.wolfCompanionRelaxHeldStay = nil
end


local function WCMD_cancelHousehold(character, reason)
    if TDDUPHousehold and TDDUPHousehold.state and TDDUPHousehold.state.active == true
        and type(TDDUPHousehold.cancel) == "function"
    then
        WCMD_safeCall("cancelHousehold", function()
            TDDUPHousehold.cancel(character, reason or "spouse_order_changed", true)
        end)
    end
end



-- v13 rollback/detox helper:
-- v12 tested the full PlayerSitOnFurnitureState path and it could leave inactive
-- companion IsoPlayers with furniture/sleep animation ownership, causing mirror drift
-- and ignored orders. Clear only transient pose/state flags; do not change the
-- user's command except where the caller intentionally does so.
local function WCMD_clearFurniturePoseState(character)
    if WolfCompanion and WolfCompanion.FrameworkBridge and WolfCompanion.FrameworkBridge.frameworkOwnsBody and WolfCompanion.FrameworkBridge.frameworkOwnsBody(character) == true then return end
    if not character then return end

    if TchAL and TchAL.clearVariable then
        WCMD_safeCall("detox.TchAL.SleepState", function() TchAL.clearVariable(character, "SleepState") end)
        WCMD_safeCall("detox.TchAL.SleepStateOnGround", function() TchAL.clearVariable(character, "SleepStateOnGround") end)
    end

    if character.clearVariable then
        for _, name in ipairs({
            "SleepState", "SleepStateOnGround", "SitGroundAnim",
            "PerformingAction", "IsPerformingAnAction", "LootPosition",
            "SatChairStarted", "bSitOnGround", "bOnFloor", "bKnockedDown",
            "bCrawling", "bMoving", "bRunning", "bSprinting",
            "WolfCompanionCombatAnim", "WolfCompanionBarehandShove",
            "WolfCompanionSwingAnim", "WolfCompanionCombatIntentMode"
        }) do
            WCMD_safeCall("detox.clearVariable." .. tostring(name), function() character:clearVariable(name) end)
        end
    end

    if character.setVariable then
        for _, name in ipairs({
            "bSitOnGround", "bOnFloor", "bKnockedDown", "bCrawling",
            "bMoving", "bRunning", "bSprinting", "IsPerformingAnAction"
        }) do
            WCMD_safeCall("detox.setVariable.false." .. tostring(name), function() character:setVariable(name, "false") end)
        end
    end

    if character.setSitOnGround then WCMD_safeCall("detox.setSitOnGround.false", function() character:setSitOnGround(false) end) end
    if character.setIsResting then WCMD_safeCall("detox.setIsResting.false", function() character:setIsResting(false) end) end
    if character.setBed then WCMD_safeCall("detox.setBed.nil", function() character:setBed(nil) end) end
    if character.setSitOnFurnitureObject then WCMD_safeCall("detox.setSitOnFurnitureObject.nil", function() character:setSitOnFurnitureObject(nil) end) end

    if character.NPCSetAiming then WCMD_safeCall("detox.NPCSetAiming.false", function() character:NPCSetAiming(false) end) end
    if character.NPCSetAttack then WCMD_safeCall("detox.NPCSetAttack.false", function() character:NPCSetAttack(false) end) end
    if character.NPCSetMelee then WCMD_safeCall("detox.NPCSetMelee.false", function() character:NPCSetMelee(false) end) end

    if character.getX then
        local x = character:getX()
        local y = character.getY and character:getY() or nil
        local z = character.getZ and character:getZ() or nil
        if x and character.setLx then WCMD_safeCall("detox.setLx", function() character:setLx(x) end) end
        if y and character.setLy then WCMD_safeCall("detox.setLy", function() character:setLy(y) end) end
        if z and character.setLz then WCMD_safeCall("detox.setLz", function() character:setLz(z) end) end
    end
end

WolfCompanion.clearFurniturePoseState = WCMD_clearFurniturePoseState


local function WCMD_clearActionQueue(character)
    if WolfCompanion and WolfCompanion.FrameworkBridge and WolfCompanion.FrameworkBridge.frameworkOwnsBody and WolfCompanion.FrameworkBridge.frameworkOwnsBody(character) == true then return end
    if not character then return end

    -- v29: Do NOT call ISTimedActionQueue.clear or q:clear() on inactive IsoPlayers.
    -- In Build 42.17 that path threw "Object tried to call nil in clear" from
    -- vanilla ISTimedActionQueue.lua and spammed errors every Stay tick.
    -- StopAllActionQueue is the safest available character-owned clear.
    if not WCMD_frameworkOwnsBody(character) and character.StopAllActionQueue then
        WCMD_safeCall("StopAllActionQueue", function() character:StopAllActionQueue() end)
    end
end

local function WCMD_zeroMotion(character)
    if WolfCompanion and WolfCompanion.FrameworkBridge and WolfCompanion.FrameworkBridge.frameworkOwnsBody and WolfCompanion.FrameworkBridge.frameworkOwnsBody(character) == true then return end
    if not character then return end
    if character.setAutoWalk then WCMD_safeCall("setAutoWalk.false", function() character:setAutoWalk(false) end) end
    if character.setMoving then WCMD_safeCall("setMoving.false", function() character:setMoving(false) end) end
    if character.setRunning then WCMD_safeCall("setRunning.false", function() character:setRunning(false) end) end
    if character.setSprinting then WCMD_safeCall("setSprinting.false", function() character:setSprinting(false) end) end
    if character.setForceRun then WCMD_safeCall("setForceRun.false", function() character:setForceRun(false) end) end
    if character.setForceSprint then WCMD_safeCall("setForceSprint.false", function() character:setForceSprint(false) end) end
    if character.setMoveDelta then WCMD_safeCall("setMoveDelta.0", function() character:setMoveDelta(0.0) end) end
    if character.setVariable then
        WCMD_safeCall("setVariable.bMoving.false", function() character:setVariable("bMoving", "false") end)
        WCMD_safeCall("setVariable.bRunning.false", function() character:setVariable("bRunning", "false") end)
        WCMD_safeCall("setVariable.bSprinting.false", function() character:setVariable("bSprinting", "false") end)
    end
end

local function WCMD_sameZNumber(a, b)
    if a == nil or b == nil then return false end
    return math.floor(tonumber(a) or 0) == math.floor(tonumber(b) or 0)
end

local function WCMD_setStayAnchor(character)
    if not character or not character.getModData then return end
    local md = character:getModData()
    md.wolfCompanionStay = md.wolfCompanionStay or {}
    md.wolfCompanionStay.anchorX = character:getX()
    md.wolfCompanionStay.anchorY = character:getY()
    md.wolfCompanionStay.anchorZ = character:getZ()
    md.wolfCompanionStay.lastSnapTick = 0
end

local function WCMD_isActiveLeaderMoving()
    local leader = getSpecificPlayer and getSpecificPlayer(0) or nil
    if not leader then return false end
    if leader.isPlayerMoving then
        local ok, moving = pcall(function() return leader:isPlayerMoving() end)
        if ok and moving == true then return true end
    end

    local md = leader:getModData()
    md.wolfCompanionStayLeaderProbe = md.wolfCompanionStayLeaderProbe or {}
    local probe = md.wolfCompanionStayLeaderProbe
    local x, y = leader:getX(), leader:getY()
    local lastX, lastY = probe.x, probe.y
    probe.x, probe.y = x, y
    if lastX == nil or lastY == nil then return false end
    local dx = x - lastX
    local dy = y - lastY
    return ((dx * dx) + (dy * dy)) > 0.0004
end

local function WCMD_applyStayAnchorCorrection(character)
    -- Framework-ready build: no setX/setY/setZ anchor correction or teleporting.
    -- Stay is maintained by simple metadata + movement lock only.
    if character then WCMD_zeroMotion(character) end
end

function WolfCompanion.getCharacterCommandId(character)
    if not character then return nil end
    local md = character:getModData()
    if md and md.wolfCompanionId then return md.wolfCompanionId end
    return tostring(character)
end

local function WCMD_clearTransientMovement(character)
    if not character then return end
    local md = character:getModData()
    if not md then return end

    md.eventQueued = md.eventQueued or {}
    md.eventQueued["walk"] = false
    md.roamSquare = nil
    md.wolfCompanionLastTargetX = nil
    md.wolfCompanionLastTargetY = nil
    md.wolfCompanionPacingLeash = nil
    md.wolfCompanionStayMode = false
    md.wolfCompanionStayHoldTicks = 0
    md.wolfCompanionGuardPositionActive = false
    md.wolfCompanionGuardPosition = nil

    WCMD_clearActionQueue(character)
end

function WolfCompanion.setCommand(character, command, target)
    if not character then return end

    WCMD_clearFurniturePoseState(character)
    WCMD_clearLegacyRelaxState(character)
    WCMD_cancelHousehold(character, "spouse_order_changed")

    local md = character:getModData()
    md.eventQueued = md.eventQueued or {}
    md.eventQueued["walk"] = false
    md.wolfCompanionPacingLeash = nil
    md.wolfCompanionCommand = command
    md.wolfCompanionCommandTarget = target
    md.roamSquare = nil

    if command ~= "radio_goto" and command ~= "radio_vehicle" then
        md.wolfCompanionRadioCommand = nil
        md.wolfCompanionRadioCommandActive = false
        md.wolfCompanionRadioSuppressFollow = false
        md["wolfCompanionSimCombatROE"] = nil
    end

    if command == "follow" then
        md.roamFollow = target
        md.wolfCompanionStayMode = false
        md.wolfCompanionStayHoldTicks = 0
        md.wolfCompanionGuardPositionActive = false
        md.wolfCompanionGuardPosition = nil

    else
        md.roamFollow = nil
        if command ~= "stay" then
            md.wolfCompanionStayMode = false
            md.wolfCompanionStayHoldTicks = 0
        end
    end

    local id = WolfCompanion.getCharacterCommandId(character)
    WolfCompanion.commands[id] = {
        character = character,
        command = command,
        target = target
    }

    WolfCompanion.log("command set: " .. tostring(command) .. " for " .. tostring(id))
end

function WolfCompanion.clearCommand(character)
    if not character then return end

    WCMD_clearFurniturePoseState(character)

    local id = WolfCompanion.getCharacterCommandId(character)
    WolfCompanion.commands[id] = nil

    local md = character:getModData()
    if md then
        md.wolfCompanionCommand = nil
        md.wolfCompanionCommandTarget = nil
        md.wolfCompanionRadioCommand = nil
        md.wolfCompanionRadioCommandActive = false
        md.wolfCompanionRadioSuppressFollow = false
        md["wolfCompanionSimCombatROE"] = nil
        md.roamFollow = nil
        md.roamSquare = nil
        md.wolfCompanionLastTargetX = nil
        md.wolfCompanionLastTargetY = nil
        md.eventQueued = md.eventQueued or {}
        md.eventQueued["walk"] = false
        md.wolfCompanionPacingLeash = nil
        md.wolfCompanionGuardPositionActive = false
        md.wolfCompanionGuardPosition = nil
    end

    WCMD_clearActionQueue(character)

    -- v31: do NOT unlock movement inside clearCommand.
    -- The original solid Stay path called clearCommand() and then setBlockMovement(true).
    -- v26-v30 added an unlock here, which reopened movement ownership during Stay.
    -- Follow/Stay/Guard release their own locks without transferring control.

    WolfCompanion.log("command cleared for " .. tostring(id))
end

function WolfCompanion.commandFollow(character)
    WCMD_cancelHousehold(character, "follow_command")
    WCMD_clearLegacyRelaxState(character)
    WCMD_clearFurniturePoseState(character)
    local leader = getSpecificPlayer(0)
    if not character or not leader or character == leader then return end

    WCMD_clearTransientMovement(character)

    -- Follow records an intent and releases the hard Stay lock; NPC framework owns pathing.
    WCMD_setHardMovementLock(character, WolfCompanion.Config.followBlocksMovement == true)

    WolfCompanion.setCommand(character, "follow", leader)

    if leader.playEmote then
        leader:playEmote("comehere")
    end
end

function WolfCompanion.commandStay(character)
    WCMD_cancelHousehold(character, "stay_command")
    WCMD_clearLegacyRelaxState(character)
    WCMD_clearFurniturePoseState(character)
    if not character then return end

    --------------------------------------------------
    -- v31 RESTORED V16-STYLE SIMPLE STAY
    --------------------------------------------------
    -- Earlier working builds treated Stay as absence of a follow command
    -- plus setBlockMovement(true). v26-v29 changed Stay into an explicit
    -- tick-maintained command and then added anchor snapping with setX/setY.
    -- That caused visible vanish/teleport behavior as the inactive IsoPlayer
    -- mirror drift fought the anchor correction. v30 correctly removed anchors,
    -- but clearCommand still contained a newer unlock step. v31 removes that.
    --
    -- So Stay is intentionally simple again:
    --   * clear any Follow command
    --   * clear walk request flags
    --   * block movement once
    --   * do NOT add a persistent "stay" command
    --   * do NOT anchor snap / setX / setY / setZ
    --------------------------------------------------

    WolfCompanion.clearCommand(character)

    local md = character:getModData()
    if md then
        md.wolfCompanionCommand = nil
        md.wolfCompanionCommandTarget = nil
        md.wolfCompanionRadioCommand = nil
        md.wolfCompanionRadioCommandActive = false
        md.wolfCompanionRadioSuppressFollow = false
        md["wolfCompanionSimCombatROE"] = nil
        md.roamFollow = nil
        md.roamSquare = nil
        md.eventQueued = md.eventQueued or {}
        md.eventQueued["walk"] = false
        md.wolfCompanionStayMode = true
        md.wolfCompanionStayHoldTicks = 240
        md.wolfCompanionStay = nil
        md.wolfCompanionGuardPositionActive = false
        md.wolfCompanionGuardPosition = nil
    end

    if not WCMD_frameworkOwnsBody(character) and character.StopAllActionQueue then
        WCMD_safeCall("stay.StopAllActionQueue.once", function() character:StopAllActionQueue() end)
    end

    local shouldBlock = WolfCompanion.Config.stayBlocksMovement ~= false
    if not WCMD_frameworkOwnsBody(character) and character.setBlockMovement then
        WCMD_safeCall("stay.setBlockMovement.true", function()
            character:setBlockMovement(shouldBlock)
        end)
    end

    -- Do not use setIgnoreMovement, setX/setY anchor correction, or repeated
    -- StopAllActionQueue here. Those were the v27-v29 causes of jitter/vanish.

    local leader = getSpecificPlayer(0)
    if leader and leader.playEmote then
        leader:playEmote("stop")
    end

    WolfCompanion.log("stay command issued - simple block mode block=" .. tostring(WolfCompanion.Config.stayBlocksMovement ~= false))
end


function WolfCompanion.commandGuardPosition(character)
    WCMD_cancelHousehold(character, "guard_command")
    WCMD_clearLegacyRelaxState(character)
    if not character then return end

    --------------------------------------------------
    -- v109 GUARD POSITION
    --------------------------------------------------
    -- Holds the companion at their current location without clearing Follow protection systems.
    -- This is a persistent command intent. The NPC framework owns movement/combat.
    -- No teleporting, no corpse/proxy path.
    --------------------------------------------------

    WCMD_clearTransientMovement(character)

    local md = character:getModData()
    if md then
        md.roamFollow = nil
        md.roamSquare = nil
        md.eventQueued = md.eventQueued or {}
        md.eventQueued["walk"] = false
        md.wolfCompanionStayMode = false
        md.wolfCompanionStayHoldTicks = 0
        md.wolfCompanionGuardPositionActive = true
        md.wolfCompanionGuardPosition = md.wolfCompanionGuardPosition or {}
        md.wolfCompanionGuardPosition.anchorX = character:getX()
        md.wolfCompanionGuardPosition.anchorY = character:getY()
        md.wolfCompanionGuardPosition.anchorZ = character:getZ()
        md.wolfCompanionGuardPosition.startedTick = (WolfCompanion._commandTick or 0)
        md.wolfCompanionGuardPositionROE = md.wolfCompanionGuardPositionROE or "defensive"
    end

    -- A held guard should be stationary. Combat/pathing is intentionally not owned here.
    if not WCMD_frameworkOwnsBody(character) and character.setBlockMovement then
        WCMD_safeCall("guardposition.setBlockMovement.true", function()
            character:setBlockMovement(true)
        end)
    end
    WCMD_zeroMotion(character)

    WolfCompanion.setCommand(character, "guardposition", nil)

    local leader = getSpecificPlayer(0)
    if leader and leader.playEmote then
        leader:playEmote("stop")
    end

    WolfCompanion.log("guard position command issued for " .. tostring(WolfCompanion.getFullName and WolfCompanion.getFullName(character) or WolfCompanion.getCharacterCommandId(character)))
end

function WolfCompanion.updateGuardPositionCommand(character, data)
    if not character then return end
    local md = character:getModData()
    if not md then return end

    md.wolfCompanionCommand = "guardposition"
    md.wolfCompanionCommandTarget = nil
    md.roamFollow = nil
    md.roamSquare = nil
    md.eventQueued = md.eventQueued or {}
    md.eventQueued["walk"] = false
    md.wolfCompanionGuardPositionActive = true
    md.wolfCompanionGuardPosition = md.wolfCompanionGuardPosition or {}
    if md.wolfCompanionGuardPosition.anchorX == nil then
        md.wolfCompanionGuardPosition.anchorX = character:getX()
        md.wolfCompanionGuardPosition.anchorY = character:getY()
        md.wolfCompanionGuardPosition.anchorZ = character:getZ()
    end
    md.wolfCompanionPacingLeash = nil

    -- Keep them planted, but do not spam action-queue clearing or teleport corrections.
    if not WCMD_frameworkOwnsBody(character) and character.setBlockMovement then
        WCMD_safeCall("guardposition.maintain.setBlockMovement.true", function()
            character:setBlockMovement(true)
        end)
    end
    WCMD_zeroMotion(character)
end

function WolfCompanion.updateStayCommand(character, data)
    --------------------------------------------------
    -- v30 compatibility only.
    -- If an older in-memory tick table somehow still contains command=stay,
    -- remove it and leave the body in simple block mode.
    --------------------------------------------------
    if not character then return end

    local id = WolfCompanion.getCharacterCommandId(character)
    if id and WolfCompanion.commands then
        WolfCompanion.commands[id] = nil
    end

    local md = character:getModData()
    if md then
        md.wolfCompanionCommand = nil
        md.wolfCompanionCommandTarget = nil
        md.wolfCompanionRadioCommand = nil
        md.wolfCompanionRadioCommandActive = false
        md.wolfCompanionRadioSuppressFollow = false
        md["wolfCompanionSimCombatROE"] = nil
        md.roamFollow = nil
        md.roamSquare = nil
        md.eventQueued = md.eventQueued or {}
        md.eventQueued["walk"] = false
        md.wolfCompanionStayMode = true
        md.wolfCompanionStayHoldTicks = 240
        md.wolfCompanionStay = nil
        md.wolfCompanionGuardPositionActive = false
        md.wolfCompanionGuardPosition = nil
    end

    if not WCMD_frameworkOwnsBody(character) and character.setBlockMovement then
        local shouldBlock = WolfCompanion.Config.stayBlocksMovement ~= false
        WCMD_safeCall("stay.compat.setBlockMovement.true", function()
            character:setBlockMovement(shouldBlock)
        end)
    end
end


function WolfCompanion.maintainSimpleStay()
    --------------------------------------------------
    -- v31 STAY HOLD MAINTAINER
    --------------------------------------------------
    -- No teleporting, no anchor snapping, no action queue clearing each tick.
    -- This only preserves the original v36 active death guard quarantined
    -- follow metadata while the body is meant to be stationary.
    --------------------------------------------------
    if not WolfCompanion.members then return end
    for i = 1, #WolfCompanion.members do
        local character = WolfCompanion.members[i]
        if character and WolfCompanion.isValidCharacter and WolfCompanion.isValidCharacter(character) then
            local active = getSpecificPlayer and getSpecificPlayer(0) or nil
            if character ~= active then
                local md = character.getModData and character:getModData() or nil
                if md and md.wolfCompanionStayMode == true then
                    if TDDUPCompanionCore and TDDUPCompanionCore.IsPassiveOrderSuspended
                        and TDDUPCompanionCore.IsPassiveOrderSuspended(character) == true then
                        -- M51P1: offscreen Stay is snapshot-frozen; no per-tick hold rewrites.
                    else
                    md.wolfCompanionCommand = nil
                    md.wolfCompanionCommandTarget = nil
                    md.roamFollow = nil
                    md.roamSquare = nil
                    md.eventQueued = md.eventQueued or {}
                    md.eventQueued["walk"] = false
                    md.wolfCompanionPacingLeash = nil

                    if not WCMD_frameworkOwnsBody(character) and character.setBlockMovement then
                        local shouldBlock = WolfCompanion.Config.stayBlocksMovement ~= false
                        WCMD_safeCall("stay.maintain.setBlockMovement.true", function()
                            character:setBlockMovement(shouldBlock)
                        end)
                    end

                    if md.wolfCompanionStayHoldTicks and md.wolfCompanionStayHoldTicks > 0 then
                        md.wolfCompanionStayHoldTicks = md.wolfCompanionStayHoldTicks - 1
                    end
                    end -- M51P1 passive-suspension else
                end
            end
        end
    end
end

function WolfCompanion.updateCommands()
    if WolfCompanion.maintainSimpleStay then
        WolfCompanion.maintainSimpleStay()
    end

    -- Framework-ready build:
    -- Follow/Guard/Stay are state intents only. No Lua pathing, teleport
    -- catch-up, or simulated combat is run from this command loop.
    for id, data in pairs(WolfCompanion.commands) do
        local character = data.character

        if character and WolfCompanion.isValidCharacter(character) then
            if data.command == "follow" then
                -- NPC framework owns follow locomotion.
                if character.getModData then
                    local md = character:getModData()
                    if md then
                        md.wolfCompanionCommand = "follow"
                        md.wolfCompanionCommandTarget = data.target
                        md.roamFollow = data.target
                        md.eventQueued = md.eventQueued or {}
                        md.eventQueued["walk"] = false
                    end
                end
            elseif data.command == "guardposition" or data.command == "guard" or data.command == "guard_position" then
                if WolfCompanion.updateGuardPositionCommand then WolfCompanion.updateGuardPositionCommand(character, data) end
            elseif data.command == "stay" then
                WolfCompanion.updateStayCommand(character, data)
            end
        else
            WolfCompanion.commands[id] = nil
        end
    end
end
