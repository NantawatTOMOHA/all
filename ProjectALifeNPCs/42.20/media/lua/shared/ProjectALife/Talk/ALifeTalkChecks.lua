require "ProjectALife/Compat/ALifeFeatureGate"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Records/ALifeRepLevels"

ProjectALife = ProjectALife or {}

local Checks = {
    settings = { cap = 10, groupFree = 2, groupMax = 3, aimedBonus = 2, playerAimBonus = 1, logGapMs = 4000, opinionStep = 20,
        strictMin = 25, strictMax = 300, unknownTier = "survivor",
        jobBonus = { law = 2, military = 2 }, jobChance = { law = 10, military = 10 }, jobChanceMax = 96 },
    jobLabels = { law = "Police", military = "Military" },
    stats = {
        strength = { perk = "Strength", icon = "strength", label = function() return ProjectALife.Text.ui("Strength") end },
        fitness = { perk = "Fitness", icon = "fitness", label = function() return ProjectALife.Text.ui("Fitness") end },
        aiming = { perk = "Aiming", icon = "aiming", label = function() return ProjectALife.Text.ui("Aiming") end },
        reputation = { icon = "reputation", label = function() return ProjectALife.Text.ui("Reputation") end, signed = true },
        charisma = { icon = "charisma", label = function() return ProjectALife.Text.ui("Standing") end, signed = true },
    },
    tiers = { civilian = 0.35, survivor = 0.4, worker = 0.4, rescue = 0.5, scavenger = 0.5, criminal = 0.6, raider = 0.6,
        police = 0.65, military = 1, elite = 1 },
    classTier = { civilian = "civilian", worker = "worker", rescue = "rescue", police = "police", military = "military",
        criminal = "criminal", raider = "raider", scavenger = "scavenger", elite = "elite" },
    factionTier = {},
    options = {
        ORDER_ROB = { stat = "strength", base = 10, tag = function() return ProjectALife.Text.ui("Intimidate") end, kind = "rob", icon = "strength" },
        ORDER_SURRENDER = { stat = "strength", base = 8, tag = function() return ProjectALife.Text.ui("Intimidate") end, kind = "surrender", waive = { law = true, military = true } },
        ORDER_DROP_WEAPON = { stat = "strength", base = 7, tag = function() return ProjectALife.Text.ui("Intimidate") end, kind = "drop", waive = { law = true, military = true } },
        ORDER_GET_OUT = { stat = "strength", base = 6, tag = function() return ProjectALife.Text.ui("Menace") end, kind = "out", waive = { law = true, military = true } },
        ORDER_LEAVE_AREA = { stat = "strength", base = 6, tag = function() return ProjectALife.Text.ui("Menace") end, kind = "leave", waive = { law = true, military = true } },
    },
    byKind = {},
    refusals = {
        function() return ProjectALife.Text.ui("You? Don't make me laugh.") end,
        function() return ProjectALife.Text.ui("Try that on someone who scares easy.") end,
        function() return ProjectALife.Text.ui("Look at you. No.") end,
        function() return ProjectALife.Text.ui("Not a chance. Not from you.") end,
    },
    refusalAt = 0,
    lastLog = {},
    metrics = { evaluated = 0, shaped = 0, hidden = 0, locked = 0, refused = 0, gated = 0, logged = 0 },
}
ProjectALife.TalkChecks = Checks

Checks.perkStat = {}
for name, entry in pairs(Checks.stats) do
    if entry.perk ~= nil then Checks.perkStat[entry.perk] = name end
end
for id, def in pairs(Checks.options) do
    def.id = id
    if def.kind ~= nil then Checks.byKind[def.kind] = def end
end

Checks.iconDir = "media/ui/ProjectALife/TalkChecks/"
Checks.textures = {}
Checks.missing = {}
Checks.retryMs = 20000

function Checks.enabled()
    return ProjectALife.FeatureGate.flag("Talk_ChecksEnabled", true)
end

function Checks.strictness()
    local gate = ProjectALife.FeatureGate
    return gate.number("Talk_CheckStrictness", 100, Checks.settings.strictMin, Checks.settings.strictMax) / 100
end

function Checks.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Checks.iconPath(id)
    return Checks.iconDir .. tostring(id or "lock") .. ".png"
