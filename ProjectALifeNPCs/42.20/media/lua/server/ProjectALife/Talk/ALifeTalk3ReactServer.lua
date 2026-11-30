require "ProjectALife/Talk/ALifeTalk3"
require "ProjectALife/Talk/ALifeTalk3React"
require "ProjectALife/Talk/ALifeTalkRowHook"
require "ProjectALife/Talk/ALifeTalkRowHookServer"
require "ProjectALife/Talk/ALifeFactionTalk"
require "ProjectALife/Talk/ALifeFactionTalkServer"
require "ProjectALife/Talk/ALifeSpeech"

ProjectALife = ProjectALife or {}

local T3 = ProjectALife.Talk3
local R = ProjectALife.Talk3React
local Hook = ProjectALife.TalkRowHook
local HS = ProjectALife.TalkRowHookServer
local FT = ProjectALife.FactionTalk
local FS = ProjectALife.FactionTalkServer

local RS = { used = {}, usedCount = 0, kills = {}, metrics = { reacted = 0, skipped = 0, rows = 0 } }
ProjectALife.Talk3ReactServer = RS

function RS.num(object, method)
    if object == nil or type(object[method]) ~= "function" then return nil end
    return tonumber(object[method](object))
end

function RS.hour()
    if type(getGameTime) ~= "function" then return nil end
    local time = getGameTime()
    return RS.num(time, "getHour")
end

function RS.weapon(player)
    if type(player.getPrimaryHandItem) ~= "function" then return nil end
    local item = player:getPrimaryHandItem()
    if item == nil or type(instanceof) ~= "function" or not instanceof(item, "HandWeapon") then return nil end
    if type(item.isRanged) == "function" and item:isRanged() == true then return "gun" end
    return "melee"
end

function RS.indoors(player)
    if type(player.getCurrentSquare) ~= "function" then return false end
    local square = player:getCurrentSquare()
    return square ~= nil and type(square.getBuilding) == "function" and square:getBuilding() ~= nil
end

function RS.health(player)
    if type(player.getBodyDamage) ~= "function" then return nil end
    return RS.num(player:getBodyDamage(), "getOverallBodyHealth")
end

function RS.doctor(player)
    if type(player.getPerkLevel) ~= "function" or Perks == nil or Perks.Doctor == nil then return 0 end
    return tonumber(player:getPerkLevel(Perks.Doctor)) or 0
end

function RS.read(player, level)
    local n = R.numbers
    local facts = { n = 0 }
    if player == nil then return facts end
    local key = ProjectALife.Speech.playerKey(player)
    local total = RS.num(player, "getZombieKills")
    if total ~= nil and key ~= nil then
        local base = RS.kills[key]
        if base == nil then RS.kills[key] = total; base = total end
        facts.n = total - base
        facts.kills = facts.n >= n.killsDelta
        facts.killTotal = total
    end
    local health = RS.health(player)
    facts.hurt = health ~= nil and health < n.hurtBelow
    local weapon = RS.weapon(player)
    facts.gun = weapon == "gun"
    facts.melee = weapon == "melee"
    facts.night = R.isNight(RS.hour())
    facts.indoors = RS.indoors(player)
    facts.doctor = RS.doctor(player) >= n.doctorLevel
    facts.trusted = (tonumber(level) or 0) >= n.trustedLevel
    return facts
end

function RS.usedFor(player, uid)
    local playerKey = ProjectALife.Speech.playerKey(player)
    local key = tostring(playerKey) .. "|" .. tostring(uid)
    local set = RS.used[key]
    if set == nil then
        if RS.usedCount >= R.numbers.usedMax then RS.used, RS.usedCount = {}, 0 end
        set = {}
        RS.used[key] = set
        RS.usedCount = RS.usedCount + 1
    end
    return set
end

function RS.levelOf(record, player)
    local value = FS.opinionValue(record, player)
    local level = math.floor((tonumber(value) or 0) / 20)
    if level < 0 then return 0 end
    if level > 5 then return 5 end
    return level
end

function RS.provide(ctx)
    return RS.read(ctx.player, ctx.repLevel)
end

Hook.provider("talk3", RS.provide)

RS.previousSay = FS.say

function FS.say(record, shell, player, key, vars, context, group)
    if type(key) ~= "string" or string.sub(key, 1, 12) ~= "GREET_AGAIN." or not R.on() or type(record) ~= "table" then
        return RS.previousSay(record, shell, player, key, vars, context, group)
    end
    local facts = RS.read(player, RS.levelOf(record, player))
    local used = RS.usedFor(player, record.uid)
    local fact = R.pick(facts, used)
    if fact ~= nil and FT.roll(R.numbers.chance, "talk3react") then
        local text = RS.previousSay(record, shell, player, R.keyFor(fact), { n = facts.n }, context, group)
        if text ~= nil then
            used[fact] = true
            if fact == "kills" and facts.killTotal ~= nil then RS.kills[ProjectALife.Speech.playerKey(player)] = facts.killTotal end
            RS.metrics.reacted = RS.metrics.reacted + 1
            R.metrics.picked = R.metrics.picked + 1
            return text
        end
    end
    RS.metrics.skipped = RS.metrics.skipped + 1
    return RS.previousSay(record, shell, player, key, vars, context, group)
end

function RS.handler(def, record, shell, player, ctx, now)
    local facts = Hook.facts(ctx, "talk3")
    local text = HS.say(ctx, def.id .. ".ok", { n = facts ~= nil and facts.n or 0 })
    if text == nil then return nil end
    if def.id == "T3_KILLS" and facts ~= nil and facts.killTotal ~= nil then RS.kills[ProjectALife.Speech.playerKey(player)] = facts.killTotal end
    RS.metrics.rows = RS.metrics.rows + 1
    return text, "answered"
end

for _, row in ipairs(R.rows) do
    local def = Hook.rows[row.id]
    if def ~= nil then
        def.handler = RS.handler
        HS.install(def)
    end
end

return RS
