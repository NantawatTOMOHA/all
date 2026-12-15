-- logging, spouse guard, framework helpers, Java bridge helpers
TDDUPCompanionCore = TDDUPCompanionCore or {}
TDDUPCompanionCore.Private = TDDUPCompanionCore.Private or {}
local P = TDDUPCompanionCore.Private

function P.log(msg)
    local text = tostring(msg)
    if TDDUPCompanionCore.SLIM_LOG then
        local keep =
            string.find(text, "Loaded", 1, true) or
            string.find(text, "Spawned IsoPlayer", 1, true) or
            string.find(text, "revived", 1, true) or
            string.find(text, "Vehicle bridge", 1, true) or
            string.find(text, "vehicle-", 1, true) or
            string.find(text, "ERROR", 1, true) or
            string.find(text, "error", 1, true) or
            string.find(text, "Dismiss", 1, true) or
            string.find(text, "stuck", 1, true) or
            string.find(text, "nudge", 1, true)
        if not keep then return end
    end
    print((TDDUPCompanionCore.TAG or "[TDDUP CompanionCore]") .. " " .. text)
end
function P.say(player, msg)
    local text = tostring(msg or "")
    P.log(text)
    -- Polished workshop builds keep framework/debug status out of floating world text.
    -- When explicitly enabled, status text is routed to the WolfBond subtitle panel.
    if TDDUPCompanionCore.state.showFrameworkStatusText == true and player and WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say then
        pcall(function() WolfBond.PairedDialogue.say(player, text, nil) end)
    end
end

function P.once(key, msg)
    if TDDUPCompanionCore.state.printed[key] then return end
    TDDUPCompanionCore.state.printed[key] = true
    P.log(msg)
end

-- CompanionCore050: spouse-control switching is intentionally disabled.
-- This keeps vanilla player ownership, TDDUP shadow-needs, TABAS/Nature's Call
-- bridges, and AIComponent control from getting crossed during weapon/ROE testing.
TDDUPCompanionCore.FOUNDATION_SWITCHING_DISABLED = true
TDDUPCompanionCore.ALLOW_DUAL_SPOUSE_SWITCHING = false

function P.switchBlockedLog(reason)
    local msg = "Loaded no-switch guard: spouse control switching is disabled in CompanionCore050"
    if reason then msg = msg .. " (" .. tostring(reason) .. ")" end
    P.once("foundation04_no_switch_guard", msg)
end

function TDDUPCompanionCore.IsSpouseSwitchingDisabled()
    return true
end

function TDDUPCompanionCore.DisableSpouseSwitching(reason)
    TDDUPCompanionCore.state.spouseSwitchingDisabled = true
    TDDUPCompanionCore.state.dualSpouseSwitchingEnabled = false
    TDDUPCompanionCore.state.allowLegacyCompanionSwitching = false
    P.switchBlockedLog(reason or "manual")
    return true
end

function TDDUPCompanionCore.EnableSpouseSwitching()
    -- Deliberately blocked in this build.  Build a shadow-needs survival guard
    -- before re-enabling dual IsoPlayer control switching.
    P.switchBlockedLog("enable request blocked")
    return false
end

function TDDUPCompanionCore.SwitchToSpouse()
    P.switchBlockedLog("TDDUPCompanionCore.SwitchToSpouse blocked")
    return false
end

function TDDUPCompanionCore.SwitchToIndex()
    P.switchBlockedLog("TDDUPCompanionCore.SwitchToIndex blocked")
    return false
end

function TDDUPCompanionCore.CycleSpouseControl()
    P.switchBlockedLog("TDDUPCompanionCore.CycleSpouseControl blocked")
    return false
end

function P.installNoSwitchCompatibilityGuard()
    return false
end

function TDDUPCompanionCore.InstallNoSwitchGuard()
    TDDUPCompanionCore.DisableSpouseSwitching("install")
    P.installNoSwitchCompatibilityGuard()
    return true
