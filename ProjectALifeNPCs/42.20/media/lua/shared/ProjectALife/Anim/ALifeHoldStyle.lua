require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Shells/ALifeAnimations"
require "ProjectALife/Anim/ALifeAnimVars"
require "ProjectALife/Anim/ALifeAnimStyle"
require "ProjectALife/Anim/ALifeAnimManifest"
require "ProjectALife/Records/ALifeHoldStyleData"

ProjectALife = ProjectALife or {}

local Hold = {
    data = ProjectALife.HoldStyleData,
    settings = ProjectALife.HoldStyleData.settings,
    states = setmetatable({}, { __mode = "k" }),
    adapters = {},
    installed = false,
    metrics = { picked = 0, remapped = 0, fallback = 0, dry = 0, shots = 0, lastTag = "-" },
}
ProjectALife.HoldStyle = Hold

function Hold.on(row)
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled(row) == true
end

function Hold.dryOn()
    return Hold.on("anim4_dry")
end

function Hold.nowMs()
    if type(Hold.adapters.nowMs) == "function" then return tonumber(Hold.adapters.nowMs()) or 0 end
    if type(getTimestampMs) == "function" then return tonumber(getTimestampMs()) or 0 end
    return 0
end

function Hold.note(tag)
    Hold.metrics.dry = Hold.metrics.dry + 1
    Hold.metrics.lastTag = tag
    local drivers = ProjectALife.AnimDrivers
    if drivers ~= nil and type(drivers.note) == "function" then drivers.note("hold", tag) end
end

function Hold.dataOf(shell)
    local data
    pcall(function() data = shell:getModData() end)
    return type(data) == "table" and data or nil
end

function Hold.classOf(data)
    if type(data) ~= "table" or data.ProjectALifeWeaponHeld ~= true then return nil end
    local class = ProjectALife.Animations.weaponClassOf(data)
    if class == "rifle" or class == "handgun" then return class end
    return nil
end

function Hold.state(shell)
    local st = Hold.states[shell]
    if st == nil then
        st = { shots = 0, transAt = -100000, fidgetAt = nil, lastFidget = nil, highUntil = nil, shown = nil }
        Hold.states[shell] = st
    end
    return st
end

function Hold.groupOf(uid, now)
    if type(Hold.adapters.group) == "function" then return Hold.adapters.group(uid) end
    local driver = ProjectALife.StanceDriver
    if driver == nil or type(driver.groupFor) ~= "function" then return "default" end
    local ok = pcall(driver.groupFor, uid, now)
    local held = ok and type(driver.classes) == "table" and driver.classes[uid] or nil
    local group = type(held) == "table" and held.lowGroup or nil
    if type(group) ~= "string" or Hold.data.weights[group] == nil then return "default" end
    return group
end

function Hold.pick(uid, class, group)
    local byGroup = Hold.data.weights[group] or Hold.data.weights.default
    local list = byGroup[class]
    if list == nil then return nil end
    local style = ProjectALife.AnimStyle
    local seed = style.seedOf(tostring(uid or "") .. ":" .. class)
    local total = 0
    for index = 1, #list do total = total + list[index][2] end
    if total <= 0 then return nil end
    local roll = seed % total
    for index = 1, #list do
        roll = roll - list[index][2]
        if roll < 0 then
            local name = list[index][1]
            if Hold.data.styles[name] == true then return name end
            return nil
        end
    end
    return nil
end

function Hold.styleOf(shell, data)
    local st = Hold.states[shell]
    if st ~= nil and st.shown ~= nil then return st.shown end
    data = data or Hold.dataOf(shell)
    local value = data ~= nil and data.ProjectALifeHoldStyle or nil
    if type(value) == "string" and Hold.data.styles[value] == true then return value end
    return nil
end

function Hold.highNow(shell, data, now)
    local st = Hold.states[shell]
    if st ~= nil and st.highUntil ~= nil and now < st.highUntil then return true end
    return data ~= nil and now < (tonumber(data.ProjectALifeCqbPoseUntilMs) or 0)
end

function Hold.index(shell)
    local style = ProjectALife.AnimStyle
    if style == nil or not style.stylesOn() then return 1 end
    return style.index(shell)
end

function Hold.word(shell, group)
    local list = Hold.data.words[group]
    return list[Hold.index(shell)] or list[1]
end

