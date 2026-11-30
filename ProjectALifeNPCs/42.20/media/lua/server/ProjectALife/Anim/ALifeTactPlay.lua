require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Shells/ALifeAnimations"
require "ProjectALife/Anim/ALifeAnimVars"
require "ProjectALife/Anim/ALifeAnimManifest"
require "ProjectALife/Anim/ALifeTalkAnim"
require "ProjectALife/Anim/ALifeAnimDrivers"

ProjectALife = ProjectALife or {}

local Play = {
    settings = { comboMs = 1800, blockGapMs = 3000, kickShare = 25, kickMin = 1.0, kickMax = 1.6, finisherGapMs = 1200,
        healMs = 6000, carryShare = 30, stackStaleMs = 3000 },
    ids = {
        batCombo = { "a4_combo_bat_melee_a", "a4_combo_bat_melee_b", "a4_combo_bat_melee_c" },
        knifeCombo = { "a4_combo_knife_melee_a", "a4_combo_knife_melee_b", "a4_combo_knife_melee_c" },
        kick = "a4_melee_kick_unarmed",
        block = "a4_melee_block_melee_upper",
        parry = "a4_melee_parry_melee_upper",
        finisherKnife = "a4_finisher_downed_melee_knife",
        finisherClub = "a4_finisher_downed_melee_overhead",
        finisherHandgun = "a4_finisher_downed_handgun",
        kneelEnter = "a4_surrender_kneel_unarmed_enter",
        kneelIdle = "a4_surrender_kneel_unarmed_idle",
        kneelExit = "a4_surrender_kneel_unarmed_exit",
        handsIdle = "a4_hands_up_idle_unarmed",
        handsWalk = "a4_hands_up_walk_unarmed",
        dragCarrier = "a4_drag_wounded_ally_unarmed",
        dragVictim = "a4_drag_wounded_ally_victim",
        carryCarrier = "a4_carry_ally_unarmed",
        carryVictim = "a4_carry_ally_victim",
        bandage = "a4_bandage_self_cover_unarmed_baked",
        grenade = "a4_throw_grenade_unarmed_baked",
        stackLeft = "a4_stack_breach_door_rifle_idleleft",
        stackRight = "a4_stack_breach_door_rifle_idleright",
        stackKick = "a4_stack_breach_door_rifle_kick",
        stackPie = "a4_stack_breach_door_rifle_pie",
    },
    reaction = {
        a4_combo_bat_melee_a = "HeadLeft", a4_combo_bat_melee_b = "HeadTop", a4_combo_bat_melee_c = "Uppercut",
        a4_combo_knife_melee_a = "Uppercut", a4_combo_knife_melee_b = "HeadRight", a4_combo_knife_melee_c = "Uppercut",
        a4_melee_kick_unarmed = "Uppercut",
    },
    letters = { "a", "b", "c" },
    states = setmetatable({}, { __mode = "k" }),
    adapters = {},
    metrics = { combo = 0, kick = 0, block = 0, finisher = 0, surrender = 0, handsUp = 0, drag = 0, carry = 0,
        bandage = 0, stack = 0, vault = 0, undelivered = 0, applyFailed = 0, dry = 0, released = 0, refusedBusy = 0 },
}
ProjectALife.TactPlay = Play

function Play.nowMs()
    if type(Play.adapters.nowMs) == "function" then return tonumber(Play.adapters.nowMs()) or 0 end
    if type(getTimestampMs) == "function" then return tonumber(getTimestampMs()) or 0 end
    return 0
end

function Play.live(row)
    local experiments = ProjectALife.Experiments
    if experiments == nil or experiments.enabled(row) ~= true then return false end
    local vars = ProjectALife.AnimVars
    return vars ~= nil and vars.on() == true
end

function Play.dryOnly(row)
    if Play.live(row) then return false end
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("anim4_dry") == true
end