end

function P.updateNoSwitchGuard()
    if TDDUPCompanionCore.state.spouseSwitchingDisabled ~= true then
        TDDUPCompanionCore.DisableSpouseSwitching("state repair")
    end
    P.installNoSwitchCompatibilityGuard()
end

if Events and Events.OnGameStart and TDDUPCompanionCore._noSwitchGameStartHooked ~= true then
    Events.OnGameStart.Add(P.updateNoSwitchGuard)
    TDDUPCompanionCore._noSwitchGameStartHooked = true
end

if Events and Events.OnTick and TDDUPCompanionCore._noSwitchTickHooked ~= true then
    Events.OnTick.Add(function()
        -- Keep this light but persistent. Public TDDUP may load or wrap switch
        -- functions after this foundation file, so repair the guard periodically.
        local t = tonumber(TDDUPCompanionCore.state.tick or 0) or 0
        if t < 900 or (t % 300) == 0 then
            P.updateNoSwitchGuard()
        end
    end)
    TDDUPCompanionCore._noSwitchTickHooked = true
end

function P.safeCall(label, fn)
    local ok, a, b, c = pcall(fn)
    if not ok then
        P.log(label .. " failed: " .. tostring(a))
        return false, nil
    end
    return true, a, b, c
end

function P.getPlayerSafe(playerNum)
    local player = nil
    if playerNum ~= nil then
        pcall(function() player = getSpecificPlayer(playerNum) end)
    end
    if not player then pcall(function() player = getPlayer() end) end
    return player
end

function P.dist2(a, b)
    if not a or not b then return 999999 end
    local dx = a:getX() - b:getX()
    local dy = a:getY() - b:getY()
    return math.sqrt(dx * dx + dy * dy)
end

function P.distXY(ax, ay, bx, by)
    local dx = ax - bx
    local dy = ay - by
    return math.sqrt(dx * dx + dy * dy)
end

function P.normalize(dx, dy)
    local d = math.sqrt(dx * dx + dy * dy)
    if d <= 0.0001 then return 0, 0, 0 end
    return dx / d, dy / d, d
end

function P.getFreeSpawnSquare(player)
    if not player or not player:getSquare() then return nil end
    local baseSq = player:getSquare()
    local sq = nil
    pcall(function()
        sq = AdjacentFreeTileFinder.FindClosest(baseSq, player)
    end)
    if sq then return sq end

    local cell = getCell()
    local x = baseSq:getX()
    local y = baseSq:getY()
    local z = baseSq:getZ()
    local tries = {
        {1,0},{-1,0},{0,1},{0,-1},{1,1},{-1,-1},{1,-1},{-1,1},
        {2,0},{-2,0},{0,2},{0,-2}
    }
    for _, off in ipairs(tries) do
        local testSq = cell:getGridSquare(x + off[1], y + off[2], z)
        if testSq and not testSq:isBlockedTo(baseSq) then
            return testSq
        end
    end
    return baseSq
end


function P.frameworkCharacterDisplayName(character)
    if not character then return "Companion" end
    local okName, full = pcall(function()
        if character.getFullName then return character:getFullName() end
        return nil
    end)
    if okName and full and tostring(full) ~= "" then return tostring(full) end

    local desc = nil
    pcall(function() if character.getDescriptor then desc = character:getDescriptor() end end)
    if desc then
        local first, last = nil, nil
        pcall(function() if desc.getForename then first = desc:getForename() end end)
        pcall(function() if desc.getSurname then last = desc:getSurname() end end)
        first = tostring(first or "")
        last = tostring(last or "")
        local both = (first .. " " .. last):gsub("^%s+", ""):gsub("%s+$", "")
        if both ~= "" then return both end
    end

    return "Companion"
end

function P.frameworkCharacterFirstName(character)
    local name = P.frameworkCharacterDisplayName(character)
    local first = tostring(name or ""):match("^%s*([^%s]+)")
    if first and first ~= "" then return first end
    return "Companion"
