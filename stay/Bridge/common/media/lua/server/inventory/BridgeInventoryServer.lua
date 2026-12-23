if not isServer() then return end

local function failLine(cmd, why, who, item, dest)
    return string.format("ev=transfer.fail cmd=%s why=%s who=%s item=%s dest=%s",
        tostring(cmd), tostring(why), tostring(who), tostring(item), tostring(dest))
end

local function failKey(cmd, why, who, item)
    return tostring(cmd) .. "|" .. tostring(why) .. "|" .. tostring(who) .. "|" .. tostring(item)
end

local function register()
    if BridgeServer == nil or BridgeServer.Commands == nil then return end
BridgeServer.Commands.outfit = function(player, args)
    local rec = BridgeServer.record(player:getUsername())


    local items = BridgeItems.text(args.items)
    if type(items) ~= "string" or #items > BridgeItems.MAX_LENGTH then return end


    if type(args.iseq) == "number" and type(rec.iseq) == "number" and args.iseq < rec.iseq then return end
    if items ~= BridgeItems.text(rec.items) then
        BridgeItems.set(rec, items)
        rec.saved = 1
        BridgeServer.transmit()
    end
end



BridgeServer.Commands.gift = function(player, args)
    local who = player:getUsername()
    local rec = BridgeServer.record(who)
    local rel = BridgeData.relOf(rec)
    local item = args and args.item
    local hours = 0
    pcall(function() hours = getGameTime():getWorldAgeHours() end)

    if not BridgeServer.GIFTS[item] or (rec.bodyId == nil and not BridgeServer.inCarWith(player, rec)) or (rel.f or 0) < 35 then
        BridgeServer.logFailOnce(failKey("gift", "not allowed", who, item), failLine("gift", "not allowed", who, item, nil))
        sendServerCommand(player, "Bridge", "gifted", { ok = false })
        return
    end
    if hours < (rel.giftAt or 0) then
        BridgeServer.logFailOnce(failKey("gift", "cooldown", who, item), failLine("gift", "cooldown", who, item, nil))
        sendServerCommand(player, "Bridge", "gifted", { ok = false, wait = true, giftAt = rel.giftAt })
        return
    end
    local given = nil
    pcall(function()
        local inv = player:getInventory()
        given = inv:AddItem(item)
        if given ~= nil then sendAddItemToContainer(inv, given) end
    end)
    if given == nil then
        BridgeServer.logFailOnce(failKey("gift", "add failed", who, item), failLine("gift", "add failed", who, item, nil))
        sendServerCommand(player, "Bridge", "gifted", { ok = false })
        return
    end
    rel.giftAt = hours + 36 + ZombRand(24)
    BridgeServer.transmit()
    BridgeServer.log("gift " .. tostring(item) .. " to " .. tostring(who))
    sendServerCommand(player, "Bridge", "gifted", { ok = true, item = item, giftAt = rel.giftAt })
end






