require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Interface/Creator/ALifeCreatorCore"

local Creator = ProjectALife.CreatorScreen

local Compat = {
    covered = nil,
    layerSources = { Top = true },
    layerSlots = { ["base:sweater"] = "Sweater", ["base:sweaterhat"] = "Sweater",
        ["base:tshirt"] = "Tshirt", ["base:tanktop"] = "TankTop" },
    ownerTags = { "APPLY_OWNER_NAME", "MONOGRAM_OWNER_NAME" },
    view = { animSet = "alife-creator", zoom = -3, yOffset = 0, xOffset = 0 },
    metrics = { layersMoved = 0, capturesReleased = 0, viewResets = 0 },
}
Creator.compat = Compat

function Compat.on(row)
    local experiments = ProjectALife.Experiments
    if experiments == nil or type(experiments.enabled) ~= "function" then return false end
    return experiments.enabled(row) == true
end

function Compat.normalize(raw)
    if raw == nil or raw == false then return nil end
    local text = string.match(string.lower(tostring(raw)), "^%s*(.-)%s*$")
    if text == "" or text == "none" or text == "nil" then return nil end
    if string.find(text, ":", 1, true) == nil then text = "base:" .. text end
    return text
end

function Compat.coveredLocations()
    if Compat.covered ~= nil then return Compat.covered end
    local set = {}
    for _, list in pairs(Creator.clothingLocations or {}) do
        for _, name in ipairs(list) do
            local id = Compat.normalize(name)
            if id ~= nil then set[id] = true end
        end
    end
    Compat.covered = set
    return set
end

function Compat.isFaceLocation(id)
    local path = string.match(tostring(id or ""), ":(.+)$") or tostring(id or "")
    return string.find(path, "face", 1, true) ~= nil
end

function Creator.isModdedLocation(id)
    id = Compat.normalize(id)
    if id == nil then return false end
    if not Compat.on("creatorcompat_locations") then
        return string.find(id, ":", 1, true) ~= nil and string.sub(id, 1, 5) ~= "base:"
    end
    if Creator.hiddenLocations ~= nil and Creator.hiddenLocations[id] then return false end
    if Compat.coveredLocations()[id] then return false end
    return not Compat.isFaceLocation(id)
end