end

function P.frameworkNormalizeOrder(order)
    order = tostring(order or "follow"):lower()
    if order == "guardposition" or order == "guard_position" or order == "guard" then return "guard" end
    if order == "stayhere" or order == "hold" then return "stay" end
    if order == "relax" then return "stay" end -- legacy save migration
    if order == "stay" then return "stay" end
    return "follow"
end

function P.frameworkInferOrderFromModData(character, fallback)
    local md = character and character.getModData and character:getModData() or nil
    if not md then return P.frameworkNormalizeOrder(fallback or "follow") end
    if md.wolfCompanionRelaxActive == true or md.wolfCompanionCommand == "relax" then return "stay" end -- legacy save migration
    if md.wolfCompanionGuardPositionActive == true or md.wolfCompanionCommand == "guardposition" then return "guard" end
    if md.wolfCompanionStayMode == true or md.wolfCompanionCommand == "stay" then return "stay" end
    if md.wolfCompanionCommand == "follow" or md.roamFollow ~= nil then return "follow" end
    return P.frameworkNormalizeOrder(fallback or md.wolfCompanionFrameworkRequestedOrder or "follow")
end

function P.frameworkRemoveWorldActor(actor, reason)
    if not actor then return false end
    -- This helper is declared before clearAIControls, so keep cleanup to safe actor-owned calls only.
    pcall(function() actor:setInvisible(true) end)
    pcall(function() actor:removeFromSquare() end)
    pcall(function() actor:removeFromWorld() end)
    P.log("Removed framework actor during adoption: " .. tostring(reason))
    return true
end


function P.createDescriptor()
    local desc = nil

    local neutral = nil
    pcall(function() neutral = SurvivorType.Neutral end)

    local ok = pcall(function()
        desc = SurvivorFactory.CreateSurvivor(neutral, true)
    end)
    if not ok or not desc then
        pcall(function() desc = SurvivorFactory.CreateSurvivor() end)
    end
    if not desc then return nil end

    pcall(function() desc:setForename(TDDUPCompanionCore.DEFAULT_NAME.forename) end)
    pcall(function() desc:setSurname(TDDUPCompanionCore.DEFAULT_NAME.surname) end)

    -- Use common vanilla outfit names only as best-effort. Failure is harmless.
    local outfits = { "Police", "Waiter_Diner", "OfficeWorker", "Classy" }
    for _, outfit in ipairs(outfits) do
        local dressed = false
        pcall(function()
            desc:dressInNamedOutfit(outfit)
            dressed = true
        end)
        if dressed then break end
    end

    pcall(function()
        local visual = desc:getHumanVisual()
        if visual then
            pcall(function() visual:setHairModel("OverEye") end)
            pcall(function() visual:setSkinTextureIndex(1) end)
            pcall(function()
                local color = ImmutableColor.new(0.34, 0.19, 0.08, 1.0)
                visual:setHairColor(color)
            end)
        end
    end)

    return desc
end

function P.setNPCMode(npc, enabled)
    local attempts = {
        { "setNpc", function() npc:setNpc(enabled) end },
        { "setNPC", function() npc:setNPC(enabled) end },
        { "setIsNPC", function() npc:setIsNPC(enabled) end }
    }

    for _, attempt in ipairs(attempts) do
        local ok = pcall(attempt[2])
        if ok then
            P.log("NPC flag call worked: " .. attempt[1] .. "(" .. tostring(enabled) .. ")")
            return true, attempt[1]
        end
    end

    P.log("NPC flag call failed for setNpc/setNPC/setIsNPC")
    return false, nil
end

function P.isNPCMode(npc)
    local attempts = {
        function() return npc:isNpc() end,
        function() return npc:isNPC() end,
        function() return npc:getIsNPC() end
    }
    for _, fn in ipairs(attempts) do
        local ok, result = pcall(fn)
        if ok then return result == true end
    end
    return false
end