function Hold.ok(id, dry)
    local manifest = ProjectALife.AnimManifest
    local row = manifest.row(id)
    if row == nil or row.twin == true then return false end
    if dry == true then return true end
    if row.mask == true and not (manifest.on("anim4_mask") and manifest.on("anim4_core")) then return false end
    return true
end

function Hold.atCover(shell)
    if type(Hold.adapters.atCover) == "function" then return Hold.adapters.atCover(shell) == true end
    local combat = ProjectALife.Combat
    if combat ~= nil and type(combat.atCover) == "function" then
        local ok, value = pcall(combat.atCover, shell)
        if ok and value == true then return true end
    end
    local cover = ProjectALife.CoverAnim
    local st = cover ~= nil and cover.states ~= nil and cover.states[shell] or nil
    return st ~= nil and st.phase ~= nil
end

function Hold.distance(shell)
    if type(Hold.adapters.distance) == "function" then return Hold.adapters.distance(shell) end
    local lean = ProjectALife.CombatLean
    local data = Hold.dataOf(shell)
    if lean == nil or data == nil or type(lean.engagement) ~= "function" then return nil end
    local target = lean.engagement(data.ProjectALifeUID)
    if target == nil or type(target.getX) ~= "function" then return nil end
    local dx, dy = shell:getX() - target:getX(), shell:getY() - target:getY()
    return math.sqrt(dx * dx + dy * dy)
end

function Hold.cqb(distance)
    if distance == nil then return false end
    if distance > Hold.settings.hipTiles then return false end
    local combat = ProjectALife.Combat
    if combat ~= nil and type(combat.cqb) == "function" then
        local ok, value = pcall(combat.cqb, distance)
        return ok and value == true
    end
    return true
end

function Hold.moving(shell)
    if type(shell.isMoving) ~= "function" then return false end
    local ok, value = pcall(shell.isMoving, shell)
    return ok and value == true
end

function Hold.parity(shell)
    return Hold.index(shell) % 2 == 0 and "b" or "a"
end

function Hold.firstOk(list, dry)
    for index = 1, #list do
        local id = list[index]
        if id ~= nil and Hold.ok(id, dry) then return id end
    end
    return nil
end

function Hold.readyId(shell, data, class, style, now)
    local ids = Hold.data.aim[class]
    if Hold.highNow(shell, data, now) then return ids.highready, "ready:highready" end
    if style ~= nil and ids[style] ~= nil then return ids[style], "ready:" .. style end
    return nil
end

function Hold.shotId(shell, data, class, style, dry)
    local ids = Hold.data.shot[class]
    if class == "rifle" then
        local id = style ~= nil and ids[style] or nil
        return id, "shot:" .. tostring(style)
    end
    local group = style ~= nil and ids[style] or nil
    if group == nil then return nil end
    local st = Hold.state(shell)
    local run = Hold.data.shot.run
    local moving = Hold.moving(shell)
    st.shots = st.shots + 1
    local side = st.shots % 2 == 1 and "a" or "b"
    if moving then return Hold.firstOk({ run[side] }, dry) or group[side], "shot:run" end
    local distance = Hold.distance(shell)
    if Hold.cqb(distance) then return Hold.firstOk({ Hold.data.shot.hip }, dry) or group[side], "shot:hip" end
    if distance ~= nil and distance >= Hold.settings.farTiles then return group.far, "shot:far" end
    return group[side], "shot:" .. side
end

function Hold.reloadId(shell, class, style)
    local ids = Hold.data.reload[class]
    if Hold.atCover(shell) then return string.format(ids.cover, Hold.word(shell, "cover")), "reload:cover" end
    if class == "handgun" and style == "relaxed" then return string.format(ids.plain, Hold.word(shell, "loose")), "reload:plain" end
    if class == "handgun" and style == "gangster" then return string.format(ids.sideways, Hold.word(shell, "loose")), "reload:sideways" end
    if style == "lowready" or style == "canted" or style == "highready" then
        return string.format(ids.low, Hold.word(shell, "low")), "reload:low"
    end
    return nil
end