function Compat.groupLocations()
    local result = {}
    if BodyLocations == nil or type(BodyLocations.getGroup) ~= "function" then return result end
    local group = BodyLocations.getGroup("Human")
    if group == nil or type(group.getAllLocations) ~= "function" then return result end
    local all = group:getAllLocations()
    if all == nil or type(all.size) ~= "function" then return result end
    for index = 0, all:size() - 1 do
        local location = all:get(index)
        if location ~= nil and type(location.getId) == "function" then
            local id = Compat.normalize(location:getId())
            if id ~= nil then result[#result + 1] = id end
        end
    end
    return result
end

function Compat.eachItem(items, append)
    if type(items) == "table" then
        for _, fullType in ipairs(items) do append(fullType) end
    elseif items ~= nil and type(items.size) == "function" then
        for index = 0, items:size() - 1 do append(items:get(index)) end
    end
end

function Creator.appendFaceItems(append)
    if not Compat.on("creatorcompat_locations") or type(getAllItemsForBodyLocation) ~= "function" then return 0 end
    local covered, count = Compat.coveredLocations(), 0
    for _, id in ipairs(Compat.groupLocations()) do
        if Compat.isFaceLocation(id) and not covered[id]
                and not (Creator.hiddenLocations ~= nil and Creator.hiddenLocations[id]) then
            Compat.eachItem(getAllItemsForBodyLocation(id), append)
            count = count + 1
        end
    end
    return count
end

function Compat.ownerNamed(item)
    if ItemTag == nil or type(item.hasTag) ~= "function" then return false end
    for _, name in ipairs(Compat.ownerTags) do
        local tag = ItemTag[name]
        if tag ~= nil and item:hasTag(tag) == true then return true end
    end
    return false
end

function Creator.choiceLabel(made)
    if made == nil or type(made.getDisplayName) ~= "function" then return nil end
    local label = made:getDisplayName()
    if not Compat.on("creatorcompat_dogtags") or not Compat.ownerNamed(made)
            or type(made.getScriptItem) ~= "function" then return label end
    local script = made:getScriptItem()
    if script == nil or type(script.getDisplayName) ~= "function" then return label end
    local plain = script:getDisplayName()
    if type(plain) ~= "string" or plain == "" then return label end
    return plain
end

function Compat.poolIds(pool)
    local list = {}
    for id in string.gmatch(tostring(pool or "") .. "|", "(.-)|") do
        id = string.match(id, "^%s*(.-)%s*$")
        if id ~= "" and id ~= "none" and id ~= "remove" then list[#list + 1] = id end
    end
    return list
end

function Compat.planLayerSplit(slot, pool, outfit, locationOf, collide)
    if not Compat.layerSources[slot] or type(locationOf) ~= "function" then return nil end
    local base, layers = {}, {}
    for _, id in ipairs(Compat.poolIds(pool)) do
        local where = Compat.normalize(locationOf(id))
        local target = where ~= nil and Compat.layerSlots[where] or nil
        if target ~= nil and target ~= slot then
            layers[#layers + 1] = { id = id, where = where, target = target }
        else
            base[#base + 1] = { id = id, where = where }
        end
    end
    if #base == 0 or #layers == 0 then return nil end
    local moves, keep = {}, {}
    for _, entry in ipairs(base) do keep[#keep + 1] = entry.id end
    for _, layer in ipairs(layers) do
        local free = #Compat.poolIds(type(outfit) == "table" and outfit[layer.target] or nil) == 0
        local clash = false
        for _, entry in ipairs(base) do
            if entry.where ~= nil and type(collide) == "function" and collide(layer.where, entry.where) then clash = true end
        end
        if free and not clash then
            moves[layer.target] = moves[layer.target] or {}
            table.insert(moves[layer.target], layer.id)
        else
            keep[#keep + 1] = layer.id
        end
    end
    local any = false
    for _ in pairs(moves) do any = true end
    if not any then return nil end
    return table.concat(keep, "|"), moves
end

function Creator.splitLayerPool(window, slot, combo)
    if not Compat.on("creatorcompat_layers") or window == nil or combo == nil then return false end
    local combos = window.clothingCombos
    if type(combos) ~= "table" or type(Creator.selectedData) ~= "function" or type(Creator.selectData) ~= "function" then
        return false
    end
    local outfit = {}
    for name, other in pairs(combos) do outfit[name] = Creator.selectedData(other) end
    local keep, moves = Compat.planLayerSplit(slot, Creator.selectedData(combo), outfit,
        Creator.itemBodyLocation, Creator.locationsCollide)
    if keep == nil then return false end
    local moved = {}
    for target in pairs(moves) do
        if combos[target] == nil then return false end
    end
    Creator.selectData(combo, keep ~= "" and keep or "none")
    for target, ids in pairs(moves) do
        Creator.selectData(combos[target], table.concat(ids, "|"))
        moved[#moved + 1] = string.upper(target)
        Compat.metrics.layersMoved = Compat.metrics.layersMoved + #ids
    end
    table.sort(moved)
    if window.statusLabel ~= nil and type(window.statusLabel.setName) == "function" then
        window.statusLabel:setName("LAYER MOVED TO " .. table.concat(moved, ", ") .. " - WORN OVER THE " .. string.upper(slot))
    end
    return true
end

function Creator.releasePreviewCapture(panel)
    if panel == nil or panel.mouseDown ~= true then return false end
    panel.mouseDown, panel.dragX = false, 0
    if panel.javaObject ~= nil and type(panel.setCapture) == "function" then panel:setCapture(false) end
    Compat.metrics.capturesReleased = Compat.metrics.capturesReleased + 1
    return true
end

function Creator.previewCaptureWatch(panel)
    if panel == nil or panel.mouseDown ~= true or not Compat.on("creatorcompat_preview") then return false end
    if type(isMouseButtonDown) ~= "function" or isMouseButtonDown(0) == true then return false end
    return Creator.releasePreviewCapture(panel)
end

function Compat.previewList(window)
    if type(window) ~= "table" then return {} end
    if type(window.previewAvatars) == "table" and #window.previewAvatars > 0 then return window.previewAvatars end
    return window.avatar ~= nil and { window.avatar } or {}
end

function Creator.resetPreviewView(avatar)
    if avatar == nil or avatar.javaObject == nil then return false end
    Creator.releasePreviewCapture(avatar)
    local view = Compat.view
    avatar.palAnimSet = view.animSet
    if type(avatar.setAnimSetName) == "function" then avatar:setAnimSetName(view.animSet) end
    if type(avatar.setDirection) == "function" and IsoDirections ~= nil then avatar:setDirection(IsoDirections.S) end
    if type(avatar.setIsometric) == "function" then avatar:setIsometric(false) end
    if type(avatar.setDoRandomExtAnimations) == "function" then avatar:setDoRandomExtAnimations(false) end
    if type(avatar.setZoom) == "function" then avatar:setZoom(view.zoom) end
    if type(avatar.setYOffset) == "function" then avatar:setYOffset(view.yOffset) end
    if type(avatar.setXOffset) == "function" then avatar:setXOffset(view.xOffset) end
    avatar.palAppliedKey, avatar.palSubmitted = nil, false
    Compat.metrics.viewResets = Compat.metrics.viewResets + 1
    return true
end

function Creator.previewOpened(window)
    if not Compat.on("creatorcompat_preview") then return false end
    for _, avatar in ipairs(Compat.previewList(window)) do
        Creator.resetPreviewView(avatar)
        if type(avatar.clearVariables) == "function" and avatar.javaObject ~= nil then avatar:clearVariables() end
    end
    window.avatarAnimationApplied = "idle"
    if window.avatarAnimation ~= nil and type(Creator.selectData) == "function" then
        Creator.selectData(window.avatarAnimation, "idle")
    end
    return true
end

function Creator.previewProfileSwitched(window)
    return Creator.previewOpened(window)
end

function Creator.previewHidden(window)
    for _, avatar in ipairs(Compat.previewList(window)) do Creator.releasePreviewCapture(avatar) end
end

function Creator.previewClassChanged(window, weaponClass)
    if not Compat.on("creatorcompat_preview") or type(window) ~= "table" then return false end
    if window.previewWeaponClass == weaponClass then return false end
    for _, avatar in ipairs(Compat.previewList(window)) do Creator.resetPreviewView(avatar) end
    return true
end

return Compat