function P.resolveAIComponentClass()
    if TDDUPCompanionCore.state.aiClassResolved then
        return TDDUPCompanionCore.state.aiClass
    end

    TDDUPCompanionCore.state.aiClassResolved = true
    local candidates = {
        "AIComponent",
        "zombie.characters.component.AIComponent"
    }

    for _, name in ipairs(candidates) do
        local cls = rawget(_G, name)
        if cls then
            TDDUPCompanionCore.state.aiClass = cls
            P.log("Resolved AIComponent class via _G['" .. name .. "']")
            return cls
        end
    end

    -- Some Kahlua environments expose luajava; many PZ scripts never need it.
    if luajava and luajava.bindClass then
        for _, name in ipairs(candidates) do
            local ok, cls = pcall(function() return luajava.bindClass(name) end)
            if ok and cls then
                TDDUPCompanionCore.state.aiClass = cls
                P.log("Resolved AIComponent class via luajava.bindClass('" .. name .. "')")
                return cls
            end
        end
    end

    TDDUPCompanionCore.state.aiClass = false
    P.log("AIComponent class not directly reachable from Lua. NPC flag may still install it internally.")
    return false
end

function P.getAIComponent(npc)
    if not npc then return nil end
    local cls = P.resolveAIComponentClass()
    if not cls then return nil end

    local attempts = {
        function() return npc:getECSComponent(cls) end,
        function() return npc:getECSComponent(cls.class) end
    }

    for _, fn in ipairs(attempts) do
        local ok, ai = pcall(fn)
        if ok and ai then return ai end
    end

    return nil
end

function P.getAIControlVars(npc)
    local ai = P.getAIComponent(npc)
    if not ai then return nil end
    local ok, vars = pcall(function() return ai:getHumanControlVars() end)
    if ok and vars then return vars end
    return nil
end

function P.resolveAttackTypeClass()
    if TDDUPCompanionCore.state.attackTypeClassResolved then
        return TDDUPCompanionCore.state.attackTypeClass
    end

    TDDUPCompanionCore.state.attackTypeClassResolved = true
    local candidates = { "AttackType", "zombie.AttackType" }

    for _, name in ipairs(candidates) do
        local cls = rawget(_G, name)
        if cls then
            TDDUPCompanionCore.state.attackTypeClass = cls
            P.once("attack_type_global", "Resolved AttackType via _G['" .. tostring(name) .. "']")
            return cls
        end
    end

    if luajava and luajava.bindClass then
        for _, name in ipairs(candidates) do
            local ok, cls = pcall(function() return luajava.bindClass(name) end)
            if ok and cls then
                TDDUPCompanionCore.state.attackTypeClass = cls
                P.once("attack_type_luajava", "Resolved AttackType via luajava.bindClass('" .. tostring(name) .. "')")
                return cls
            end
        end
    end

    TDDUPCompanionCore.state.attackTypeClass = false
    P.once("attack_type_missing", "AttackType enum not reachable from Lua; avoiding read-only attacktype variable writes.")
    return false
end

function P.setNativeAttackType(npc, enumName)
    if not npc then return false end
    local cls = P.resolveAttackTypeClass()
    if not cls then return false end

    local value = nil
    local okField = pcall(function() value = cls[enumName] end)
    if (not okField or value == nil) and cls.valueOf then
        pcall(function() value = cls:valueOf(enumName) end)
    end
    if not value then return false end

    local ok = pcall(function() npc:setAttackType(value) end)
    if ok then
        P.once("set_attack_type_ok", "Native setAttackType(" .. tostring(enumName) .. ") accepted.")
    end
    return ok
end

function P.setAIField(vars, field, value)
    if not vars then return false end
    local ok = pcall(function() vars[field] = value end)
    return ok
end

