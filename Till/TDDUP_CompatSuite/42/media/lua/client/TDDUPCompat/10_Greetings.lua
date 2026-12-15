-- Integration for PZ Relationship / PlayerGreetings v1.7.8.
-- Uses THEIR PG.KINDS clip identifiers, PG.BONUS/beat settings, and THEIR .xml/.fbx assets.
-- The mod's multiplayer Request -> Answer -> Start controller cannot drive TDDUP's
-- inactive IsoPlayer. This is a companion-specific P1 controller, NOT a claim of
-- running the original multiplayer network/consent pipeline.
require "TDDUPCompat/00_Core"
require "TDDUPCompat/15_HandEquipment"
local C = TDDUPCompat
C.__P7LoadedModules = C.__P7LoadedModules or {}
if C.__P7LoadedModules["10_Greetings"] then return end
C.__P7LoadedModules["10_Greetings"] = true
local PG_MENU = {"shake", "bump", "secret", "hug", "kiss", "dance", "dance2"}
C.PG_MENU = PG_MENU

local function PG() return C.hasMod("PlayerGreetings") and PlayerGreetings or nil end
local function distance(a,b)
    local dx,dy = b:getX()-a:getX(),b:getY()-a:getY()
    return math.sqrt(dx*dx+dy*dy),dx,dy
end
local function emoteFor(kind, k, side, dist)
    local pg = PG()
    if k.dance then
        if side == "lead" then return k.lead end
        return k.follow
    end
    local versions = side == "follow" and (k.versions2 or k.versions) or k.versions
    if pg and pg.pickVersion and versions then
        local ok, result = pcall(pg.pickVersion, versions, dist)
        if ok and result then return result end
    end
    return versions and versions[1] and versions[1][2] or nil
end
local function effect(p, tbl)
    local st = C.call(p,"getStats")
    if not st then return end
    for key, n in pairs(tbl or {}) do
        local stat = CharacterStat and CharacterStat[key] or nil
        if stat and tonumber(n) then
            pcall(function() st:remove(stat, tonumber(n)) end)
        end
    end
end
local function xp(p, perk, a, b)
    local pk = Perks and Perks[perk]
    if not pk then return end
    local n = ZombRand and ZombRand(tonumber(a) or 1, (tonumber(b) or 1)+1) or 1
    if addXp then
        pcall(function() addXp(p, pk, n) end)
    else
        pcall(function() p:getXp():AddXP(pk, n) end)
    end
end
local function worldHours()
    local gt = getGameTime and getGameTime() or nil
    return gt and gt.getWorldAgeHours and gt:getWorldAgeHours() or 0
end
local function bonus(a, b, kind)
    local pg = PG()
    local data = pg and pg.BONUS and pg.BONUS[kind]
    if not data then return end
    -- Match source mod's one mood bonus per pair per in-game hour rule.
    local mdA,mdB = a:getModData(),b:getModData()
    local h = worldHours()
    if (tonumber(mdA.TWCompatPGLastBonusHour) or -100) + 1 > h or
       (tonumber(mdB.TWCompatPGLastBonusHour) or -100) + 1 > h then return end
    mdA.TWCompatPGLastBonusHour = h
    mdB.TWCompatPGLastBonusHour = h
    effect(a, data); effect(b, data)
end
local function beat(a, now)
    local pg, k = PG(), a.def
    if not pg or not k then return end
    local bt = k.beat
    local dh = math.max(0, math.min(1, worldHours() - (a.lastBeatHours or worldHours())))
    a.lastBeatHours = worldHours()
    if bt then
        effect(a.a, bt.both); effect(a.b, bt.both)
        effect(a.a, bt.lead); effect(a.b, bt.follow)
        if bt.xp and bt.xp.n then
            xp(bt.xp.who == "lead" and a.a or a.b, bt.xp.perk, bt.xp.n[1], bt.xp.n[2])
        end
        local p = pg.opt and pg.opt("CuddleRest",33) or 33
        if bt.rest and dh > 0 then
            effect(a.a, { FATIGUE = (pg.REST_PER_HOUR or 0.15)*(tonumber(p) or 33)/100*dh })
            effect(a.b, { FATIGUE = (pg.REST_PER_HOUR or 0.15)*(tonumber(p) or 33)/100*dh })
        end
        if bt.followRest and dh > 0 then
            effect(a.b, { FATIGUE = (pg.REST_PER_HOUR or 0.15)*tonumber(bt.followRest)/100*dh })
        end
    else
        effect(a.a, pg.DANCE_MOOD); effect(a.b, pg.DANCE_MOOD)
        if pg.DANCE_XP then
            xp(a.a,"Nimble",pg.DANCE_XP[1],pg.DANCE_XP[2])
            xp(a.b,"Nimble",pg.DANCE_XP[1],pg.DANCE_XP[2])
        end
    end