function Hold.drawId(shell, style, dry)
    local draw = Hold.data.draw
    local list = {}
    if Hold.atCover(shell) then
        list[#list + 1] = string.format(draw.cover, Hold.word(shell, "cover"))
    end
    if style == "gangster" then
        list[#list + 1] = string.format(draw.sideways, Hold.word(shell, "loose"))
    elseif style == "relaxed" then
        list[#list + 1] = string.format(draw.waist, Hold.word(shell, "loose"))
    end
    if Hold.moving(shell) then
        list[#list + 1] = string.format(draw.walk, Hold.word(shell, "low"), "walk" .. Hold.parity(shell))
    end
    return Hold.firstOk(list, dry), "draw"
end

function Hold.fireEvent(shell)
    local vars = ProjectALife.AnimVars
    if vars ~= nil then vars.set(shell, "ALifeFiring", true) end
end

function Hold.choose(shell, data, id, entry, now, dry)
    local class = entry.class
    local actual = ProjectALife.Animations.weaponClassOf(data)
    if entry.kind ~= "draw" and actual ~= nil and actual ~= class then return nil end
    if entry.kind == "draw" and actual ~= "handgun" then return nil end
    local style = Hold.styleOf(shell, data)
    if style == "gangster" and entry.kind ~= "draw" and Hold.on("holdfix_gangster_aim") then style = "relaxed" end
    if entry.kind == "ready" then return Hold.readyId(shell, data, class, style, now) end
    if entry.kind == "shot" then return Hold.shotId(shell, data, class, style, dry) end
    if entry.kind == "reload" then return Hold.reloadId(shell, class, style) end
    if entry.kind == "draw" then return Hold.drawId(shell, style, dry) end
    return nil
end

function Hold.remap(shell, id)
    local entry = Hold.data.base[id]
    if entry == nil or shell == nil then return id end
    local row = Hold.data.kindRow[entry.kind]
    local live = Hold.on(row)
    local dry = not live and Hold.dryOn()
    if not live and not dry then return id end
    local data = Hold.dataOf(shell)
    if data == nil or data.ProjectALifeWeaponHeld ~= true then return id end
    local picked, tag = Hold.choose(shell, data, id, entry, Hold.nowMs(), dry)
    if picked == nil then return id end
    if dry then
        Hold.note(tag)
        return id
    end
    if not Hold.ok(picked, false) then
        Hold.metrics.fallback = Hold.metrics.fallback + 1
        return id
    end
    Hold.metrics.remapped = Hold.metrics.remapped + 1
    if entry.kind == "shot" then
        Hold.metrics.shots = Hold.metrics.shots + 1
        Hold.fireEvent(shell)
    end
    return picked
end

function Hold.variantFor(shell, baseId)
    return Hold.remap(shell, baseId)
end

function Hold.transitionId(shell, class, style, raise)
    local ids = Hold.data.trans
    local moving = Hold.moving(shell)
    local side = "walk" .. Hold.parity(shell)
    if class == "handgun" then
        if style ~= "lowready" then return nil end
        local where = moving and side or "stand"
        return string.format(raise and ids.handgun.raise or ids.handgun.lower, where)
    end
    if style == "canted" then
        if raise then return ids.canted.raise end
        if moving then return string.format(ids.canted.lowerMove, Hold.word(shell, "canted"), side) end
        return ids.canted.lower
    end
    if style == "lowready" and not raise then
        return string.format(ids.rifle.lower, Hold.word(shell, "low"), moving and side or "stand")
    end
    return nil
end

function Hold.install()
    if Hold.installed == true then return false end
    Hold.installed = true
    local animations = ProjectALife.Animations
    local draw = Hold.data.draw
    local manifest = ProjectALife.AnimManifest
    local fps = Hold.settings.fps
    local function attach(pattern, frames, words, tails)
        for _, word in ipairs(words) do
            for _, tail in ipairs(tails) do
                local id = tail ~= "" and string.format(pattern, word, tail) or string.format(pattern, word)
                local preset = animations.presetOf(id)
                local row = manifest.row(id)
                if preset ~= nil and row ~= nil and row.timeoutMs ~= nil then
                    preset.weaponAtFraction = math.min(0.95, (frames / fps * 1000) / row.timeoutMs)
                end
            end
        end
    end
    attach(draw.walk, draw.attach.walk, Hold.data.words.low, { "upper", "walka", "walkb" })
    attach(draw.cover, draw.attach.cover, Hold.data.words.cover, { "" })
    attach(draw.waist, draw.attach.waist, Hold.data.words.loose, { "" })
    attach(draw.sideways, draw.attach.sideways, Hold.data.words.loose, { "" })
    for _, tail in ipairs({ "upper", "walka", "walkb" }) do
        local preset = animations.presetOf(string.format(Hold.data.holster, tail))
        if preset ~= nil then preset.preserveWeaponLocation = true end
    end
    return true
end

Hold.install()

return Hold