function P.setAIControls(npc, opts)
    local vars = P.getAIControlVars(npc)
    if not vars then
        P.once("ai_vars_missing", "AI control vars unavailable from Lua; path/action fallback will still run.")
        return false
    end

    P.setAIField(vars, "aiming", opts.aiming == true)
    P.setAIField(vars, "melee", opts.melee == true)
    -- bannedAttacking is read-only through Lua in B42; Java/reflection may touch AI vars, Lua must not.
    P.setAIField(vars, "initiateAttack", opts.initiateAttack == true)
    P.setAIField(vars, "running", opts.running == true)
    P.setAIField(vars, "justMoved", opts.justMoved == true)
    P.setAIField(vars, "strafeX", opts.strafeX or 0.0)
    P.setAIField(vars, "strafeY", opts.strafeY or 0.0)

    P.once("ai_vars_ok", "AI control vars are reachable and being written from Lua.")
    return true
end

function P.clearAIControls(npc)
    P.setAIControls(npc, {
        aiming = false,
        melee = false,
        bannedAttacking = false,
        initiateAttack = false,
        running = false,
        justMoved = false,
        strafeX = 0.0,
        strafeY = 0.0
    })
end

function P.TDDUP_v28ahSafeSetBoolMethod(npc, methodName, enabled)
    if not npc or not methodName then return false end
    local okLookup, fn = pcall(function() return npc[methodName] end)
    if okLookup and type(fn) == "function" then
        local ok = pcall(function() fn(npc, enabled) end)
        return ok == true
    end
    return false
end

function P.TDDUP_v28ahClearActionQueue(npc)
    if not npc then return end
    pcall(function() if ISTimedActionQueue then ISTimedActionQueue.clear(npc) end end)
    pcall(function() if npc.StopAllActionQueue then npc:StopAllActionQueue() end end)
end

function P.TDDUP_v28ahClearHeldAttackState(npc)
    if not npc then return end
    pcall(function() npc:setInitiateAttack(false) end)
    pcall(function() npc:setIsAiming(false) end)
    pcall(function() npc:setVariable("bAim", false) end)
    pcall(function() npc:setVariable("bAttack", false) end)
    pcall(function() npc:setVariable("TDDUP_AttackHeld", false) end)
    pcall(function() npc:setVariable("TDDUP_JavaMeleeIntent", false) end)
    pcall(function() npc:setVariable("TDDUP_JavaFirearmIntent", false) end)
end

function P.javaBridgeVersion()
    if type(TDDUPCompanionJavaBridgeVersion) == "function" then
        local ok, version = pcall(TDDUPCompanionJavaBridgeVersion)
        if ok and version then return tostring(version) end
    end
    return nil
end

function P.javaBridgeStatus()
    if type(TDDUPCompanionJavaBridgeStatus) == "function" then
        local ok, status = pcall(TDDUPCompanionJavaBridgeStatus)
        if ok and status then return tostring(status) end
    end
    return "status-unavailable"
end

function P.javaBridgeReady()
    local expected = tostring(TDDUPCompanionCore.EXPECTED_JAVA_BRIDGE_VERSION or "0.5.8-melee-crowd-guardian")

    if type(TDDUPCompanionJavaBridgeReady) ~= "function" then
        return false, nil, "missing-ready-function expected=" .. expected
    end

    local ok, ready, version = pcall(TDDUPCompanionJavaBridgeReady)
    if not ok then
        return false, nil, "ready-call-error:" .. tostring(ready) .. " expected=" .. expected
    end

    local v = tostring(version or P.javaBridgeVersion() or "unknown")
    local status = P.javaBridgeStatus()

    -- 10g exact bridge guard: a true ready flag is not enough. Java hooks are process-level,
    -- so enabling a new Lua mod without restarting can leave stale JVM hooks resident.
    -- Do not let stale 10a/10b/10c movement or combat run under 10c.
    if ready == true and v == expected then
        return true, v, status
    end

    local vv = P.javaBridgeVersion()
    if vv and tostring(vv) == expected then
        return true, tostring(vv), status
    end

    return false, v, "stale-or-wrong-java-bridge expected=" .. expected .. " got=" .. tostring(v) .. " status=" .. tostring(status)
