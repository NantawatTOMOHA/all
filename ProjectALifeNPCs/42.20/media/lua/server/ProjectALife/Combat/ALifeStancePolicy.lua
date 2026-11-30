require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

local Policy = {
    adapters = {},
    metrics = { decisions = 0, held = 0, capped = 0 },
}
ProjectALife.StancePolicy = Policy

Policy.limits = {
    aware = 25,
    pinned = 55,
    broken = 90,
    closeStand = 5,
    zombieStand = 8,
    escalateMinMs = 1200,
    maxChangesPerMinute = 6,
    changeWindowMs = 60000,
    settleMs = 500,
    noProneMs = 8000,
    crawlMaxTiles = 4,
    crouchMoveMaxTiles = 9,
    boundMinRange = 12,
    boundMaxRange = 40,
    boundTilesMin = 3,
    boundTilesMax = 6,
    boundStandMs = 800,
    boundSettleMs = 1500,
    boundRoundMs = 9000,
    boundIdleMs = 9000,
    boundCooldownMs = 6000,
    sweepMs = 250,
    coverCheckMs = 1500,
    lineCells = 3,
}

Policy.groups = {
    military = { awareChance = 0.9, pinnedProne = 0.85, brokenProne = 1.0, proneRange = 24, crouchRange = 12, fightProne = 0.6,
        holdMs = 4000, pinnedHoldMs = 8000, rangeHoldMs = 9000, coverHoldMs = 5000, recoverMs = 3500, cooldownMs = 2500,
        holdScatter = 0.0, bound = true, kneelCover = true, crawl = true },
    police = { awareChance = 0.85, pinnedProne = 0.25, brokenProne = 0.5, proneRange = 34, crouchRange = 14, fightProne = 0.4,
        holdMs = 3500, pinnedHoldMs = 6000, rangeHoldMs = 6000, coverHoldMs = 5000, recoverMs = 3000, cooldownMs = 2500,
        holdScatter = 0.0, bound = false, kneelCover = true, crawl = false },
    raider = { awareChance = 0.6, pinnedProne = 0.35, brokenProne = 0.5, proneRange = nil, crouchRange = nil, fightProne = 0.35,
        holdMs = 1800, pinnedHoldMs = 2800, rangeHoldMs = 0, coverHoldMs = 2500, recoverMs = 1500, cooldownMs = 1500,
        holdScatter = 0.6, bound = false, kneelCover = false, crawl = false },
    survivor = { awareChance = 0.0, pinnedProne = 0.0, brokenProne = 0.0, panicChance = 0.7, proneRange = nil, crouchRange = nil, fightProne = 0.3,
        holdMs = 2500, pinnedHoldMs = 4000, rangeHoldMs = 0, coverHoldMs = 3000, recoverMs = 2500, cooldownMs = 2000,
        holdScatter = 0.3, bound = false, kneelCover = false, crawl = false },
    default = { awareChance = 0.35, pinnedProne = 0.0, brokenProne = 0.0, proneRange = nil, crouchRange = nil, fightProne = 0.3,
        holdMs = 2500, pinnedHoldMs = 4000, rangeHoldMs = 0, coverHoldMs = 3000, recoverMs = 2500, cooldownMs = 2000,
        holdScatter = 0.3, bound = false, kneelCover = false, crawl = false },
}

Policy.classGroup = {
    military = "military", police = "police", criminal = "raider",
    civilian = "survivor", worker = "survivor", rescue = "survivor",
}

Policy.rank = { stand = 0, crouch = 1, kneel = 1, sneak = 1, prone = 2, crawl = 2 }

Policy.stance2 = {
    zombieMin = 3.5, zombieMax = 16, humanMax = 20, hitMs = 3500,
    chance = { military = 1.0, police = 0.9, raider = 0.6, survivor = 0.5, default = 0.5 },
}

