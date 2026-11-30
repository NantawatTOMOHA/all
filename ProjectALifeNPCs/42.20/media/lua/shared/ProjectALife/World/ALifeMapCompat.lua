require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/World/ALifeMapZones"
require "ProjectALife/World/ALifeTownRegions"

ProjectALife = ProjectALife or {}

if ProjectALife.MapCompat ~= nil then return ProjectALife.MapCompat end

local MC = {
    adapters = {},
    settings = {
        cell = 300,
        window = 3000,
        zonesPerStep = 500,
        buildingsPerStep = 1500,
        clusterPerStep = 400,
        cellsPerStep = 1500,
        sliceMs = 4,
        every = 3,
        watchTicks = 100,
        nearScan = true,
        nearHalf = 1500,
        nearTimeoutMs = 20000,
        fallbackHalf = 600,
        maxAnchors = 2,
        progressMs = 10000,
        leanCells = 40000,
        retryMs = 5000,
        mergeGap = 80,
        pad = 120,
        minSide = 150,
        gridCell = 150,
        minCellBuildings = 5,
        minTownBuildings = 12,
        maxTowns = 800,
        vanillaMaps = { ["brandenburg, ky"] = true, ["echo creek, ky"] = true, ["ekron, ky"] = true, ["fallas lake, ky"] = true,
            ["irvington, ky"] = true, ["march ridge, ky"] = true, ["muldraugh, ky"] = true, ["riverside, ky"] = true,
            ["rosewood, ky"] = true, ["valley station, ky"] = true, ["west point, ky"] = true },
        profiles = {
            { id = "usa", name = "Real USA", patterns = { "rusa spawn", "real usa", "realusa" }, huge = true,
                row = "usamap_far_cleaner" },
        },
        autoHuge = { beyond = 250, margin = 10, row = "usamap_far_cleaner_auto" },
        version = 1,
        tag = "ProjectALife.MapCompat.v1",
    },
    state = { phase = "idle", ready = false, nearReady = false, epoch = 0, source = "none", guarded = {}, towns = 0, nav = 0, zones = 0, buildings = 0, ms = 0 },
    metrics = { scans = 0, cacheHits = 0, guardedFeatures = 0, rulesFallback = 0, townless = 0,
        graphBounds = 0, populateWaits = 0, populateResets = 0, rescans = 0, faults = 0,
        nearScans = 0, fallbacks = 0, graphRects = 0, populateRescans = 0 },
}
ProjectALife.MapCompat = MC

function MC.on(name)
    return ProjectALife.Experiments.enabled(name)
end

function MC.clock()
    if type(MC.adapters.clock) == "function" then return MC.adapters.clock() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function MC.readMapName()
    return tostring(getWorld():getMap() or "")
end

function MC.mapName()
    if type(MC.adapters.mapName) == "function" then return tostring(MC.adapters.mapName() or "") end
    if MC.state.mapName ~= nil then return MC.state.mapName end
    if type(getWorld) ~= "function" then return "" end
    local ok, name = pcall(MC.readMapName)
    if ok and type(name) == "string" then return name end
    return ""
end

function MC.knownMap()
    local name = MC.mapName()
    if name == "" then return false end
    local zones = ProjectALife.MapZones
    local base = zones ~= nil and zones.map or "Muldraugh, KY"
    return string.find(name, base, 1, true) ~= nil
end

function MC.readBounds()
    local grid = getWorld():getMetaGrid()
    return grid:getMinX(), grid:getMinY(), grid:getMaxX(), grid:getMaxY()
end

function MC.bounds()
    if type(MC.adapters.bounds) == "function" then return MC.adapters.bounds() end
    if MC.state.bounds ~= nil then return MC.state.bounds end
    if type(getWorld) ~= "function" then return nil end
    local ok, minX, minY, maxX, maxY = pcall(MC.readBounds)
    minX, minY, maxX, maxY = tonumber(minX), tonumber(minY), tonumber(maxX), tonumber(maxY)
    if not ok or minX == nil or minY == nil or maxX == nil or maxY == nil or maxX < minX or maxY < minY then return nil end
    local cell = MC.settings.cell
    local bounds = { minCX = minX, minCY = minY, maxCX = maxX, maxCY = maxY, cell = cell,
        x = minX * cell, y = minY * cell, w = (maxX - minX + 1) * cell, h = (maxY - minY + 1) * cell }
    MC.state.bounds = bounds
    return bounds
end

function MC.extended()
    if not MC.knownMap() then return false end
    local vanilla = MC.settings.vanillaMaps
    for entry in string.gmatch(MC.mapName() .. ";", "([^;]*);") do
        local key = string.lower(string.match(entry, "^%s*(.-)%s*$"))
        if key ~= "" and vanilla[key] ~= true and string.sub(key, 1, 9) ~= "challenge" then return true end
    end
    return false
end

function MC.profileByName()
    local lower = string.lower(MC.mapName())
    for _, profile in ipairs(MC.settings.profiles) do
        for _, pattern in ipairs(profile.patterns) do
            if string.find(lower, pattern, 1, true) ~= nil then return profile end
        end
    end
    return nil
end

function MC.autoHuge()
    local b = MC.bounds()
    if b == nil then return false end
    local limit = MC.settings.autoHuge.beyond + MC.settings.autoHuge.margin
    return b.maxCX > limit or b.maxCY > limit or b.minCX < -limit or b.minCY < -limit