end

function P.reportJavaBridgeStatus(reason)
    local ok, version, status = P.javaBridgeReady()
    if ok then
        local reasonText = tostring(reason or "")
        local shouldLogReady =
            TDDUPCompanionCore.state.javaBridgeLifecycleReady ~= true
            or reasonText == "context-menu"
            or reasonText == "spawn-request"
        if shouldLogReady then
            P.log("Java bridge lifecycle READY: " .. tostring(version or "unknown")
                .. " status=" .. tostring(status or "none")
                .. (reason and (" [" .. tostring(reason) .. "]") or ""))
        end
        TDDUPCompanionCore.state.javaBridgeLifecycleReady = true
        TDDUPCompanionCore.state.javaBridgeLifecycleVersion = version
        return true
    end
    P.log("Java bridge lifecycle MISSING: TDDUP Java API unavailable. Start with RUN_TDDUP.bat (standalone) OR ZombieBuddy with TDDUPZBFullBridge enabled; never both Java agents. Fully restart the game; companion combat stays disabled while bridge is missing."
        .. " reason=" .. tostring(status or "unknown")
        .. (reason and (" [" .. tostring(reason) .. "]") or ""))
    TDDUPCompanionCore.state.javaBridgeLifecycleReady = false
    return false
end

function P.javaCombatClear(npc)
    if type(TDDUPCompanionCombatClear) == "function" then
        pcall(TDDUPCompanionCombatClear, npc)
    end
    P.clearAIControls(npc)
end

function P.javaLifecycleProbeTick(npc, reason)
    if type(TDDUPCompanionJavaBridgeProbeTick) == "function" then
        local ok, status = pcall(TDDUPCompanionJavaBridgeProbeTick, npc)
        if ok then
            TDDUPCompanionCore.state.javaBridgeLastProbe = tostring(status or "probe-ok")
            return true, tostring(status or "probe-ok")
        end
        return false, "probe-error:" .. tostring(status)
    end
    if type(TDDUPCompanionBridgeProbeTick) == "function" then
        local ok, status = pcall(TDDUPCompanionBridgeProbeTick, npc)
        if ok then
            TDDUPCompanionCore.state.javaBridgeLastProbe = tostring(status or "probe-ok")
            return true, tostring(status or "probe-ok")
        end
        return false, "probe-error:" .. tostring(status)
    end
    return false, "probe-function-missing"
end

-- CompanionCore050 sends both melee and firearm diagnostics through Java.
-- This function exists so Lua combat paths cannot fall back to old Lua attack calls.
-- CompanionCore050: old TDDUP-tether javaCombatTick removed; CompanionAuthority owns combat.
if Events and Events.OnGameStart and TDDUPCompanionCore._javaBridgeStatusHooked ~= true then
    Events.OnGameStart.Add(function()
        P.reportJavaBridgeStatus("OnGameStart")
    end)
    TDDUPCompanionCore._javaBridgeStatusHooked = true
end

-- 10g: no periodic bridge-status spam on OnTick.  Stale-bridge protection still runs
-- when the authority call is made, and startup/spawn/context checks remain available.

function P.javaBridgeItemFullType(item)
    if not item then return nil end
    local fullType = nil
    pcall(function()
        if item.getFullType then fullType = item:getFullType() end
    end)
    return fullType
end

function P.javaBridgeItemText(item)
    if not item then return "" end
    local parts = {}
    local ft = P.javaBridgeItemFullType(item)
    if ft then table.insert(parts, tostring(ft)) end
    pcall(function()
        if item.getDisplayName then table.insert(parts, tostring(item:getDisplayName())) end
    end)
    return string.lower(table.concat(parts, " "))
end

