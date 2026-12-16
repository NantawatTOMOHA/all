-- TDDUP HF67G3 child presentation + follow owner.
-- Repairs the direct age-3 child actor without registering it as an adult companion.
-- Production policy:
--   * uniform height scaling only (no non-uniform child bone profile)
--   * child follows the bonded spouse by a safe one-square/catch-up tether
--   * no combat, no adult companion registration, no timed actions, no animation ownership

pcall(require, "WolfBondChildhood/WBC_Core")
pcall(require, "WolfBondChildhood/WBC_ChildMorph")
pcall(require, "WolfBond/ZZZZ_WolfBond_IntegratedFamilyRuntime")

WolfBond = WolfBond or {}
WolfBondChildhood = WolfBondChildhood or {}
WolfBond.HF67G3Child = WolfBond.HF67G3Child or {}

local G = WolfBond.HF67G3Child
G.VERSION = "0.1-hf67g3b-b42-player-slot-guard"
G.FOLLOW_HOLD_DISTANCE = 1.65
G.FOLLOW_STEP_DISTANCE = 4.50
G.FOLLOW_CATCHUP_DISTANCE = 6.50
G.FOLLOW_TICKS = 30
G._tick = G._tick or 0
G._lastChild = G._lastChild
G._lastTarget = G._lastTarget
G._morphPending = G._morphPending or {}
G._morphTickFn = G._morphTickFn or nil

local function log(msg)
    print("[TDDUP HF67G3 Child] " .. tostring(msg))
end

local function safe(label, fn, fallback)
    local ok, a, b, c, d = pcall(fn)
    if ok then
        if a == nil then return fallback end
        return a, b, c, d
    end
    log("safe failed " .. tostring(label) .. " err=" .. tostring(a))
    return fallback
end

local function numberValue(value, fallback)
    if value == nil then return fallback end
    if type(value) == "number" then return value end
    local ok, s = pcall(function() return tostring(value) end)
    if ok and s then
        local n = tonumber(s)
        if n ~= nil then return n end
    end
    return fallback
end

local function modData(actor)
    if not actor or not actor.getModData then return nil end
    return safe("actor:getModData", function() return actor:getModData() end, nil)
end

local function isChild(actor)
    local md = modData(actor)
    if not md then return false end
    if md.TDDUPHF67GAutoChild == true then return true end
    if md.WolfBondFamilyRole == "child" then return true end
    if md.WolfBondDescendant == true and md.WolfBondNoAdultContent == true then return true end
    if md.WolfBondChildID ~= nil or md.WolfBondChildId ~= nil then return true end
    if md.WolfBondP35JPartyStyleChild == true then return true end
    local rec = md.WolfBondChildhood
    return type(rec) == "table" and (rec.familyRole == "child" or rec.noAdultContent == true)
end

local function actorName(actor)
    if not actor then return "child" end
    local d = actor.getDescriptor and safe("actor:getDescriptor", function() return actor:getDescriptor() end, nil) or nil
    if d then
        local first = d.getForename and safe("desc:getForename", function() return d:getForename() end, "") or ""
        local last = d.getSurname and safe("desc:getSurname", function() return d:getSurname() end, "") or ""
        local name = tostring(first or "")
        if tostring(last or "") ~= "" then name = name .. " " .. tostring(last) end
        if name ~= "" then return name end
    end
    return tostring(actor)
end

