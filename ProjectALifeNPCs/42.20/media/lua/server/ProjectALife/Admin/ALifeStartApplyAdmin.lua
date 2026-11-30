require "ProjectALife/Records/ALifeStartApply"

ProjectALife = ProjectALife or {}

local Admin = {}
ProjectALife.StartApplyAdmin = Admin

function Admin.tiers(args)
    local start = ProjectALife.StartApply
    local store = start.store()
    local live = start.liveSource()
    local difficulty = start.tier(args.difficulty, nil)
    local population = start.tier(args.population, nil)
    if difficulty == nil and store ~= nil then difficulty = start.tier(store.difficulty, nil) end
    if population == nil and store ~= nil then population = start.tier(store.population, nil) end
    if difficulty == nil then difficulty = start.tier(live.Preset_Difficulty, start.defaultTier()) end
    if population == nil then population = start.tier(live.Preset_Population, 3) end
    return difficulty, population
end

function Admin.storeLine(store)
    if store == nil then return "save flag: no mod data" end
    return "save flag applied=" .. tostring(store.applied) .. " mode=" .. tostring(store.mode) .. " source=" .. tostring(store.source)
        .. " diff=" .. tostring(store.difficulty) .. " pop=" .. tostring(store.population) .. " spawn=" .. tostring(store.spawn)
        .. " enforce=" .. tostring(store.enforce)
end

function Admin.run(player, args)
    local start = ProjectALife.StartApply
    args = type(args) == "table" and args or {}
    if not start.lab("startapply_admin") or not start.lab("startapply_core") then return { ok = false, reason = "feature_off" } end
    local action = tostring(args.action or "status")
    local lines = {}
    if action == "status" then
        lines[1] = start.qaLine()
        lines[2] = Admin.storeLine(start.store())
    elseif action == "reapply" or action == "apply" then
        local store = start.store()
        if store ~= nil and store.source == "kept" and args.force ~= true and args.difficulty == nil and args.population == nil then
            start.metrics.refused = start.metrics.refused + 1
            return { ok = false, reason = "kept_custom", text = "This save keeps the custom sandbox values, nothing re-applied" }
        end
        local difficulty, population = Admin.tiers(args)
        local record, reason = start.applyNow(start.gameMode(), { difficulty = difficulty, population = population }, nil, "admin")
        if record == nil then return { ok = false, reason = reason or "failed", text = "Start settings not applied: " .. tostring(reason) } end
        lines[1] = "re-applied difficulty=" .. tostring(difficulty) .. " population=" .. tostring(population)
        lines[2] = start.qaLine()
    else
        return { ok = false, reason = "unknown_action" }
    end
    for index = 1, #lines do print("[ALIFE-START] admin " .. lines[index]) end
    return { ok = true, lines = lines, text = lines[1] }
end

function Admin.handle(Service, player, args)
    local answer = Admin.run(player, args)
    Service.sendReply(player, "adminStartApplyResult", answer)
    return answer.ok == true
end

return Admin
