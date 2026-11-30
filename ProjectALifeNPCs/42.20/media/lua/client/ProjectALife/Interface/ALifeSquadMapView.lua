ProjectALife = ProjectALife or {}
if ProjectALife.SquadMapView then return ProjectALife.SquadMapView end

local View = {
    labelRadius = 220,
    labelNearest = 12,
    lowZoom = 0.3,
    pingMs = 600,
    modes = { "smart", "all", "none" },
    chips = { "Friendly", "Neutral", "Hostile", "Vehicles", "Outposts" },
    relationCache = {},
    relationCount = 0,
    last = {},
    lastCount = 0,
    pings = {},
    pingCount = 0,
    metrics = { passes = 0, shown = 0, hidden = 0, pings = 0 },
    query = "",
}
ProjectALife.SquadMapView = View

function View.prefs()
    local prefs = ProjectALife.MenuPrefs
    if type(prefs) ~= "table" then return nil end
    return prefs
end

function View.labelMode()
    if View.forcedMode ~= nil then return View.forcedMode end
    local prefs = View.prefs()
    local mode = prefs ~= nil and type(prefs.mapLabels) == "function" and prefs.mapLabels() or nil
    if mode == "all" or mode == "none" then return mode end
    return "smart"
end

function View.cycleLabels()
    local mode = View.labelMode()
    local nextMode = "smart"
    for index = 1, #View.modes do
        if View.modes[index] == mode then nextMode = View.modes[index % #View.modes + 1] end
    end
    local prefs = View.prefs()
    if prefs ~= nil and type(prefs.setMapLabels) == "function" then prefs.setMapLabels(nextMode) end
    if View.forcedMode ~= nil then View.forcedMode = nextMode end
    return nextMode
end

function View.chipOn(name)
    if View.forcedChips ~= nil then return View.forcedChips[name] ~= false end
    local prefs = View.prefs()
    if prefs ~= nil and type(prefs.mapShow) == "function" then return prefs.mapShow(name) == true end
    return true
end

function View.toggleChip(name)
    local on = not View.chipOn(name)
    local prefs = View.prefs()
    if prefs ~= nil and type(prefs.setMapShow) == "function" then prefs.setMapShow(name, on) end
    if View.forcedChips ~= nil then View.forcedChips[name] = on end
    View.filterStamp = (View.filterStamp or 0) + 1
    return on
end

function View.searchText()
    if View.forcedSearch ~= nil then return View.forcedSearch end
    local prefs = View.prefs()
    if prefs ~= nil and type(prefs.mapSearch) == "function" then return prefs.mapSearch() end
    return View.typed or ""
end

function View.setSearch(text)
    text = string.sub(tostring(text or ""), 1, 24)
    if View.forcedSearch ~= nil then View.forcedSearch = text end
    View.typed = text
    local prefs = View.prefs()
    if prefs ~= nil and type(prefs.setMapSearch) == "function" then prefs.setMapSearch(text) end
    View.filterStamp = (View.filterStamp or 0) + 1
    return text
end

function View.needle()
    local text = View.searchText()
    if text == View.needleSource then return View.needleLower end
    View.needleSource = text
    local trimmed = string.gsub(text, "^%s+", "")
    trimmed = string.gsub(trimmed, "%s+$", "")
    View.needleLower = string.lower(trimmed)
    return View.needleLower
end

function View.matches(row, needle)
    if needle == nil or needle == "" then return true end
    local label = type(row) == "table" and row.label or nil
    if type(label) ~= "string" then return false end
    return string.find(string.lower(label), needle, 1, true) ~= nil
end

function View.relationOf(row)
    local id = type(row) == "table" and row.factionId or nil
    if type(id) ~= "string" or id == "" then
        if type(row) == "table" and (row.bloc == "raider" or row.bloc == "crime" or row.bloc == "gang") then return "hostile" end
        return "neutral"
    end
    local cached = View.relationCache[id]
    if cached ~= nil then return cached end
    local relation
    local catalog = ProjectALife.Catalog
    if catalog ~= nil and type(catalog.faction) == "function" then
        local ok, faction = pcall(catalog.faction, id)
        if ok and type(faction) == "table" and type(faction.relations) == "table" then relation = faction.relations.player end
    end
    if relation == "allied" or relation == "friendly" or relation == "peaceful" then relation = "friendly"
    elseif relation == "hostile" or relation == "careful" then relation = relation
    else relation = "neutral" end
    if View.relationCount >= 256 then View.relationCache, View.relationCount = {}, 0 end
    View.relationCache[id] = relation
    View.relationCount = View.relationCount + 1
    return relation
end

function View.classOf(row)
    if row.outpost == true then return "Outposts" end
    local relation = View.relationOf(row)
    if relation == "friendly" then return "Friendly" end
    if relation == "hostile" then return "Hostile" end
    return "Neutral"
end

function View.visible(row, state)
    if type(row) ~= "table" then return false end
    if state.all then return state.needle == "" or View.matches(row, state.needle) end
    if not state.show[View.classOf(row)] then return false end
    return View.matches(row, state.needle)
end

function View.filterState()
    local state = View.state or { show = {} }
    View.state = state
    local all = true
    local bits = 0
    for index = 1, #View.chips do
        local name = View.chips[index]
        local on = View.chipOn(name)
        state.show[name] = on
        if not on then all = false else bits = bits + 2 ^ index end
    end
    state.bits = bits
    state.needle = View.needle()
    state.all = all
    return state
end

function View.titleTone(relation, tones)
    local function mix(a, b, t)
        return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
    end
    if relation == "friendly" then return mix(tones.green, tones.faint, 0.5) end
    if relation == "hostile" then return tones.red end
    if relation == "careful" then return tones.amber end
    return mix(tones.faint, tones.line, 0.4)
end

function View.insertNear(listE, listD, count, entry, distance, limit)
    if count >= limit and distance >= listD[count] then return count end
    local at = count + 1
    for i = 1, count do
        if distance < listD[i] then
            at = i
            break
        end
    end
    local top = math.min(count + 1, limit)
    for i = top, at + 1, -1 do
        listE[i], listD[i] = listE[i - 1], listD[i - 1]
    end
    listE[at], listD[at] = entry, distance
    return top
end

function View.choose(entries, view)
    local metrics = View.metrics
    metrics.passes = metrics.passes + 1
    local mode = view.mode or View.labelMode()
    local lowZoom = (tonumber(view.scale) or 1) < View.lowZoom
    local near = View.nearScratch
    if near == nil then
        near = { mouseE = {}, mouseD = {}, centreE = {}, centreD = {} }
        View.nearScratch = near
    end
    local mouseE, mouseD, centreE, centreD = near.mouseE, near.mouseD, near.centreE, near.centreD
    local nMouse, nCentre = 0, 0
    local radius2 = View.labelRadius * View.labelRadius
    local limit = View.labelNearest
    local cx, cy, mx, my = view.cx, view.cy, view.mx, view.my
    local hoveredKey, selectedKey = view.hoveredKey, view.selectedKey
    local ambient = mode == "smart" and not lowZoom
    local shown = 0
    for index = 1, #entries do
        local entry = entries[index]
        local key = entry.key
        local hit = entry.hit == true
        local want = false
        if hit or (key ~= nil and (key == hoveredKey or key == selectedKey)) or (entry.interest and mode ~= "none") or mode == "all" then
            want = true
        elseif ambient then
            if entry.squad.fight == true then
                want = true
            else
                local dx, dy = entry.sx - mx, entry.sy - my
                local d = dx * dx + dy * dy
                if d <= radius2 then nMouse = View.insertNear(mouseE, mouseD, nMouse, entry, d, limit) end
                dx, dy = entry.sx - cx, entry.sy - cy
                nCentre = View.insertNear(centreE, centreD, nCentre, entry, dx * dx + dy * dy, limit)
            end
        end
        entry.want = want
        entry.match = hit
        if want then shown = shown + 1 end
    end
    local budget = limit
    for index = 1, nMouse do
        local entry = mouseE[index]
        if budget > 0 and not entry.want then
            entry.want = true
            budget = budget - 1
            shown = shown + 1
        end
        mouseE[index] = nil
    end
    for index = 1, nCentre do
        local entry = centreE[index]
        if budget > 0 and not entry.want then
            entry.want = true
            budget = budget - 1
            shown = shown + 1
        end
        centreE[index] = nil
    end
    metrics.shown, metrics.hidden = shown, #entries - shown
    return shown
end

function View.observe(key, veh, now)
    if key == nil then return end
    local before = View.last[key]
    local flying = veh == "car" or veh == "heli"
    if before ~= nil and before ~= false and (before == "car" or before == "heli") and not flying then
        if View.pings[key] == nil then View.pingCount = View.pingCount + 1 end
        View.pings[key] = now
        View.metrics.pings = View.metrics.pings + 1
    end
    if before == nil then
        View.lastCount = View.lastCount + 1
        if View.lastCount > 600 then View.last, View.lastCount, View.pings, View.pingCount = {}, 0, {}, 0 end
    end
    View.last[key] = veh or false
end

function View.pingAge(key, now)
    local started = View.pings[key]
    if started == nil then return nil end
    local age = (tonumber(now) or 0) - started
    if age < 0 or age > View.pingMs then
        View.pings[key] = nil
        View.pingCount = math.max(0, View.pingCount - 1)
        return nil
    end
    return age / View.pingMs
end

return View
