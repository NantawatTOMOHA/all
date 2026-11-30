ProjectALife = ProjectALife or {}

local Admin = {
    resultCommand = "adminEggsResult",
    metrics = { asked = 0, refused = 0 },
}
ProjectALife.EggAdmin = Admin

Admin.reasons = {
    egg_alive = "an egg is already alive",
    unknown_egg = "no such egg",
    no_player = "no player found for this request",
    no_eggs = "the registry is empty",
}

function Admin.reasonText(reason)
    local text = Admin.reasons[reason]
    if text ~= nil then return text end
    return tostring(reason)
end

function Admin.reply(Service, player, payload)
    if payload.ok ~= true then Admin.metrics.refused = Admin.metrics.refused + 1 end
    Service.sendReply(player, Admin.resultCommand, payload)
    return payload.ok == true
end

function Admin.handle(Service, player, args)
    Admin.metrics.asked = Admin.metrics.asked + 1
    local action = type(args) == "table" and args.action or nil
    local eggs = ProjectALife.EasterEggs
    if eggs == nil then
        return Admin.reply(Service, player, { ok = false, action = action, reason = "eggs_unavailable", text = "Eggs are not loaded" })
    end
    if action == "spawn" then
        local ok, result = eggs.adminSpawn(player, args.id)
        if ok then
            return Admin.reply(Service, player, { ok = true, action = action, id = result, text = "Egg spawned: " .. tostring(result) })
        end
        return Admin.reply(Service, player, { ok = false, action = action, reason = tostring(result),
            text = "Egg refused: " .. Admin.reasonText(result) })
    end
    if action == "list" then
        local lines = eggs.listSeen()
        for _, line in ipairs(lines) do print("[ALIFE-EGG] seen " .. line) end
        return Admin.reply(Service, player, { ok = true, action = action, lines = lines, text = "Eggs: " .. table.concat(lines, ", ") })
    end
    if action == "clear" then
        local count = eggs.clearSeen()
        return Admin.reply(Service, player, { ok = true, action = action, count = count, text = "Egg memory cleared (" .. tostring(count) .. " rows)" })
    end
    if action == "remove" then
        local count = eggs.adminRemove()
        return Admin.reply(Service, player, { ok = true, action = action, count = count, text = "Live eggs removed: " .. tostring(count) })
    end
    return Admin.reply(Service, player, { ok = false, action = tostring(action), reason = "eggs_action_unknown", text = "Unknown egg action" })
end

return Admin