function Play.mode(row)
    if Play.live(row) then return "live" end
    if Play.dryOnly(row) then return "dry" end
    return nil
end

function Play.note(tag)
    Play.metrics.dry = Play.metrics.dry + 1
    local drivers = ProjectALife.AnimDrivers
    if drivers ~= nil and type(drivers.note) == "function" then drivers.note("tactplay", tag) end
end

function Play.delivered(id, mode)
    local manifest = ProjectALife.AnimManifest
    if manifest == nil or id == nil then return false end
    local row = manifest.row(id)
    if row == nil or row.twin == true then
        Play.metrics.undelivered = Play.metrics.undelivered + 1
        return false
    end
    if mode == "dry" then return true end
    if manifest.usable(id) ~= true or ProjectALife.Animations.presetOf(id) == nil then
        Play.metrics.undelivered = Play.metrics.undelivered + 1
        return false
    end
    return true
end

function Play.dataOf(shell)
    local data
    pcall(function() data = shell:getModData() end)
    return type(data) == "table" and data or nil
end

function Play.classOf(shell)
    return ProjectALife.TalkAnim.classOf(Play.dataOf(shell))
end

function Play.state(shell)
    local st = Play.states[shell]
    if st == nil then
        st = { combo = 0, comboAt = -1e9, comboTarget = nil, blockAt = -1e9, blocks = 0, finisherAt = -1e9,
            yield = nil, stack = nil, stackAt = -1e9 }
        Play.states[shell] = st
    end
    return st
end

function Play.free(shell)
    local animations = ProjectALife.Animations
    return animations.current[shell] == nil and animations.active[shell] == nil
end

function Play.apply(shell, id)
    local ok, applied = pcall(ProjectALife.Animations.apply, shell, id)
    if ok and applied == true then return true end
    Play.metrics.applyFailed = Play.metrics.applyFailed + 1
    return false
end

function Play.comboFamily(class)
    if class == "knife" then return Play.ids.knifeCombo end
    if class == "oneHanded" or class == "twoHanded" then return Play.ids.batCombo end
    return nil
end

function Play.melee(shell, target, weapon, preset, reaction, class, distance)
    local mode = Play.mode("anim4_tact")
    if mode == nil or shell == nil then return preset, reaction end
    local now = Play.nowMs()
    local st = Play.state(shell)
    local pick, tag
    if class == "unarmed" then
        local d = tonumber(distance)
        if d ~= nil and d >= Play.settings.kickMin and d <= Play.settings.kickMax and type(ZombRand) == "function"
                and ZombRand(100) < Play.settings.kickShare and Play.delivered(Play.ids.kick, mode) then
            pick, tag = Play.ids.kick, "kick"
        end
    else
        local family = Play.comboFamily(class)
        if family ~= nil then
            local n = 1
            if st.comboTarget == target and now - st.comboAt <= Play.settings.comboMs then n = st.combo % 3 + 1 end
            local id = family[n]
            if Play.delivered(id, mode) then
                pick, tag = id, "combo:" .. Play.letters[n]
                if mode == "live" then st.combo, st.comboAt, st.comboTarget = n, now, target end
            end
        end
    end
    if pick == nil then return preset, reaction end
    if mode == "dry" then
        Play.note(tag)
        return preset, reaction
    end
    if tag == "kick" then Play.metrics.kick = Play.metrics.kick + 1 else Play.metrics.combo = Play.metrics.combo + 1 end
    return pick, Play.reaction[pick] or reaction
end

function Play.block(shell, attacker)
    local mode = Play.mode("anim4_tact")
    if mode == nil or shell == nil then return false end
    local data = Play.dataOf(shell)
    if data == nil or data.ProjectALifeUID == nil or Play.classOf(shell) ~= "melee" then return false end
    local st = Play.state(shell)
    local now = Play.nowMs()
    if now - st.blockAt < Play.settings.blockGapMs then return false end
    local id = st.blocks % 2 == 0 and Play.ids.block or Play.ids.parry
    if not Play.delivered(id, mode) then return false end
    if mode == "dry" then
        st.blockAt = now
        Play.note("block")
        return false
    end
    if not Play.free(shell) then
        Play.metrics.refusedBusy = Play.metrics.refusedBusy + 1
        return false
    end
    if not Play.apply(shell, id) then return false end
    st.blockAt, st.blocks = now, st.blocks + 1
    Play.metrics.block = Play.metrics.block + 1
    return true
