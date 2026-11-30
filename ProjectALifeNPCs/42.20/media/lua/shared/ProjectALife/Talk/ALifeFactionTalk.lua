require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeLegacyIds"
require "ProjectALife/Talk/ALifeTalkIntents"
require "ProjectALife/Talk/ALifeTalkOrderRows"
require "ProjectALife/Talk/ALifeDialogueRoles"
require "ProjectALife/Talk/ALifeFactionTalkData"
require "ProjectALife/Talk/ALifeFactionTalkLines"
require "ProjectALife/Talk/ALifeTalkSituation"
require "ProjectALife/Talk/ALifeTalkTrees"

ProjectALife = ProjectALife or {}

local FT = { adapters = {}, metrics = { rows = 0, pools = 0, visible = 0, hints = 0, rolls = 0 }, byId = {} }
ProjectALife.FactionTalk = FT

local Data = ProjectALife.FactionTalkData
local Lines = ProjectALife.FactionTalkLines

function FT.enabled(name)
    local experiments = ProjectALife.Experiments
    if experiments == nil or type(experiments.enabled) ~= "function" then return false end
    return experiments.enabled(name) == true
end

function FT.hash(text)
    local value = 0
    text = tostring(text or "")
    for index = 1, #text do value = (value * 31 + string.byte(text, index)) % 2147483647 end
    return value
end

function FT.roll(percent, salt)
    FT.metrics.rolls = FT.metrics.rolls + 1
    local adapter = FT.adapters.roll
    local drawn
    if type(adapter) == "function" then
        drawn = adapter(100, salt)
    elseif type(ZombRand) == "function" then
        drawn = ZombRand(100)
    else
        drawn = 99
    end
    return (tonumber(drawn) or 99) < (tonumber(percent) or 0)
end

function FT.contains(list, value)
    if type(list) ~= "table" then return false end
    for index = 1, #list do
        if list[index] == value then return true end
    end
    return false
end

FT.crewRow = "dialogue4_crew_gate"

function FT.playerKey(player)
    if player == nil then return nil end
    local companions = ProjectALife.Companions
    if companions ~= nil and type(companions.playerKey) == "function" then return companions.playerKey(player) end
    local speech = ProjectALife.Speech
    if speech ~= nil and type(speech.playerKey) == "function" then return speech.playerKey(player) end
    return nil
end

function FT.companionOf(record, player)
    local memory = type(record) == "table" and record.memory or nil
    local entry = type(memory) == "table" and memory.companion or nil
    if type(entry) ~= "table" or entry.owner == nil or entry.owner == "" then return false end
    local key = FT.playerKey(player)
    return key ~= nil and entry.owner == key
end

function FT.isCrew(record, player, party)
    if party == true then return true end
    if type(record) ~= "table" or player == nil then return false end
    if FT.companionOf(record, player) then return true end
    local store = ProjectALife.Party
    if store == nil or type(store.mineFor) ~= "function" or type(store.keyOf) ~= "function" or type(store.store) ~= "function" then return false end
    if type(record.memory) ~= "table" or record.memory.groupId == nil then return false end
    return store.mineFor(record, player) ~= nil
end

function FT.crewAllows(row, record, player, party)
    if type(row) ~= "table" or not FT.enabled(FT.crewRow) then return true end
    if row.crewOnly == true and not FT.isCrew(record, player, party) then return false end
    if row.stranger == true and FT.isCrew(record, player, party) then return false end
    if row.cmpTwin == true and FT.enabled("companionfix_talk") and FT.companionOf(record, player)
            and not (FT.cmpKeep[row.id] == true and FT.enabled("dlgtrees_engine")) then return false end
    return true
end

FT.cmpKeep = { F2_ORD_GUARD = true, F2_ORD_SHARE = true }

function FT.info(record)
    local roles = ProjectALife.DialogueRoles
    local info = { profession = "survivor", group = "civ", register = nil, role = nil, title = "" }
    if type(record) ~= "table" or roles == nil then return info end
    local memory = type(record.memory) == "table" and record.memory or nil
    local flag = FT.enabled("factions2_professions")
    local memo = FT.memo
    if memo ~= nil and memo.record == record and memo.memory == memory and memo.profileId == record.profileId
            and memo.factionId == record.factionId and memo.role == (memory ~= nil and memory.dialogueRole or nil) and memo.flag == flag then
        return memo.info
    end
    local ok, who = pcall(roles.describe, record, 0)
    if not ok or type(who) ~= "table" then return info end
    info.register, info.role = who.register, who.role
    info.group = Data.groupOf[tostring(who.register)] or "civ"
    local facts = roles.factsFor(record)
    info.title = roles.titleOf(facts.name or facts.role or "")
    info.profession = FT.professionFor(info)
    FT.memo = { record = record, memory = memory, profileId = record.profileId, factionId = record.factionId,
        role = memory ~= nil and memory.dialogueRole or nil, flag = flag, info = info }
    return info
