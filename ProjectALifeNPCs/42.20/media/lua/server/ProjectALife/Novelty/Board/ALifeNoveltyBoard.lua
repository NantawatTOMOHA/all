require "ProjectALife/Novelty/Core/ALifeNoveltyHub"
require "ProjectALife/Novelty/Board/ALifeNoveltyBoardData"

ProjectALife = ProjectALife or {}

local Novelty = ProjectALife.Novelty
local World = ProjectALife.NoveltyWorld
local Hub = ProjectALife.NoveltyHub

local Board = {
    id = "board",
    metrics = { placed = 0, removed = 0, answered = 0, refused = 0, refusedBy = {} },
}
ProjectALife.NoveltyBoard = Board
Novelty.register("board", Board)

function Board.num(name) return Novelty.number("board", name, 0) end

function Board.slot()
    local slot = Hub.slot("board")
    if type(slot.sites) ~= "table" then slot.sites = {} end
    return slot
end

function Board.reset()
    Board.metrics = { placed = 0, removed = 0, answered = 0, refused = 0, refusedBy = {} }
end

function Board.walkNeeded() return false end

function Board.refuse(reason)
    local m = Board.metrics
    m.refused = m.refused + 1
    m.refusedBy[reason] = (m.refusedBy[reason] or 0) + 1
    return nil, reason
end

function Board.siteId(site)
    if site.id ~= nil then return tostring(site.id) end
    return tostring(math.floor(tonumber(site.x) or 0)) .. "_" .. tostring(math.floor(tonumber(site.y) or 0))
end

function Board.place(site, id)
    local data = ProjectALife.NoveltyData.board
    local slot = Board.slot()
    local spot = World.spot({ x = tonumber(site.x), y = tonumber(site.y) }, Board.num("spotMin"), Board.num("spotMax"), false)
    if spot == nil then return Board.refuse("no_spot") end
    local tag = "pb_" .. id
    local handle = World.place(spot, data.item, Novelty.text(data.itemName), { PALId = tag, PALBoard = true }, tag)
    if handle == nil then return Board.refuse("place_failed") end
    slot.sites[id] = { x = spot.x, y = spot.y, z = spot.z, handle = handle }
    Board.metrics.placed = Board.metrics.placed + 1
    Hub.touch()
    return slot.sites[id]
end

function Board.hourly(ctx)
    local slot = Board.slot()
    local present = {}
    local sites = World.sites()
    for _, site in ipairs(sites) do
        local x, y = tonumber(site.x), tonumber(site.y)
        if x ~= nil and y ~= nil then
            local id = Board.siteId(site)
            present[id] = true
            if slot.sites[id] == nil and Novelty.count(slot.sites) < Board.num("cap") then
                local near = false
                for _, entry in ipairs(ctx.players) do
                    if Novelty.distance(entry.x, entry.y, x, y) <= Board.num("placeTiles") then near = true end
                end
                if near then Board.place(site, id) end
            end
        end
    end
    for id, row in pairs(slot.sites) do
        if not present[id] then
            Hub.release(row.handle)
            slot.sites[id] = nil
            Board.metrics.removed = Board.metrics.removed + 1
            Hub.touch()
        end
    end
end

function Board.nearBoard(entry, factor)
    local reach = Board.num("readTiles") * (factor or 1)
    for _, row in pairs(Board.slot().sites) do
        if math.floor(entry.z) == row.z and Novelty.distance(entry.x, entry.y, row.x, row.y) <= reach then return true end
    end
    return false
end

