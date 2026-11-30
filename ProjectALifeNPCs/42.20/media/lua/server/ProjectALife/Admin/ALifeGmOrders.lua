require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Admin/ALifeGmData"

ProjectALife = ProjectALife or {}

if ProjectALife.GmOrders ~= nil then return ProjectALife.GmOrders end

local Gm = {
    store = nil,
    adapters = {},
    nextRunMs = 0,
    cursor = 0,
    seq = 0,
    gone = {},
    registered = false,
    names = { gmSelect = true, gmShow = true, gmOrder = true, gmCancel = true, gmClear = true, gmList = true },
    writes = { gmOrder = true, gmCancel = true, gmClear = true },
    saved = { "stance", "stanceAnchor", "stanceFace", "garrisonPost", "stanceRole", "holdPost",
        "stanceHeading", "stancePost", "stancePostUntilMs", "garrisonRest" },
    metrics = { commands = 0, denied = 0, refused = 0, applied = 0, released = 0, expired = 0, gone = 0, runs = 0,
        orders = 0, saves = 0 },
}
ProjectALife.GmOrders = Gm

function Gm.on()
    return ProjectALife.Experiments.enabled("gmtools")
end

function Gm.execOn()
    return ProjectALife.Experiments.enabled("gmtools") and ProjectALife.Experiments.enabled("gmtools_execute")
end

function Gm.nowMs()
    if type(Gm.adapters.nowMs) == "function" then return Gm.adapters.nowMs() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function Gm.hours()
    if type(Gm.adapters.hours) == "function" then return Gm.adapters.hours() end
    local hours = 0
    pcall(function() hours = getGameTime():getWorldAgeHours() end)
    return tonumber(hours) or 0
end

function Gm.configure(adapters)
    Gm.adapters = type(adapters) == "table" and adapters or {}
    Gm.store, Gm.gone, Gm.nextRunMs, Gm.cursor = nil, {}, 0, 0
end

function Gm.registry()
    return Gm.adapters.registry or ProjectALife.ActorRegistry
end

function Gm.state()
    if Gm.store ~= nil then return Gm.store end
    local registry = Gm.registry()
    local saved = registry ~= nil and type(registry.getWorldValue) == "function" and registry.getWorldValue("gmtools") or nil
    if type(saved) ~= "table" or saved.v ~= 1 then saved = { v = 1, orders = {}, places = {}, seq = 0 } end
    saved.orders = type(saved.orders) == "table" and saved.orders or {}
    saved.places = type(saved.places) == "table" and saved.places or {}
    saved.seq = tonumber(saved.seq) or 0
    Gm.store = saved
    return saved
end

function Gm.save()
    local registry = Gm.registry()
    if registry == nil or type(registry.setWorldValue) ~= "function" or Gm.store == nil then return false end
    Gm.metrics.saves = Gm.metrics.saves + 1
    return registry.setWorldValue("gmtools", Gm.store) == true
end

function Gm.authorized(player)
    if type(Gm.adapters.authorized) == "function" then return Gm.adapters.authorized(player) == true end
    if type(isServer) ~= "function" or not isServer() then return true end
    if player == nil or type(player.getAccessLevel) ~= "function" then return false end
    local ok, level = pcall(player.getAccessLevel, player)
    return ok and string.lower(tostring(level or "")) == "admin"
end

function Gm.reply(player, command, payload)
    Gm.seq = Gm.seq + 1
    payload = payload or {}
    payload.seq = Gm.seq
    if type(Gm.adapters.send) == "function" then
        Gm.adapters.send(player, "ProjectALife", command, payload)
        return
    end
    if type(isServer) == "function" and isServer() then
        if type(sendServerCommand) == "function" then sendServerCommand(player, "ProjectALife", command, payload) end
        return
    end
    local client = ProjectALife.GmClient
    if client ~= nil and type(client.receive) == "function" then client.receive("ProjectALife", command, payload) end
end

function Gm.finite(value)
    return type(value) == "number" and value == value and value > -ProjectALife.GmData.caps.coordinate
        and value < ProjectALife.GmData.caps.coordinate
end

function Gm.shortId(groupId)
    local text = string.gsub(tostring(groupId or ""), "[^%w]", "")
    if #text > 6 then text = string.sub(text, #text - 5) end
    return text
end

function Gm.factionName(factionId)
    local catalog = ProjectALife.Catalog
    local faction = catalog ~= nil and type(catalog.faction) == "function" and catalog.faction(factionId) or nil
    if type(faction) == "table" then
        local general = type(faction.general) == "table" and faction.general or {}
        return tostring(general.name or faction.name or factionId)
    end
    return tostring(factionId)