end

function Play.finisher(shell, target, class, floorPreset)
    local mode = Play.mode("anim4_tact")
    if mode == nil or shell == nil then return floorPreset end
    local id
    if class == "knife" then id = Play.ids.finisherKnife
    elseif class == "oneHanded" or class == "twoHanded" then id = Play.ids.finisherClub end
    if id == nil or floorPreset == "combat_stomp" or not Play.delivered(id, mode) then return floorPreset end
    if mode == "dry" then
        Play.note("finisher:" .. class)
        return floorPreset
    end
    Play.metrics.finisher = Play.metrics.finisher + 1
    return id
end

function Play.finisherShot(shell, target, downPreset)
    local mode = Play.mode("anim4_tact")
    if mode == nil or shell == nil or downPreset == nil then return downPreset end
    if Play.classOf(shell) ~= "handgun" then return downPreset end
    local id = Play.ids.finisherHandgun
    if not Play.delivered(id, mode) then return downPreset end
    if mode == "dry" then
        Play.note("finisher:handgun")
        return downPreset
    end
    local st = Play.state(shell)
    local now = Play.nowMs()
    if now - st.finisherAt < Play.settings.finisherGapMs then return downPreset end
    st.finisherAt = now
    Play.metrics.finisher = Play.metrics.finisher + 1
    return id
end

function Play.surrender(shell)
    local mode = Play.mode("anim4_tact")
    if mode == nil or shell == nil then return false end
    local data = Play.dataOf(shell)
    if data == nil then return false end
    local class = Play.classOf(shell)
    if class ~= "none" and class ~= "holstered" then return false end
    local moving = false
    pcall(function() moving = shell:isMoving() == true end)
    if data.ProjectALifePathActive == true then moving = true end
    local ids = Play.ids
    local want, yield
    if moving then
        want, yield = ids.handsWalk, "walk"
    elseif Play.delivered(ids.kneelEnter, mode) and Play.delivered(ids.kneelIdle, mode) then
        want, yield = ids.kneelEnter, "kneel"
    else
        want, yield = ids.handsIdle, "kneel"
    end
    if not Play.delivered(want, mode) then return false end
    if mode == "dry" then
        Play.note("surrender:" .. yield)
        return false
    end
    local st = Play.state(shell)
    local current = ProjectALife.Animations.current[shell]
    if st.yield == yield and current ~= nil and string.sub(current, 1, 3) == "a4_" then return true end
    if not Play.apply(shell, want) then return false end
    st.yield = yield
    if want == ids.kneelEnter then ProjectALife.Animations.fallback[shell] = ids.kneelIdle end
    ProjectALife.AnimVars.set(shell, "ALifeYield", yield)
    if yield == "walk" then
        Play.metrics.handsUp = Play.metrics.handsUp + 1
    else
        Play.metrics.surrender = Play.metrics.surrender + 1
    end
    return true
end

function Play.surrenderEnd(shell)
    local st = Play.states[shell]
    if st == nil or st.yield == nil then return false end
    st.yield = nil
    if Play.mode("anim4_tact") ~= "live" then return false end
    local animations = ProjectALife.Animations
    local current = animations.current[shell]
    ProjectALife.AnimVars.clear(shell, { "ALifeYield" })
    if current == Play.ids.kneelIdle and Play.delivered(Play.ids.kneelExit, "live") then
        animations.clear(shell)
        if Play.apply(shell, Play.ids.kneelExit) then
            Play.metrics.released = Play.metrics.released + 1
            return true
        end
    elseif current ~= nil and string.sub(current, 1, 3) == "a4_" then
        animations.clear(shell)
        Play.metrics.released = Play.metrics.released + 1
        return true
    end
    return false