end

function MC.profile()
    local cached = MC.state.profile
    if cached ~= nil then return cached end
    local mode = MC.mode()
    if mode == "pending" then return { id = "pending", huge = false } end
    local profile = { id = "none", huge = false }
    if mode ~= "known" then
        local named = MC.profileByName()
        if named ~= nil then
            profile = named
        elseif MC.autoHuge() then
            profile = { id = "auto_huge", name = "auto", huge = true, auto = true, row = MC.settings.autoHuge.row }
        end
    elseif MC.mapName() ~= "" then
        profile = { id = "knox", huge = false }
    end
    MC.state.profile = profile
    return profile
end

function MC.cleanerOn()
    local profile = MC.profile()
    return profile.row ~= nil and MC.on(profile.row) == true
end

function MC.inStatic(x, y)
    for _, d in ipairs(ProjectALife.TownRegions.static) do
        if x >= d.minX and x <= d.maxX and y >= d.minY and y <= d.maxY then return true end
    end
    return false
end

function MC.mode()
    local cached = MC.state.mode
    if cached ~= nil then return cached end
    if MC.bounds() == nil then return "pending" end
    local name = MC.mapName()
    if name == "" then return "pending" end
    local mode = "unknown"
    if MC.knownMap() then mode = MC.extended() and "extended" or "known" end
    MC.state.mapName, MC.state.mode = name, mode
    return mode
end

function MC.active()
    if not MC.on("mapcompat_regions") then return false end
    local mode = MC.mode()
    return mode == "unknown" or mode == "extended"
end

function MC.graphActive()
    if not MC.on("mapcompat_graph") then return false end
    local mode = MC.mode()
    return mode == "unknown" or mode == "extended"
end

function MC.dropsKnoxNames()
    return MC.graphActive() and MC.mode() == "unknown"
end

function MC.townsKnown()
    local s = MC.state
    if s.source == "buildings" and s.ready == true then return true end
    return MC.on("usamap_spread") and s.ready ~= true and s.nearReady == true
        and s.nearSource == "buildings"
end

function MC.buildingTownAt(x, y)
    if not MC.townsKnown() or not MC.on("mapcompat_regions") then return false end
    local box = ProjectALife.TownRegions.at({ x = x, y = y })
    return box ~= nil and box.dynamic == true
end

function MC.buildingTownNear(px, py, inner, outer)
    if not MC.townsKnown() or not MC.on("mapcompat_regions") then return false end
    local distance, box = ProjectALife.TownRegions.distanceToTown({ x = px, y = py })
    if box == nil or box.dynamic ~= true or distance > outer then return false end
    local fx = math.max(math.abs(box.minX - px), math.abs(box.maxX - px))
    local fy = math.max(math.abs(box.minY - py), math.abs(box.maxY - py))
    return fx * fx + fy * fy >= inner * inner
end

function MC.waiting()
    return MC.active() and MC.mode() ~= "extended" and MC.state.ready ~= true and MC.state.nearReady ~= true
end

function MC.graphLean()
    if not MC.graphActive() then return false end
    local b = MC.bounds()
    return b ~= nil and (b.maxCX - b.minCX + 1) * (b.maxCY - b.minCY + 1) > MC.settings.leanCells
end

function MC.graphRects()
    if not MC.graphActive() then return nil end
    if MC.state.ready ~= true then return false end
    local out = {}
    local pad = MC.settings.pad
    for _, d in ipairs(ProjectALife.TownRegions.definitions) do
        if d.dynamic == true and d.fallback ~= true then
            out[#out + 1] = { x = d.minX + pad, y = d.minY + pad, w = math.max(1, d.maxX - d.minX - 2 * pad),
                h = math.max(1, d.maxY - d.minY - 2 * pad) }
        end
    end
    MC.metrics.graphRects = #out
    return out
end

