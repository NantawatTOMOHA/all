require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Shells/ALifeAnimations"
require "ProjectALife/Anim/ALifeAnimVars"
require "ProjectALife/Anim/ALifeAnimStyle"
require "ProjectALife/Anim/ALifeAnimManifest"

ProjectALife = ProjectALife or {}

local Hurt = {
    settings = { woundWindowMs = 1500, gutPercent = 40, nearMissCooldownMs = 2500, dropArmScale = 0.7,
        dropAtFraction = 0.4 },
    adapters = {},
    ids = { hit = {}, stagger = {}, arm = {}, leg = {}, nearmiss = {} },
    meta = {},
    owned = {},
    cool = setmetatable({}, { __mode = "k" }),
    drops = setmetatable({}, { __mode = "k" }),
    dirs = { "front", "back", "left", "right" },
    away = { front = "Back", back = "Forward", left = "Right", right = "Left" },
    towards = { front = "Front", back = "Back", left = "Left", right = "Right" },
    prefixes = { unarmed = "Unarmed", rifle = "Rifle", handgun = "Handgun" },
    installed = false,
    metrics = { reacts = 0, played = 0, dry = 0, fallbacks = 0, reentry = 0, applyFailed = 0, staggers = 0,
        nearPlayed = 0, nearCooldown = 0, nearCover = 0, nearMoving = 0, nearBusy = 0, nearClass = 0,
        dropCues = 0, dropped = 0, missing = 0, lastFallback = "-" },
}
ProjectALife.HurtAnim = Hurt

function Hurt.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("anim4_hurt") == true
end

function Hurt.dry()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("anim4_dry") == true
end

function Hurt.nowMs()
    if type(getTimestampMs) == "function" then return tonumber(getTimestampMs()) or 0 end
    return 0
end