end

function Play.pairHash(carrier)
    local data = Play.dataOf(carrier)
    local uid = data ~= nil and data.ProjectALifeUID or nil
    local style = ProjectALife.AnimStyle
    if type(uid) ~= "string" or style == nil or type(style.seedOf) ~= "function" then return 0 end
    return style.seedOf(uid)
end

function Play.pair(carrier, body)
    local mode = Play.mode("anim4_tact")
    if mode == nil or carrier == nil or body == nil then return false end
    local class = Play.classOf(carrier)
    if class ~= "none" and class ~= "holstered" then return false end
    local ids = Play.ids
    local carry = Play.pairHash(carrier) % 100 < Play.settings.carryShare
        and Play.delivered(ids.carryCarrier, mode) and Play.delivered(ids.carryVictim, mode)
    local first, second = ids.dragCarrier, ids.dragVictim
    if carry then first, second = ids.carryCarrier, ids.carryVictim end
    if not (Play.delivered(first, mode) and Play.delivered(second, mode)) then return false end
    if mode == "dry" then
        Play.note(carry and "carry" or "drag")
        return false
    end
    local animations = ProjectALife.Animations
    local okBody = Play.apply(body, second)
    local okCarrier = okBody and Play.apply(carrier, first)
    if not (okBody and okCarrier) then
        if okBody then animations.clear(body) end
        return false
    end
    if carry then Play.metrics.carry = Play.metrics.carry + 1 else Play.metrics.drag = Play.metrics.drag + 1 end
    return true
end

function Play.heal(shell, pose, ms)
    local mode = Play.mode("anim4_tact")
    if mode == nil or shell == nil then return pose end
    local combat = ProjectALife.Combat
    if combat == nil or type(combat.atCover) ~= "function" or combat.atCover(shell) ~= true then return pose end
    local id = Play.ids.bandage
    if not Play.delivered(id, mode) then return pose end
    if mode == "dry" then
        Play.note("bandage")
        return pose
    end
    Play.metrics.bandage = Play.metrics.bandage + 1
    Play.state(shell).healUntil = Play.nowMs() + (tonumber(ms) or Play.settings.healMs)
    return id
end

function Play.stackSide(slot)
    return type(slot) == "table" and slot.wall == -1 and "left" or "right"
end

function Play.stack(shell, slot, phase)
    local mode = Play.mode("anim4_tact")
    if mode == nil or shell == nil or Play.classOf(shell) ~= "rifle" then return false end
    local ids = Play.ids
    local id
    if phase == "kick" then id = ids.stackKick
    elseif phase == "pie" then id = ids.stackPie
    else id = Play.stackSide(slot) == "left" and ids.stackLeft or ids.stackRight end
    if not Play.delivered(id, mode) then return false end
    if mode == "dry" then
        Play.note("stack:" .. tostring(phase) .. ":" .. Play.stackSide(slot))
        return false
    end
    local st = Play.state(shell)
    local now = Play.nowMs()
    local current = ProjectALife.Animations.current[shell]
    if phase == "hold" then
        local data = Play.dataOf(shell)
        local moving = false
        pcall(function() moving = shell:isMoving() == true end)
        if moving or (data ~= nil and data.ProjectALifePathActive == true) then
            Play.stackEnd(shell)
            return false
        end
        st.stackAt = now
        if current == id then return true end
        if current ~= nil and current ~= ids.stackLeft and current ~= ids.stackRight then return false end
    end
    if not Play.apply(shell, id) then return false end
    if phase == "hold" then st.stack = id end
    Play.metrics.stack = Play.metrics.stack + 1
    return true
end