function Board.workRows(entry)
    local text = ProjectALife.NoveltyData.board.text
    local names = ProjectALife.Names
    local rows = {}
    local limit = Board.num("taskRows")
    local radius = Board.num("taskRadius")
    for _, record in ipairs(World.records()) do
        local memory = type(record.memory) == "table" and record.memory or nil
        local at = record.worldPosition
        if memory ~= nil and record.lifecycle ~= "dead" and memory.taskKind ~= nil and type(at) == "table"
                and Novelty.distance(entry.x, entry.y, tonumber(at.x) or 0, tonumber(at.y) or 0) <= radius then
            local who = names ~= nil and names.of(record) or nil
            if who ~= nil then
                local template = text.taskOther
                if memory.taskKind == "man_building" then template = text.taskMan end
                if memory.taskKind == "lookout" then template = text.taskLookout end
                rows[#rows + 1] = { kind = "row", tone = "info", text = Novelty.text(template, { name = who }) }
                if #rows >= limit then break end
            end
        end
    end
    return rows
end

function Board.build(entry, hours)
    local text = ProjectALife.NoveltyData.board.text
    local rows = {}
    rows[#rows + 1] = { kind = "head", text = Novelty.text(text.headRaid) }
    local raid = World.raid()
    local label = raid.factionId ~= nil and World.factionLabel(raid.factionId) or nil
    if raid.live then
        if label ~= nil then
            rows[#rows + 1] = { kind = "row", tone = "bad", text = Novelty.text(text.raidLive, { faction = label, waves = raid.waves }) }
        else
            rows[#rows + 1] = { kind = "row", tone = "bad", text = Novelty.text(text.raidLiveNoFaction, { waves = raid.waves }) }
        end
    elseif raid.scouts then
        local scout = raid.scoutFaction ~= nil and World.factionLabel(raid.scoutFaction) or nil
        if scout ~= nil then
            rows[#rows + 1] = { kind = "row", tone = "warn", text = Novelty.text(text.raidScouts, { faction = scout }) }
        else
            rows[#rows + 1] = { kind = "row", tone = "warn", text = Novelty.text(text.raidScoutsNoFaction) }
        end
    elseif raid.lastHour ~= nil and raid.lastHour > -1e8 then
        rows[#rows + 1] = { kind = "row", tone = "info", text = Novelty.text(text.raidLast, { day = math.floor(raid.lastHour / 24) + 1 }) }
    else
        rows[#rows + 1] = { kind = "row", tone = "info", text = Novelty.text(text.raidNone) }
    end
    rows[#rows + 1] = { kind = "head", text = Novelty.text(text.headWork) }
    local work = Board.workRows(entry)
    if #work == 0 then rows[#rows + 1] = { kind = "row", tone = "dim", text = Novelty.text(text.noWork) } end
    for _, row in ipairs(work) do rows[#rows + 1] = row end
    local lost = ProjectALife.NoveltyLost
    if lost ~= nil and Novelty.enabled("lost") then
        local active = lost.slot().active[entry.key]
        if active ~= nil then
            rows[#rows + 1] = { kind = "head", text = Novelty.text(text.headRequests) }
            rows[#rows + 1] = { kind = "row", tone = "warn", text = Novelty.text(text.lost, { name = active.name, thing = Novelty.text(active.thing) }) }
        end
    end
    local rumors = ProjectALife.NoveltyRumors
    if rumors ~= nil and Novelty.enabled("rumors") then
        rows[#rows + 1] = { kind = "head", text = Novelty.text(text.headWord) }
        local heard = rumors.heardBy(entry.key)
        local first = math.max(1, #heard - Board.num("rumorRows") + 1)
        if #heard == 0 then rows[#rows + 1] = { kind = "row", tone = "dim", text = Novelty.text(text.noWord) } end
        for index = #heard, first, -1 do rows[#rows + 1] = { kind = "row", tone = "info", text = heard[index] } end
    end
    return { title = Novelty.text(text.title), rows = rows, day = math.floor(hours / 24) + 1 }
end

function Board.answer(player, args)
    local entry
    for _, row in ipairs(World.players()) do
        if row.player == player then entry = row end
    end
    if entry == nil then return Board.refuse("no_player") end
    if not Novelty.enabled("board") then return Board.refuse("row_off") end
    if not (type(args) == "table" and args.force == true) and not Board.nearBoard(entry, 2) then return Board.refuse("too_far") end
    local payload = Board.build(entry, World.hours())
    local channel = ProjectALife.AnswerChannel
    if channel == nil or type(channel.send) ~= "function" then return Board.refuse("no_channel") end
    channel.send(player, Novelty.boardCommand, payload)
    Board.metrics.answered = Board.metrics.answered + 1
    return payload
end

function Board.onClientCommand(module, command, player, args)
    if module ~= "ProjectALife" or command ~= "noveltyBoardAsk" or player == nil then return end
    Board.answer(player, args)
end

function Board.clean()
    local slot = Board.slot()
    local count = 0
    for id, row in pairs(slot.sites) do
        Hub.release(row.handle)
        slot.sites[id] = nil
        count = count + 1
    end
    Hub.touch()
    return count
end

function Board.admin(action, entry)
    if action == "list" then return true, "Boards: " .. Novelty.count(Board.slot().sites) end
    if action == "force" then
        local id = "admin" .. tostring(math.floor(entry.x)) .. "_" .. tostring(math.floor(entry.y))
        local row, why = Board.place({ x = entry.x, y = entry.y }, id)
        if row == nil then return false, "Board refused: " .. tostring(why) end
        return true, "Board placed at " .. row.x .. "," .. row.y
    end
    if action == "read" then
        local payload = Board.answer(entry.player, { force = true })
        if payload == nil then return false, "Board read refused" end
        return true, "Board sent: " .. #payload.rows .. " rows"
    end
    return false, "Unknown board action"
end

function Board.qa()
    local m = Board.metrics
    return "boards=" .. Novelty.count(Board.slot().sites) .. " placed=" .. m.placed .. " answered=" .. m.answered
        .. " removed=" .. m.removed .. " refused=" .. m.refused
end

if ProjectALife.Handlers ~= nil then
    ProjectALife.Handlers.add("OnClientCommand", "ALifeNoveltyBoardAsk", Board.onClientCommand)
end

return Board