function MC.readAnchors()
    local list = {}
    local online = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
    if online ~= nil and online:size() > 0 then
        for index = 0, math.min(online:size(), MC.settings.maxAnchors) - 1 do
            local p = online:get(index)
            list[#list + 1] = { x = p:getX(), y = p:getY() }
        end
    elseif type(getPlayer) == "function" then
        local p = getPlayer()
        if p ~= nil then list[1] = { x = p:getX(), y = p:getY() } end
    end
    return list
end

function MC.rawAnchors()
    if type(MC.adapters.anchors) == "function" then return MC.adapters.anchors() or {} end
    local ok, list = pcall(MC.readAnchors)
    if ok and type(list) == "table" then return list end
    return {}
end

function MC.anchors()
    local mode = MC.mode()
    if mode == "known" then return {} end
    local list = MC.rawAnchors()
    if mode ~= "extended" then return list end
    local out = {}
    for _, a in ipairs(list) do
        local x, y = tonumber(a.x), tonumber(a.y)
        if x ~= nil and y ~= nil and not MC.inStatic(x, y) then out[#out + 1] = a end
    end
    return out
end

function MC.signatureTag()
    if MC.graphActive() then return ";mapcompat=" .. tostring(MC.settings.version) end
    return ""
end

function MC.graphBounds(graph)
    if not MC.graphActive() then return nil end
    local b = MC.bounds()
    if b == nil then return nil end
    MC.metrics.graphBounds = MC.metrics.graphBounds + 1
    return { x = b.x, y = b.y, w = b.w, h = b.h }
end

function MC.blocks(feature)
    if not MC.on("mapcompat_guards") then return false end
    if MC.mode() ~= "unknown" then return false end
    local seen = MC.state.guarded
    if seen[feature] ~= true then
        seen[feature] = true
        MC.metrics.guardedFeatures = MC.metrics.guardedFeatures + 1
        print("[ALIFE-MAP] feature=" .. tostring(feature) .. " idle: it is built on fixed Knox County coordinates and this map is not Knox County")
    end
    return true
end

function MC.townless()
    if not MC.on("mapcompat_rules") or not MC.state.ready then return false end
    if MC.mode() ~= "unknown" or not MC.on("mapcompat_regions") then return false end
    if ProjectALife.TownRegions.dynamicCount > 0 then return false end
    MC.metrics.townless = MC.metrics.townless + 1
    return true
end

function MC.townPoolUnknown(selected)
    if not MC.on("mapcompat_rules") or not MC.on("mapcompat_regions") then return false end
    if MC.mode() ~= "unknown" or type(selected) ~= "table" then return false end
    local regions = ProjectALife.TownRegions
    local any = false
    for id in pairs(selected) do
        any = true
        if regions.get(id) ~= nil then return false end
    end
    if any then MC.metrics.rulesFallback = MC.metrics.rulesFallback + 1 end
    return any
end

function MC.populateGate(state)
    if not MC.active() then return false end
    local s = MC.state
    if not s.ready and not s.nearReady and MC.mode() ~= "extended" then
        MC.metrics.populateWaits = MC.metrics.populateWaits + 1
        return true
    end
    if type(state) == "table" then
        local stage = s.ready and "full" or "near"
        if state.mcEpoch ~= s.epoch then
            state.mcEpoch = s.epoch
            if state.scanned == true and type(state.places) == "table" then
                if #state.places == 0 then
                    state.scanned = false
                    state.seen, state.candidates, state.order = {}, {}, nil
                    state.cursor = { town = 1, bx = nil, by = nil }
                    MC.metrics.populateResets = MC.metrics.populateResets + 1
                elseif stage == "full" and state.mcStage ~= "full" then
                    state.scanned = false
                    state.candidates, state.order = {}, nil
                    state.cursor = { town = 1, bx = nil, by = nil }
                    MC.metrics.populateRescans = MC.metrics.populateRescans + 1
                end
            end
        end
        state.mcStage = stage
    end
    return false
end

function MC.zoneCount(list)
    if list == nil then return 0 end
    if type(list.size) == "function" then return tonumber(list:size()) or 0 end
    if type(list) == "table" then return #list end
    return 0
end

function MC.zoneRow(list, index)
    if type(list.get) ~= "function" then return list[index] end
    local zone = list:get(index - 1)
    if zone == nil then return nil end
    local kind = tostring(zone:getType() or "")
    if kind == "TownZone" or kind == "TrailerPark" then
        return { type = kind, x = zone:getX(), y = zone:getY(), w = zone:getWidth(), h = zone:getHeight(), name = zone:getName() }
    elseif kind == "Nav" then
        return { type = kind, x = zone:getX(), y = zone:getY() }
    end
    return { type = kind }
end

function MC.fetchReal(x, y, w, h)
    return getWorld():getMetaGrid():getZonesIntersecting(x, y, 0, w, h)
end

function MC.fetchZones(x, y, w, h)
    if type(MC.adapters.zones) == "function" then return MC.adapters.zones(x, y, w, h) end
    local ok, list = pcall(MC.fetchReal, x, y, w, h)
    if ok then return list end
    return nil
end

function MC.buildingsReal()
    return getWorld():getMetaGrid():getBuildings()
end

function MC.buildingsNearReal(x, y, w, h)
    local list = ArrayList.new()
    getWorld():getMetaGrid():getBuildingsIntersecting(x, y, w, h, list)
    return list
end

function MC.buildingList(box)
    if type(MC.adapters.buildings) == "function" then return MC.adapters.buildings(box) end
    local ok, list
    if box ~= nil then
        ok, list = pcall(MC.buildingsNearReal, box.x, box.y, box.w, box.h)
    else
        ok, list = pcall(MC.buildingsReal)
    end
    if ok then return list end
    return nil
end

function MC.buildingPoint(list, index)
    if type(list.get) ~= "function" then
        local row = list[index]
        if row == nil then return nil end
        return row.x, row.y
    end
    local def = list:get(index - 1)
    if def == nil then return nil end
    return def:getX(), def:getY()
end

function MC.find(parent, i)
    while parent[i] ~= i do
        parent[i] = parent[parent[i]]
        i = parent[i]
    end
    return i
end

function MC.clusterBegin(rects, gap)
    return { rects = rects, half = gap / 2, size = math.max(gap * 2, 128), parent = {}, hash = {},
        at = 1, gat = 1, groups = {}, order = {}, phase = "union" }
end

function MC.clusterStep(cl, batch)
    local rects, parent, hash = cl.rects, cl.parent, cl.hash
    local count, half, size = #rects, cl.half, cl.size
    if cl.phase == "union" then
        local last = math.min(count, cl.at + batch - 1)
        for index = cl.at, last do
            parent[index] = index
            local r = rects[index]
            local x1, y1, x2, y2 = r.x - half, r.y - half, r.x + r.w + half, r.y + r.h + half
            local cx1, cx2 = math.floor(x1 / size), math.floor(x2 / size)
            local cy1, cy2 = math.floor(y1 / size), math.floor(y2 / size)
            if (cx2 - cx1 + 1) * (cy2 - cy1 + 1) > 400 then
                cx2 = math.min(cx2, cx1 + 19)
                cy2 = math.min(cy2, cy1 + 19)
            end
            for cx = cx1, cx2 do
                for cy = cy1, cy2 do
                    local key = cx * 65536 + cy
                    local bucket = hash[key]
                    if bucket == nil then
                        bucket = {}
                        hash[key] = bucket
                    end
                    for _, j in ipairs(bucket) do
                        local o = rects[j]
                        if x1 < o.x + o.w + half and x2 > o.x - half and y1 < o.y + o.h + half and y2 > o.y - half then
                            local a, b = MC.find(parent, index), MC.find(parent, j)
                            if a ~= b then parent[b] = a end
                        end
                    end
                    bucket[#bucket + 1] = index
                end
            end
        end
        cl.at = last + 1
        if cl.at > count then
            cl.phase = "group"
            cl.hash = nil
        end
        return false
    end
    local groups, order = cl.groups, cl.order
    local last = math.min(count, cl.gat + batch - 1)
    for index = cl.gat, last do
        local r = rects[index]
        local root = MC.find(parent, index)
        local g = groups[root]
        if g == nil then
            g = { minX = r.x, minY = r.y, maxX = r.x + r.w, maxY = r.y + r.h, count = 0, names = {} }
            groups[root] = g
            order[#order + 1] = g
        end
        g.count = g.count + 1
        if r.x < g.minX then g.minX = r.x end
        if r.y < g.minY then g.minY = r.y end
        if r.x + r.w > g.maxX then g.maxX = r.x + r.w end
        if r.y + r.h > g.maxY then g.maxY = r.y + r.h end
        local name = r.name
        if type(name) == "string" and name ~= "" and name ~= "TownZone" and name ~= "TrailerPark" then
            g.names[name] = (g.names[name] or 0) + 1
        end
    end
    cl.gat = last + 1
    return cl.gat > count
end

function MC.clusterRects(rects, gap)
    local cl = MC.clusterBegin(rects, gap)
    while not MC.clusterStep(cl, 1000000) do end
    return cl.order
end

function MC.cellsBegin(cells, size, minCell, minTotal)
    return { cells = cells, size = size, minCell = minCell, minTotal = minTotal, keys = nil, ki = 1,
        seen = {}, queue = nil, head = 1, cur = nil, order = {} }
end

function MC.cellsStep(cc, batch)
    local cells, size = cc.cells, cc.size
    if cc.keys == nil then
        local keys = {}
        for key, count in pairs(cells) do
            if count >= cc.minCell then keys[#keys + 1] = key end
        end
        cc.keys = keys
        return false
    end
    local work = 0
    while work < batch do
        if cc.queue == nil then
            local start
            while cc.ki <= #cc.keys do
                local key = cc.keys[cc.ki]
                cc.ki = cc.ki + 1
                if not cc.seen[key] then
                    start = key
                    break
                end
            end
            if start == nil then return true end
            cc.seen[start] = true
            cc.queue, cc.head = { start }, 1
            cc.cur = { minX = math.huge, minY = math.huge, maxX = -math.huge, maxY = -math.huge, count = 0, names = {} }
        elseif cc.head > #cc.queue then
            if cc.cur.count >= cc.minTotal then cc.order[#cc.order + 1] = cc.cur end
            cc.queue, cc.cur = nil, nil
        else
            local key = cc.queue[cc.head]
            cc.head = cc.head + 1
            local g = cc.cur
            local cx = math.floor((key + 32768) / 65536)
            local cy = key - cx * 65536
            g.count = g.count + cells[key]
            if cx * size < g.minX then g.minX = cx * size end
            if cy * size < g.minY then g.minY = cy * size end
            if (cx + 1) * size > g.maxX then g.maxX = (cx + 1) * size end
            if (cy + 1) * size > g.maxY then g.maxY = (cy + 1) * size end
            for dx = -1, 1 do
                for dy = -1, 1 do
                    local nkey = (cx + dx) * 65536 + (cy + dy)
                    if not cc.seen[nkey] and (cells[nkey] or 0) >= cc.minCell then
                        cc.seen[nkey] = true
                        cc.queue[#cc.queue + 1] = nkey
                    end
                end
            end
            work = work + 1
        end
    end
    return false
end

function MC.clusterCells(cells, size, minCell, minTotal)
    local cc = MC.cellsBegin(cells, size, minCell, minTotal)
    while not MC.cellsStep(cc, 1000000) do end
    return cc.order
end

function MC.definitions(groups)
    local s = MC.settings
    table.sort(groups, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        if a.minY ~= b.minY then return a.minY < b.minY end
        return a.minX < b.minX
    end)
    local capped = 0
    while #groups > s.maxTowns do
        groups[#groups] = nil
        capped = capped + 1
    end
    table.sort(groups, function(a, b)
        if a.minY ~= b.minY then return a.minY < b.minY end
        return a.minX < b.minX
    end)
    local list = {}
    for index, g in ipairs(groups) do
        local minX, minY, maxX, maxY = g.minX - s.pad, g.minY - s.pad, g.maxX + s.pad, g.maxY + s.pad
        if maxX - minX < s.minSide then
            local grow = (s.minSide - (maxX - minX)) / 2
            minX, maxX = minX - grow, maxX + grow
        end
        if maxY - minY < s.minSide then
            local grow = (s.minSide - (maxY - minY)) / 2
            minY, maxY = minY - grow, maxY + grow
        end
        minX, minY, maxX, maxY = math.floor(minX), math.floor(minY), math.ceil(maxX), math.ceil(maxY)
        local label, best = nil, 0
        for name, votes in pairs(g.names or {}) do
            if votes > best or (votes == best and label ~= nil and name < label) then label, best = name, votes end
        end
        list[index] = { id = "mc_" .. math.floor((minX + maxX) / 2) .. "_" .. math.floor((minY + maxY) / 2),
            label = label or ("Town " .. index), minX = minX, maxX = maxX, minY = minY, maxY = maxY, dynamic = true }
    end
    return list, capped
end

function MC.store()
    if type(MC.adapters.store) == "function" then return MC.adapters.store() end
    if ModData == nil or type(ModData.getOrCreate) ~= "function" then return nil end
    local ok, value = pcall(ModData.getOrCreate, MC.settings.tag)
    if ok and type(value) == "table" then return value end
    return nil
end

function MC.cacheKey()
    local b = MC.bounds()
    return MC.mapName() .. "|" .. (b ~= nil and (b.minCX .. "," .. b.minCY .. "," .. b.maxCX .. "," .. b.maxCY) or "?")
        .. "|v" .. MC.settings.version
end

function MC.cacheLoad()
    local store = MC.store()
    if store == nil or store.key ~= MC.cacheKey() or type(store.towns) ~= "table" then return nil end
    local list = {}
    for index, row in ipairs(store.towns) do
        list[index] = { id = row[1], label = row[2], minX = row[3], maxX = row[4], minY = row[5], maxY = row[6], dynamic = true }
    end
    return list, store
end

function MC.cacheSave(list)
    local store = MC.store()
    if store == nil then return end
    local rows = {}
    for index, d in ipairs(list) do rows[index] = { d.id, d.label, d.minX, d.maxX, d.minY, d.maxY } end
    store.key, store.towns = MC.cacheKey(), rows
    store.nav, store.zones, store.source, store.buildings = MC.state.nav, MC.state.zones, MC.state.source, MC.state.buildings
end

function MC.line()
    local s = MC.state
    local regions = ProjectALife.TownRegions
    local zones = ProjectALife.MapZones
    local known = MC.mode() == "known"
    local towns, roads = s.towns, s.nav
    if known and zones ~= nil and type(zones.counts) == "table" then roads = zones.counts.roads or roads end
    local b = MC.bounds()
    return "[ALIFE-MAP] known=" .. tostring(MC.knownMap()) .. " towns=" .. tostring(towns) .. " roads=" .. tostring(roads)
        .. " regions=" .. tostring(#regions.definitions) .. " mode=" .. MC.mode() .. " profile=" .. tostring(MC.profile().id)
        .. " source=" .. tostring(s.source)
        .. " dynamic=" .. tostring(regions.dynamicCount) .. " zones=" .. tostring(s.zones) .. " buildings=" .. tostring(s.buildings)
        .. " near=" .. tostring(s.nearSource or "-") .. " ms=" .. tostring(s.ms) .. " cells=" .. (b ~= nil and (b.minCX .. ".." .. b.maxCX .. "x" .. b.minCY .. ".." .. b.maxCY) or "?")
        .. " map=\"" .. MC.mapName() .. "\""
end

function MC.qaLine()
    local m, s = MC.metrics, MC.state
    return "MapCompat mode=" .. MC.mode() .. " phase=" .. tostring(s.phase) .. " ready=" .. tostring(s.ready)
        .. " source=" .. tostring(s.source) .. " towns=" .. tostring(s.towns) .. " nav=" .. tostring(s.nav)
        .. " regions=" .. tostring(#ProjectALife.TownRegions.definitions) .. " scans=" .. m.scans .. " cacheHits=" .. m.cacheHits
        .. " guarded=" .. m.guardedFeatures .. " rulesFallback=" .. m.rulesFallback .. " townless=" .. m.townless
        .. " graphBounds=" .. m.graphBounds .. " populateWaits=" .. m.populateWaits .. " populateResets=" .. m.populateResets
        .. " rescans=" .. m.rescans .. " faults=" .. m.faults .. " nearReady=" .. tostring(s.nearReady) .. " near=" .. tostring(s.nearSource or "-")
        .. " profile=" .. tostring(MC.profile().id) .. " huge=" .. tostring(MC.profile().huge == true)
        .. " cleaner=" .. tostring(MC.cleanerOn())
        .. " nearScans=" .. m.nearScans .. " fallbacks=" .. m.fallbacks .. " graphRects=" .. m.graphRects .. " populateRescans=" .. m.populateRescans
        .. (s.scan ~= nil and (" win=" .. (s.scan.cy * s.scan.cols + s.scan.cx) .. "/" .. (s.scan.cols * s.scan.rows) .. " scanPhase=" .. tostring(s.scan.phase)) or "")
end

function MC.finish(list, source, keepStatic)
    local s = MC.state
    local regions = ProjectALife.TownRegions
    if list ~= nil then regions.setDynamic(list, keepStatic) end
    s.towns = list ~= nil and #list or #regions.definitions
    s.source = source
    s.phase = "done"
    s.ready = true
    s.epoch = s.epoch + 1
    s.scan, s.near = nil, nil
    print(MC.line())
end

function MC.shouldRun()
    if type(MC.adapters.shouldRun) == "function" then return MC.adapters.shouldRun() end
    local client = type(isClient) == "function" and isClient() == true
    local server = type(isServer) == "function" and isServer() == true
    return not (client and not server)
end

function MC.newScan(bounds, box)
    local window = MC.settings.window
    return { bounds = bounds, box = box, cols = math.max(1, math.ceil(bounds.w / window)), rows = math.max(1, math.ceil(bounds.h / window)),
        cx = 0, cy = 0, list = nil, count = 0, at = 1, rects = {}, nav = 0, zones = 0,
        phase = "zones", startedMs = MC.clock(), cells = {}, buildingList = nil, bAt = 1, bCount = 0, buildings = 0 }
end

function MC.begin()
    local s = MC.state
    local mode = MC.mode()
    if mode == "pending" then
        s.nextTryMs = MC.clock() + MC.settings.retryMs
        return
    end
    if mode == "known" or not MC.on("mapcompat_regions") then
        MC.finish(nil, mode == "known" and "static" or "row_off", false)
        return
    end
    local b = MC.bounds()
    if b == nil then
        s.nextTryMs = MC.clock() + MC.settings.retryMs
        return
    end
    local cached = MC.cacheLoad()
    if cached ~= nil then
        MC.metrics.cacheHits = MC.metrics.cacheHits + 1
        local store = MC.store()
        s.nav, s.zones, s.buildings = tonumber(store.nav) or 0, tonumber(store.zones) or 0, tonumber(store.buildings) or 0
        MC.finish(cached, "cache", mode == "extended")
        return
    end
    s.scan = MC.newScan(b, nil)
    s.phase = "scan"
    s.ready = false
    s.progressAt = nil
    MC.metrics.scans = MC.metrics.scans + 1
end

function MC.windowStep(scan)
    local b, size = scan.bounds, MC.settings.window
    local x, y = b.x + scan.cx * size, b.y + scan.cy * size
    if scan.list == nil then
        scan.list = MC.fetchZones(x, y, size, size) or false
        scan.count = scan.list and MC.zoneCount(scan.list) or 0
        scan.at = 1
    end
    local last = math.min(scan.count, scan.at + MC.settings.zonesPerStep - 1)
    for index = scan.at, last do
        local ok, zone = pcall(MC.zoneRow, scan.list, index)
        if ok and zone ~= nil then
            local zx, zy = tonumber(zone.x), tonumber(zone.y)
            local kind = zone.type
            if zx ~= nil and zy ~= nil and (kind == "TownZone" or kind == "TrailerPark" or kind == "Nav") then
                local owns = zx >= x and zx < x + size and zy >= y and zy < y + size
                if not owns and scan.cx == 0 and scan.cy == 0 and (zx < b.x or zy < b.y) then owns = true end
                if owns then
                    scan.zones = scan.zones + 1
                    if kind == "Nav" then
                        scan.nav = scan.nav + 1
                    else
                        scan.rects[#scan.rects + 1] = { x = zx, y = zy, w = tonumber(zone.w) or 0, h = tonumber(zone.h) or 0, name = zone.name }
                    end
                end
            end
        elseif not ok then
            MC.metrics.faults = MC.metrics.faults + 1
        end
    end
    scan.at = last + 1
    if scan.at <= scan.count then return end
    scan.list = nil
    scan.cx = scan.cx + 1
    if scan.cx >= scan.cols then
        scan.cx = 0
        scan.cy = scan.cy + 1
        if scan.cy >= scan.rows then scan.phase = "cluster" end
    end
end

function MC.buildingStep(scan)
    if scan.buildingList == nil then
        scan.buildingList = MC.buildingList(scan.box) or false
        scan.bCount = scan.buildingList and MC.zoneCount(scan.buildingList) or 0
        scan.bAt = 1
    end
    local size = MC.settings.gridCell
    local last = math.min(scan.bCount, scan.bAt + MC.settings.buildingsPerStep - 1)
    for index = scan.bAt, last do
        local ok, x, y = pcall(MC.buildingPoint, scan.buildingList, index)
        x, y = tonumber(x), tonumber(y)
        if ok and x ~= nil and y ~= nil then
            local key = math.floor(x / size) * 65536 + math.floor(y / size)
            scan.cells[key] = (scan.cells[key] or 0) + 1
            scan.buildings = scan.buildings + 1
        elseif not ok then
            MC.metrics.faults = MC.metrics.faults + 1
        end
    end
    scan.bAt = last + 1
    if scan.bAt > scan.bCount then scan.phase = "finish_buildings" end
end

function MC.scanWork(scan)
    local s = MC.settings
    local phase = scan.phase
    if phase == "zones" then
        MC.windowStep(scan)
    elseif phase == "cluster" then
        scan.cl = MC.clusterBegin(scan.rects, s.mergeGap)
        scan.phase = "clustering"
    elseif phase == "clustering" then
        if MC.clusterStep(scan.cl, s.clusterPerStep) then
            if #scan.cl.order > 0 then
                scan.groups, scan.groupSource, scan.phase = scan.cl.order, "zones", "done"
            else
                scan.phase = "buildings"
            end
        end
    elseif phase == "buildings" then
        MC.buildingStep(scan)
    elseif phase == "finish_buildings" then
        scan.cc = MC.cellsBegin(scan.cells, s.gridCell, s.minCellBuildings, s.minTownBuildings)
        scan.phase = "cells"
    elseif phase == "cells" then
        if MC.cellsStep(scan.cc, s.cellsPerStep) then
            scan.groups, scan.groupSource, scan.phase = scan.cc.order, #scan.cc.order > 0 and "buildings" or "none", "done"
        end
    end
end

function MC.scanFinish(scan, groups, source)
    local s = MC.state
    local list, capped = MC.definitions(groups)
    s.nav, s.zones, s.buildings = scan.nav, scan.zones, scan.buildings
    s.ms = MC.clock() - scan.startedMs
    s.capped = capped
    MC.cacheSave(list)
    MC.finish(list, source, MC.mode() == "extended")
end

function MC.progress(scan)
    local s = MC.state
    if s.scan ~= scan then return end
    local now = MC.clock()
    if s.progressAt == nil then
        s.progressAt = now
        return
    end
    if now - s.progressAt < MC.settings.progressMs then return end
    s.progressAt = now
    print("[ALIFE-MAP] scan phase=" .. tostring(scan.phase) .. " window=" .. (scan.cy * scan.cols + scan.cx) .. "/" .. (scan.cols * scan.rows)
        .. " rects=" .. #scan.rects .. " nav=" .. scan.nav .. " buildings=" .. scan.buildings .. " near=" .. tostring(s.nearSource or "-"))
end

function MC.scanStep(budgetMs)
    local scan = MC.state.scan
    if scan == nil then return true end
    local started = MC.clock()
    local budget = math.max(1, tonumber(budgetMs) or MC.settings.sliceMs)
    while MC.state.scan == scan do
        if scan.phase == "done" then
            MC.scanFinish(scan, scan.groups, scan.groupSource)
        else
            MC.scanWork(scan)
        end
        if MC.clock() - started >= budget then break end
    end
    MC.progress(scan)
    return MC.state.scan == nil
end

function MC.fallbackBoxes(anchors)
    local half = MC.settings.fallbackHalf
    local list = {}
    for index, a in ipairs(anchors) do
        local x, y = math.floor(tonumber(a.x) or 0), math.floor(tonumber(a.y) or 0)
        list[#list + 1] = { id = "mc_local_" .. x .. "_" .. y, label = "Local " .. index, minX = x - half, maxX = x + half,
            minY = y - half, maxY = y + half, dynamic = true, fallback = true }
    end
    return list
end

function MC.nearBegin(anchors)
    local s, st = MC.settings, MC.state
    local half = s.nearHalf
    local squares = {}
    for _, a in ipairs(anchors) do
        local x, y = tonumber(a.x), tonumber(a.y)
        if x ~= nil and y ~= nil and #squares < s.maxAnchors then
            local dup = false
            for _, q in ipairs(squares) do
                if math.abs(q.x - x) < half and math.abs(q.y - y) < half then dup = true end
            end
            if not dup then
                squares[#squares + 1] = { x = x, y = y, box = { x = math.floor(x) - half, y = math.floor(y) - half, w = half * 2, h = half * 2 } }
            end
        end
    end
    if #squares == 0 then return false end
    st.near = { squares = squares, si = 1, groups = {}, nav = 0, zones = 0, buildings = 0, source = "none" }
    st.near.scan = MC.newScan(squares[1].box, squares[1].box)
    st.near.scan.startedMs = MC.clock()
    st.near.startedMs = st.near.scan.startedMs
    MC.metrics.nearScans = MC.metrics.nearScans + 1
    return true
end

function MC.finishNear(near)
    local st = MC.state
    local list = MC.definitions(near.groups)
    local source = near.source
    if #list == 0 then
        local anchors = {}
        for index, q in ipairs(near.squares) do anchors[index] = { x = q.x, y = q.y } end
        list = MC.fallbackBoxes(anchors)
        source = "local_box"
        MC.metrics.fallbacks = MC.metrics.fallbacks + 1
    end
    st.near = nil
    if st.ready then return end
    ProjectALife.TownRegions.setDynamic(list, MC.mode() == "extended")
    st.nearReady, st.nearSource = true, source
    st.epoch = st.epoch + 1
    print("[ALIFE-MAP] near scan done towns=" .. #list .. " source=" .. tostring(source) .. " zones=" .. near.zones .. " nav=" .. near.nav
        .. " buildings=" .. near.buildings .. " ms=" .. (MC.clock() - (near.startedMs or 0)) .. " the full scan continues")
end

function MC.nearStep(budgetMs)
    local st = MC.state
    local near = st.near
    if near == nil then return true end
    local started = MC.clock()
    local budget = math.max(1, tonumber(budgetMs) or MC.settings.sliceMs)
    while st.near == near do
        local scan = near.scan
        if scan.phase == "done" then
            for _, g in ipairs(scan.groups) do near.groups[#near.groups + 1] = g end
            near.nav, near.zones, near.buildings = near.nav + scan.nav, near.zones + scan.zones, near.buildings + scan.buildings
            if scan.groupSource ~= "none" and (near.source == "none" or scan.groupSource == "zones") then near.source = scan.groupSource end
            near.si = near.si + 1
            local square = near.squares[near.si]
            if square == nil then
                MC.finishNear(near)
            else
                near.scan = MC.newScan(square.box, square.box)
            end
        else
            MC.scanWork(scan)
        end
        if MC.clock() - started >= budget then break end
    end
    return st.near == nil
end

function MC.fallbackDue()
    local s = MC.state
    if s.nearReady or s.ready then return false end
    if s.anchorSince == nil then
        if #MC.anchors() == 0 then return false end
        s.anchorSince = MC.clock()
        return false
    end
    return MC.clock() - s.anchorSince >= MC.settings.nearTimeoutMs
end

function MC.forceFallback()
    local s = MC.state
    local anchors = MC.anchors()
    if #anchors == 0 then return false end
    local list = MC.fallbackBoxes(anchors)
    s.near = nil
    ProjectALife.TownRegions.setDynamic(list, MC.mode() == "extended")
    s.nearReady, s.nearSource = true, "timeout_box"
    s.epoch = s.epoch + 1
    MC.metrics.fallbacks = MC.metrics.fallbacks + 1
    print("[ALIFE-MAP] no near scan result in " .. math.floor(MC.settings.nearTimeoutMs / 1000) .. " s, seeding around the player ("
        .. #list .. " boxes), the full scan continues")
    return true
end

function MC.sliceMs()
    local slice = ProjectALife.TickSlice
    if slice ~= nil and type(slice.sliceMs) == "function" then return slice.sliceMs() end
    return MC.settings.sliceMs
end

function MC.revalidate()
    local s = MC.state
    local name = nil
    if type(MC.adapters.mapName) == "function" then
        name = tostring(MC.adapters.mapName() or "")
    elseif type(getWorld) == "function" then
        local ok, value = pcall(MC.readMapName)
        if ok then name = value end
    end
    if name ~= nil and name ~= "" and s.mapName ~= nil and name ~= s.mapName then
        MC.reset()
        return true
    end
    return false
end

function MC.tick()
    local s = MC.state
    if s.phase == "scan" then
        local budget = MC.sliceMs()
        if not s.nearReady then
            if MC.fallbackDue() then MC.forceFallback() end
            if s.near == nil and s.nearTried ~= true and s.anchorSince ~= nil and MC.settings.nearScan and not s.nearReady then
                s.nearTried = true
                MC.nearBegin(MC.anchors())
            end
        end
        if s.near ~= nil then
            MC.nearStep(budget)
        else
            MC.scanStep(budget)
        end
    elseif s.phase == "idle" then
        if not MC.shouldRun() then
            s.phase = "off"
            return
        end
        if s.nextTryMs ~= nil and MC.clock() < s.nextTryMs then return end
        MC.begin()
    else
        s.watch = (s.watch or 0) + 1
        if s.watch >= MC.settings.watchTicks then
            s.watch = 0
            MC.revalidate()
        end
    end
end

function MC.rescan()
    local s = MC.state
    MC.metrics.rescans = MC.metrics.rescans + 1
    local store = MC.store()
    if store ~= nil then store.key, store.towns = nil, nil end
    s.bounds, s.mapName, s.mode, s.profile, s.scan, s.nextTryMs = nil, nil, nil, nil, nil, nil
    s.phase, s.ready, s.nearReady, s.near, s.anchorSince, s.nearTried = "idle", false, false, nil, nil, nil
    return true
end

function MC.reset()
    MC.state = { phase = "idle", ready = false, nearReady = false, epoch = 0, source = "none", guarded = {}, towns = 0, nav = 0, zones = 0, buildings = 0, ms = 0 }
    MC.metrics = { scans = 0, cacheHits = 0, guardedFeatures = 0, rulesFallback = 0, townless = 0,
        graphBounds = 0, populateWaits = 0, populateResets = 0, rescans = 0, faults = 0,
        nearScans = 0, fallbacks = 0, graphRects = 0, populateRescans = 0 }
    if ProjectALife.TownRegions ~= nil then ProjectALife.TownRegions.restoreStatic() end
end

function MC.admin(player, action)
    if not MC.on("mapcompat_admin") then return { ok = false, text = "Map data rows are off" } end
    if action == "mapcompat_rescan" then
        MC.rescan()
        return { ok = true, text = "Map data rescan started, watch the [ALIFE-MAP] line in the console" }
    elseif action == "mapcompat_qa" then
        return { ok = true, text = MC.qaLine() .. " | " .. MC.line() }
    end
    return { ok = false, text = "Unknown map data action" }
end

ProjectALife.Handlers.add("OnTick", "ALifeMapCompat", MC.tick, { every = MC.settings.every })

return MC