Policy.classes = {
    rifle = { kind = "lab", maxRank = 2 },
    handgun = { kind = "lab", maxRank = 1, row = "stance2_handgun" },
    melee = { kind = "sneak", row = "stance2_melee" },
    spear = { kind = "sneak", row = "stance2_melee" },
    unarmed = { kind = "sneak", row = "stance2_melee" },
}

Policy.sneakReasons = { aware = true, pinned = true, broken = true, hit = true, cover_phase = true }

Policy.lowMove = {
    chance = { military = 1.0, police = 0.7, raider = 0.4, survivor = 0.0, default = 0.2 },
    blocs = { law = "police", military = "military", elite = "military", crime = "raider", raider = "raider", gang = "raider",
        civilian = "survivor", family = "survivor", worker = "survivor", rescue = "survivor", survivor = "survivor" },
    holdMs = 1200,
    clips = {
        rifle = { walk = "crouch", run = "crouch" },
        handgun = { walk = "crouch", run = "crouch" },
        melee = { walk = "sneak", run = "sneak", twoHandRun = false },
        spear = { walk = "sneak" },
        unarmed = { walk = "sneak", run = "sneak" },
    },
}

function Policy.lowMoveGroup(record, group)
    local cfg = Policy.lowMove
    local catalog, rules = ProjectALife.Catalog, ProjectALife.FactionSpawnRules
    if type(record) == "table" and record.factionId ~= nil and catalog ~= nil and type(catalog.faction) == "function"
            and rules ~= nil and type(rules.blocOf) == "function" then
        local ok, faction = pcall(catalog.faction, record.factionId)
        local bloc = nil
        if ok and type(faction) == "table" then bloc = rules.blocOf(faction) end
        local mapped = nil
        if bloc ~= nil then mapped = cfg.blocs[tostring(bloc)] end
        if mapped ~= nil then return mapped end
    end
    if group ~= nil and cfg.chance[group] ~= nil then return group end
    return "default"
end

function Policy.lowMoveClip(ctx)
    local class = ctx.klass
    if class == nil and ctx.rifle == true then class = "rifle" end
    local row = nil
    if class ~= nil then row = Policy.lowMove.clips[class] end
    if row == nil then return nil end
    local pace = ctx.pace
    if pace == nil or pace == "" then pace = "walk" end
    if pace ~= "walk" and ctx.grip == "2hand" and row.twoHandRun == false then return nil end
    return row[pace]
end

function Policy.lowMoveWant(ctx, st)
    if not Policy.on("stance_low_move") or ctx.juggernaut == true or ctx.away == true then return nil end
    if ctx.boundRole ~= "mover" and not (ctx.moving == true and ctx.human == true) then return nil end
    if ProjectALife.CombatBeh ~= nil and not ProjectALife.CombatBeh.lowMoveOk(ctx) then return nil end
    local pose = Policy.lowMoveClip(ctx)
    if pose == nil then return nil end
    local chance = Policy.lowMove.chance[ctx.lowGroup or ctx.group]
    if chance == nil then chance = Policy.lowMove.chance.default end
    if Policy.unit(ctx.uid, tostring(st.moves or 0) .. ":low_move") >= (tonumber(chance) or 0) then return nil end
    return pose
end

function Policy.lowMoveKeeps(st, ctx)
    if st.pose == nil or ctx.blocked ~= nil or ctx.zombieNear == true or Policy.ruleFor(ctx) == nil then return false end
    return Policy.lowMoveWant(ctx, st) == st.pose
end

function Policy.on(name)
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled(name) == true
end

function Policy.ruleFor(ctx)
    local class = ctx.klass
    if class == nil and ctx.rifle == true then class = "rifle" end
    local rule = class ~= nil and Policy.classes[class] or nil
    if rule == nil then return nil end
    if rule.row ~= nil and not Policy.on(rule.row) then return nil end
    return rule
end

