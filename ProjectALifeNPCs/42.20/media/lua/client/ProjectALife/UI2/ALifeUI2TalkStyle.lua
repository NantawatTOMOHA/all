require "ProjectALife/Compat/ALifeFeatureGate"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/UI2/ALifeUI2Prefs"
require "ProjectALife/UI2/ALifeUI2TalkAnim"
require "ProjectALife/Talk/ALifeTalkChecks"

ProjectALife = ProjectALife or {}

local Style = {
    settings = { repStep = 20, repMax = 5 },
    impactIds = {
        ORDER_HANDS_UP = true, ORDER_DROP_WEAPON = true, ORDER_SURRENDER = true, ORDER_ROB = true, ORDER_GET_OUT = true,
        ORDER_LEAVE_AREA = true, ORDER_FOLLOW = true, ORDER_AT_EASE = true, FRISK_WEAPONS = true, FRISK_ITEMS = true,
        PRO_LAW = true, PRO_MEDIC = true, PRO_MILITARY = true, PRO_TRADE = true,
        ASK_TOLL = true, ASK_SHELTER = true, ASK_TRADE = true, ASK_ORDERS = true,
        JOIN_REQUEST = true, WALK_WITH_ME = true, OFFER_HELP = true,
        ASK_FOOD = true, ASK_WATER = true, ASK_MEDS = true,
        PARTY_JOIN = true, PARTY_LEAVE = true, PARTY_TASK_ASK = true, PARTY_TASK_REMIND = true, PARTY_TASK_DONE = true,
        DOOR_GIVE = true, DOOR_TRADE = true, DOOR_TRADE_CONFIRM = true, DOOR_PAY = true, DOOR_BLUFF = true, DOOR_SEARCH = true,
        DOOR_INVITE = true, DOOR_TREAT = true, DOOR_TREAT_ME = true, DOOR_JOB = true, DOOR_LEND = true, DOOR_HAND_GUNS = true,
        DOOR_WEAPONS_DOWN = true, DOOR_LEAVE = true, DOOR_LEAVE_RUDE = true, GUEST_LEAVE = true,
        ENC_DEMAND_DROP = true, ENC_DEMAND_TOLL = true, ENC_DEMAND_LEAVE = true, ENC_ANS_PAY = true, ENC_ANS_COMPLY = true,
        ENC_ANS_JOIN = true, ENC_ANS_REFUSE = true,
    },
    lines = {
        { id = "FIRSTAID_HELP", base = "OFFER_HELP", requires = { kind = "perk", perk = "Doctor", min = 3 }, tag = function() return ProjectALife.Text.ui("First aid") end,
            say = function() return ProjectALife.Text.ui("I know first aid, let me patch someone up") end },
        { id = "FIRSTAID_LOOK", base = "ASK_OKAY", requires = { kind = "perk", perk = "Doctor", min = 5 }, tag = function() return ProjectALife.Text.ui("First aid") end,
            say = function() return ProjectALife.Text.ui("Let me look at that, I have stitched worse") end },
        { id = "COOK_FOOD", base = "ASK_FOOD", requires = { kind = "perk", perk = "Cooking", min = 3 }, tag = function() return ProjectALife.Text.ui("Cooking") end,
            say = function() return ProjectALife.Text.ui("I can cook, give me a little and I will make it count") end },
        { id = "AIM_DANGER", base = "ASK_DANGER", requires = { kind = "perk", perk = "Aiming", min = 5 }, tag = function() return ProjectALife.Text.ui("Aiming") end,
            say = function() return ProjectALife.Text.ui("I shoot straight, show me where the trouble is") end },
        { id = "REP_JOIN", base = "JOIN_REQUEST", requires = { kind = "repLevel", min = 1 }, tag = function() return ProjectALife.Text.ui("Reputation") end,
            say = function() return ProjectALife.Text.ui("After what I did around here, take me in") end },
        { id = "REP_ABOUT", base = "ASK_ABOUT_ME", requires = { kind = "rep", min = 2 }, tag = function() return ProjectALife.Text.ui("Rep") end,
            say = function() return ProjectALife.Text.ui("Ask around, people here know what I did") end },
        { id = "REPL_PASSAGE", base = "ASK_PASSAGE", requires = { kind = "repLevel", min = 2 }, tag = function() return ProjectALife.Text.ui("Reputation") end,
            say = function() return ProjectALife.Text.ui("I'm known around here, ask anyone, let me through") end },
        { id = "REPL_TRADE", base = "ASK_TRADE", requires = { kind = "repLevel", min = 1 }, tag = function() return ProjectALife.Text.ui("Reputation") end,
            say = function() return ProjectALife.Text.ui("People say I deal straight, so let's trade fair") end },
        { id = "REPL_TOLL", base = "ASK_TOLL", requires = { kind = "repLevel", max = -2 }, tag = function() return ProjectALife.Text.ui("Infamy") end,
            say = function() return ProjectALife.Text.ui("You know my name, so nobody charges me a toll") end },
        { id = "TRUST_ROUTE", base = "ASK_DESTINATION", requires = { kind = "opinion", min = 3 }, tag = function() return ProjectALife.Text.ui("Standing") end,
            say = function() return ProjectALife.Text.ui("We have been straight with each other, where are you headed?") end },
        { id = "STR_HAUL", base = "ASK_LOOT_SPOT", requires = { kind = "perk", perk = "Strength", min = 6 }, tag = function() return ProjectALife.Text.ui("Strength") end,
            say = function() return ProjectALife.Text.ui("I can haul heavy loads, point me at the big stash") end },
    },
    metrics = { shaped = 0, hidden = 0, tagged = 0, locked = 0 },
}
ProjectALife.TalkStyle = Style
Style.anim = ProjectALife.UI2TalkAnim.tokens
Style.memory = { count = 0 }