function Hurt.subset(row, prefix, head)
    local list = {}
    local cut = #prefix
    for index = 1, #row.variants do
        local name = row.variants[index]
        if string.sub(name, 1, cut) == prefix and string.sub(name, cut + 1, cut + #head) == head then
            list[#list + 1] = { bumpType = name }
        end
    end
    return list
end

function Hurt.register(id, mid, variants, flags)
    local manifest = ProjectALife.AnimManifest
    local row = manifest.row(mid)
    if row == nil or #variants == 0 then
        Hurt.metrics.missing = Hurt.metrics.missing + 1
        return nil
    end
    local animations = ProjectALife.Animations
    local ok = animations.registerPreset({ id = id, bumpType = variants[1].bumpType, hidden = true,
        combat = row.combat == true, gate = manifest.gate, styled = true, timeoutMs = row.timeoutMs,
        variants = variants })
    if not ok then
        Hurt.metrics.missing = Hurt.metrics.missing + 1
        return nil
    end
    Hurt.meta[id] = { mid = mid }
    Hurt.owned[id] = true
    if not (flags ~= nil and flags.chain == true) then animations.reactions[id] = true end
    return id
end

function Hurt.install()
    if Hurt.installed == true then return false end
    Hurt.installed = true
    local manifest = ProjectALife.AnimManifest
    local classMid = { unarmed = "a4_", rifle = "a4_rifle", handgun = "a4_handgun" }
    for cls, mid in pairs(classMid) do
        local row = manifest.row(mid)
        Hurt.ids.hit[cls] = {}
        if row ~= nil then
            local prefix = "ALifeReactHitDir" .. Hurt.prefixes[cls]
            for _, dir in ipairs(Hurt.dirs) do
                local id = "a4h_hit_" .. cls .. "_" .. dir
                Hurt.ids.hit[cls][dir] = Hurt.register(id, mid, Hurt.subset(row, prefix, Hurt.towards[dir]))
            end
        end
    end
    local head = manifest.row("a4_head")
    if head ~= nil then
        local list = {}
        for index = 1, #head.variants do list[index] = { bumpType = head.variants[index] } end
        Hurt.ids.head = Hurt.register("a4h_head", "a4_head", list)
    end
    local arm = manifest.row("a4_arm_handgun")
    local leg = manifest.row("a4_leghit")
    for _, side in ipairs({ "l", "r" }) do
        local word = side == "l" and "Left" or "Right"
        if arm ~= nil then
            Hurt.ids.arm[side] = Hurt.register("a4h_arm_" .. side, "a4_arm_handgun",
                Hurt.subset(arm, "ALifeReactArmHitHandgun", word))
        end
        if leg ~= nil then
            Hurt.ids.leg[side] = Hurt.register("a4h_leg_" .. side, "a4_leghit",
                Hurt.subset(leg, "ALifeReactLegHitUnarmed", word))
        end
    end
    local stagger = manifest.row("a4_stagger")
    if stagger ~= nil then
        for _, dir in ipairs(Hurt.dirs) do
            Hurt.ids.stagger[dir] = Hurt.register("a4h_stagger_" .. dir, "a4_stagger",
                Hurt.subset(stagger, "ALifeReactStaggerDirUnarmed", Hurt.away[dir]))
        end
    end
    local enter, hold, leave = manifest.row("a4_gut_enter"), manifest.row("a4_gut_hold"), manifest.row("a4_gut_exit")
    if enter ~= nil and hold ~= nil and leave ~= nil then
        local function whole(row)
            local list = {}
            for index = 1, #row.variants do list[index] = { bumpType = row.variants[index] } end
            return list
        end
        Hurt.ids.gut = {
            enter = Hurt.register("a4h_gut_enter", "a4_gut_enter", whole(enter)),
            hold = Hurt.register("a4h_gut_hold", "a4_gut_hold", whole(hold), { chain = true }),
            leave = Hurt.register("a4h_gut_exit", "a4_gut_exit", whole(leave), { chain = true }),
        }
        local ids = Hurt.ids.gut
        if ids.enter ~= nil and ids.hold ~= nil and ids.leave ~= nil then
            ProjectALife.Animations.chains[ids.hold] = ids.leave
            ProjectALife.Animations.chains[ids.leave] = false
        else
            Hurt.ids.gut = nil
        end
    end
    for _, cls in ipairs({ "handgun", "rifle" }) do
        local mid = "a4_nearmiss_" .. cls
        local row = manifest.row(mid)
        if row ~= nil then
            local list = {}
            for index = 1, #row.variants do list[index] = { bumpType = row.variants[index] } end
            Hurt.ids.nearmiss[cls] = Hurt.register("a4h_nm_" .. cls, mid, list)
        end
    end
    return true
end

function Hurt.eligible(id, dry)
    local meta = Hurt.meta[id]
    if meta == nil then return false end
    local manifest = ProjectALife.AnimManifest
    local row = manifest.row(meta.mid)
    if row == nil or row.twin == true then return false end
    if dry == true then return true end
    if not Hurt.on() then return false end
    if row.mask == true or row.root == true then
        if not (manifest.on("anim4_mask") and manifest.on("anim4_core")) then return false end
    end
    return true
end

function Hurt.dataOf(shell)
    local data
    pcall(function() data = shell:getModData() end)
    return type(data) == "table" and data or nil
end

function Hurt.classOf(data)
    if data == nil then return nil end
    if data.ProjectALifeWeaponHeld ~= true then return "unarmed" end
    local class = ProjectALife.Animations.weaponClassOf(data)
    if class == "rifle" or class == "handgun" then return class end
    return nil
end

function Hurt.positionOf(body)
    local x, y
    pcall(function()
        x, y = body:getX(), body:getY()
    end)
    return tonumber(x), tonumber(y)
end

function Hurt.sector(shell, ctx)
    if ctx.dir ~= nil then return ctx.dir end
    local ax, ay = tonumber(ctx.ax), tonumber(ctx.ay)
    if (ax == nil or ay == nil) and ctx.attacker ~= nil then ax, ay = Hurt.positionOf(ctx.attacker) end
    if ax == nil or ay == nil then return nil end
    local x, y = Hurt.positionOf(shell)
    if x == nil or y == nil then return nil end
    local fx, fy
    pcall(function()
        local forward = shell:getForwardDirection()
        fx, fy = forward:getX(), forward:getY()
    end)
    fx, fy = tonumber(fx), tonumber(fy)
    if fx == nil or fy == nil then return nil end
    local vx, vy = ax - x, ay - y
    if vx * vx + vy * vy < 0.0025 then return nil end
    local dot = fx * vx + fy * vy
    local cross = fx * vy - fy * vx
    local span = cross < 0 and -cross or cross
    if dot >= span then return "front" end
    if -dot >= span then return "back" end
    if cross > 0 then return "right" end
    return "left"
end

function Hurt.partOf(data, now)
    local part = data.ProjectALifeLastWoundPart
    local at = tonumber(data.ProjectALifeLastWoundAtMs)
    if type(part) ~= "string" or at == nil then return nil end
    local age = now - at
    if age < 0 or age > Hurt.settings.woundWindowMs then return nil end
    if part == "head" then return "head" end
    if part == "torso" then
        local uid = data.ProjectALifeUID
        local seed = ProjectALife.AnimStyle.seedOf(type(uid) == "string" and uid or "")
        if (seed + at) % 100 < Hurt.settings.gutPercent then return "gut" end
        return "chest"
    end
    local kind, side = string.sub(part, 1, 3), string.sub(part, -1)
    if (kind == "arm" or kind == "leg") and (side == "l" or side == "r") then return kind, side end
    return nil
end

function Hurt.pickId(shell, ctx, now, dry)
    local data = Hurt.dataOf(shell)
    local cls = Hurt.classOf(data)
    if cls == nil then return nil, nil, nil, nil, "class" end
    local dir = Hurt.sector(shell, ctx)
    if dir == nil then return nil, nil, nil, nil, "direction" end
    local part, side = Hurt.partOf(data, now)
    local ids = Hurt.ids
    local pick
    if ctx.stagger == true and cls == "unarmed" then pick = ids.stagger[dir] end
    if pick == nil or not Hurt.eligible(pick, dry) then
        pick = nil
        if part == "head" and cls == "unarmed" then pick = ids.head end
        if part == "arm" and cls == "handgun" then pick = ids.arm[side] end
        if part == "leg" and cls == "unarmed" then pick = ids.leg[side] end
        if part == "gut" and cls == "unarmed" and ids.gut ~= nil then pick = ids.gut.enter end
    end
    if pick == nil or not Hurt.eligible(pick, dry) then pick = ids.hit[cls][dir] end
    if pick == nil or not Hurt.eligible(pick, dry) then return nil, dir, part, side, "undelivered" end
    return pick, dir, part, side, nil, data, cls
end

function Hurt.writeVars(shell, dir, part, side)
    local vars = ProjectALife.AnimVars
    vars.set(shell, "ALifeHitDir", dir)
    vars.set(shell, "ALifeHitPart", part or "chest")
    if side ~= nil then vars.set(shell, "ALifeHitSide", side) end
end

function Hurt.note(tag)
    local drivers = ProjectALife.AnimDrivers
    if drivers ~= nil and type(drivers.note) == "function" then drivers.note("hurt", tag) end
end

function Hurt.react(shell, ctx)
    if shell == nil or type(ctx) ~= "table" then return false end
    -- A seated NPC keeps its seat pose: report the hit as handled so no standing reaction plays.
    local seats = ProjectALife.DrivingSeats
    if seats ~= nil and type(seats.vehicle) == "function" then
        local ok, car = pcall(seats.vehicle, shell)
        if ok and car then return true end
    end
    local dry = Hurt.dry()
    if not dry and not Hurt.on() then return false end
    local metrics = Hurt.metrics
    metrics.reacts = metrics.reacts + 1
    local now = Hurt.nowMs()
    local id, dir, part, side, why, data, cls = Hurt.pickId(shell, ctx, now, dry)
    if id == nil then
        metrics.fallbacks = metrics.fallbacks + 1
        metrics.lastFallback = tostring(why)
        return false
    end
    local animations = ProjectALife.Animations
    if dry then
        metrics.dry = metrics.dry + 1
        Hurt.writeVars(shell, dir, part, side)
        Hurt.note(id)
        return false
    end
    local current = animations.current[shell]
    if current ~= nil and Hurt.owned[current] == true and animations.active[shell] ~= nil then
        metrics.reentry = metrics.reentry + 1
        return true
    end
    Hurt.writeVars(shell, dir, part, side)
    local ok, applied = pcall(animations.apply, shell, id)
    if not (ok and applied == true) then
        metrics.applyFailed = metrics.applyFailed + 1
        return false
    end
    metrics.played = metrics.played + 1
    if ctx.stagger == true and cls == "unarmed" then metrics.staggers = metrics.staggers + 1 end
    local gut = Hurt.ids.gut
    if gut ~= nil and id == gut.enter then animations.fallback[shell] = gut.hold end
    if part == "arm" and side == "r" then Hurt.dropCue(shell, data, id, now) end
    return true
end

function Hurt.dropCue(shell, data, id, now)
    local scale = tonumber(data.ProjectALifeArmAimScale)
    if scale == nil or scale >= Hurt.settings.dropArmScale then return false end
    local meta = Hurt.meta[id]
    local clip = ProjectALife.AnimManifest.clipMs(meta ~= nil and meta.mid or "")
    if clip == nil then return false end
    Hurt.drops[shell] = { at = now + math.floor(clip * Hurt.settings.dropAtFraction), id = id }
    return true
end

function Hurt.step(shell, data, st, ctx, now)
    local due = Hurt.drops[shell]
    if due == nil or now < due.at then return false end
    Hurt.drops[shell] = nil
    if ProjectALife.Animations.current[shell] ~= due.id then return false end
    local drop = Hurt.adapters.dropWeapon
    if type(drop) == "function" then
        local ok = pcall(drop, shell)
        if ok then Hurt.metrics.dropped = Hurt.metrics.dropped + 1 end
        return ok
    end
    Hurt.metrics.dropCues = Hurt.metrics.dropCues + 1
    return false
end

function Hurt.inCover(shell)
    local animations = ProjectALife.Animations
    local current = animations.current[shell]
    if type(current) == "string" and string.find(current, "cover", 1, true) ~= nil then return true end
    local vars = ProjectALife.AnimVars
    local value = vars.get(shell, "ALifeCover")
    return value ~= nil and value ~= ""
end

function Hurt.nearMiss(shell, round, candidate, now)
    if shell == nil then return false end
    local dry = Hurt.dry()
    if not dry and not Hurt.on() then return false end
    local metrics = Hurt.metrics
    now = tonumber(now) or Hurt.nowMs()
    local data = Hurt.dataOf(shell)
    local cls = Hurt.classOf(data)
    if cls ~= "rifle" and cls ~= "handgun" then
        metrics.nearClass = metrics.nearClass + 1
        return false
    end
    local last = Hurt.cool[shell]
    if last ~= nil and now - last < Hurt.settings.nearMissCooldownMs then
        metrics.nearCooldown = metrics.nearCooldown + 1
        return false
    end
    if Hurt.inCover(shell) then
        metrics.nearCover = metrics.nearCover + 1
        return false
    end
    local moving = false
    pcall(function() moving = shell:isMoving() == true end)
    if moving then
        metrics.nearMoving = metrics.nearMoving + 1
        return false
    end
    local animations = ProjectALife.Animations
    local current = animations.current[shell]
    if current ~= nil then
        local preset = animations.presetOf(current)
        if not (preset ~= nil and preset.combat == true and preset.held == true) then
            metrics.nearBusy = metrics.nearBusy + 1
            return false
        end
    end
    local id = Hurt.ids.nearmiss[cls]
    if id == nil or not Hurt.eligible(id, dry) then return false end
    Hurt.cool[shell] = now
    if dry then
        metrics.dry = metrics.dry + 1
        Hurt.note(id)
        return false
    end
    local saved = animations.fallback[shell]
    local ok, applied = pcall(animations.apply, shell, id)
    if saved ~= nil and animations.fallback[shell] == nil then animations.fallback[shell] = saved end
    if not (ok and applied == true) then
        metrics.applyFailed = metrics.applyFailed + 1
        return false
    end
    metrics.nearPlayed = metrics.nearPlayed + 1
    return true
end

function Hurt.qaLine()
    local m = Hurt.metrics
    return "[ALIFE-QA] HurtAnim: reacts=" .. m.reacts .. " played=" .. m.played .. " dry=" .. m.dry
        .. " fallbacks=" .. m.fallbacks .. " reentry=" .. m.reentry .. " near=" .. m.nearPlayed
        .. " nearCooldown=" .. m.nearCooldown .. " nearCover=" .. m.nearCover .. " dropCues=" .. m.dropCues
        .. " missing=" .. m.missing .. " lastFallback=" .. tostring(m.lastFallback)
end

Hurt.install()

return Hurt