end

function Checks.texture(id)
    local key = tostring(id or "lock")
    local cached = Checks.textures[key]
    if cached ~= nil then return cached end
    local now = Checks.nowMs()
    local failed = Checks.missing[key]
    if failed ~= nil and now - failed < Checks.retryMs then return nil end
    local texture = nil
    if type(getTexture) == "function" then
        local ok, result = pcall(getTexture, Checks.iconPath(key))
        if ok then texture = result end
    end
    if texture == nil then
        Checks.missing[key] = now
        return nil
    end
    Checks.missing[key] = nil
    Checks.textures[key] = texture
    return texture
end

function Checks.roundHalf(value)
    return math.floor(value + 0.5 + 0.000001)
end

function Checks.clamp(value, low, high)
    if value < low then return low end
    if value > high then return high end
    return value
end

function Checks.profileClass(record)
    local catalog = ProjectALife.Catalog
    if type(record) ~= "table" or catalog == nil or type(catalog.npc) ~= "function" or record.profileId == nil then return nil end
    local ok, profile = pcall(catalog.npc, record.profileId)
    local general = ok and type(profile) == "table" and type(profile.general) == "table" and profile.general or nil
    local own = general ~= nil and general.npcClass or nil
    if type(own) == "string" and own ~= "" then return own end
    return nil
end

function Checks.factionClass(record)
    local rarity = ProjectALife.LootRarity
    if type(record) ~= "table" or record.factionId == nil or rarity == nil or type(rarity.factionClass) ~= "function" then return nil end
    local ok, class = pcall(rarity.factionClass, record.factionId)
    if ok and type(class) == "string" then return class end
    return nil
end

function Checks.tierOf(record, facts)
    if type(facts) == "table" and Checks.tiers[facts.tier] ~= nil then return facts.tier end
    local override = type(record) == "table" and Checks.factionTier[tostring(record.factionId or "")] or nil
    if type(override) == "string" and Checks.tiers[override] ~= nil then return override end
    local own = Checks.classTier[Checks.profileClass(record) or ""]
    local faction = Checks.factionClass(record)
    if faction == "elite" then return "elite" end
    if own ~= nil then return own end
    if faction ~= nil and Checks.classTier[faction] ~= nil then return Checks.classTier[faction] end
    return Checks.settings.unknownTier
end

function Checks.factionMult(record)
    local override = type(record) == "table" and Checks.factionTier[tostring(record.factionId or "")] or nil
    if type(override) == "table" and tonumber(override.mult) ~= nil then return tonumber(override.mult), override.tier end
    return nil, type(override) == "table" and override.tier or nil
end

function Checks.perkLevel(player, perk)
    if player == nil or type(player.getPerkLevel) ~= "function" or Perks == nil or Perks[perk] == nil then return nil end
    local ok, level = pcall(player.getPerkLevel, player, Perks[perk])
    if ok and type(level) == "number" then return level end
    return nil
end

function Checks.hysteresisOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("talkchecks_hysteresis") == true
end

function Checks.personalLevel(personal)
    local Levels = ProjectALife.RepLevels
    if not Checks.hysteresisOn() then return Levels.at(personal.score, personal.level).id end
    if type(personal.level) == "string" and Levels.indexOf(personal.level) ~= nil then return personal.level end
    return Levels.at(personal.score).id
end

function Checks.repLevel(player, target)
    local facts = type(target) == "table" and target.facts or nil
    if type(target) == "table" and tonumber(target.repLevel) ~= nil then return tonumber(target.repLevel) end
    if type(facts) == "table" and tonumber(facts.repLevel) ~= nil then return tonumber(facts.repLevel) end
    local Levels = ProjectALife.RepLevels
    local store = ProjectALife.StatusStore
    local personal = type(store) == "table" and type(store.reputation) == "table" and store.reputation.personal or nil
    local id = nil
    if type(personal) == "table" and tonumber(personal.score) ~= nil then
        id = Checks.personalLevel(personal)
    elseif type(personal) == "table" then
        id = personal.level
    end
    if id == nil then
        local rep = ProjectALife.PersonalRep
        if rep ~= nil and type(rep.score) == "function" and player ~= nil then
            local ok, score = pcall(rep.score, player)
            if ok and tonumber(score) ~= nil then id = Levels.at(score).id end
        end
    end
    local index = Levels.indexOf(id)
    if index == nil then return 0 end
    return index - Levels.neutralIndex()