function P.javaBridgeWeaponIsRanged(item)
    if not item then return false end
    if TDDUPCompanionCore.state and TDDUPCompanionCore.state.firearmSystemsEnabled ~= true then
        return false
    end
    local ok, result = pcall(function()
        if item.isRanged and item:isRanged() then return true end
        if item.isAimedFirearm and item:isAimedFirearm() then return true end
        return false
    end)
    if ok and result == true then return true end
    local text = P.javaBridgeItemText(item)
    return text:find("pistol", 1, true) ~= nil
        or text:find("revolver", 1, true) ~= nil
        or text:find("shotgun", 1, true) ~= nil
        or text:find("rifle", 1, true) ~= nil
        or text:find("carbine", 1, true) ~= nil
end

function P.javaBridgeWeaponRange(item)
    if not item then return TDDUPCompanionCore.DEFAULTS.attackRange or 1.45 end
    local maxRange = nil
    pcall(function()
        if item.getMaxRange then maxRange = item:getMaxRange() end
    end)
    maxRange = tonumber(maxRange or 0) or 0
    if P.javaBridgeWeaponIsRanged(item) then
        local ft = P.javaBridgeItemFullType(item)
        local profile = nil
        if ft and P.FIREARM_PROFILES then
            profile = P.FIREARM_PROFILES[ft]
        end
        local fallback = (profile and profile.range) or TDDUPCompanionCore.DEFAULTS.firearmAttackRange or 18.0
        if maxRange <= 0 then maxRange = fallback end
        return math.min(maxRange, TDDUPCompanionCore.DEFAULTS.firearmMaxRange or 30.0)
    end
    if maxRange <= 0 then maxRange = TDDUPCompanionCore.DEFAULTS.attackRange or 1.45 end
    return math.min(maxRange + 0.35, TDDUPCompanionCore.DEFAULTS.meleeWeaponAttackRange or 2.50)
end

function P.javaCombatTick(npc, brain, zombie, weapon, zd)
    if P.isDraggedCorpseProxy and P.isDraggedCorpseProxy(zombie) then
        P.clearHeldAttackState(npc)
        TDDUPCompanionCore.state.pendingHit = nil
        return false, "dragged-corpse-protected"
    end
    if type(TDDUPCompanionCombatTick) ~= "function" then
        local t = tonumber(TDDUPCompanionCore.state.tick or 0) or 0
        if t == 1 or (t % 300) == 0 then
            P.log("Java combat bridge missing: TDDUPCompanionCombatTick is not registered. Ensure the standalone TDDUP Java agent loaded at JVM startup and TDDUPStandaloneBridge is enabled.")
        end
        return false, "java-missing"
    end
    local player = brain and (brain.targetPlayer or P.getPlayerSafe(0)) or P.getPlayerSafe(0)
    local mode = P.javaBridgeWeaponIsRanged(weapon) and "firearm" or "melee"
    -- 10g legacy fallback only. Normal control uses javaCompanionAuthorityTick()
    -- so TDDUP ROE/tether cannot fight Companion-style combat.
    local roe = "aggressive"
    local meleeRange = tonumber(TDDUPCompanionCore.state.meleeEngageMaxDistance or TDDUPCompanionCore.DEFAULTS.meleeEngageMaxDistance or 3.0) or 3.0
    local firearmRange = tonumber(P.javaBridgeWeaponRange(weapon) or TDDUPCompanionCore.DEFAULTS.firearmAttackRange or 18.0) or 18.0
    local ok, status = pcall(TDDUPCompanionCombatTick, npc, zombie, player, mode, roe, meleeRange, firearmRange, 999.0)
    if not ok then return false, "java-error:" .. tostring(status) end
    return true, tostring(status or "java-no-status")
end