function Policy.engageWant(ctx, st, profile)
    local cfg = Policy.stance2
    local chance = cfg.chance[ctx.group] or cfg.chance.default
    local episode = st.episode
    if ctx.hitRecent == true and Policy.unit(ctx.uid, "e" .. episode) < chance then
        return "crouch", "hit", profile.holdMs
    end
    if ctx.phase == "cover" and Policy.unit(ctx.uid, "c" .. episode) < chance then
        return "crouch", "cover_phase", profile.coverHoldMs
    end
    local distance = ctx.distance
    if distance == nil then return nil end
    if ctx.kind == "zombie" then
        if distance <= cfg.zombieMax and Policy.unit(ctx.uid, "z" .. episode) < chance then
            return "crouch", "zombie_low", profile.holdMs
        end
    elseif ctx.human and Policy.fightProne(ctx, profile, distance, episode) then
        return "prone", "engaged_prone", profile.pinnedHoldMs
    elseif ctx.human and distance >= Policy.limits.closeStand and distance <= cfg.humanMax
            and Policy.unit(ctx.uid, "m" .. episode) < chance then
        return "crouch", "engaged_low", profile.holdMs
    end
    return nil
end

Policy.fightProneRange = 10
Policy.fightProneMax = 40

function Policy.fightProne(ctx, profile, distance, episode)
    if not Policy.on("zt_prone_firefight") then return false end
    local chance = tonumber(profile.fightProne) or 0
    if chance <= 0 or distance < Policy.fightProneRange or distance > Policy.fightProneMax then return false end
    if ctx.inPosition == false then return false end
    return Policy.unit(ctx.uid, "fp" .. episode) < chance
end

function Policy.groupOf(class)
    return Policy.classGroup[tostring(class or "")] or "default"
end

function Policy.profile(group)
    return Policy.groups[group] or Policy.groups.default
end

function Policy.unit(uid, salt)
    local text = tostring(uid) .. ":" .. tostring(salt)
    local h = 7
    for index = 1, #text do h = (h * 31 + string.byte(text, index)) % 1000003 end
    return (h % 10000) / 10000
end

function Policy.holdFor(profile, base, uid, episode)
    base = tonumber(base) or 0
    local scatter = tonumber(profile.holdScatter) or 0
    if scatter <= 0 or base <= 0 then return base end
    return math.floor(base * (1 - scatter * 0.5 + scatter * Policy.unit(uid, "h" .. tostring(episode))))
end

function Policy.newState(uid)
    return { uid = uid, pose = nil, enteredAt = 0, holdUntil = 0, nextChangeAt = 0, calmSince = nil,
        episode = 0, changes = {}, changeCount = 0, reason = nil, lastWant = "stand" }
end

Policy.dwell = { prone = 6000, kneel = 3000, crouch = 2500, sneak = 2000, stand = 1500 }
Policy.dwellMult = { military = 1.6, police = 1.3, raider = 0.9, survivor = 1.0, default = 1.0 }
Policy.dwellCfg = { stageMs = 800, blockedMs = 2000, keepTiles = 3, proneLeaveTiles = 3, calmEpisodeMs = 10000 }

function Policy.dwellOn()
    return Policy.on("stance_dwell")
end

function Policy.dwellFor(pose, group)
    local base = Policy.dwell[pose or "stand"] or Policy.dwell.stand
    local mult = Policy.dwellMult[group or "default"] or Policy.dwellMult.default
    return math.floor(base * mult + 0.5)
end

function Policy.bump(name)
    Policy.metrics[name] = (Policy.metrics[name] or 0) + 1
end

function Policy.noteBreak(reason)
    local map = Policy.metrics.breaks
    if map == nil then
        map = {}
        Policy.metrics.breaks = map
    end
    map[reason] = (map[reason] or 0) + 1
end

function Policy.hitBreak(st, reason, now)
    if reason ~= "hit" or not Policy.dwellOn() then return false end
    if now - (st.hitBreakAt or -1000000000) < Policy.stance2.hitMs then return false end
    st.hitBreakAt = now
    return true
end

