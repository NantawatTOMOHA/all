require "ProjectALife/Factions/ALifeFollowB"
require "ProjectALife/Fear/ALifeBravery"
require "ProjectALife/Talk/ALifeTalkOrders"
require "ProjectALife/Talk/ALifeFactionTalk"

ProjectALife = ProjectALife or {}

local FB = ProjectALife.FollowB
local D = ProjectALife.FollowBData
local Bravery = ProjectALife.Bravery
local Orders = ProjectALife.TalkOrders
local FT = ProjectALife.FactionTalk

local Sr = { metrics = { checked = 0, rolled = 0, surrendered = 0, skipped = {} } }
ProjectALife.FollowBSurrender = Sr

Sr.data = D.surrender

function Sr.skip(reason)
    Sr.metrics.skipped[reason] = (Sr.metrics.skipped[reason] or 0) + 1
    return false
end

function Sr.armed(player)
    local standoff = ProjectALife.Standoff
    if standoff == nil or type(standoff.playerArmed) ~= "function" then return false end
    return standoff.playerArmed(player) == true
end

function Sr.nearest(shell)
    local sx, sy, sz = FB.xy(shell)
    if sx == nil then return nil end
    local best, bestD = nil, nil
    for _, player in ipairs(FB.players()) do
        local px, py, pz = FB.xy(player)
        if px ~= nil and math.floor(pz) == math.floor(sz) then
            local dist = FB.flat(px, py, sx, sy)
            if dist <= Sr.data.radius and (bestD == nil or dist < bestD) then best, bestD = player, dist end
        end
    end
    return best
end

function Sr.chance(ratio)
    local percent = Sr.data.percent
    if ratio ~= nil and ratio < Sr.data.woundedBelow then percent = percent + Sr.data.woundedBonus end
    return percent
end

function Sr.consider(uid, state, now)
    Sr.metrics.checked = Sr.metrics.checked + 1
    if state.fbSurrender == true then return false end
    local record = FB.read(uid)
    local talk = ProjectALife.Talk
    local shell = talk ~= nil and type(talk.shellFor) == "function" and talk.shellFor(uid) or nil
    if record == nil or shell == nil then return Sr.skip("gone") end
    local memory = type(record.memory) == "table" and record.memory or {}
    if type(memory.orderedTo) == "table" and memory.orderedTo.kind == "surrender" then return Sr.skip("already") end
    local info = FT.info(record)
    if Sr.data.groups[info.group] ~= true then return Sr.skip("group") end
    local player = Sr.nearest(shell)
    if player == nil then return Sr.skip("no_player") end
    if not Sr.armed(player) then return Sr.skip("unarmed") end
    if type(talk.lineOfSight) == "function" and not talk.lineOfSight(player, shell) then return Sr.skip("no_sight") end
    state.fbSurrender = true
    Sr.metrics.rolled = Sr.metrics.rolled + 1
    local survival = ProjectALife.Survival
    local ratio = survival ~= nil and type(survival.healthRatio) == "function" and survival.healthRatio(record, shell) or nil
    if FT.roll(Sr.chance(ratio), "surrender") ~= true then return false end
    if not Orders.beginSurrender(record, shell, player, now, Sr.data.kind) then return Sr.skip("refused") end
    local member = { record = record, shell = shell }
    Orders.say(record, shell, player, Sr.data.lineKey, Orders.memberContext(member, player))
    Sr.metrics.surrendered = Sr.metrics.surrendered + 1
    return true
end

function Sr.tick(now)
    if not FB.on("followb_surrender") or not FB.on("bravery_shatter") or not FB.authoritative() then return end
    if Bravery == nil or type(Bravery.states) ~= "table" then return end
    local done = 0
    for uid, state in pairs(Bravery.states) do
        if state.broken == true then
            if done >= Sr.data.maxPerTick then break end
            done = done + 1
            Sr.consider(uid, state, now)
        elseif state.fbSurrender == true then
            state.fbSurrender = nil
        end
    end
end

function Sr.qaLine()
    local m = Sr.metrics
    local parts = {}
    for reason, count in pairs(m.skipped) do parts[#parts + 1] = reason .. "=" .. tostring(count) end
    table.sort(parts)
    return "[ALIFE-QA] FollowBSurrender: checked=" .. m.checked .. " rolled=" .. m.rolled .. " surrendered=" .. m.surrendered
        .. " skipped{" .. table.concat(parts, ",") .. "}"
end

FB.every("surrender", Sr.data.tickMs, Sr.tick)

return Sr