function P.javaCompanionAuthorityTick(npc, brain, player, protectOverride)
    if type(TDDUPCompanionAuthorityTick) ~= "function" then
        return false, "companion-authority-missing"
    end
    local bridgeOK, bridgeVersion, bridgeStatus = P.javaBridgeReady()
    if not bridgeOK then
        if TDDUPCompanionCore and TDDUPCompanionCore.state then
            if TDDUPCompanionCore.state.bridgeRefusedUntilRestart == true then
                return false, "companion-authority-bridge-refused-suppressed"
            end
            TDDUPCompanionCore.state.bridgeRefusedUntilRestart = true
        end
        return false, "companion-authority-bridge-refused:" .. tostring(bridgeStatus)
    end
    local order = brain and brain.order or "follow"
    local protect = TDDUPCompanionCore.state.protect == true
    if protectOverride ~= nil then
        protect = protectOverride == true
    end
    local allowGround = TDDUPCompanionCore.state.companionAllowGroundOpportunities ~= false
    local ok, status = pcall(TDDUPCompanionAuthorityTick, npc, player, order, protect, allowGround)
    if not ok then
        return false, "companion-authority-error:" .. tostring(status)
    end
    return true, tostring(status or "companion-authority-no-status")
end



if Events and Events.OnGameStart and TDDUPCompanionCore._javaBridgeStatusHooked ~= true then
    Events.OnGameStart.Add(function()
        P.reportJavaBridgeStatus("OnGameStart")
    end)
    TDDUPCompanionCore._javaBridgeStatusHooked = true
end

function P.createItemSafe(itemType)
    local item = nil

    -- In B42 client Lua, InventoryItemFactory is not always a global.
    -- instanceItem() is used throughout vanilla debug/client UI code and is safer here.
    if instanceItem then
        local okInst, created = pcall(function() return instanceItem(itemType) end)
        if okInst and created then
            return created, "instanceItem"
        end
    end

    -- Fallback: some ItemContainer builds expose AddItem(String) and return the item.
    return nil, "none"
end

function P.isRangedWeapon(item)
    if not item then return false end
    local ranged = false
    pcall(function()
        if item.isRanged and item:isRanged() then ranged = true end
    end)
    pcall(function()
        if item.isAimedFirearm and item:isAimedFirearm() then ranged = true end
    end)
    return ranged
end


function P.itemFullType(item)
    if not item then return nil end
    local fullType = nil
    pcall(function()
        if item.getFullType then fullType = item:getFullType() end
    end)
    if fullType ~= nil and tostring(fullType) ~= "" then return tostring(fullType) end
    local typ = nil
    pcall(function()
        if item.getType then typ = item:getType() end
    end)
    if typ ~= nil and tostring(typ) ~= "" then return "Base." .. tostring(typ) end
    return nil
end

function P.itemDisplayText(item)
    if not item then return "" end
    local parts = {}
    local function add(v)
        if v ~= nil and tostring(v) ~= "" then table.insert(parts, tostring(v)) end
    end
    pcall(function() if item.getFullType then add(item:getFullType()) end end)
    pcall(function() if item.getName then add(item:getName()) end end)
    pcall(function() if item.getDisplayName then add(item:getDisplayName()) end end)
    pcall(function() if item.getType then add(item:getType()) end end)
    pcall(function() if item.getCategory then add(item:getCategory()) end end)
    pcall(function() if item.getDisplayCategory then add(item:getDisplayCategory()) end end)
    pcall(function() if item.getSwingAnim then add(item:getSwingAnim()) end end)
    return string.lower(table.concat(parts, " "))
end

function P.tryItemNumber(item, methodName, fallback)
    local out = fallback
    pcall(function()
        if item and item[methodName] then
            local v = item[methodName](item)
            if tonumber(v) ~= nil then out = tonumber(v) end
        end
    end)
    return out
end

function P.tryPerkLevel(character, names)
    if not character or not names or not Perks then return 0 end
    for _, name in ipairs(names) do
        local perk = nil
        pcall(function() perk = Perks[name] end)
        if perk and character.getPerkLevel then
            local ok, level = pcall(function() return character:getPerkLevel(perk) end)
            if ok and tonumber(level) then return tonumber(level) end
        end
    end
    return 0
end