end

function Checks.standing(target)
    local value = type(target) == "table" and tonumber(target.opinion) or nil
    if value == nil then return 0 end
    local step = Checks.settings.opinionStep
    return Checks.clamp(math.floor(value / step), -5, 5)
end

function Checks.have(player, stat, target)
    local def = Checks.stats[stat]
    if def == nil then return 0 end
    if def.perk ~= nil then return Checks.perkLevel(player, def.perk) end
    if stat == "reputation" then return Checks.repLevel(player, target) end
    if stat == "charisma" then return Checks.standing(target) end
    return 0
end

function Checks.posture(player)
    local armed, aiming = false, false
    if player == nil then return armed, aiming end
    if type(player.getPrimaryHandItem) == "function" then
        local ok, weapon = pcall(player.getPrimaryHandItem, player)
        if ok and weapon ~= nil and type(instanceof) == "function" and instanceof(weapon, "HandWeapon")
                and tostring(weapon:getFullType()) ~= "Base.BareHands" then
            armed = true
        end
    end
    if armed and type(player.isAiming) == "function" then
        local ok, value = pcall(player.isAiming, player)
        aiming = ok and value == true
    end
    return armed, aiming
end

function Checks.jobOf(player)
    local rows = ProjectALife.TalkOrderRows
    if rows == nil or type(rows.jobOf) ~= "function" or player == nil then return nil end
    local ok, job = pcall(rows.jobOf, player)
    if ok then return job end
    return nil
end

function Checks.groupAdjust(player, facts)
    local settings = Checks.settings
    local adjust = 0
    if type(facts) == "table" then
        local armed = tonumber(facts.armed) or 0
        adjust = adjust + Checks.clamp(armed - settings.groupFree, 0, settings.groupMax)
        if facts.aimed == true then adjust = adjust + settings.aimedBonus end
    end
    local armed, aiming = Checks.posture(player)
    if armed and aiming then adjust = adjust - settings.playerAimBonus end
    return adjust
end

function Checks.required(def, player, target)
    local settings = Checks.settings
    if def.base == nil then
        if def.max ~= nil then return tonumber(def.max), nil end
        return tonumber(def.min) or 0, nil
    end
    local record = type(target) == "table" and target.record or nil
    local facts = type(target) == "table" and target.facts or nil
    local tier = Checks.tierOf(record, facts)
    local mult, forced = Checks.factionMult(record)
    if forced ~= nil and Checks.tiers[forced] ~= nil then tier = forced end
    mult = mult or Checks.tiers[tier] or Checks.tiers[settings.unknownTier]
    local need = Checks.roundHalf(def.base * mult * Checks.strictness())
    need = need + Checks.groupAdjust(player, facts)
    return Checks.clamp(need, 0, settings.cap), tier
end

function Checks.signedText(value)
    if value > 0 then return "+" .. tostring(value) end
    return tostring(value)
end

function Checks.label(def, stat, required)
    local name = stat.label()
    if stat.signed == true then return name .. " " .. Checks.signedText(required) end
    return name .. " " .. tostring(required)
end

function Checks.resolve(check)
    if type(check) == "string" then return Checks.options[check] end
    if type(check) == "table" then return check end
    return nil
end

function Checks.evaluate(player, target, check)
    local def = Checks.resolve(check)
    if def == nil then return { met = true, required = 0, have = 0, label = "", icon = nil, stat = "", unknown = true } end
    local stat = Checks.stats[def.stat]
    if stat == nil then return { met = true, required = 0, have = 0, label = "", icon = nil, stat = tostring(def.stat), unknown = true } end
    Checks.metrics.evaluated = Checks.metrics.evaluated + 1
    local required, tier = Checks.required(def, player, target)
    local have = Checks.have(player, def.stat, target)
    local met = true
    local unknown = have == nil
    if unknown then
        have = 0
        met = def.base ~= nil
    elseif def.max ~= nil and def.base == nil then
        met = have <= required
    else
        met = have >= required
    end
    local result = { met = met, unknown = unknown, required = required, have = have, stat = def.stat, class = tier, id = def.id,
        label = Checks.label(def, stat, required), icon = def.icon or stat.icon, direction = def.max ~= nil and "max" or "min" }
    if type(def.waive) == "table" and Checks.fullOrders() then
        Checks.applyJob(result, def, stat, player)
    elseif met == false and type(def.waive) == "table" then
        local job = Checks.jobOf(player)
        if job ~= nil and def.waive[job] == true then
            result.met, result.waived = true, true
        end
    end
    return result
