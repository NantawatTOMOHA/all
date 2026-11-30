require "ProjectALife/Companions/ALifeCompanions"
require "ProjectALife/Companions/ALifeCompanionInventory"

ProjectALife = ProjectALife or {}

local Srv = { installed = false, gate = {}, metrics = { snapshots = 0, ok = 0, refused = 0 } }
ProjectALife.CompanionInventoryServer = Srv

function Srv.inv()
    return ProjectALife.CompanionInventory
end

function Srv.companions()
    return ProjectALife.Companions
end

function Srv.container(character)
    if character == nil or type(character.getInventory) ~= "function" then return nil end
    local ok, container = pcall(character.getInventory, character)
    if ok then return container end
    return nil
end

function Srv.items(container)
    local out = {}
    if container == nil then return out end
    pcall(function()
        local list = container:getItems()
        for index = 0, list:size() - 1 do out[#out + 1] = list:get(index) end
    end)
    return out
end

function Srv.call(item, name, fallback)
    local value = fallback
    pcall(function() value = item[name](item) end)
    if value == nil then return fallback end
    return value
end

function Srv.fullType(item)
    return tostring(Srv.call(item, "getFullType", ""))
end

function Srv.weightOf(item)
    local value = tonumber(Srv.call(item, "getActualWeight", 0)) or 0
    if value ~= value then return 0 end
    return value
end

function Srv.isWeapon(item)
    if type(instanceof) ~= "function" then return false end
    local ok, yes = pcall(instanceof, item, "HandWeapon")
    return ok and yes == true
end

function Srv.isCurrent(shell, item)
    local weapons = ProjectALife.Weapons
    if weapons == nil or type(weapons.current) ~= "function" then return false end
    local ok, current = pcall(weapons.current, shell)
    return ok and current ~= nil and current == item
end

function Srv.isWorn(shell, item)
    local worn = false
    pcall(function() worn = shell:isEquippedClothing(item) == true end)
    if worn then return true end
    pcall(function() worn = shell:isEquipped(item) == true and not Srv.isWeapon(item) end)
    return worn
end

function Srv.released(item)
    local c = Srv.companions()
    local data = nil
    pcall(function() data = item:getModData() end)
    local stamp = type(data) == "table" and tonumber(data.ProjectALifeSheetRelease) or nil
    if stamp == nil then return false end
    return c.worldHours() - stamp <= Srv.inv().releaseHours
end

function Srv.capacity(character, container)
    local cap = nil
    pcall(function() cap = tonumber(container:getEffectiveCapacity(character)) end)
    if cap == nil or cap <= 0 then pcall(function() cap = tonumber(character:getMaxWeight()) end) end
    if cap == nil or cap <= 0 then cap = Srv.inv().fallbackCapacity end
    local carried = 0
    pcall(function() carried = tonumber(container:getCapacityWeight()) or 0 end)
    return cap, carried
end

function Srv.rowFor(shell, item)
    local inv = Srv.inv()
    local display, category = nil, nil
    pcall(function() display = item:getDisplayCategory() end)
    pcall(function() category = item:getCategory() end)
    local name = tostring(Srv.call(item, "getDisplayName", Srv.fullType(item)))
    local row = { t = Srv.fullType(item), n = name, c = 1, w = Srv.weightOf(item), cat = inv.classify(display, category) }
    if Srv.isWeapon(item) then
        row.wp = true
        if Srv.isCurrent(shell, item) then
            row.cur = true
            if Srv.released(item) then row.rel = true end
        end
    end
    if Srv.isWorn(shell, item) then row.wn = true end
    return row
end

function Srv.snapshot(shell, canEdit)
    local inv = Srv.inv()
    local container = Srv.container(shell)
    if container == nil then return nil end
    local rows, index = {}, {}
    for _, item in ipairs(Srv.items(container)) do
        local row = Srv.rowFor(shell, item)
        local key = row.t .. (row.cur and "!c" or "") .. (row.wn and "!w" or "")
        local seen = index[key]
        if seen ~= nil then
            seen.c = seen.c + 1
        else
            row.sec = inv.sectionIndex(row.cat)
            index[key] = row
            rows[#rows + 1] = row
        end
    end
    table.sort(rows, inv.compare)
    local more = 0
    while #rows > inv.snapshotMax do
        table.remove(rows)
        more = more + 1
    end
    for _, row in ipairs(rows) do row.sec = nil end
    local cap, carried = Srv.capacity(shell, container)
    Srv.metrics.snapshots = Srv.metrics.snapshots + 1
    return { rows = rows, weight = carried, cap = cap, more = more, edit = canEdit == true }
end

function Srv.admin(player)
    local debug = ProjectALife.DebugService
    if debug == nil or type(debug.authorizedPlayer) ~= "function" then return false end
    local ok, yes = pcall(debug.authorizedPlayer, player)
    return ok and yes == true
end

function Srv.groupMate(player, ownerKey)
    if type(Faction) ~= "table" or type(Faction.getPlayerFaction) ~= "function" or type(getPlayerFromUsername) ~= "function" then return false end
    local ok, yes = pcall(function()
        local owner = getPlayerFromUsername(ownerKey)
        if owner == nil then return false end
        local a, b = Faction.getPlayerFaction(player), Faction.getPlayerFaction(owner)
        return a ~= nil and b ~= nil and a == b
    end)
    return ok and yes == true
end

function Srv.access(player, entry)
    local c = Srv.companions()
    local key = c.playerKey(player)
    local owner = entry ~= nil and key ~= nil and entry.owner == key
    local admin = Srv.admin(player)
    return owner, admin, (not owner) and (not admin) and entry ~= nil and Srv.groupMate(player, entry.owner)
end

function Srv.match(shell, container, args)
    local out = {}
    for _, item in ipairs(Srv.items(container)) do
        if Srv.fullType(item) == args.t then
            local current = Srv.isCurrent(shell, item)
            local worn = Srv.isWorn(shell, item)
            local wantCurrent = args.cur == true
            local wantWorn = args.wn == true
            if current == wantCurrent and worn == wantWorn then out[#out + 1] = item end
        end
    end
    return out
end

function Srv.matchPlayer(player, container, fullType)
    local out = {}
    for _, item in ipairs(Srv.items(container)) do
        if Srv.fullType(item) == fullType then
            local equipped = false
            pcall(function() equipped = player:isEquipped(item) == true end)
            if not equipped then out[#out + 1] = item end
        end
    end
    return out
end

function Srv.sync(source, destination, item)
    if type(isServer) == "function" and isServer() then
        if type(sendRemoveItemFromContainer) == "function" then pcall(sendRemoveItemFromContainer, source, item) end
        if type(sendAddItemToContainer) == "function" then pcall(sendAddItemToContainer, destination, item) end
    end
end

function Srv.move(source, destination, items, limit)
    local moved = 0
    for _, item in ipairs(items) do
        if moved >= limit then break end
        local ok = pcall(function()
            source:Remove(item)
            destination:AddItem(item)
        end)
        if ok then
            Srv.sync(source, destination, item)
            moved = moved + 1
        end
    end
    return moved
end

function Srv.drop(shell, source, items, limit)
    local square = nil
    pcall(function() square = shell:getCurrentSquare() end)
    if square == nil then return 0 end
    local dropped = 0
    for _, item in ipairs(items) do
        if dropped >= limit then break end
        local ok = pcall(function()
            source:Remove(item)
            square:AddWorldInventoryItem(item, 0.5, 0.5, 0)
        end)
        if ok then dropped = dropped + 1 end
    end
    return dropped
end

function Srv.log(op, item, result)
    print("[ALIFE] companion_item " .. tostring(op) .. " item=" .. tostring(item) .. " " .. tostring(result))
end

function Srv.dropCount(inv, ctx, args)
    local count = math.min(ctx.count, tonumber(args.n) or inv.maxPerClick)
    local lab = ProjectALife.Experiments
    if lab ~= nil and lab.enabled("audfix_a15_dropcap") == true then
        count = inv.fit(count, 0, nil)
    end
    return count
end

function Srv.reply(player, uid, op, ok, reason, count)
    local sheet = ProjectALife.CompanionSheetServer
    local c = Srv.companions()
    local facts = sheet ~= nil and sheet.build(uid, player, true) or nil
    return c.reply(player, "companionSheet", { uid = uid, sheet = facts or {}, note = { op = op, ok = ok == true, reason = reason, count = count } })
end

function Srv.refusal(ok, reason)
    if ok then return nil end
    return reason
end

function Srv.finish(player, uid, args, ok, reason, count)
    if ok then
        Srv.metrics.ok = Srv.metrics.ok + 1
        Srv.log(args.op, args.t, "ok")
    else
        Srv.metrics.refused = Srv.metrics.refused + 1
        Srv.log(args.op, args.t, tostring(reason))
    end
    Srv.reply(player, uid, args.op, ok, reason, count)
    return ok
end

function Srv.context(player, shell, entry, args)
    local inv = Srv.inv()
    local c = Srv.companions()
    local owner, admin = Srv.access(player, entry)
    local ctx = { enabled = inv.enabled() and ProjectALife.CompanionSheetData.enabled(), alive = shell ~= nil, owner = owner, admin = admin,
        distance = shell ~= nil and c.flatDistance(player, shell) or 99, count = 0 }
    return ctx
end

function Srv.act(player, args)
    local inv = Srv.inv()
    local c = Srv.companions()
    local uid = type(args.uid) == "string" and args.uid or ""
    local op = type(args.op) == "string" and args.op or ""
    args.op, args.t = op, type(args.t) == "string" and args.t or ""
    local actors = ProjectALife.ActorRegistry
    local entry = c.entry(actors ~= nil and actors.read(uid) or nil)
    local shell = entry ~= nil and c.shellOf(uid) or nil
    if entry == nil then return Srv.finish(player, uid, args, false, "gone") end
    local ctx = Srv.context(player, shell, entry, args)
    local early = inv.refuse(op, { enabled = ctx.enabled, alive = ctx.alive, owner = ctx.owner, admin = ctx.admin, distance = ctx.distance, count = 1, weapon = true })
    if early ~= nil and early ~= "not_weapon" then return Srv.finish(player, uid, args, false, early) end
    local now = c.nowMs()
    if now < (Srv.gate[uid] or 0) then return Srv.finish(player, uid, args, false, "busy") end
    Srv.gate[uid] = now + inv.gapMs
    local theirs, mine = Srv.container(shell), Srv.container(player)
    if theirs == nil or mine == nil then return Srv.finish(player, uid, args, false, "gone") end
    if op == "give" then
        local items = Srv.matchPlayer(player, mine, args.t)
        ctx.count = #items
        local unit = ctx.count > 0 and Srv.weightOf(items[1]) or 0
        local cap, carried = Srv.capacity(shell, theirs)
        local count = inv.fit(math.min(ctx.count, tonumber(args.n) or inv.maxPerClick), unit, cap - carried)
        ctx.room, ctx.weight = cap - carried, count * unit
        local reason = inv.refuse(op, ctx)
        if reason == nil and count <= 0 then reason = "too_heavy" end
        if reason ~= nil then return Srv.finish(player, uid, args, false, reason) end
        local moved = Srv.move(mine, theirs, items, count)
        return Srv.finish(player, uid, args, moved > 0, Srv.refusal(moved > 0, "no_item"), moved)
    end
    local items = Srv.match(shell, theirs, args)
    ctx.count = #items
    local first = items[1]
    ctx.weapon = first ~= nil and Srv.isWeapon(first)
    ctx.current = args.cur == true
    ctx.worn = args.wn == true
    ctx.released = first ~= nil and Srv.released(first)
    local weapons = ProjectALife.Weapons
    if op == "equip" and first ~= nil and weapons ~= nil and type(weapons.barred) == "function" then
        local ok, barred = pcall(weapons.barred, shell, first)
        ctx.barred = ok and barred == true
    end
    if op == "take" then
        local cap, carried = Srv.capacity(player, mine)
        local unit = first ~= nil and Srv.weightOf(first) or 0
        local count = inv.fit(math.min(ctx.count, tonumber(args.n) or inv.maxPerClick), unit, cap - carried)
        ctx.room, ctx.weight = cap - carried, count * unit
        local reason = inv.refuse(op, ctx)
        if reason == nil and count <= 0 then reason = "too_heavy" end
        if reason ~= nil then return Srv.finish(player, uid, args, false, reason) end
        local moved = Srv.move(theirs, mine, items, count)
        if moved > 0 and weapons ~= nil and ctx.current then pcall(weapons.select, shell, nil) end
        return Srv.finish(player, uid, args, moved > 0, Srv.refusal(moved > 0, "no_item"), moved)
    end
    local reason = inv.refuse(op, ctx)
    if reason ~= nil then return Srv.finish(player, uid, args, false, reason) end
    if op == "drop" then
        local dropped = Srv.drop(shell, theirs, items, Srv.dropCount(inv, ctx, args))
        return Srv.finish(player, uid, args, dropped > 0, Srv.refusal(dropped > 0, "no_item"), dropped)
    end
    if op == "equip" then
        if weapons == nil or type(weapons.select) ~= "function" then return Srv.finish(player, uid, args, false, "bad_op") end
        local slot = type(weapons.slot) == "function" and weapons.slot(first) or nil
        local ok = pcall(weapons.select, shell, first, slot)
        return Srv.finish(player, uid, args, ok, Srv.refusal(ok, "barred"), 1)
    end
    local data = nil
    pcall(function() data = first:getModData() end)
    if type(data) ~= "table" then return Srv.finish(player, uid, args, false, "no_item") end
    data.ProjectALifeSheetRelease = c.worldHours()
    if weapons ~= nil and type(weapons.select) == "function" then pcall(weapons.select, shell, nil) end
    return Srv.finish(player, uid, args, true, nil, 1)
end

function Srv.install()
    local c = Srv.companions()
    if c == nil or Srv.installed then return false end
    Srv.installed = true
    local baseHandle = c.handle
    c.handle = function(command, player, args)
        if command == "companionItem" then return Srv.act(player, args) end
        return baseHandle(command, player, args)
    end
    return true
end

Srv.install()

return Srv