end
function C.startGreeting(kind, p, b)
    local pg = PG()
    if not pg or not pg.KINDS or not pg.KINDS[kind] then return false, "PlayerGreetings mod not active" end
    local listed = false
    for _, name in ipairs(PG_MENU) do if name == kind then listed = true; break end end
    if not listed then return false, "Gesture is not available in this test build" end
    local k = pg.KINDS[kind]
    local ok, why = C.ready(p,b,C.Config.MaxGreetingDistance)
    if not ok then return false,why end
    if k.place == "bed" or k.seatOnly or k.free or k.spin or k.game then
        return false,"Requires more original-mod choreography; not enabled"
    end
    if C.call(p,"isSittingOnFurniture") or C.call(b,"isSittingOnFurniture") or C.call(p,"isSitOnGround") or C.call(b,"isSitOnGround") then
        return false,"Stand up first (bed/couch seating integration is separate)"
    end
    -- Ask the original mod to evaluate target/floor/wall conditions, if loaded.
    if pg.problem then
        local probOk, prob = pcall(pg.problem, p, b, kind, "accept", false)
        if not probOk or prob then return false, tostring(prob or "Original mod rejected greeting") end
    end
    local d,dx,dy = distance(p,b)
    if d < 0.03 then return false, "Stand slightly apart" end
    local emoteA = emoteFor(kind,k,"lead", k.gap)
    local emoteB = emoteFor(kind,k,"follow",k.gap)
    if not emoteA or not emoteB then return false,"Original mod's animation identifier unavailable" end
    local half = k.dance and 0 or (k.gap or d)/2
    local ux,uy = dx/d,dy/d
    local midx,midy = (p:getX()+b:getX())/2,(p:getY()+b:getY())/2
    local xA,yA = midx-ux*half, midy-uy*half
    local xB,yB = midx+ux*half, midy+uy*half
    local magA,magB = math.abs(d/2-half),math.abs(d/2-half)
    if C.Config.MicroAlign and (magA > C.Config.MaxAlignTiles or magB > C.Config.MaxAlignTiles) then
        return false,"Get closer for safe alignment"
    end
    if C.Config.MicroAlign and pg.standable then
        local one,goodA=pcall(pg.standable,xA,yA,p:getZ())
        local two,goodB=pcall(pg.standable,xB,yB,b:getZ())
        if not one or not two or not goodA or not goodB then return false,"Not enough safe floor space for the interaction" end
    end
    local hold, err = C.hold(b)
    if not hold then return false,tostring(err) end
    local gear,gearErr=C.Gear.clearPair(p,b,"PG "..tostring(kind))
    if not gear then C.release(b,hold);return false,tostring(gearErr) end
    local pOld,bOld = {p:getX(),p:getY()},{b:getX(),b:getY()}
    local solidA = C.call(p,"isSolid")
    local solidB = C.call(b,"isSolid")
    if solidA == nil then solidA = true end
    if solidB == nil then solidB = true end
    local oldMoveA,oldMoveB=C.call(p,"isBlockMovement"),C.call(b,"isBlockMovement")
    local started, startErr = pcall(function()
        if p.setSolid then p:setSolid(false) end
        if b.setSolid then b:setSolid(false) end
        if C.Config.MicroAlign then
            p:setX(xA); p:setY(yA)
            b:setX(xB); b:setY(yB)
        end
        if k.same then
            local f = p:getForwardDirection()
            p:setForwardDirection(f:getX(),f:getY())
            b:setForwardDirection(f:getX(),f:getY())
        else
            if p.faceLocationF then p:faceLocationF(b:getX(),b:getY()) end
            if b.faceLocationF then b:faceLocationF(p:getX(),p:getY()) end
        end
        -- Do not launch emotes in the same frame as a closing radial menu.
        -- The local player may otherwise keep EmotePlaying=true while the
        -- rendered action is immediately cancelled by the menu/input state.
        -- Do NOT lock the active player's movement before playEmote. That can
        -- prevent its first emote-state transition even though EmotePlaying=true.
        -- Readiness and displacement checks still cancel on actual movement.
        if b.setBlockMovement then b:setBlockMovement(true) end
    end)
    if not started then
        pcall(function() p:setVariable("EmotePlaying",false) end)
        pcall(function() b:setVariable("EmotePlaying",false) end)
        pcall(function() p:setSolid(solidA); b:setSolid(solidB) end)
        if C.Config.MicroAlign then
            pcall(function() p:setX(pOld[1]);p:setY(pOld[2]);b:setX(bOld[1]);b:setY(bOld[2]) end)
        end
        pcall(function() if p.setBlockMovement and oldMoveA~=nil then p:setBlockMovement(oldMoveA) end end)
        pcall(function() if b.setBlockMovement and oldMoveB~=nil then b:setBlockMovement(oldMoveB) end end)
        C.Gear.restore(gear,"PG startup failed")
        C.release(b,hold)
        return false,"Animation start failed: "..tostring(startErr)
    end
    local now=getTimestampMs()
    C.active = {
        kind="pg",name=k.label or kind, action=kind,def=k,a=p,b=b,original=hold,
        emoteA=emoteA,emoteB=emoteB,solid={solidA,solidB},blocked={oldMoveA,oldMoveB},gear=gear,
        retryPairedOnce=false,
        phase="queued", playAt=now+(tonumber(C.Config.GreetingStartDelayMs) or 850), start=now,
        maxQueueAt=now+(tonumber(C.Config.GreetingStartTimeoutMs) or 2800),
        queueStableAt=0,
        expires=now+(k.dance and 24500 or (k.ms or 3500)+600)+850,
        nextBeat=now+((pg.danceLoopMs and pg.danceLoopMs(k)) or 6350),
        beatMs=(pg.danceLoopMs and pg.danceLoopMs(k)) or 6350,lastBeatHours=worldHours(),
        verifyAt=now+830,verified=false,
        startX=p:getX(),startY=p:getY(),startBX=b:getX(),startBY=b:getY(),
    }
    C.trace("PG QUEUED (waiting for idle state): "..tostring(kind).." actor="..tostring(emoteA).." spouse="..tostring(emoteB))
    return true