BridgeServer.Commands.give = function(player, args)
    local ids = args.ids
    if type(ids) ~= "table" then ids = (args.id ~= nil) and { args.id } or {} end
    local function fail(why, id)
        local failId = id or args.id
        BridgeServer.logFailOnce(failKey("give", why, player:getUsername(), failId),
            failLine("give", why, player:getUsername(), failId, nil))
        sendServerCommand(player, "Bridge", "giveFailed", { id = failId, ids = ids, token = args.token, why = why })
    end
    local rec = BridgeServer.record(player:getUsername())
    if rec.bodyId == nil and not rec.parked then return fail("no body") end
    if #ids == 0 then return fail("no item") end
    local srcC = nil
    if type(args.srcRef) == "table" then
        pcall(function()
            local ref = args.srcRef
            local _, sq = BridgeServer.companionAtRelaxed(player, ref, 6)
            if sq == nil then return end
            local c = BridgeServer.resolveRef(sq, ref, player)
            if c == nil then return end
            if SafeHouse ~= nil and SafeHouse.isSafeHouse ~= nil and c:getSourceGrid() ~= nil
                and SafeHouse.isSafeHouse(c:getSourceGrid(), player:getUsername(), true) then return end
            srcC = c
        end)
        if srcC == nil then return fail("not at source") end
    end
    local found = {}
    for i = 1, #ids do
        local wantId = ids[i]
        local item, container = nil, nil
        if srcC ~= nil then
            pcall(function()
                local list = srcC:getItems()
                for j = 0, list:size() - 1 do
                    local it = list:get(j)
                    if it ~= nil and (wantId == nil or it:getID() == wantId) then item, container = it, srcC break end
                end
            end)
            if item == nil then return fail("not at source", wantId) end
        else
            pcall(function() item = player:getInventory():getItemWithIDRecursiv(wantId) end)
            if item == nil then return fail("not in inventory", wantId) end
            local equipped = false
            pcall(function()
                equipped = player:isEquipped(item) or player:getPrimaryHandItem() == item or player:getSecondaryHandItem() == item
            end)
            if equipped then return fail("equipped", wantId) end
            container = item:getContainer()
        end
        found[i] = { item = item, container = container }
    end
    local list = BridgeItems.decode(rec.items or "")
    local recs = {}
    for i = 1, #found do
        recs[i] = BridgeItems.record(found[i].item, true)
        BridgeServer.flatten(recs[i], nil, list)
    end
    local items = BridgeItems.encode(list)
    if BridgeItems.overBlock() then return fail("carrying too much") end
    if #BridgeItems.decode(items) ~= #list then return fail("snapshot full") end
    local ok, err = pcall(function()
        for i = 1, #found do
            local item, container = found[i].item, found[i].container
            pcall(function() player:removeAttachedItem(item) end)
            if container ~= nil then container:Remove(item) end
            sendRemoveItemFromContainer(container, item)
        end
    end)
    if not ok then return fail("remove failed: " .. tostring(err)) end
    BridgeItems.set(rec, items)
    rec.saved = 1
    rec.iseq = (rec.iseq or 0) + 1
    local outIds = {}
    for i = 1, #found do
        outIds[i] = found[i].item:getID()
        local added = {}
        BridgeServer.flatten(recs[i], nil, added)
        BridgeServer.journalNote("G", player:getUsername(), rec, found[i].item:getID(), added)
    end
    BridgeServer.transmit()
    sendServerCommand(player, "Bridge", "gave", { ids = outIds, recs = recs, token = args.token, iseq = rec.iseq })
    BridgeServer.log("give " .. tostring(recs[1] and recs[1].t) .. " x" .. tostring(#found) .. " from " .. tostring(player:getUsername()))
end




BridgeServer.Commands.fetchSupply = function(player, args)
    local who = player:getUsername()
    local rec = BridgeServer.record(who)
    local wantId = args.id
    local function fail(why)
        BridgeServer.logFailOnce(failKey("fetchSupply", why, who, wantId), failLine("fetchSupply", why, who, wantId, nil))
        sendServerCommand(player, "Bridge", "giveFailed",
            { id = wantId, ids = (wantId ~= nil) and { wantId } or {}, token = args.token, why = why })
    end
    if rec.bodyId == nil then return fail("no body") end
    local all = BridgeData.optionOf(rec, "homeAllFloors")
    local h = BridgeServer.homeRectOf(rec, all)
    if h == nil then return fail("no home") end
    local body = BridgeServer.bodies[who] or BridgeServer.currentBody(who, rec)
    if body == nil then return fail("no body") end
    local bx, by, bz = nil, nil, nil
    pcall(function() bx, by, bz = math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ()) end)
    if bx == nil then return fail("no position") end
    if not BridgeData.homeHas(h, bx, by, bz, BridgeServer.FETCH_MARGIN, all) then
        return fail("not at home")
    end

    if args.loose ~= nil then
        local ammoType = nil
        pcall(function()
            local gun = BridgeServer.gunItemFor(body, rec)
            if gun == nil and rec.gunType ~= nil then gun = instanceItem(rec.gunType) end
            if gun ~= nil then
                local desc = BridgeGunRules.describe(gun)
                ammoType = desc ~= nil and desc.ammoTypeKey or nil
            end
        end)
        if type(args.loose) ~= "string" or ammoType == nil or args.loose ~= ammoType then
            return fail("bad ammo type")
        end
        local want = math.floor(tonumber(args.take) or 0)
        if want < 1 then return fail("no ammo") end
        if want > 500 then want = 500 end
        local picked, available = BridgeServer.collectHomeItems(rec, body, player, ammoType, want)
        if available < 1 or #picked == 0 then return fail("no ammo") end
        local take = math.min(want, available)
        if instanceItem(ammoType) == nil then return fail("no ammo item") end
        local list = BridgeItems.decode(rec.items or "")
        local recs = {}
        for i = 1, take do
            local r = BridgeItems.record(instanceItem(ammoType), true)
            recs[i] = r
            BridgeServer.flatten(r, nil, list)
        end
        local encoded = BridgeItems.encode(list)
        if BridgeItems.overBlock() then return fail("carrying too much") end
        if #BridgeItems.decode(encoded) ~= #list then return fail("snapshot full") end
        local left = take
        for i = 1, #picked do
            if left <= 0 then break end
            local it, c = picked[i].item, picked[i].container
            local have = picked[i].count
            local use = math.min(have, left)
            if use >= have then
                pcall(function() c:Remove(it) end)
                pcall(function() sendRemoveItemFromContainer(c, it) end)
            else
                pcall(function() it:setCount(have - use) end)
                pcall(function() sendItemStats(it) end)
            end
            left = left - use
        end
        BridgeItems.set(rec, encoded)
        rec.saved = 1
        rec.iseq = (rec.iseq or 0) + 1
        local ids = {}
        local base = (rec.iseq or 0) * 1000
        for i = 1, take do ids[i] = -(base + i) - 1 end
        local got = {}
        for i = 1, take do BridgeServer.flatten(recs[i], nil, got) end
        BridgeServer.journalNote("G", who, rec, ids[1], got)
        BridgeServer.transmit()
        sendServerCommand(player, "Bridge", "gave",
            { ids = ids, recs = recs, token = args.token, iseq = rec.iseq })
        BridgeServer.log(string.format("fetchSupply: loose %s for %s, took %d/%d, left %d in home storage",
            tostring(ammoType), tostring(who), take, want, available - take))
        return
    end

    if wantId == nil then return fail("no item") end
    local item, container = BridgeServer.findHomeItem(rec, body, player, wantId)
    if item == nil or container == nil then return fail("not in home storage") end

    if args.takeOne == true then
        local full = nil
        pcall(function() full = item:getFullType() end)
        local singleType = "Base.CigaretteSingle"
        local single = instanceItem(singleType)
        if single == nil then return fail("no single item") end
        local list = BridgeItems.decode(rec.items or "")
        local r = BridgeItems.record(single, true)
        BridgeServer.flatten(r, nil, list)
        local items = BridgeItems.encode(list)
        if BridgeItems.overBlock() then return fail("carrying too much") end
        if #BridgeItems.decode(items) ~= #list then return fail("snapshot full") end
        local consumed = false
        local ok, err = pcall(function()
            local t = nil
            pcall(function() t = item:getType() end)
            if t == "CigarettePack" then
                local uses = 0
                pcall(function() uses = item:getCurrentUses() end)
                uses = tonumber(uses) or 0
                if uses > 1 then
                    item:setCurrentUses(uses - 1)
                    sendItemStats(item)
                    consumed = true
                elseif uses == 1 then
                    container:Remove(item)
                    sendRemoveItemFromContainer(container, item)
                    consumed = true
                end
            else
                container:Remove(item)
                sendRemoveItemFromContainer(container, item)
                consumed = true
            end
        end)
        if not ok or not consumed then
            BridgeServer.log("fetchSupply: takeOne failed for " .. tostring(who) .. ": " .. tostring(err))
            return fail("takeOne failed")
        end
        BridgeItems.set(rec, items)
        rec.saved = 1
        rec.iseq = (rec.iseq or 0) + 1
        local oneId = nil
        pcall(function() oneId = single:getID() end)
        if oneId == nil or oneId == 0 then oneId = -(rec.iseq or 0) - 1 end
        local got = {}
        BridgeServer.flatten(r, nil, got)
        BridgeServer.journalNote("G", who, rec, oneId, got)
        BridgeServer.transmit()
        sendServerCommand(player, "Bridge", "gave",
            { ids = { oneId }, recs = { r }, token = args.token, iseq = rec.iseq })
        BridgeServer.log(string.format("fetchSupply: took 1 cigarette from %s for %s, pack left in home storage",
            tostring(full), tostring(who)))
        return
    end

    if args.breakCarton == true then
        local full = nil
        pcall(function() full = item:getFullType() end)
        local breakdown, why, spec = nil, nil, nil
        pcall(function() breakdown, why, spec = BridgeGunRules.cartonBreakdown(full) end)
        local outputs = (spec ~= nil and type(spec.out) == "table") and #spec.out or 0
        if breakdown == nil then
            BridgeServer.log("fetchSupply: carton " .. tostring(full) .. " breakdown unsupported for " .. tostring(who)
                .. ": " .. tostring(why) .. " (out=" .. tostring(outputs) .. ", amount="
                .. tostring(spec ~= nil and spec.amount or "?") .. ")")
            return fail("unsupported carton breakdown")
        end
        local boxType = breakdown.out
        local count = breakdown.amount - 1
        local one = instanceItem(boxType)
        if one == nil then
            BridgeServer.log("fetchSupply: carton " .. tostring(full) .. " breakdown unsupported for " .. tostring(who)
                .. ": no item " .. tostring(boxType))
            return fail("unsupported carton breakdown")
        end
        local list = BridgeItems.decode(rec.items or "")
        local r = BridgeItems.record(one, true)
        BridgeServer.flatten(r, nil, list)
        local items = BridgeItems.encode(list)
        if BridgeItems.overBlock() then return fail("carrying too much") end
        if #BridgeItems.decode(items) ~= #list then return fail("snapshot full") end
        local added, addedCount, removed, removeSent = nil, 0, false, false
        local ok, err = pcall(function()
            local probe = instanceItem(boxType)
            if probe == nil or container:hasRoomFor(player, probe) == false
                    or container:isItemAllowed(probe) == false then
                error("no room")
            end
            container:Remove(item)
            removed = true
            sendRemoveItemFromContainer(container, item)
            removeSent = true
            pcall(function() added = container:AddItems(boxType, count) end)
            if added ~= nil then pcall(function() addedCount = added:size() end) end
            if addedCount < count then error("could only add " .. tostring(addedCount)) end
            sendAddItemsToContainer(container, added)
        end)
        if not ok then
            pcall(function()
                if added ~= nil then
                    for i = addedCount - 1, 0, -1 do
                        local box = added:get(i)
                        if box ~= nil then container:Remove(box) end
                    end
                end
                if removed then
                    container:AddItem(item)
                    if removeSent then sendAddItemToContainer(container, item) end
                end
            end)
            BridgeServer.log("fetchSupply: carton " .. tostring(full) .. " breakdown failed for " .. tostring(who)
                .. ": " .. tostring(err))
            return fail("no room for carton breakdown")
        end
        BridgeItems.set(rec, items)
        rec.saved = 1
        rec.iseq = (rec.iseq or 0) + 1
        local oneId = nil
        pcall(function() oneId = one:getID() end)
        if oneId == nil or oneId == 0 then oneId = -(rec.iseq or 0) - 1 end
        local got = {}
        BridgeServer.flatten(r, nil, got)
        BridgeServer.journalNote("G", who, rec, oneId, got)
        BridgeServer.transmit()
        sendServerCommand(player, "Bridge", "gave",
            { ids = { oneId }, recs = { r }, token = args.token, iseq = rec.iseq })
        BridgeServer.log(string.format("fetchSupply: carton %s for %s, left %d boxes in home storage, gave 1 box",
            tostring(full), tostring(who), count))
        return
    end

    local list = BridgeItems.decode(rec.items or "")
    local r = BridgeItems.record(item, true)
    BridgeServer.flatten(r, nil, list)
    local items = BridgeItems.encode(list)
    if BridgeItems.overBlock() then return fail("carrying too much") end
    if #BridgeItems.decode(items) ~= #list then return fail("snapshot full") end
    local ok, err = pcall(function()
        container:Remove(item)
        sendRemoveItemFromContainer(container, item)
    end)
    if not ok then return fail("remove failed: " .. tostring(err)) end
    BridgeItems.set(rec, items)
    rec.saved = 1
    rec.iseq = (rec.iseq or 0) + 1
    local outIds = { item:getID() }
    local added = {}
    BridgeServer.flatten(r, nil, added)
    BridgeServer.journalNote("G", who, rec, item:getID(), added)
    BridgeServer.transmit()
    sendServerCommand(player, "Bridge", "gave", { ids = outIds, recs = { r }, token = args.token, iseq = rec.iseq })
    BridgeServer.log("fetch " .. tostring(r.t) .. " from home storage for " .. tostring(who))
end




BridgeServer.Commands.fetchSeeds = function(player, args)
    local who = player:getUsername()
    local rec = BridgeServer.record(who)
    local kind = args.kind
    local function fail(why)
        BridgeServer.logFailOnce(failKey("fetchSeeds", why, who, kind), failLine("fetchSeeds", why, who, kind, nil))
    end
    if BridgeGardening == nil or BridgeItems == nil then return fail("not loaded") end
    if rec.bodyId == nil then return fail("no body") end
    local all = BridgeData.optionOf(rec, "homeAllFloors")
    local h = BridgeServer.homeRectOf(rec, all)
    if h == nil then return fail("no home") end
    local body = BridgeServer.bodies[who] or BridgeServer.currentBody(who, rec)
    if body == nil then return fail("no body") end
    local bx, by, bz = nil, nil, nil
    pcall(function() bx, by, bz = math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ()) end)
    if bx == nil then return fail("no position") end
    if not BridgeData.homeHas(h, bx, by, bz, BridgeServer.FETCH_MARGIN, all) then return fail("not at home") end
    local types = BridgeGardening.seedTypesOf(kind)
    if #types == 0 then return fail("bad kind") end
    local want = math.floor(tonumber(args.want) or 0)
    if want < 1 then return fail("no want") end
    if want > 200 then want = 200 end
    local seedType = nil
    for i = 1, #types do
        if instanceItem(types[i]) ~= nil then
            seedType = types[i]
            break
        end
    end
    if seedType == nil then return fail("no seed item") end
    local picked, available = BridgeServer.collectHomeItems(rec, body, player, types, want)
    if available < want then
        local entry = BridgeGardening.seedTable().byKind[kind]
        local packets = entry ~= nil and entry.packets or {}
        if #packets > 0 then
            local needPacks = math.ceil((want - available) / (BridgeGardening.SEEDS_PER_PACKET or 5))
            local packs = BridgeServer.collectHomeItems(rec, body, player, packets, needPacks)
            local opened = 0
            for i = 1, #packs do
                if opened >= needPacks then break end
                local item, cont = packs[i].item, packs[i].container
                local full = nil
                pcall(function() full = item ~= nil and item:getFullType() or nil end)
                local info = BridgeGardening.packetInfo(full)
                if info ~= nil and BridgeServer.splitHomePacket(player, cont, item, info) then
                    opened = opened + 1
                end
            end
            if opened > 0 then
                picked, available = BridgeServer.collectHomeItems(rec, body, player, types, want)
            end
        end
    end
    if available < 1 or #picked == 0 then return fail("no seeds") end
    local take = math.min(want, available)
    local list = BridgeItems.decode(rec.items or "")
    local recs = {}
    local made = 0
    for i = 1, #picked do
        if made >= take then break end
        local it = picked[i].item
        local full = nil
        pcall(function() full = it ~= nil and it:getFullType() or nil end)
        local have = picked[i].count
        local use = math.min(have, take - made)
        if full ~= nil then
            for _ = 1, use do
                local r = BridgeItems.record(instanceItem(full), true)
                recs[#recs + 1] = r
                BridgeServer.flatten(r, nil, list)
                made = made + 1
            end
        end
    end
    if made < take then return fail("no seed item") end
    local encoded = BridgeItems.encode(list)
    if BridgeItems.overBlock() then return fail("carrying too much") end
    if #BridgeItems.decode(encoded) ~= #list then return fail("snapshot full") end
    local left = take
    for i = 1, #picked do
        if left <= 0 then break end
        local it, c = picked[i].item, picked[i].container
        local have = picked[i].count
        local use = math.min(have, left)
        if use >= have then
            pcall(function() c:Remove(it) end)
            pcall(function() sendRemoveItemFromContainer(c, it) end)
        else
            pcall(function() it:setCount(have - use) end)
            pcall(function() sendItemStats(it) end)
        end
        left = left - use
    end
    BridgeItems.set(rec, encoded)
    rec.saved = 1
    rec.iseq = (rec.iseq or 0) + 1
    local ids = {}
    local base = (rec.iseq or 0) * 1000
    for i = 1, take do ids[i] = -(base + i) - 1 end
    BridgeServer.transmit()
    sendServerCommand(player, "Bridge", "gave",
        { ids = ids, recs = recs, token = args.token, iseq = rec.iseq })
    BridgeServer.log(string.format("fetchSeeds: %d of %s for %s, left %d in home storage",
        take, tostring(kind), tostring(who), available - take))
end


BridgeServer.Commands.take = function(player, args)
    local who = player:getUsername()
    local rec = BridgeServer.record(who)
    local recs = args.recs
    if type(recs) ~= "table" then recs = (type(args.rec) == "table") and { args.rec } or {} end
    local function answer(ok, ids, why, direct, home)
        if args.token ~= nil then
            sendServerCommand(player, "Bridge", "took", { token = args.token, ok = ok, ids = ids, id = (ids and ids[1]) or nil,
                why = why, iseq = rec.iseq, direct = direct == true, home = home == true })
        end
    end
    if #recs == 0 or type(recs[1]) ~= "table" or type(recs[1].t) ~= "string" then
        BridgeServer.logFailOnce(failKey("take", "no record", who, nil), failLine("take", "no record", who, nil, nil))
        return answer(false, nil, "no record")
    end
    if rec.bodyId == nil and args.returnId == nil and not rec.parked then
        BridgeServer.logFailOnce(failKey("take", "no body", who, nil), failLine("take", "no body", who, nil, nil))
        return answer(false, nil, "no body")
    end
    local list = BridgeItems.decode(rec.items or "")
    if args.deposit == true then
        local function refText()
            local r = args.destRef
            if type(r) ~= "table" then return "?" end
            return string.format("%s@%s,%s,%s", tostring(r.kind), tostring(r.x), tostring(r.y), tostring(r.z))
        end
        local function fail(reason)
            BridgeServer.logFailOnce(failKey("take.deposit", reason, who, nil),
                failLine("take.deposit", reason, who, nil, refText()))
            return answer(false, nil, reason)
        end
        if type(args.destRef) ~= "table" then return fail("no destination") end
        local body = BridgeServer.bodies[who] or BridgeServer.currentBody(who, rec)
        if body == nil then return fail("no body") end
        local ref = args.destRef
        local destSq = nil
        if args.home == true then
            if ref.kind == "body" or ref.kind == "floor" then return fail("not a storage container") end
            local member = BridgeData.storeRefInList(rec, ref)
            BridgeServer.log(string.format("deposit home ref=%s member=%s", refText(), tostring(member)))
            if not member then return fail("not marked storage") end
        end
        if args.home == true then
            local all = BridgeData.optionOf(rec, "homeAllFloors")
            local h = BridgeServer.homeRectOf(rec, all)
            if h == nil then return fail("no home") end
            local bx, by, bz = nil, nil, nil
            pcall(function() bx, by, bz = math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ()) end)
            if bx == nil then return fail("no position") end
            if not BridgeData.homeHas(h, bx, by, bz, 0, all) then return fail("not at home") end
            if tonumber(ref.x) == nil or tonumber(ref.y) == nil or tonumber(ref.z) == nil then
                return fail("bad destination")
            end
            if not BridgeData.homeHas(h, ref.x, ref.y, ref.z, 0, all) then
                return fail("destination outside home")
            end
            pcall(function() destSq = getCell():getGridSquare(math.floor(ref.x), math.floor(ref.y), math.floor(ref.z)) end)
        else
            local _, sq = BridgeServer.companionAtRelaxed(player, ref, 6)
            destSq = sq
        end
        if destSq == nil then return fail("no destination square") end
        local destC = BridgeServer.resolveRef(destSq, ref, player)
        if destC == nil then return fail("no destination") end
        local out = list
        for i = 1, #recs do
            local idx = BridgeServer.matchRecord(out, recs[i], nil)
            if idx == nil then return fail("not in body snapshot") end
            out = BridgeServer.removeSubtree(out, idx)
        end
        local wsum = 0
        for i = 1, #recs do
            local probe = instanceItem(recs[i].t)
            if probe == nil then return fail("bad item") end
            local allowed = true
            pcall(function() allowed = destC:isItemAllowed(probe) ~= false end)
            if not allowed then return fail("item not allowed") end
            local w = 0
            pcall(function() w = probe:getUnequippedWeight() or 0 end)
            w = (tonumber(w) or 0) + ((recs[i].fl ~= nil and tonumber(recs[i].fa)) or 0)
            wsum = wsum + w
        end
        local free = nil
        pcall(function() free = destC:getEffectiveCapacity(player) - destC:getContentsWeight() end)
        local cap, load = nil, nil
        pcall(function()
            cap = destC:getEffectiveCapacity(player)
            load = destC:getContentsWeight()
        end)
        BridgeServer.log(string.format("deposit check n=%d dest=%s type=%s wsum=%.2f free=%s cap=%s load=%s",
            #recs, refText(), tostring(destC:getType()), wsum, tostring(free), tostring(cap), tostring(load)))
        if type(free) ~= "number" or wsum > free + 0.001 then return fail("no room") end
        local made = {}
        local ok, err = pcall(function()
            for i = 1, #recs do
                local item = BridgeItems.make(destC, recs[i])
                if item == nil then error("AddItem returned nil") end
                pcall(function() sendAddItemToContainer(destC, item) end)
                pcall(function() sendItemStats(item) end)
                made[#made + 1] = item
            end
        end)
        if not ok then
            for i = 1, #made do
                local item = made[i]
                pcall(function() destC:Remove(item) end)
                pcall(function() sendRemoveItemFromContainer(destC, item) end)
            end
            BridgeServer.log("deposit take failed: " .. tostring(err))
            return fail(tostring(err))
        end
        BridgeItems.set(rec, BridgeItems.encode(out))
        rec.saved = 1
        rec.iseq = (rec.iseq or 0) + 1
        local outIds = {}
        for i = 1, #made do
            outIds[i] = made[i]:getID()
            local gone = {}
            BridgeServer.flatten(recs[i], nil, gone)
            BridgeServer.journalNote("T", who, rec, outIds[i], gone)
        end
        BridgeServer.transmit()
        answer(true, outIds, nil, true, args.home == true)
        BridgeServer.log(string.format("deposit take %d item(s) by %s dest=%s home=%s", #made, tostring(who), refText(),
            tostring(args.home == true)))
        return
    end
    local flags = { w = args.w == true, h = tonumber(args.h), top = args.top == true }
    local out = list
    for i = 1, #recs do
        local idx = BridgeServer.matchRecord(out, recs[i], args.returnId == nil and flags or nil)
        if idx == nil then
            BridgeServer.logFailOnce(failKey("take", "not in body snapshot", who, nil),
                failLine("take", "not in body snapshot", who, nil, nil))
            return answer(false, nil, "not in body snapshot")
        end
        out = BridgeServer.removeSubtree(out, idx)
    end


    local floor = nil
    if type(args.drop) == "table" then
        local _, sq = BridgeServer.companionAtRelaxed(player, args.drop, 6)
        if sq == nil then
            BridgeServer.logFailOnce(failKey("take", "no floor square", who, nil),
                failLine("take", "no floor square", who, nil, nil))
            return answer(false, nil, "no floor square")
        end
        floor = sq
    end






    local destC = nil
    if type(args.destRef) == "table" and floor == nil then
        pcall(function()
            local ref = args.destRef
            local _, sq = BridgeServer.companionAtRelaxed(player, ref, 6)
            if sq == nil then return end
            destC = BridgeServer.resolveRef(sq, ref, player)
        end)
    end
    local inv = player:getInventory()
    if args.dest ~= nil and floor == nil then
        pcall(function()
            local bag = player:getInventory():getItemWithIDRecursiv(args.dest)
            if bag ~= nil and bag:IsInventoryContainer() then inv = bag:getInventory() end
        end)
    end
    local made = {}
    local ok, err = pcall(function()
        for i = 1, #recs do
            local item = BridgeItems.make(inv, recs[i])
            if item == nil then error("AddItem returned nil") end
            made[#made + 1] = item
        end
    end)
    if not ok then
        pcall(function()
            for _, item in ipairs(made) do if inv:contains(item) then inv:Remove(item) end end
        end)
        BridgeServer.logFailOnce(failKey("take", tostring(err), who, nil), failLine("take", tostring(err), who, nil, nil))
        return answer(false, nil, tostring(err))
    end
    local usedDirect = false
    if floor ~= nil then
        for _, item in ipairs(made) do
            inv:Remove(item)
            local x, y = ZombRandFloat(0.1, 0.9), ZombRandFloat(0.1, 0.9)
            local z = 0
            pcall(function() z = floor:getApparentZ(x, y) - floor:getZ() end)
            floor:AddWorldInventoryItem(item, x, y, z)
        end
    else
        local directCount = 0
        if destC ~= nil then
            for _, item in ipairs(made) do
                local fits = false
                pcall(function()
                    fits = destC:hasRoomFor(player, item) ~= false and destC:isItemAllowed(item) ~= false
                end)
                if not fits then break end
                inv:Remove(item)
                destC:AddItem(item)
                sendAddItemToContainer(destC, item)
                pcall(function() sendItemStats(item) end)
                directCount = directCount + 1
            end
        end
        for i = directCount + 1, #made do
            sendAddItemToContainer(inv, made[i])
            pcall(function() sendItemStats(made[i]) end)
        end
        usedDirect = (destC ~= nil and directCount == #made and #made > 0)
    end
    BridgeItems.set(rec, BridgeItems.encode(out))
    rec.saved = 1
    rec.iseq = (rec.iseq or 0) + 1
    local outIds = {}
    for i = 1, #made do outIds[i] = made[i]:getID() end
    for i = 1, #made do
        local gone = {}
        BridgeServer.flatten(recs[i], nil, gone)
        BridgeServer.journalNote("T", who, rec, made[i]:getID(), gone)
    end
    BridgeServer.transmit()
    answer(true, outIds, nil, usedDirect)
    BridgeServer.log("take " .. tostring(recs[1] and recs[1].t) .. " x" .. tostring(#made) .. (floor ~= nil and " to floor by " or (usedDirect and " straight into the container by " or " to ")) .. tostring(who))
end


end

Events.OnGameStart.Add(register)
Events.OnServerStarted.Add(register)