end

function Checks.fullOrders()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled("talk_orders_full") == true
end

function Checks.jobBonusFor(def, player)
    if type(def) ~= "table" or type(def.waive) ~= "table" then return nil, 0 end
    local job = Checks.jobOf(player)
    if job == nil or def.waive[job] ~= true then return nil, 0 end
    return job, tonumber(Checks.settings.jobBonus[job]) or 0
end

function Checks.applyJob(result, def, stat, player)
    local job, bonus = Checks.jobBonusFor(def, player)
    if job == nil or bonus <= 0 then return result end
    result.required = Checks.clamp(result.required - bonus, 0, Checks.settings.cap)
    if result.unknown ~= true then result.met = result.have >= result.required end
    result.job, result.bonus = job, bonus
    result.label = Checks.label(def, stat, result.required)
    return result
end

function Checks.jobChance(kind, player)
    if not Checks.fullOrders() or not Checks.enabled() then return 0 end
    local job = Checks.jobBonusFor(Checks.byKind[kind], player)
    if job == nil then return 0 end
    return tonumber(Checks.settings.jobChance[job]) or 0
end

function Checks.tagText(def, result)
    if def.tag == nil then return nil end
    local name = type(def.tag) == "function" and def.tag() or tostring(def.tag)
    if type(result) == "table" and def.id ~= nil and Checks.options[def.id] == def and Checks.fullOrders()
            and result.unknown ~= true and tonumber(result.required) ~= nil then
        name = name .. " " .. tostring(result.required)
        local job = result.job ~= nil and Checks.jobLabels[result.job] or nil
        if job ~= nil then name = name .. ", " .. ProjectALife.Text.ui(job) end
    end
    return "[" .. name .. "]"
end

function Checks.lockLine(choice)
    local check = type(choice) == "table" and choice.check or nil
    if type(check) ~= "table" or check.met ~= false or choice.checkLocked ~= true then return nil end
    return Checks.refusalToast({ stat = check.stat, required = check.value, have = check.have or 0 })
end

function Checks.fields(def, result)
    local fields = { tag = Checks.tagText(def, result) }
    if result.waived ~= true then
        if def.stat == "reputation" then
            fields.repReq = { level = result.required, met = result.met, have = result.have, label = result.label }
        else
            fields.check = { stat = result.stat, icon = result.icon, value = result.required, met = result.met, have = result.have,
                label = result.label, class = result.class }
        end
    end
    fields.checkLocked = result.met == false
    return fields
end

function Checks.attach(row, def, result)
    local fields = Checks.fields(def, result)
    row.tag, row.check, row.repReq, row.checkLocked = fields.tag, fields.check, fields.repReq, fields.checkLocked
    return row
end

function Checks.targetOf(win)
    if type(win) ~= "table" then return nil end
    local menu = ProjectALife.TalkMenu
    local record = nil
    if menu ~= nil and type(menu.recordFor) == "function" and win.uid ~= nil then record = menu.recordFor(win.uid) end
    local opinion = nil
    if type(win.opinionValue) == "function" then opinion = win:opinionValue() end
    return { record = record, facts = win.checkFacts, opinion = opinion }
end

function Checks.copy(choice)
    local copy = {}
    for key, value in pairs(choice) do copy[key] = value end
    return copy
end