function Play.stackEnd(shell)
    local st = Play.states[shell]
    if st == nil or st.stack == nil then return false end
    local ids = Play.ids
    local current = ProjectALife.Animations.current[shell]
    st.stack = nil
    if current == ids.stackLeft or current == ids.stackRight then
        ProjectALife.Animations.clear(shell)
        return true
    end
    return false
end

function Play.vault(shell, kind, low)
    local mode = Play.mode("anim4_trav")
    if mode == nil or shell == nil then return false end
    if kind ~= "fence" or low ~= true then return false end
    if mode == "dry" then
        Play.note("vault:low:" .. Play.classOf(shell))
        return false
    end
    ProjectALife.AnimVars.set(shell, "ALifeVault", "low")
    Play.metrics.vault = Play.metrics.vault + 1
    return true
end

function Play.adopt(shell, kind)
    local mode = Play.mode("anim4_trav")
    if mode == nil or shell == nil then return false end
    if kind ~= "fence" and kind ~= "window" then return false end
    if kind == "window" then
        if mode == "dry" then Play.note("window:" .. Play.classOf(shell)) end
        return false
    end
    local traversal = ProjectALife.ObstacleTraversal
    local lof = ProjectALife.LineOfFire
    local low = false
    if traversal ~= nil and lof ~= nil and type(traversal.nativeLanding) == "function" then
        local landing, from = traversal.nativeLanding(shell)
        if landing ~= nil and from ~= nil then
            local ok, hop = pcall(lof.hoppableEdge, from, landing)
            low = ok and hop == true
        end
    end
    if not low and mode == "dry" then Play.note("fence:" .. Play.classOf(shell)) end
    return Play.vault(shell, kind, low)
end

function Play.vaultEnd(shell)
    local vars = ProjectALife.AnimVars
    if shell == nil or vars == nil or vars.get(shell, "ALifeVault") == nil then return false end
    vars.clear(shell, { "ALifeVault" })
    return true
end

function Play.landed(shell)
    if shell == nil or Play.mode("anim4_trav") ~= "live" then return false end
    if Play.classOf(shell) ~= "rifle" then return false end
    return ProjectALife.AnimVars.set(shell, "ALifeLand", "roll")
end

function Play.step(shell, data, st0, ctx, now)
    local st = Play.states[shell]
    if st == nil then return end
    if st.healUntil ~= nil and now >= st.healUntil then
        st.healUntil = nil
        if ProjectALife.Animations.current[shell] == Play.ids.bandage then ProjectALife.Animations.clear(shell) end
    end
    if st.stack == nil then return end
    if now - st.stackAt <= Play.settings.stackStaleMs then return end
    if ctx ~= nil and ctx.dry == true and Play.mode("anim4_tact") ~= "live" then
        st.stack = nil
        return
    end
    Play.stackEnd(shell)
end

function Play.qaLine()
    local m = Play.metrics
    return "[ALIFE-QA] TactPlay: combo=" .. m.combo .. " kick=" .. m.kick .. " block=" .. m.block
        .. " finisher=" .. m.finisher .. " surrender=" .. m.surrender .. " handsUp=" .. m.handsUp
        .. " drag=" .. m.drag .. " carry=" .. m.carry .. " bandage=" .. m.bandage .. " stack=" .. m.stack
        .. " vault=" .. m.vault .. " undelivered=" .. m.undelivered .. " failed=" .. m.applyFailed
        .. " busy=" .. m.refusedBusy .. " released=" .. m.released .. " dry=" .. m.dry
end

function Play.install()
    if Play.installed == true then return false end
    Play.installed = true
    local animations = ProjectALife.Animations
    local ids = Play.ids
    if animations ~= nil and type(animations.chains) == "table" then
        local manifest = ProjectALife.AnimManifest
        if manifest.delivered(ids.kneelEnter) and manifest.delivered(ids.kneelIdle) then
            animations.chains[ids.kneelIdle] = false
        end
    end
    return true
end

Play.install()

return Play