end

function FT.professionFor(info)
    local group = info.group
    local fallback = Data.groupFallback[group] or "survivor"
    if not FT.enabled("factions2_professions") then return fallback end
    local byRole = Data.roleProfession[tostring(info.role)]
    if group == "law" or group == "mil" or group == "out" or group == "raid" then return byRole or fallback end
    local title = tostring(info.title or "")
    for _, entry in ipairs(Data.words) do
        for _, word in ipairs(entry.words) do
            if string.find(title, word, 1, true) ~= nil then return entry.id end
        end
    end
    return byRole or fallback
end

function FT.poolFor(info, uid)
    local list = Data.pools[info.profession] or Data.pools[Data.groupFallback[info.group]] or Data.pools.survivor
    local head, tail = {}, {}
    for index = 1, #list do
        if index <= Data.limits.visible then head[#head + 1] = list[index] else tail[#tail + 1] = list[index] end
    end
    local out = {}
    for index = 1, #head do out[#out + 1] = head[index] end
    local shift = #tail > 0 and FT.hash(uid) % #tail or 0
    for index = 1, #tail do
        if #out >= Data.limits.poolMax then break end
        out[#out + 1] = tail[(index - 1 + shift) % #tail + 1]
    end
    FT.metrics.pools = FT.metrics.pools + 1
    return out
end

function FT.rowOf(id)
    return FT.byId[id]
end

function FT.metaOf(id)
    local row = FT.byId[id]
    if row ~= nil then return row end
    return Data.impacts[id]
end

function FT.gate(row, ctx)
    if type(row) ~= "table" or type(ctx) ~= "table" then return false, "none" end
    if row.pro ~= nil and not FT.contains(row.pro, ctx.profession) then return false, "pro" end
    if row.grp ~= nil and not FT.contains(row.grp, ctx.group) then return false, "group" end
    if ctx.stance == "hostile" then return false, "stance" end
    if row.stances ~= nil and ctx.stance ~= nil and row.stances[ctx.stance] ~= true then return false, "stance" end
    return true, nil
end

function FT.hasBadge(ctx)
    return ctx.badge == true or ctx.job == "law"
end

function FT.needMet(need, ctx)
    if type(need) ~= "table" or need.soft == true then return true end
    if need.kind == "rep" then return (tonumber(ctx.repLevel) or 0) >= (tonumber(need.min) or 1) end
    if need.kind == "badge" then return FT.hasBadge(ctx) end
    if need.kind == "skill" then return ProjectALife.TalkTrees.skillAtLeast(ctx, need.perk, need.min) end
    return true
end

function FT.hintTag(need)
    if type(need) ~= "table" then return "" end
    if need.kind == "rep" then return "REP " .. tostring(need.min or 1) end
    if need.kind == "badge" then return "BADGE" end
    return ""
end

function FT.pickVisible(pool, available, asked, limit)
    limit = limit or Data.limits.visible
    local out, seen = {}, {}
    local heads = {}
    for _, id in ipairs(Data.headExtras) do
        if available[id] ~= nil and asked[id] ~= true and #heads < Data.headCap then
            heads[#heads + 1] = id
            seen[id] = true
        end
    end
    for _, id in ipairs(heads) do out[#out + 1] = id end
    if ProjectALife.TalkSituation.on() then pool = ProjectALife.TalkSituation.lead(pool, available, asked, #heads, limit) end
    pool = ProjectALife.TalkTrees.lead(pool, available, asked, #heads, limit, FT.hash)
    for _, id in ipairs(pool) do
        if #out >= limit then break end
        if not seen[id] and available[id] ~= nil and asked[id] ~= true then
            out[#out + 1] = id
            seen[id] = true
        end
    end
    FT.metrics.visible = FT.metrics.visible + 1
    return out
end

function FT.firstHint(pool, locked, asked)
    for _, id in ipairs(pool) do
        local entry = locked[id]
        if entry ~= nil and asked[id] ~= true then return id, entry end
    end
    return nil, nil
end

function FT.group(register)
    return Data.groupOf[tostring(register)] or "civ"
end

function FT.recordsFor(key, group)
    local set = Lines.sets[key]
    if type(set) ~= "table" then return nil end
    local list = set[group] or set.any
    if type(list) ~= "table" then return nil end
    local records = {}
    for index = 1, #list do records[index] = { t = list[index], w = 1 } end
    return records
end

function FT.alias(id)
    local legacy = ProjectALife.LegacyIds
    if legacy == nil then return id end
    return legacy.map(id)
end

function FT.recordsForEncounter(variant, event)
    local list = Lines.encounter[FT.alias(tostring(variant)) .. "|" .. tostring(event)]
    if type(list) ~= "table" then return nil end
    local records = {}
    for index = 1, #list do records[index] = { t = list[index], w = 1 } end
    return records
end

function FT.canAsk(info)
    if info == nil then return true end
    if Data.canAskPro[info.profession] == true then return true end
    return Data.canAsk[info.group] == true
end

function FT.rowShow(row)
    return function(view)
        local topic = row.tab == "Orders" and "factions2_orders" or "factions2_questions"
        if not FT.enabled(topic) or (type(view) == "table" and view.surrendered == true) then return false end
        if row.flag ~= nil and not FT.enabled(row.flag) then return false end
        if type(view) == "table" and not FT.crewAllows(row, view.record, view.player, view.party == true) then return false end
        local info = FT.info(type(view) == "table" and view.record or nil)
        local ok = FT.gate(row, { profession = info.profession, group = info.group, stance = type(view) == "table" and view.stance or nil })
        if ok and row.tree ~= nil then return ProjectALife.TalkTrees.matches(row, view) end
        if ok and row.sit ~= nil then return ProjectALife.TalkSituation.matches(row, view) end
        return ok
    end
end

function FT.register()
    local Intents = ProjectALife.TalkIntents
    for _, row in ipairs(Data.rows) do
        FT.byId[row.id] = row
        local tone = nil
        if row.effect == "kos_didtime" or row.effect == "kos_badge" then tone = "risky"
        elseif row.tab == "Orders" or row.effect == "tip_den" or row.effect == "raid_info" or row.effect == "tip_den_trust" then tone = "important" end
        local added = Intents.addChoice({ id = row.id, text = row.text, words = string.lower(row.text), topic = row.tab,
            show = FT.rowShow(row), tone = tone, f2 = true })
        if added then FT.metrics.rows = FT.metrics.rows + 1 end
    end
    Intents.encounterQuestions.ENC_ASK_HELP = true
    local answers = {
        { id = "ENC_ANS_BADGE", text = "I'm police. Here's my badge", words = "here is my badge", tags = Data.kos.askTags.badge },
        { id = "ENC_ANS_DIDTIME", text = "I did time myself", words = "i did time", tags = Data.kos.askTags.didtime },
        { id = "ENC_ANS_CLAIM", text = "I'm police", words = "i am police", tags = Data.kos.askTags.claim },
    }
    local help = {
        { id = "ENC_ANS_HELP", text = "I'll help you out", words = "i will help", tone = "important" },
        { id = "ENC_ANS_SPARE", text = "Here, take some of mine", words = "take some of mine", tone = "important" },
    }
    for _, row in ipairs(help) do
        row.answer, row.encounter, row.answerTo = true, true, { ENC_ASK_HELP = true }
        Intents.addChoice(row)
    end
    for _, row in ipairs(answers) do
        local only = {}
        if FT.enabled("factions2_kos") then
            for tag in pairs(row.tags) do only[tag] = true end
        end
        row.tags = nil
        row.answer, row.encounter, row.answerTo, row.tone = true, true, only, "risky"
        Intents.addChoice(row)
    end
end

function FT.variantGate(gate, ctx)
    if type(gate) ~= "table" then return true end
    if gate.hours ~= nil then
        local hour = tonumber(ctx.hour)
        if hour == nil then return false end
        local from, to = gate.hours[1], gate.hours[2]
        local inside
        if from <= to then inside = hour >= from and hour <= to else inside = hour >= from or hour <= to end
        if not inside then return false end
    end
    if gate.repMin ~= nil and (tonumber(ctx.repLevel) or 0) < gate.repMin then return false end
    if gate.weaponVisible == true and ctx.weaponVisible ~= true then return false end
    if gate.soloPlayer == true and ctx.partySize ~= nil and ctx.partySize > 1 then return false end
    if gate.crewMax ~= nil and (tonumber(ctx.crew) or 1) > gate.crewMax then return false end
    if gate.infamous == true and ctx.infamous ~= true then return false end
    return true
end

function FT.pickVariant(group, ctx)
    local key = Data.encounterGroups[group]
    local list = key ~= nil and Data.variants[key] or nil
    if list == nil then return nil end
    local total, open = 0, {}
    for _, variant in ipairs(list) do
        if FT.variantGate(variant.gate, ctx) then
            local specific = 1
            for _ in pairs(variant.gate or {}) do specific = specific + 1 end
            local weight = (tonumber(variant.weight) or 1) * specific
            open[#open + 1] = { variant = variant, weight = weight }
            total = total + weight
        end
    end
    if #open == 0 then return nil end
    local draw = (tonumber(ctx.draw) or FT.hash(tostring(ctx.seed or "") .. tostring(group))) % total
    for _, entry in ipairs(open) do
        draw = draw - entry.weight
        if draw < 0 then return entry.variant end
    end
    return open[#open].variant
end

function FT.applyVariant(profile, variant)
    local out = {}
    for key, value in pairs(profile) do out[key] = value end
    for key, value in pairs(variant.patch) do out[key] = value end
    if FT.contains(variant.patch.questions, "ENC_ASK_HELP") then
        out.refuse, out.silence, out.walkAway, out.afterWarn = "left", "left", "left", "left"
    end
    out.variant = variant.id
    return out
end

function FT.kosOutcome(kind, ctx)
    local kos = Data.kos
    local audience = kos.groups[ctx.group] or kos.groups.civ
    if kind == "badge" then
        local rule = kos.badge
        if not FT.hasBadge(ctx) then return { ok = false, reason = "no_badge", effect = "refused" } end
        local percent = ctx.job == "law" and rule.realJobPercent or rule.detectPercent
        local seen = FT.roll(percent, "badge")
        if seen then return { ok = false, reason = "seen_through", effect = "hostile", delta = rule.opinion.fail } end
        return { ok = true, reason = audience.badge, effect = audience.badge, delta = rule.opinion.ok }
    end
    if kind == "claim" then
        local rule = kos.claim
        if FT.hasBadge(ctx) then return { ok = false, reason = "has_badge", effect = "refused" } end
        local seen = FT.roll(rule.detectPercent, "claim")
        if seen then return { ok = false, reason = "seen_through", effect = "hostile", delta = rule.opinion.fail } end
        return { ok = true, reason = audience.badge, effect = audience.badge, delta = rule.opinion.ok }
    end
    local rule = kos.didtime
    local percent = ctx.job == "thief" and rule.burglarPercent or rule.madPercent
    if audience.didtime == "respect" then
        local mad = FT.roll(percent, "didtime")
        if mad then return { ok = false, reason = "called_out", effect = "hostile", delta = rule.opinion.fail } end
        return { ok = true, reason = "respect", effect = "respect", delta = rule.opinion.ok }
    end
    return { ok = true, reason = "wary", effect = "wary", delta = 0 }
end

function FT.isExtra(id)
    return id == "ENC_ANS_BADGE" or id == "ENC_ANS_DIDTIME" or id == "ENC_ANS_CLAIM"
end

function FT.extrasFor(tag, ctx)
    local out = {}
    if not FT.enabled("factions2_kos") or type(ctx) ~= "table" then return out end
    if Data.kos.askTags.badge[tag] == true and FT.hasBadge(ctx) then out[#out + 1] = "ENC_ANS_BADGE" end
    if Data.kos.askTags.didtime[tag] == true and (ctx.group == "out" or ctx.group == "raid") then out[#out + 1] = "ENC_ANS_DIDTIME" end
    if Data.kos.askTags.claim[tag] == true and not FT.hasBadge(ctx) and FT.enabled("ownerlist_kos_claim") then out[#out + 1] = "ENC_ANS_CLAIM" end
    return out
end

function FT.mergeAnswers(ids, extras, limit)
    local out = {}
    if #ids == 0 then return out end
    for index = 1, #ids - 1 do out[#out + 1] = ids[index] end
    for _, id in ipairs(extras) do out[#out + 1] = id end
    out[#out + 1] = ids[#ids]
    while #out > limit do
        local cut = nil
        for index = #out - 1, 1, -1 do
            if not FT.isExtra(out[index]) then
                cut = index
                break
            end
        end
        if cut == nil then break end
        table.remove(out, cut)
    end
    return out
end

FT.register()

return FT