function Policy.dwellCalm(st, now)
    if st.lastEngagedAt ~= nil and now - st.lastEngagedAt > Policy.dwellCfg.calmEpisodeMs and st.epBump ~= st.lastEngagedAt then
        st.epBump = st.lastEngagedAt
        st.episode = st.episode + 1
    end
end

function Policy.dwellApplied(st, action, pose, reason, now)
    if not Policy.dwellOn() then return end
    local shown = action == "release" and "stand" or pose
    st.lockUntil = now + Policy.dwellFor(shown, st.dwellGroup)
    st.nextChangeAt = st.lockUntil
    st.blockedSince = nil
    if action == "release" then st.stageUntil = nil end
    local hist = st.hist
    if hist == nil then
        hist = {}
        st.hist = hist
    end
    hist[#hist + 1] = tostring(shown) .. ":" .. tostring(reason) .. "@" .. tostring(now)
    if #hist > 3 then table.remove(hist, 1) end
end

function Policy.lockText(st, now)
    local left = (st.lockUntil or 0) - now
    if left < 0 then left = 0 end
    local parts = {}
    local hist = st.hist or {}
    for index = 1, #hist do parts[index] = hist[index] end
    return " lock=+" .. math.floor(left) .. " staged=" .. tostring((st.stageUntil or 0) > now) .. " last3=[" .. table.concat(parts, ",") .. "]"
end

function Policy.dwellStep(st, ctx, want, reason, hold, emergency, now)
    local cfg = Policy.dwellCfg
    if want == "stand" and emergency == true then
        if ctx.blocked ~= nil then
            Policy.noteBreak("hard")
            return true, "release", nil, reason
        end
        if now < (st.stageUntil or 0) then return true end
        Policy.noteBreak("contact")
        if st.pose == "prone" then
            st.stageUntil = now + cfg.stageMs
            Policy.bump("staged")
            return true, "change", "crouch", reason, 0
        end
        return true, "release", nil, reason
    end
    local lineBlock = (want == "stand" and (reason == "line_blocked" or reason == "peek"))
        or (st.pose == "prone" and want ~= "prone" and not Policy.lineClear(ctx, "prone"))
    if lineBlock then
        st.blockedSince = st.blockedSince or now
        if now - st.blockedSince < cfg.blockedMs then return true end
        st.blockedSince = now
        Policy.noteBreak("line_blocked")
        if st.pose == "prone" then return true, "change", "crouch", "line_blocked", 0 end
        return true, "release", nil, "line_blocked"
    end
    st.blockedSince = nil
    if reason == "hit" and want ~= st.pose and Policy.hitBreak(st, reason, now) then
        Policy.noteBreak("hit")
        return true, "change", want, reason, hold
    end
    if want ~= st.pose and now < (st.lockUntil or 0) then
        Policy.bump("locked")
        return true
    end
    if want == "stand" and reason == "calm" and ctx.target ~= nil and (ctx.anchorDist or 0) <= cfg.keepTiles then
        st.calmSince = nil
        Policy.bump("kept")
        return true
    end
    return false
end

function Policy.noteChange(st, now)
    local ring = st.changes
    local size = Policy.limits.maxChangesPerMinute + (Policy.dwellOn() and 0 or 2)
    st.changeCount = (st.changeCount % size) + 1
    ring[st.changeCount] = now
end

function Policy.recentChanges(st, now)
    local window, count = Policy.limits.changeWindowMs, 0
    for index = 1, #st.changes do
        if now - st.changes[index] < window then count = count + 1 end
    end
    return count
end

function Policy.lineClear(ctx, pose)
    local line = Policy.adapters.lineClear
    if type(line) ~= "function" then return true end
    return line(ctx, pose) ~= false
end

function Policy.want(ctx, st, now)
    local limits = Policy.limits
    local profile = Policy.profile(ctx.group)
    if ctx.blocked ~= nil then return "stand", ctx.blocked, 0, true end
    local rule = Policy.ruleFor(ctx)
    if rule == nil then return "stand", "no_clip", 0, true end
    if ctx.zombieNear == true then return "stand", "melee_threat", 0, true end
    local engage = Policy.on("stance2_engage")
    if ctx.distance ~= nil and ctx.distance < limits.closeStand and not (engage and ctx.kind == "zombie") then
        return "stand", "close_threat", 0, true
    end
    local want, reason, hold
    local supp = tonumber(ctx.supp) or 0
    if supp >= limits.aware and Policy.on("stance_combat") then
        local episode = st.episode
        if supp >= limits.broken then
            want = Policy.unit(ctx.uid, "b" .. episode) < profile.brokenProne and "prone" or "crouch"
            reason, hold = "broken", profile.pinnedHoldMs
        elseif supp >= limits.pinned then
            want = Policy.unit(ctx.uid, "p" .. episode) < profile.pinnedProne and "prone" or "crouch"
            reason, hold = "pinned", profile.pinnedHoldMs
        else
            local chance = ctx.group == "survivor" and profile.panicChance or profile.awareChance
            if Policy.unit(ctx.uid, "a" .. episode) < (chance or 0) then want, reason, hold = "crouch", "aware", profile.holdMs end
        end
    end
    if want == nil and engage then want, reason, hold = Policy.engageWant(ctx, st, profile) end
    if want == nil and type(Policy.adapters.lowered) == "function" then want, reason, hold = Policy.adapters.lowered(ctx, st, profile) end
    if rule.kind == "lab" and ctx.human and ctx.inPosition and ctx.distance ~= nil and Policy.on("stance_prone_range") then
        local far, mid = profile.proneRange, profile.crouchRange
        if type(Policy.adapters.ranges) == "function" then far, mid = Policy.adapters.ranges(ctx, profile, far, mid) end
        if far ~= nil and ctx.distance >= far then
            want, reason, hold = "prone", "range_prone", profile.rangeHoldMs
        elseif mid ~= nil and ctx.distance >= mid and want == nil then
            want, reason, hold = "crouch", "range_crouch", profile.rangeHoldMs
        end
    end
    if rule.kind == "lab" and ctx.cover ~= nil and profile.kneelCover and ctx.human and ctx.inPosition
            and Policy.on("stance_cover") and (want == nil or want == "crouch") then
        want = (ctx.cover == "vehicle" or (ctx.klass == "handgun" and Policy.on("sitfire_fix"))) and "crouch" or "kneel"
        reason, hold = "cover", profile.coverHoldMs
    end
    local low = Policy.lowMoveWant(ctx, st)
    if low ~= nil and (ctx.boundRole == "mover" or Policy.rank[want or "stand"] <= Policy.rank[low]) then
        return low, "low_move", Policy.lowMove.holdMs, false
    end
    if ctx.boundRole == "mover" then return "stand", "bound_move", 0, true end
    if rule.kind == "lab" and ctx.boundRole == "overwatch" and Policy.on("stance_bound") then
        local pose = "crouch"
        if profile.proneRange ~= nil and ctx.distance ~= nil and ctx.distance >= profile.proneRange * 0.7 then pose = "prone" end
        if Policy.rank[pose] > Policy.rank[want or "stand"] then want = pose end
        reason = "bound_cover"
        hold = math.max(tonumber(hold) or 0, (ctx.boundUntil or now) - now)
    end
    if want == nil then return "stand", "calm", 0, false end
    if rule.kind == "sneak" then
        if not Policy.sneakReasons[reason] then return "stand", "no_sneak_trigger", 0, false end
        return "sneak", reason, hold, false
    end
    if rule.maxRank ~= nil and Policy.rank[want] > rule.maxRank then
        want = "crouch"
        if reason == "range_prone" then reason = "range_crouch" end
    end
    if want == "prone" and (ctx.noProne == true or not Policy.lineClear(ctx, "prone")) then
        want = "crouch"
        if reason == "range_prone" then reason = "range_crouch" end
    end
    if reason == "cover" then
        if ctx.firing and not Policy.lineClear(ctx, want) then return "stand", "peek", 0, false end
    elseif reason ~= "bound_cover" and not Policy.lineClear(ctx, want) then
        return "stand", "line_blocked", 0, false
    end
    return want, reason, hold, false
end

function Policy.step(st, ctx, now)
    local limits = Policy.limits
    Policy.metrics.decisions = Policy.metrics.decisions + 1
    local profile = Policy.profile(ctx.group)
    local want, reason, hold, emergency = Policy.want(ctx, st, now)
    st.lastWant, st.lastReason = want, reason
    local dwell = Policy.dwellOn()
    if dwell then
        if ctx.target ~= nil then st.lastEngagedAt = now end
        if st.pose ~= nil then
            local done, act, pick, why, hold2 = Policy.dwellStep(st, ctx, want, reason, hold, emergency, now)
            if done then return act, pick, why, hold2 end
        end
    end
    if want == "stand" then
        if st.pose == nil then
            st.calmSince = nil
            if dwell then Policy.dwellCalm(st, now) end
            return nil
        end
        if emergency then return "release", nil, reason end
        if ctx.keepLow then return nil end
        st.calmSince = st.calmSince or now
        if now < st.holdUntil or now - st.calmSince < profile.recoverMs or now < st.nextChangeAt then
            Policy.metrics.held = Policy.metrics.held + 1
            return nil
        end
        return "release", nil, reason
    end
    st.calmSince = nil
    local capped = Policy.recentChanges(st, now) >= limits.maxChangesPerMinute
    if st.pose == nil then
        if reason == "low_move" then
            if now < st.nextChangeAt or capped then return nil end
            return "enter", want, reason, hold
        end
        if ctx.settled == false then return nil end
        if (now < st.nextChangeAt and not Policy.hitBreak(st, reason, now)) or capped then
            if capped then Policy.metrics.capped = Policy.metrics.capped + 1 end
            return nil
        end
        return "enter", want, reason, Policy.holdFor(profile, hold, st.uid, st.episode)
    end
    local newHold = Policy.holdFor(profile, hold, st.uid, st.episode)
    if want == st.pose then
        if now + newHold > st.holdUntil then st.holdUntil = now + newHold end
        return nil
    end
    local up = Policy.rank[want] > Policy.rank[st.pose]
    if up then
        if now - st.enteredAt < limits.escalateMinMs or capped then
            if capped then Policy.metrics.capped = Policy.metrics.capped + 1 end
            return nil
        end
        return "change", want, reason, newHold
    end
    if reason == "low_move" and not ctx.keepLow and now >= st.nextChangeAt and not capped then
        return "change", want, reason, newHold
    end
    if ctx.keepLow or now < st.holdUntil or now < st.nextChangeAt or capped then
        if capped then Policy.metrics.capped = Policy.metrics.capped + 1 end
        return nil
    end
    return "change", want, reason, newHold
end

function Policy.applied(st, action, pose, reason, hold, now, profile)
    if action == "release" then
        st.pose, st.reason = nil, nil
        st.calmSince, st.holdUntil = nil, 0
        st.nextChangeAt = now + (profile and profile.cooldownMs or 2000)
        if not Policy.dwellOn() or now - (st.lastEngagedAt or -1000000000) > Policy.dwellCfg.calmEpisodeMs then
            st.episode = st.episode + 1
        end
        Policy.noteChange(st, now)
        Policy.dwellApplied(st, action, pose, reason, now)
        return
    end
    if action == "enter" or action == "change" then
        if action == "enter" then st.enteredAt = now end
        st.pose, st.reason = pose, reason
        st.holdUntil = now + (tonumber(hold) or 0)
        st.nextChangeAt = now + (profile and profile.cooldownMs or 2000)
        st.calmSince = nil
        Policy.noteChange(st, now)
        Policy.dwellApplied(st, action, pose, reason, now)
    end
end

return Policy