end

function Gm.members(groupId)
    local rows = {}
    local registry = Gm.registry()
    if registry == nil or groupId == nil then return rows end
    registry.each(function(record)
        local memory = record.memory
        if type(memory) == "table" and memory.groupId == groupId and record.lifecycle ~= "dead" then
            rows[#rows + 1] = record
        end
    end)
    table.sort(rows, function(a, b) return tostring(a.uid) < tostring(b.uid) end)
    return rows
end

function Gm.describe(groupId)
    local rows = Gm.members(groupId)
    if #rows == 0 then return nil end
    local active, members = 0, {}
    for index, record in ipairs(rows) do
        if record.lifecycle == "active" then active = active + 1 end
        if index <= ProjectALife.GmData.caps.listMembers then
            local at = type(record.worldPosition) == "table" and record.worldPosition or {}
            local memory = record.memory
            members[#members + 1] = { uid = record.uid, name = tostring(record.name or record.profileId),
                profile = record.profileId, x = math.floor(tonumber(at.x) or 0), y = math.floor(tonumber(at.y) or 0),
                z = math.floor(tonumber(at.z) or 0), live = record.lifecycle == "active",
                stance = type(memory.stance) == "string" and memory.stance or "" }
        end
    end
    local first = rows[1]
    return { id = groupId, short = Gm.shortId(groupId), faction = first.factionId, name = Gm.factionName(first.factionId),
        size = #rows, active = active, members = members }
end

function Gm.orderSummary(order)
    if type(order) ~= "table" then return nil end
    local left = nil
    if tonumber(order.untilHours) ~= nil then left = math.max(0, order.untilHours - Gm.hours()) end
    local rows = Gm.members(order.gid)
    local near = 0
    for _, record in ipairs(rows) do
        local at = type(record.worldPosition) == "table" and record.worldPosition or nil
        if at ~= nil then
            local dx, dy = (tonumber(at.x) or 0) - order.x, (tonumber(at.y) or 0) - order.y
            if dx * dx + dy * dy <= 36 then near = near + 1 end
        end
    end
    return { gid = order.gid, short = Gm.shortId(order.gid), kind = order.kind, x = order.x, y = order.y, z = order.z,
        faction = order.faction, name = order.name, left = left, size = #rows, near = near, id = order.id }
end

function Gm.summaries()
    local rows = {}
    for _, order in pairs(Gm.state().orders) do rows[#rows + 1] = Gm.orderSummary(order) end
    table.sort(rows, function(a, b) return tostring(a.id) < tostring(b.id) end)
    return rows
end

function Gm.copySaved(memory)
    local snap = {}
    for _, key in ipairs(Gm.saved) do
        local value = memory[key]
        if type(value) == "table" then
            local copy = {}
            for k, v in pairs(value) do copy[k] = v end
            value = copy
        end
        snap[key] = value
    end
    local admin = type(memory.admin) == "table" and memory.admin or nil
    if admin ~= nil and type(admin.leash) == "table" then
        snap.adminLeash = { x = admin.leash.x, y = admin.leash.y, z = admin.leash.z, radius = admin.leash.radius }
    end
    if admin ~= nil and admin.stationary == true then snap.adminStationary = true end
    return snap
end

function Gm.ring(order, index, count)
    local data = ProjectALife.GmData.orders
    local radius = order.kind == "defend" and data.defendRing or data.moveRing
    local cx, cy = order.x + 0.5, order.y + 0.5
    if count <= 1 then return { x = cx, y = cy, z = order.z }, nil end
    local angle = (index - 1) * 2 * math.pi / count
    local dx, dy = math.cos(angle), math.sin(angle)
    return { x = cx + dx * radius, y = cy + dy * radius, z = order.z }, { dx = dx, dy = dy }
end

function Gm.configureMemory(memory, order, index, count)
    local data = ProjectALife.GmData.orders
    local post, outward = Gm.ring(order, index, count)
    local anchor = { x = order.x + 0.5, y = order.y + 0.5, z = order.z }
    memory.stanceAnchor = anchor
    memory.stancePost, memory.stancePostUntilMs, memory.garrisonRest = nil, nil, nil
    memory.holdPost, memory.stanceRole, memory.stanceFace = nil, nil, nil
    if order.kind == "attack" then
        memory.stance = "garrison"
        memory.garrisonPost = { x = anchor.x, y = anchor.y, z = anchor.z }
        memory.stanceRole = "patrol"
    elseif order.kind == "defend" then
        memory.stance = "defend"
        memory.garrisonPost = post
        if outward ~= nil then
            memory.stanceFace = { x = post.x + outward.dx * data.faceReach, y = post.y + outward.dy * data.faceReach }
        end
    else
        memory.stance = "garrison"
        memory.garrisonPost = post
    end
    memory.gmOrder = order.id
    memory.gmKind = order.kind
end

function Gm.setAdmin(uid, patch)
    local service = ProjectALife.DebugService
    local registry = Gm.registry()
    if service == nil or registry == nil or type(service.normalizeAdminFlags) ~= "function" then return false end
    local actor = registry.read(uid)
    if actor == nil then return false end
    local old = type(actor.memory) == "table" and actor.memory.admin or nil
    local source, anchor = {}, actor.worldPosition
    if patch.stationary ~= nil then source.stationary = patch.stationary end
    if type(patch.leash) == "table" then
        source.leashRadius = patch.leash.radius
        anchor = patch.leash
    elseif patch.leash == false then
        source.leashRadius = 0
    end
    local flags = service.normalizeAdminFlags(source, anchor, old)
    local updated = registry.updateTransient(uid, actor.revision, function(record)
        record.memory = type(record.memory) == "table" and record.memory or {}
        record.memory.admin = flags
    end)
    if updated == nil then return false end
    local binding = ProjectALife.Watchdog ~= nil and ProjectALife.Watchdog.bindings[uid] or nil
    if binding ~= nil and binding.generation == updated.generation then
        pcall(function()
            local data = binding.shell:getModData()
            data.ProjectALifeAdminManaged = true
            data.ProjectALifeAdminStationary = flags.stationary == true
            data.ProjectALifeLeashX = flags.leash and flags.leash.x or nil
            data.ProjectALifeLeashY = flags.leash and flags.leash.y or nil
            data.ProjectALifeLeashZ = flags.leash and flags.leash.z or nil
            data.ProjectALifeLeashRadius = flags.leash and flags.leash.radius or nil
        end)
    end
    if type(service.pushAdminFlags) == "function" then pcall(service.pushAdminFlags, uid, updated.generation, flags) end
    return true
end

function Gm.patchMember(record, order, index, count)
    local registry = Gm.registry()
    local memory = type(record.memory) == "table" and record.memory or {}
    if memory.gmOrder == order.id and memory.gmKind == order.kind then return false end
    local done = registry.updateTransient(record.uid, record.revision, function(current)
        local m = type(current.memory) == "table" and current.memory or {}
        current.memory = m
        if m.gmPrev == nil then m.gmPrev = Gm.copySaved(m) end
        Gm.configureMemory(m, order, index, count)
    end, true)
    if done ~= true then return false end
    local admin = type(memory.admin) == "table" and memory.admin or {}
    local patch = {}
    if order.kind == "attack" then
        patch.leash = { x = order.x + 0.5, y = order.y + 0.5, z = order.z, radius = ProjectALife.GmData.orders.attackRadius }
    elseif type(admin.leash) == "table" then
        patch.leash = false
    end
    if admin.stationary == true then patch.stationary = false end
    if patch.leash ~= nil or patch.stationary ~= nil then Gm.setAdmin(record.uid, patch) end
    Gm.metrics.applied = Gm.metrics.applied + 1
    return true
end

function Gm.releaseMember(record)
    local registry = Gm.registry()
    local memory = type(record.memory) == "table" and record.memory or {}
    if memory.gmOrder == nil and memory.gmPrev == nil then return false end
    local prev = type(memory.gmPrev) == "table" and memory.gmPrev or {}
    local done = registry.updateTransient(record.uid, record.revision, function(current)
        local m = type(current.memory) == "table" and current.memory or {}
        current.memory = m
        for _, key in ipairs(Gm.saved) do m[key] = prev[key] end
        m.gmOrder, m.gmKind, m.gmPrev = nil, nil, nil
    end, true)
    if done ~= true then return false end
    if memory.gmKind == "attack" or prev.adminLeash ~= nil or prev.adminStationary == true then
        Gm.setAdmin(record.uid, { leash = prev.adminLeash or false, stationary = prev.adminStationary == true })
    end
    Gm.metrics.released = Gm.metrics.released + 1
    return true
end

function Gm.releaseGroup(groupId)
    local count = 0
    for _, record in ipairs(Gm.members(groupId)) do
        if Gm.releaseMember(record) then count = count + 1 end
    end
    return count
end

function Gm.applyOrder(order, budget)
    local rows = Gm.members(order.gid)
    if #rows == 0 then return 0, 0 end
    local used = 0
    for index, record in ipairs(rows) do
        if used >= budget then break end
        if Gm.patchMember(record, order, index, #rows) then used = used + 1 end
    end
    return used, #rows
end

function Gm.expired(order)
    return tonumber(order.untilHours) ~= nil and Gm.hours() >= order.untilHours
end

function Gm.drop(gid, why)
    local state = Gm.state()
    state.orders[gid] = nil
    Gm.gone[gid] = nil
    Gm.releaseGroup(gid)
    if why == "expired" then Gm.metrics.expired = Gm.metrics.expired + 1 end
    Gm.save()
end

function Gm.run(force)
    if not Gm.execOn() then return 0 end
    local now = Gm.nowMs()
    if not force and now < Gm.nextRunMs then return 0 end
    Gm.nextRunMs = now + ProjectALife.GmData.timing.cadenceMs
    local state = Gm.state()
    local gids = {}
    for gid in pairs(state.orders) do gids[#gids + 1] = gid end
    if #gids == 0 then return 0 end
    table.sort(gids)
    Gm.metrics.runs = Gm.metrics.runs + 1
    local budget = ProjectALife.GmData.caps.membersPerRun
    local total = 0
    Gm.cursor = Gm.cursor % #gids
    for step = 1, #gids do
        local gid = gids[((Gm.cursor + step - 1) % #gids) + 1]
        local order = state.orders[gid]
        if order ~= nil then
            if Gm.expired(order) then
                Gm.drop(gid, "expired")
            elseif budget > 0 then
                local used, size = Gm.applyOrder(order, budget)
                budget = budget - used
                total = total + used
                if size == 0 then
                    Gm.gone[gid] = (Gm.gone[gid] or 0) + 1
                    if Gm.gone[gid] >= ProjectALife.GmData.timing.goneRuns then
                        Gm.metrics.gone = Gm.metrics.gone + 1
                        Gm.drop(gid, "gone")
                    end
                else
                    Gm.gone[gid] = nil
                end
            end
        end
    end
    Gm.cursor = Gm.cursor + 1
    return total
end

function Gm.validOrder(args)
    local data = ProjectALife.GmData
    if type(args) ~= "table" or type(args.groupId) ~= "string" or args.groupId == "" or #args.groupId > 96 then
        return nil, "gm_group_missing"
    end
    local kind = args.kind
    local known = false
    for _, name in ipairs(data.orders.kinds) do if name == kind then known = true end end
    if not known then return nil, "gm_order_kind" end
    local x, y, z = tonumber(args.x), tonumber(args.y), tonumber(args.z) or 0
    if not Gm.finite(x) or not Gm.finite(y) or not Gm.finite(z) then return nil, "gm_target_invalid" end
    local hours = tonumber(args.hours)
    if hours == nil then hours = data.orders.defaultHours end
    local allowed = false
    for _, option in ipairs(data.orders.expiryHours) do if option == hours then allowed = true end end
    if not allowed then hours = data.orders.defaultHours end
    return { kind = kind, x = math.floor(x), y = math.floor(y), z = math.floor(z), hours = hours }
end

function Gm.handleOrder(player, args)
    local clean, why = Gm.validOrder(args)
    if clean == nil then return false, why end
    local state = Gm.state()
    local info = Gm.describe(args.groupId)
    if info == nil then return false, "gm_group_gone" end
    local count = 0
    for gid in pairs(state.orders) do if gid ~= args.groupId then count = count + 1 end end
    if count >= ProjectALife.GmData.caps.orders then return false, "gm_orders_full" end
    if state.orders[args.groupId] ~= nil then Gm.releaseGroup(args.groupId) end
    state.seq = state.seq + 1
    local order = { id = "gm" .. tostring(state.seq), gid = args.groupId, kind = clean.kind, x = clean.x, y = clean.y,
        z = clean.z, faction = info.faction, name = info.name, at = Gm.hours(),
        untilHours = clean.hours > 0 and (Gm.hours() + clean.hours) or nil }
    state.orders[args.groupId] = order
    Gm.gone[args.groupId] = nil
    Gm.metrics.orders = Gm.metrics.orders + 1
    Gm.applyOrder(order, ProjectALife.GmData.caps.membersPerRun)
    Gm.save()
    return true, nil, Gm.orderSummary(order)
end

function Gm.handle(module, command, player, args)
    if module ~= "ProjectALife" or Gm.names[command] ~= true then return false end
    args = type(args) == "table" and args or {}
    local result = command .. "Result"
    if command == "gmShow" or command == "gmSelect" then result = "gmSelectResult" end
    if command == "gmCancel" or command == "gmClear" then result = "gmOrderResult" end
    if not Gm.on() then
        Gm.reply(player, result, { ok = false, reason = "gm_off" })
        return true
    end
    if not Gm.authorized(player) then
        Gm.metrics.denied = Gm.metrics.denied + 1
        Gm.reply(player, result, { ok = false, reason = "admin_required" })
        return true
    end
    if Gm.writes[command] == true and not Gm.execOn() then
        Gm.metrics.refused = Gm.metrics.refused + 1
        Gm.reply(player, result, { ok = false, reason = "gm_execute_off" })
        return true
    end
    Gm.metrics.commands = Gm.metrics.commands + 1
    if command == "gmSelect" or command == "gmShow" then
        local groupId = args.groupId
        if command == "gmSelect" then
            local registry = Gm.registry()
            local actor = type(args.uid) == "string" and registry ~= nil and registry.peek(args.uid) or nil
            groupId = actor ~= nil and type(actor.memory) == "table" and actor.memory.groupId or nil
        end
        local info = type(groupId) == "string" and Gm.describe(groupId) or nil
        if info == nil then
            Gm.reply(player, result, { ok = false, reason = "gm_no_squad", select = command == "gmSelect" })
            return true
        end
        info.order = Gm.orderSummary(Gm.state().orders[groupId])
        Gm.reply(player, result, { ok = true, group = info, select = command == "gmSelect" })
    elseif command == "gmOrder" then
        local ok, why, summary = Gm.handleOrder(player, args)
        if not ok then Gm.metrics.refused = Gm.metrics.refused + 1 end
        Gm.reply(player, result, { ok = ok, reason = why, order = summary, kind = args.kind })
    elseif command == "gmCancel" then
        local state = Gm.state()
        local had = type(args.groupId) == "string" and state.orders[args.groupId] ~= nil
        if had then Gm.drop(args.groupId, "cancel") end
        Gm.reply(player, result, { ok = had, reason = (not had) and "gm_no_order" or nil, cancelled = args.groupId })
    elseif command == "gmClear" then
        local state = Gm.state()
        local cleared = 0
        for gid in pairs(state.orders) do
            Gm.releaseGroup(gid)
            cleared = cleared + 1
        end
        state.orders, Gm.gone = {}, {}
        local place = ProjectALife.GmPlace
        if args.places == true and place ~= nil then place.clearAll() end
        Gm.save()
        Gm.reply(player, result, { ok = true, cleared = cleared, all = true })
    elseif command == "gmList" then
        local place = ProjectALife.GmPlace
        Gm.reply(player, "gmListResult", { ok = true, orders = Gm.summaries(),
            places = place ~= nil and place.summaries() or {} })
    end
    return true
end

function Gm.onTick()
    if not Gm.execOn() then return end
    local runtime = ProjectALife.Runtime
    if runtime ~= nil and runtime.started ~= true and Gm.adapters.registry == nil then return end
    if Gm.store == nil and Gm.nextRunMs == 0 then Gm.state() end
    Gm.run(false)
end

function Gm.qaLine()
    local state = Gm.store
    local orders, places = 0, 0
    if state ~= nil then
        for _ in pairs(state.orders) do orders = orders + 1 end
        for _ in pairs(state.places) do places = places + 1 end
    end
    local m = Gm.metrics
    return "[ALIFE-QA] GmTools: orders=" .. orders .. " places=" .. places .. " commands=" .. m.commands
        .. " denied=" .. m.denied .. " refused=" .. m.refused .. " applied=" .. m.applied .. " released=" .. m.released
        .. " expired=" .. m.expired .. " gone=" .. m.gone .. " runs=" .. m.runs
end

function Gm.register()
    if Gm.registered or type(Events) ~= "table" then return false end
    Gm.registered = true
    if Events.OnClientCommand ~= nil and type(Events.OnClientCommand.Add) == "function" then
        Events.OnClientCommand.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnClientCommand:Gm.handle", Gm.handle) or Gm.handle)
    end
    if Events.OnTick ~= nil and type(Events.OnTick.Add) == "function" then
        if ProjectALife.Handlers ~= nil then
            ProjectALife.Handlers.add("OnTick", "ALifeGmOrders", Gm.onTick, { every = 30 })
        else
            Events.OnTick.Add(Gm.onTick)
        end
    end
    return true
end

Gm.register()

return Gm