function Style.on()
    return ProjectALife.FeatureGate.flag("Talk_CyberStyle", true)
end

function Style.showLocked()
    return ProjectALife.FeatureGate.flag("Talk_ShowLockedLines", false)
end

function Style.isImpact(choice, mark)
    if choice.locked == true then return false end
    if Style.impactIds[choice.id] == true then return true end
    return choice.order ~= nil or choice.ui2 ~= nil or choice.gift == true
end

function Style.hours()
    if type(getGameTime) ~= "function" then return 0 end
    local ok, clock = pcall(getGameTime)
    if not ok or clock == nil or type(clock.getWorldAgeHours) ~= "function" then return 0 end
    local good, value = pcall(clock.getWorldAgeHours, clock)
    if good and type(value) == "number" then return value end
    return 0
end

function Style.cooldownHours()
    return ProjectALife.FeatureGate.number("Talk_RepeatCooldownMinutes", 30, 1, 600) / 60
end

function Style.remember(win, id)
    local uid = tostring(win.uid)
    local entry = Style.memory[uid]
    if entry == nil then
        if Style.memory.count >= 48 then Style.memory = { count = 0 } end
        entry = {}
        Style.memory[uid] = entry
        Style.memory.count = Style.memory.count + 1
    end
    entry[id] = Style.hours()
end

function Style.askedHere(win, id)
    local entry = Style.memory[tostring(win.uid)]
    local at = entry ~= nil and entry[id] or nil
    if at == nil then return false end
    if Style.hours() - at >= Style.cooldownHours() then
        entry[id] = nil
        return false
    end
    return true
end

function Style.isAsked(win, choice, mark)
    if choice.locked == true or choice.info == true or choice.localOnly == true or choice.answer == true or choice.answerTo ~= nil then return false end
    return (type(mark) == "table" and mark.asked == true) or Style.askedHere(win, choice.id)
end

function Style.onPick(win, button)
    local choice = button ~= nil and button.choice or nil
    if choice == nil or choice.localOnly == true or choice.locked == true or not Style.on() then return end
    if Style.isImpact(choice, win.marks ~= nil and win.marks[choice.id] or nil) or choice.answer == true or choice.answerTo ~= nil then return end
    Style.remember(win, choice.id)
end

function Style.repLevel(win)
    local value = 0
    if type(win.opinionValue) == "function" then value = tonumber((win:opinionValue())) or 0 end
    local level = math.floor(value / Style.settings.repStep)
    if level < 0 then return 0 end
    if level > Style.settings.repMax then return Style.settings.repMax end
    return level