local function javaListToArray(list)
    local out = {}
    if not list then return out end

    -- B42 Java collections (ArrayList/PZ lists) expose size()/get().
    -- Do not probe method fields outside pcall: a raw Java array such as
    -- IsoPlayer.players is not a Kahlua table/list and field indexing can throw.
    local rawSize = safe("list:size", function() return list:size() end, nil)
    local size = numberValue(rawSize, nil)
    if size == nil then return out end

    size = math.max(0, math.floor(size))
    for i = 0, size - 1 do
        local obj = safe("list:get", function() return list:get(i) end, nil)
        if obj then out[#out + 1] = obj end
    end
    return out
end

local function collectChildActors()
    local out, seen = {}, {}
    local function add(actor)
        if not actor or seen[actor] or not isChild(actor) then return end
        seen[actor] = true
        out[#out + 1] = actor
    end

    local J = WolfBondChildhood and WolfBondChildhood.P35JPartyStyleChildCreatorAdoptionProbe or nil
    if J then add(J.lastActor) end

    local A = WolfBond and WolfBond.HF67GFamilyRecovery or nil
    if A then add(A.lastActor) end

    -- B42.20: IsoPlayer.players is IsoPlayer[] (a Java array), not java.util.List.
    -- getSpecificPlayer() below already covers local player slots, so the raw array
    -- scan is intentionally omitted.
    if getOnlinePlayers then
        for _, actor in ipairs(javaListToArray(safe("getOnlinePlayers", function() return getOnlinePlayers() end, nil))) do add(actor) end
    end
    -- B42.20 exposes at most four local IsoPlayer slots (0..3).  Prefer the
    -- current active-player count, but never probe beyond the four-slot backing
    -- array: getSpecificPlayer(4+) throws ArrayIndexOutOfBoundsException.
    local localSlots = 4
    if getNumActivePlayers then
        local activeCount = numberValue(safe("getNumActivePlayers", function()
            return getNumActivePlayers()
        end, nil), nil)
        if activeCount ~= nil then
            activeCount = math.max(0, math.floor(activeCount))
            localSlots = math.min(4, activeCount)
        end
    end
    if getSpecificPlayer then
        for i = 0, localSlots - 1 do
            add(safe("getSpecificPlayer[" .. tostring(i) .. "]", function()
                return getSpecificPlayer(i)
            end, nil))
        end
    end

    if #out > 0 then G._lastChild = out[1] end
    return out
end

local function activePlayer()
    if getSpecificPlayer then
        local p = safe("getSpecificPlayer(0)", function() return getSpecificPlayer(0) end, nil)
        if p then return p end
    end
    return getPlayer and safe("getPlayer", function() return getPlayer() end, nil) or nil
end

local function spouseTarget()
    local p = activePlayer()
    local R = WolfBond and WolfBond.FamilyLifecycleRegistry or nil
    if p and R and type(R.GetPartnerFor) == "function" then
        local partner = safe("FamilyLifecycleRegistry.GetPartnerFor", function() return R.GetPartnerFor(p) end, nil)
        if partner and partner ~= p and not isChild(partner) then
            G._lastTarget = partner
            return partner
        end
    end
    if WolfCompanion and type(WolfCompanion.getCompanion) == "function" then
        local c = safe("WolfCompanion.getCompanion", function() return WolfCompanion.getCompanion() end, nil)
        if c and c ~= p and not isChild(c) then
            G._lastTarget = c
            return c
        end
    end
    if WolfCompanion and WolfCompanion.Companion and WolfCompanion.Companion ~= p and not isChild(WolfCompanion.Companion) then
        G._lastTarget = WolfCompanion.Companion
        return WolfCompanion.Companion
    end
    return G._lastTarget
end

local function objPos(obj)
    if not obj then return nil end
    local x = obj.getX and numberValue(safe("obj:getX", function() return obj:getX() end, nil), nil) or nil
    local y = obj.getY and numberValue(safe("obj:getY", function() return obj:getY() end, nil), nil) or nil
    local z = obj.getZ and numberValue(safe("obj:getZ", function() return obj:getZ() end, 0), 0) or 0
    if x == nil or y == nil then return nil end
    return { x=x, y=y, z=z or 0 }
end

local function distance(a, b)
    local pa, pb = objPos(a), objPos(b)
    if not pa or not pb then return 99999 end
    local dx, dy = pa.x - pb.x, pa.y - pb.y
    return math.sqrt(dx * dx + dy * dy)
end

local function getCellSafe()
    if getCell then
        local c = safe("getCell", function() return getCell() end, nil)
        if c then return c end
    end
    local w = getWorld and safe("getWorld", function() return getWorld() end, nil) or nil
    return w and w.getCell and safe("world:getCell", function() return w:getCell() end, nil) or nil
end

local function squareAt(x, y, z)
    local c = getCellSafe()
    if not c or not c.getGridSquare then return nil end
    return safe("cell:getGridSquare", function() return c:getGridSquare(math.floor(x), math.floor(y), math.floor(z or 0)) end, nil)
end

local function movingCountExcept(sq, exceptA, exceptB)
    if not sq or not sq.getMovingObjects then return 0 end
    local list = safe("sq:getMovingObjects", function() return sq:getMovingObjects() end, nil)
    local count = 0
    for _, obj in ipairs(javaListToArray(list)) do
        if obj and obj ~= exceptA and obj ~= exceptB then count = count + 1 end
    end
    return count
end

local function squareOpen(sq, child, target)
    if not sq then return false end
    if sq.isSolid and safe("sq:isSolid", function() return sq:isSolid() end, false) == true then return false end
    if sq.isSolidTrans and safe("sq:isSolidTrans", function() return sq:isSolidTrans() end, false) == true then return false end
    if movingCountExcept(sq, child, target) > 0 then return false end
    return true
end

local function safeAdjacentTo(target, child)
    local tp = objPos(target)
    if not tp then return nil end
    local cp = objPos(child) or tp
    local offsets = {
        {1,0},{-1,0},{0,1},{0,-1},{1,1},{-1,1},{1,-1},{-1,-1}
    }
    local best, bestD = nil, 99999
    for _, o in ipairs(offsets) do
        local sq = squareAt(tp.x + o[1], tp.y + o[2], tp.z)
        if squareOpen(sq, child, target) then
            local sx = numberValue(safe("sq:getX", function() return sq:getX() end, tp.x), tp.x) + 0.5
            local sy = numberValue(safe("sq:getY", function() return sq:getY() end, tp.y), tp.y) + 0.5
            local dx, dy = sx - cp.x, sy - cp.y
            local d = math.sqrt(dx*dx + dy*dy)
            if d < bestD then best, bestD = sq, d end
        end
    end
    return best
end

local function oneStepToward(child, target)
    local cp, tp = objPos(child), objPos(target)
    if not cp or not tp then return nil end
    if math.floor(cp.z or 0) ~= math.floor(tp.z or 0) then return nil end
    local sx, sy, z = math.floor(cp.x), math.floor(cp.y), math.floor(cp.z or 0)
    local offsets = {
        {1,0},{-1,0},{0,1},{0,-1},{1,1},{-1,1},{1,-1},{-1,-1}
    }
    local current = distance(child, target)
    local best, bestD = nil, current
    for _, o in ipairs(offsets) do
        local sq = squareAt(sx + o[1], sy + o[2], z)
        if squareOpen(sq, child, target) then
            local x = numberValue(safe("sq:getX", function() return sq:getX() end, sx), sx) + 0.5
            local y = numberValue(safe("sq:getY", function() return sq:getY() end, sy), sy) + 0.5
            local dx, dy = x - tp.x, y - tp.y
            local d = math.sqrt(dx*dx + dy*dy)
            if d < bestD and d >= 1.0 then best, bestD = sq, d end
        end
    end
    return best
end

local function faceTarget(child, target)
    if not child or not target or not child.setDir or not IsoDirections then return end
    local cp, tp = objPos(child), objPos(target)
    if not cp or not tp then return end
    local dx, dy = tp.x - cp.x, tp.y - cp.y
    local dir = nil
    if math.abs(dx) > math.abs(dy) then
        dir = dx >= 0 and IsoDirections.E or IsoDirections.W
    else
        dir = dy >= 0 and IsoDirections.S or IsoDirections.N
    end
    if dir then safe("child:setDir", function() child:setDir(dir) end, nil) end
end

local function placeChild(child, sq, target, reason)
    if not child or not sq then return false end
    local x = numberValue(safe("sq:getX", function() return sq:getX() end, 0), 0) + 0.5
    local y = numberValue(safe("sq:getY", function() return sq:getY() end, 0), 0) + 0.5
    local z = numberValue(safe("sq:getZ", function() return sq:getZ() end, 0), 0)

    local ok = safe("placeChild", function()
        if child.setBlockMovement then child:setBlockMovement(false) end
        if child.setIgnoreMovement then child:setIgnoreMovement(false) end
        if child.setMoving then child:setMoving(false) end
        if child.setRunning then child:setRunning(false) end
        if child.setSprinting then child:setSprinting(false) end
        if child.setX then child:setX(x) end
        if child.setY then child:setY(y) end
        if child.setZ then child:setZ(z) end
        if child.setLx then child:setLx(x) end
        if child.setLy then child:setLy(y) end
        if child.setLz then child:setLz(z) end
        if child.setNx then child:setNx(x) end
        if child.setNy then child:setNy(y) end
        if child.setNz then child:setNz(z) end
        if child.setCurrent then child:setCurrent(sq) end
        if child.setCurrentSquare then child:setCurrentSquare(sq) end
        if child.setLastSquare then child:setLastSquare(sq) end
        if child.setSquare then child:setSquare(sq) end
        if child.setSceneCulled then child:setSceneCulled(false) end
        if child.setInvisible then child:setInvisible(false) end
        if child.setBlockMovement then child:setBlockMovement(true) end
        return true
    end, false) == true

    if ok then
        local md = modData(child)
        if md then
            md.TDDUPHF67G3FollowLastReason = tostring(reason or "follow")
            md.TDDUPHF67G3FollowLastX = x
            md.TDDUPHF67G3FollowLastY = y
            md.TDDUPHF67G3FollowLastZ = z
            md.WolfCompanionIgnore = true
            md.WolfBondNoCompanionRegistration = true
            md.WolfBondNoCombat = true
            md.WolfBondNoAnimationOwnership = true
        end
        faceTarget(child, target)
    end
    return ok
end

local function followMode(child)
    local md = modData(child)
    if not md then return "spouse" end
    local mode = tostring(md.TDDUPHF67G3FollowMode or "")
    if mode ~= "stay" and mode ~= "spouse" then
        mode = "spouse"
        md.TDDUPHF67G3FollowMode = mode
    end
    return mode
end

function G.SetFollow(child, enabled)
    child = child or G._lastChild or collectChildActors()[1]
    if not child then return false, "child_not_found" end
    local md = modData(child)
    if not md then return false, "child_moddata_missing" end
    md.TDDUPHF67G3FollowMode = enabled == false and "stay" or "spouse"
    md.TDDUPHF67G3FollowVersion = G.VERSION
    if enabled ~= false then
        local target = spouseTarget()
        if target then
            local sq = safeAdjacentTo(target, child)
            if sq and distance(child, target) > G.FOLLOW_CATCHUP_DISTANCE then
                placeChild(child, sq, target, "follow_enabled_catchup")
            end
        end
    end
    return true, md.TDDUPHF67G3FollowMode
end

function G.ComeToSpouse(child)
    child = child or G._lastChild or collectChildActors()[1]
    local target = spouseTarget()
    if not child or not target then return false, "child_or_spouse_missing" end
    local sq = safeAdjacentTo(target, child)
    if not sq then return false, "no_safe_adjacent_square" end
    G.SetFollow(child, true)
    return placeChild(child, sq, target, "manual_come_to_spouse"), child
end

function G.FollowPulse()
    local target = spouseTarget()
    if not target then return false, "spouse_missing" end
    local moved = 0
    for _, child in ipairs(collectChildActors()) do
        if followMode(child) == "spouse" then
            local d = distance(child, target)
            if d > G.FOLLOW_CATCHUP_DISTANCE then
                local sq = safeAdjacentTo(target, child)
                if sq and placeChild(child, sq, target, "far_catchup") then moved = moved + 1 end
            elseif d > G.FOLLOW_HOLD_DISTANCE then
                local sq = oneStepToward(child, target)
                if sq and placeChild(child, sq, target, "one_square_follow") then moved = moved + 1 end
            else
                faceTarget(child, target)
            end
        end
    end
    return true, moved
end

-- ---------------------------------------------------------------------------
-- Uniform child scaling. The old per-bone profile is intentionally bypassed.
-- ---------------------------------------------------------------------------

local function renderBridge()
    return rawget(_G, "TDDUPRenderMorphBridge")
        or (WolfBond and WolfBond.TDDUPRenderMorphBridge)
end

local function ageStage(age)
    local C = WolfBondChildhood and WolfBondChildhood.ChildMorph or nil
    local P = C and C.Presets or nil
    age = math.max(3, math.min(18, math.floor(numberValue(age, 3) or 3)))
    local key = "age" .. tostring(age)
    local stage = P and P.stages and P.stages[key] or nil
    return stage, key
end

local function actorAge(actor)
    local md = modData(actor)
    local rec = md and md.WolfBondChildhood or nil
    local age = rec and (rec.ageYears or rec.debugAgeYears) or nil
    if age == nil and rec and WolfBondChildhood and WolfBondChildhood.CalculateAge then
        age = safe("CalculateAge", function() return WolfBondChildhood.CalculateAge(rec) end, nil)
    end
    return math.max(3, math.min(18, math.floor(numberValue(age, 3) or 3)))
end

local MORPH_DELAYS = { 1, 8, 20, 45, 90, 150 }

local function ensureMorphHook()
    if G._morphTickFn or not (Events and Events.OnTick) then return end
    G._morphTickFn = function()
        local remove = {}
        for actor, st in pairs(G._morphPending) do
            if not actor or not isChild(actor) then
                remove[#remove + 1] = actor
            else
                st.ticks = (st.ticks or 1) - 1
                if st.ticks <= 0 then
                    local R = renderBridge()
                    local ok = false
                    if R and type(R.SetUniform) == "function" then
                        ok = safe("Render.SetUniform retry", function() return R.SetUniform(actor, st.scale) end, false) == true
                        if R.Reapply then safe("Render.Reapply retry", function() return R.Reapply(actor) end, false) end
                    end
                    st.attempt = (st.attempt or 0) + 1
                    log("uniform child scale reapply actor=" .. actorName(actor)
                        .. " age=" .. tostring(st.age)
                        .. " scale=" .. tostring(st.scale)
                        .. " ok=" .. tostring(ok)
                        .. " attempt=" .. tostring(st.attempt))
                    if st.attempt >= #MORPH_DELAYS then
                        remove[#remove + 1] = actor
                    else
                        st.ticks = MORPH_DELAYS[st.attempt + 1] or 60
                    end
                end
            end
        end
        for _, actor in ipairs(remove) do G._morphPending[actor] = nil end
        local any = false
        for _ in pairs(G._morphPending) do any = true; break end
        if not any and G._morphTickFn and Events and Events.OnTick then
            safe("remove morph hook", function() Events.OnTick.Remove(G._morphTickFn) end, nil)
            G._morphTickFn = nil
        end
    end
    Events.OnTick.Add(G._morphTickFn)
end

function G.ApplyUniformChildScale(actor, age, reason)
    if not actor or not isChild(actor) then return false, "not_child_actor" end
    local stage, key = ageStage(age or actorAge(actor))
    if not stage then return false, "growth_stage_missing:" .. tostring(key) end
    local height = numberValue(stage.heightMeters, 0.95) or 0.95
    local scale = height / 1.70
    local R = renderBridge()
    if not R or type(R.SetUniform) ~= "function" then return false, "render_bridge_missing" end

    if R.Clear then safe("Render.Clear child", function() return R.Clear(actor) end, false) end
    local ok = safe("Render.SetUniform child", function() return R.SetUniform(actor, scale) end, false) == true
    if R.Reapply then safe("Render.Reapply child", function() return R.Reapply(actor) end, false) end

    local md = modData(actor)
    if md then
        md.WolfBondChildMorph = md.WolfBondChildMorph or {}
        md.WolfBondChildMorph.version = G.VERSION
        md.WolfBondChildMorph.ageYears = numberValue(stage.approxAgeYears, age or 3) or 3
        md.WolfBondChildMorph.presetId = tostring(stage.id or key)
        md.WolfBondChildMorph.heightMeters = height
        md.WolfBondChildMorph.uniformScale = scale
        md.WolfBondChildMorph.changedBones = 0
        md.WolfBondChildMorph.uniformOnly = true
        md.WolfBondChildMorph.nonUniformBonesDisabled = true
        md.WolfBondChildMorph.reason = tostring(reason or "hf67g3_uniform_child")
        md.WolfBondChildGrowthApplied = md.WolfBondChildMorph
        md.TDDUPHF67G3UniformChild = true
    end

    G._morphPending[actor] = { age=numberValue(stage.approxAgeYears, age or 3) or 3, scale=scale, attempt=0, ticks=MORPH_DELAYS[1] }
    ensureMorphHook()
    log("uniform child scale queued actor=" .. actorName(actor)
        .. " age=" .. tostring(stage.approxAgeYears or age)
        .. " heightMeters=" .. tostring(height)
        .. " uniform=" .. tostring(scale)
        .. " boneProfile=false"
        .. " ok=" .. tostring(ok)
        .. " reason=" .. tostring(reason))
    return ok, stage.id or key
end

local function installMorphOverride()
    local C = WolfBondChildhood and WolfBondChildhood.ChildMorph or nil
    if not C or C.__hf67g3UniformInstalled == true then return false end
    C._hf67g2BoneApply = C.Apply
    C.Apply = function(actor, age, reason)
        return G.ApplyUniformChildScale(actor, age, reason or "child_morph_apply")
    end
    C.ApplyFromRecord = function(actor, record, reason)
        local age = record and (record.ageYears or record.debugAgeYears) or actorAge(actor)
        return G.ApplyUniformChildScale(actor, age, reason or "child_morph_record")
    end
    C.__hf67g3UniformInstalled = true
    C.VERSION = "0.6-hf67g3-uniform-only-child-growth"
    log("installed uniform-only child morph; non-uniform bone profile disabled")
    return true
end

local function repairExistingChildren(reason)
    local n = 0
    for _, child in ipairs(collectChildActors()) do
        G.SetFollow(child, true)
        if G.ApplyUniformChildScale(child, actorAge(child), reason or "existing_child_repair") then n = n + 1 end
    end
    if n > 0 then log("existing child repair count=" .. tostring(n)) end
    return n
end

local function statusText(child)
    local target = spouseTarget()
    if not child then return "No child actor found." end
    local d = target and distance(child, target) or nil
    local md = modData(child)
    local mode = md and tostring(md.TDDUPHF67G3FollowMode or "spouse") or "spouse"
    local age = actorAge(child)
    return actorName(child) .. " — age " .. tostring(age)
        .. " — " .. (mode == "stay" and "staying here" or "staying close to spouse")
        .. (d and (" — distance " .. tostring(math.floor(d * 10 + 0.5) / 10)) or "")
end

local function halo(text)
    local p = activePlayer()
    if p and HaloTextHelper and HaloTextHelper.addText then
        safe("HaloTextHelper.addText", function() HaloTextHelper.addText(p, tostring(text)) end, nil)
    end
end

local function contextMenu(playerIndex, context, worldObjects, test)
    if test or not context then return end
    local children = collectChildActors()
    local child = children[1]
    if not child then return end
    local label = "Child — " .. actorName(child)
    local root = context:addOption(label, nil, nil)
    local sub = ISContextMenu and ISContextMenu.getNew and ISContextMenu:getNew(context) or nil
    if sub and context.addSubMenu then context:addSubMenu(root, sub) end
    local menu = sub or context

    local md = modData(child)
    local mode = md and tostring(md.TDDUPHF67G3FollowMode or "spouse") or "spouse"
    if mode == "spouse" then
        menu:addOption("Stay Here", child, function(c)
            G.SetFollow(c, false)
            halo(actorName(c) .. " will stay here.")
        end)
    else
        local target = spouseTarget()
        menu:addOption("Stay Close to " .. actorName(target), child, function(c)
            G.SetFollow(c, true)
            halo(actorName(c) .. " will stay close.")
        end)
    end

    menu:addOption("Come to Spouse", child, function(c)
        local ok, why = G.ComeToSpouse(c)
        if ok then halo(actorName(c) .. " comes over.") else halo("Could not move child: " .. tostring(why)) end
    end)

    menu:addOption("Check on " .. actorName(child), child, function(c)
        halo(statusText(c))
    end)

    menu:addOption("Reapply Child Size", child, function(c)
        local ok, why = G.ApplyUniformChildScale(c, actorAge(c), "context_reapply")
        halo(ok and "Child size reapplied." or ("Child size could not be reapplied: " .. tostring(why)))
    end)
end

local function onTick()
    G._tick = (G._tick or 0) + 1
    if TDDUPChildPassive_IsSuspended and TDDUPChildPassive_IsSuspended() == true then return end
    if G._tick % G.FOLLOW_TICKS ~= 0 then return end
    G.FollowPulse()
end

local function onGameStart()
    installMorphOverride()
    G._startupTicks = 0
    if Events and Events.OnTick then
        local fn
        fn = function()
            G._startupTicks = (G._startupTicks or 0) + 1
            if G._startupTicks >= 90 then
                -- Remove the one-shot hook before repair. If a future repair bug
                -- throws, it cannot become a per-frame console storm.
                safe("remove startup repair", function() Events.OnTick.Remove(fn) end, nil)
                safe("hf67g3a_game_start_repair", function()
                    return repairExistingChildren("hf67g3a_game_start_repair")
                end, 0)
            end
        end
        Events.OnTick.Add(fn)
    else
        repairExistingChildren("hf67g3_game_start_no_tick")
    end
end

installMorphOverride()
if Events and Events.OnGameStart then Events.OnGameStart.Add(onGameStart) end
if Events and Events.OnTick then Events.OnTick.Add(onTick) end
-- HF67G3L.3: world-context surface consolidated by
-- ZZZZZZZZZZZZ_97C_TDDUP_UnifiedChildContextMenu.lua.
-- Scale/follow console APIs remain available; duplicate root is not registered.

function TDDUP_HF67G3_ChildStatus()
    local child = collectChildActors()[1]
    local text = statusText(child)
    print("[TDDUP HF67G3 Child] " .. text)
    return child, text
end

function TDDUP_HF67G3_ChildFollow()
    local child = collectChildActors()[1]
    return G.SetFollow(child, true)
end

function TDDUP_HF67G3_ChildStay()
    local child = collectChildActors()[1]
    return G.SetFollow(child, false)
end

function TDDUP_HF67G3_ChildCome()
    local child = collectChildActors()[1]
    return G.ComeToSpouse(child)
end

function TDDUP_HF67G3_ChildScale()
    local child = collectChildActors()[1]
    if not child then return false, "child_not_found" end
    return G.ApplyUniformChildScale(child, actorAge(child), "console_reapply")
end

log("loaded " .. G.VERSION
    .. " morph=uniform_only"
    .. " followTarget=bonded_spouse"
    .. " followDefault=true"
    .. " combat=false"
    .. " companionRegistration=false"
    .. " animationOwnership=false"
    .. " b42JavaArrayGuard=true playerSlotGuard=true")
return G