function Checks.shape(win, list)
    if type(list) ~= "table" or not Checks.enabled() then return list end
    local any = false
    for _, choice in ipairs(list) do
        if Checks.options[choice.id] ~= nil then
            any = true
            break
        end
    end
    if not any then return list end
    local player = win.player
    local target = Checks.targetOf(win)
    local out = {}
    for _, choice in ipairs(list) do
        local entry = Checks.options[choice.id]
        if entry == nil or choice.checkLocked ~= nil then
            out[#out + 1] = choice
        else
            local result = Checks.evaluate(player, target, entry)
            if result.met == false and entry.hidden == true then
                Checks.metrics.hidden = Checks.metrics.hidden + 1
            else
                out[#out + 1] = Checks.attach(Checks.copy(choice), entry, result)
                if result.met == false then Checks.metrics.locked = Checks.metrics.locked + 1 end
            end
        end
    end
    Checks.metrics.shaped = Checks.metrics.shaped + 1
    return out
end

function Checks.requirement(win, requires)
    if type(requires) ~= "table" then return nil end
    local def = nil
    if requires.kind == "repLevel" then def = { stat = "reputation", min = requires.min, max = requires.max, tag = requires.tag }
    elseif requires.kind == "opinion" then def = { stat = "charisma", min = requires.min, max = requires.max, tag = requires.tag }
    elseif requires.kind == "perk" then
        local stat = Checks.perkStat[tostring(requires.perk)]
        if stat == nil then return nil end
        def = { stat = stat, min = requires.min, tag = requires.tag }
    end
    if def == nil then return nil end
    local player = type(win) == "table" and win.player or nil
    return Checks.evaluate(player, Checks.targetOf(win), def), def
end

function Checks.styleFields(win, requires, tagName)
    if not Checks.enabled() then return nil end
    local result, def = Checks.requirement(win, requires)
    if result == nil then return nil end
    def.tag = tagName
    return Checks.fields(def, result)
end

function Checks.note(result, text)
    if result == nil then return false end
    local key = tostring(result.stat) .. ":" .. tostring(result.id)
    local now = Checks.nowMs()
    local last = Checks.lastLog[key]
    if last ~= nil and now >= last and now - last < Checks.settings.logGapMs then return false end
    Checks.lastLog[key] = now
    Checks.metrics.logged = Checks.metrics.logged + 1
    print("[ALIFE-TALK] check stat=" .. tostring(result.stat) .. " need=" .. tostring(result.required) .. " have=" .. tostring(result.have)
        .. " class=" .. tostring(result.class or "-") .. " met=" .. tostring(result.met == true) .. (text ~= nil and (" " .. text) or ""))
    return true
end

function Checks.refusalLine()
    local lines = Checks.refusals
    Checks.refusalAt = Checks.refusalAt % #lines + 1
    return lines[Checks.refusalAt]()
end

function Checks.refusalToast(result)
    local stat = Checks.stats[result.stat]
    local name = stat ~= nil and stat.label() or tostring(result.stat)
    return ProjectALife.Text.ui("{stat} {need} needed, you have {have}",
        { stat = name, need = Checks.signedOrPlain(result, result.required), have = Checks.signedOrPlain(result, result.have) })
end

function Checks.signedOrPlain(result, value)
    local stat = Checks.stats[result.stat]
    if stat ~= nil and stat.signed == true then return Checks.signedText(value) end
    return tostring(value)
end

function Checks.toast(text)
    local prefs = ProjectALife.MenuPrefs
    if prefs ~= nil and type(prefs.say) == "function" then return prefs.say(text) end
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if player ~= nil and HaloTextHelper ~= nil and type(HaloTextHelper.addText) == "function" then
        return pcall(HaloTextHelper.addText, player, text) == true
    end
    return false
end

function Checks.refuse(win, button)
    local choice = button ~= nil and button.choice or nil
    local def = choice ~= nil and Checks.options[choice.id] or nil
    if def == nil then return false end
    local result = Checks.evaluate(win.player, Checks.targetOf(win), def)
    Checks.metrics.refused = Checks.metrics.refused + 1
    Checks.note(result, "id=" .. tostring(choice.id) .. " refused=ui")
    Checks.toast(Checks.refusalToast(result))
    if type(win.append) == "function" then win:append(Checks.refusalLine()) end
    return true
end

function Checks.gate(kind, player, target)
    local def = Checks.byKind[kind]
    if def == nil or not Checks.enabled() then return nil end
    local result = Checks.evaluate(player, target, def)
    Checks.note(result, "id=" .. tostring(def.id) .. " gate=server")
    if result.met == true then return nil end
    Checks.metrics.gated = Checks.metrics.gated + 1
    return Checks.refusalLine(), result
end

return Checks
