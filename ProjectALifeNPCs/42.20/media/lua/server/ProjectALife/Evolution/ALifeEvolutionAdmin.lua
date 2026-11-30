require "ProjectALife/Evolution/ALifeEvolutionLive"
require "ProjectALife/Evolution/ALifeEvolutionLoot"

ProjectALife = ProjectALife or {}

local Admin = { maxRows = 30 }
ProjectALife.EvolutionAdmin = Admin

function Admin.list()
    local lines = {}
    local ledger = ProjectALife.SquadLedger
    if type(ledger) ~= "table" or type(ledger.eachLive) ~= "function" then return lines end
    ledger.eachLive(function(squad)
        local evo = type(squad.evo) == "table" and squad.evo or nil
        lines[#lines + 1] = tostring(squad.id) .. " " .. tostring(squad.name) .. " faction=" .. tostring(squad.factionId)
            .. " arch=" .. tostring(evo and evo.arch or "-") .. " stage=" .. tostring(evo and evo.stage or "-")
            .. " finds=" .. tostring(evo and evo.finds or 0) .. " floor=" .. tostring(evo and evo.floor or 0)
            .. " dry=" .. tostring(evo ~= nil and evo.dry == true)
        return #lines < Admin.maxRows
    end)
    return lines
end

function Admin.number(value, default)
    return tonumber(value) or default
end

function Admin.run(args)
    args = type(args) == "table" and args or {}
    local action = tostring(args.action or "list")
    local evolution = ProjectALife.Evolution
    if evolution == nil then return { ok = false, reason = "evolution_missing" } end
    local live = ProjectALife.EvolutionLive
    local lines = {}
    if action == "list" then
        lines = Admin.list()
    elseif action == "info" then
        local text = live.describe(tostring(args.id or ""))
        if text == nil then return { ok = false, reason = "squad_not_found" } end
        lines[1] = text
    elseif action == "inspect" then
        local text = live.describeActor(tostring(args.uid or ""))
        if text == nil then return { ok = false, reason = "actor_not_found" } end
        lines[1] = text
    elseif action == "ff" then
        local ok, steps = live.fastForward(tostring(args.id or ""), tonumber(args.days) or 1)
        if not ok then return { ok = false, reason = steps } end
        lines[1] = "fast-forward days processed=" .. tostring(steps)
        lines[2] = live.describe(tostring(args.id or "")) or ""
    elseif action == "base" then
        local ok, stage = live.rebase(tostring(args.id or ""))
        if not ok then return { ok = false, reason = stage } end
        lines[1] = "baseline floor stage=" .. tostring(stage)
        lines[2] = live.describe(tostring(args.id or "")) or ""
    elseif action == "loot" then
        local spec = { kind = tostring(args.kind or "cloth"), item = tostring(args.item or ""), rounds = tonumber(args.rounds), force = args.force == true }
        local ok, why = live.testLoot(tostring(args.id or ""), spec)
        lines[1] = "loot " .. spec.kind .. " " .. spec.item .. " -> " .. tostring(ok) .. " " .. tostring(why)
        lines[2] = live.describe(tostring(args.id or "")) or ""
    elseif action == "share" then
        local ok, moved = live.testShare(tostring(args.id or ""), tostring(args.other or ""))
        if not ok then return { ok = false, reason = moved } end
        lines[1] = "share moved=" .. tostring(moved)
    elseif action == "qa" then
        lines[1] = evolution.qaLine()
    else
        return { ok = false, reason = "unknown_action" }
    end
    lines[#lines + 1] = evolution.qaLine()
    for index = 1, #lines do print("[ALIFE-EVOLUTION] " .. lines[index]) end
    return { ok = true, lines = lines }
end

function Admin.handle(Service, player, args)
    local answer = Admin.run(args)
    Service.sendReply(player, "adminEvolutionResult", answer)
    return answer.ok == true
end

return Admin