end

function Style.perkLevel(win, perk)
    local player = win.player
    if player == nil and type(getSpecificPlayer) == "function" then player = getSpecificPlayer(win.playerNum or 0) end
    if player == nil or type(player.getPerkLevel) ~= "function" or Perks == nil then return 0 end
    local kind = Perks[perk]
    if kind == nil then return 0 end
    local ok, level = pcall(player.getPerkLevel, player, kind)
    if ok and type(level) == "number" then return level end
    return 0
end

function Style.professionIs(win, id)
    local layers = ProjectALife.RelationLayers
    local player = win.player
    if layers == nil or type(layers.professionOf) ~= "function" or player == nil then return false end
    local ok, value = pcall(layers.professionOf, player)
    return ok and value ~= nil and tostring(value) == tostring(id)
end

function Style.met(win, requires)
    if type(requires) ~= "table" then return false end
    if requires.kind == "repLevel" or requires.kind == "opinion" then
        local checks = ProjectALife.TalkChecks
        local result = checks ~= nil and checks.requirement(win, requires) or nil
        return result ~= nil and result.met == true
    end
    if requires.kind == "rep" then return Style.repLevel(win) >= (requires.min or 1) end
    if requires.kind == "perk" then return Style.perkLevel(win, requires.perk) >= (requires.min or 1) end
    if requires.kind == "profession" then return Style.professionIs(win, requires.id) end
    return false
end

function Style.tagFor(line)
    local requires = line.requires
    local name = line.tag()
    if requires ~= nil and requires.min ~= nil then name = name .. " " .. tostring(requires.min) end
    return string.upper(name)
end

function Style.checkFields(win, line, row)
    local checks = ProjectALife.TalkChecks
    local fields = checks ~= nil and checks.styleFields(win, line.requires, line.tag()) or nil
    if fields == nil then return row end
    row.tag, row.check, row.repReq = fields.tag, fields.check, fields.repReq
    return row
end

function Style.variant(base, line, win)
    local copy = {}
    for key, value in pairs(base) do copy[key] = value end
    copy.variants = { line.say() }
    copy.styleTag = Style.tagFor(line)
    return Style.checkFields(win, line, copy)
end

function Style.lockedRow(base, line, win)
    return Style.checkFields(win, line, { id = "LOCK_" .. line.id, text = line.say(), topic = base.topic, info = true, locked = true,
        styleTag = Style.tagFor(line) })
end

function Style.shape(win, list, marks, topic)
    if not Style.on() or type(list) ~= "table" then return list end
    marks = type(marks) == "table" and marks or {}
    local present = {}
    for _, choice in ipairs(list) do present[choice.id] = choice end
    local met, locked = {}, {}
    local showLocked = Style.showLocked()
    for _, line in ipairs(Style.lines) do
        local base = present[line.base]
        if base ~= nil then
            if Style.met(win, line.requires) then met[line.base] = line
            elseif showLocked then locked[#locked + 1] = Style.lockedRow(base, line, win) end
        end
    end
    local impact, special, plain, asked = {}, {}, {}, {}
    for _, choice in ipairs(list) do
        local mark = marks[choice.id]
        local row = choice
        local line = met[choice.id]
        if line ~= nil then
            row = Style.variant(choice, line, win)
            Style.metrics.tagged = Style.metrics.tagged + 1
        end
        if Style.isImpact(choice, mark) then
            impact[#impact + 1] = row
        elseif line ~= nil then
            special[#special + 1] = row
        elseif Style.isAsked(win, choice, mark) then
            asked[#asked + 1] = row
            Style.metrics.hidden = Style.metrics.hidden + 1
        else
            plain[#plain + 1] = row
        end
    end
    local out = {}
    for _, row in ipairs(impact) do out[#out + 1] = row end
    for _, row in ipairs(special) do out[#out + 1] = row end
    for _, row in ipairs(plain) do out[#out + 1] = row end
    for _, row in ipairs(asked) do out[#out + 1] = row end
    for _, row in ipairs(locked) do
        out[#out + 1] = row
        Style.metrics.locked = Style.metrics.locked + 1
    end
    Style.metrics.shaped = Style.metrics.shaped + 1
    return out
end

return Style