end
function C.updatePG(a,now)
    if not a or a.kind~="pg" then return end
    if a.phase=="queued" then
        if now<a.playAt then return end
        local function busyChar(actor)
            if C.call(actor,"isPlayerMoving")==true or C.call(actor,"isPerformingAnAction")==true
               or C.call(actor,"getVariableBoolean","IsPerformingAnAction")==true then return true end
            local state=C.call(actor,"getCurrentActionContextStateName")
            if state=="actions" then return true end
            if ISTimedActionQueue and ISTimedActionQueue.isPlayerDoingAction then
                local ok,active=pcall(ISTimedActionQueue.isPlayerDoingAction,actor)
                if ok and active==true then return true end
            end
            return false
        end
        if busyChar(a.a) or busyChar(a.b) then
            a.queueStableAt=0
            if now>=a.maxQueueAt then
                C.trace("PG START REJECTED: actor not fully idle after radial/menu closing")
                C.stop("Could not start paired animation: actor still busy")
            end
            return
        end
        if a.queueStableAt==0 then a.queueStableAt=now;return end
        if now-a.queueStableAt<180 then return end
        local started,why=pcall(function()
            -- No timed-action queue clearing: this is a paired, short scene.
            -- Reset only stale emote flags owned by this actor before restart.
            a.a:setVariable("EmotePlaying",false)
            a.b:setVariable("EmotePlaying",false)
            a.a:playEmote(a.emoteA)
            a.b:playEmote(a.emoteB)
        end)
        if not started then C.trace("PG START FAILED: "..tostring(why));C.stop("Paired emote start failed");return end
        a.phase="playing"
        a.verifyAt=now+650
        a.expires=now+(a.def.dance and 24500 or (a.def.ms or 3500)+600)
        C.trace("PG START: "..tostring(a.action).." actor="..tostring(a.emoteA).." spouse="..tostring(a.emoteB))
        return
    end
    -- Original PlayerGreetings also verifies that its emote actually began.
    -- Never grant benefits for a clip that the inactive IsoPlayer cannot play.
    if not a.verified and now>=a.verifyAt then
        local animA=C.call(a.a,"getVariableBoolean","EmotePlaying")
        local animB=C.call(a.b,"getVariableBoolean","EmotePlaying")
        local actualA=C.call(a.a,"getVariableString","emote")
        local actualB=C.call(a.b,"getVariableString","emote")
        local stateA=C.call(a.a,"getCurrentActionContextStateName")
        local stateB=C.call(a.b,"getCurrentActionContextStateName")
        local blockedA=C.call(a.a,"isPerformingAnAction")==true or C.call(a.a,"isPlayerMoving")==true
        local blockedB=C.call(a.b,"isPerformingAnAction")==true or C.call(a.b,"isPlayerMoving")==true
        local validA=animA==true and actualA==a.emoteA and not blockedA and stateA~="actions"
        local validB=animB==true and actualB==a.emoteB and not blockedB and stateB~="actions"
        if not validA or not validB then
            C.trace("PG PAIR CHECK: "..tostring(a.action)
                .." player="..tostring(animA).." spouse="..tostring(animB)
                .." playerEmote="..tostring(C.call(a.a,"getVariableString","emote"))
                .." spouseEmote="..tostring(C.call(a.b,"getVariableString","emote"))
                .." playerState="..tostring(stateA).." spouseState="..tostring(stateB)
                .." busyPlayer="..tostring(blockedA).." busySpouse="..tostring(blockedB))
            if not a.retryPairedOnce then
                -- One bounded retry ONLY for the participant whose emote failed
                -- after the equipment was cleared, never a perpetual animation loop.
                a.retryPairedOnce=true
                if not validA then pcall(function() a.a:playEmote(a.emoteA) end) end
                if not validB then pcall(function() a.b:playEmote(a.emoteB) end) end
                a.verifyAt=now+700
                return
            end
            C.stop("Paired "..tostring(a.action).." did not animate for both characters")
            return
        end
        C.trace("PG PAIR VERIFIED (vars+state, visual test needed): "..tostring(a.action).." player="..tostring(actualA)
            .." spouse="..tostring(actualB).." statePlayer="..tostring(stateA).." stateSpouse="..tostring(stateB))
        a.verified=true
    end
    if now >= a.expires then
        if a.verified and not a.successApplied then
            a.successApplied = true
            if not a.def.dance then bonus(a.a,a.b,a.action) end
            if type(a.onSuccess) == "function" then
                local ok, err = pcall(a.onSuccess, a)
                if not ok then C.warn("TDDUP affection effect callback failed: "..tostring(err)) end
            end
        end
        C.stop("Interaction finished")
        return
    end
    -- stop both on significant movement, never pin them back every frame.
    if math.abs(a.a:getX()-a.startX)>0.7 or math.abs(a.a:getY()-a.startY)>0.7
        or math.abs(a.b:getX()-a.startBX)>0.7 or math.abs(a.b:getY()-a.startBY)>0.7 then
        C.stop("Movement interrupted interaction");return
    end
    if a.def.dance and now>=a.nextBeat then
        beat(a,now)
        a.nextBeat=a.nextBeat+a.beatMs
    end
end
