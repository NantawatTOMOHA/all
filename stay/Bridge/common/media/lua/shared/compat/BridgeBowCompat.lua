BridgeBowCompat = BridgeBowCompat or {}
local M = BridgeBowCompat

local MOD_ID = "RadArchery"
local MOD_IDS = { "RadArchery", "RadArcheryRestrung", "Fletcher" }
local RETRY_EVERY = 60
local ticks = 0
local lastArrowByBowType = {}
local ARROW_ROUND = "Base.RadPinpointCarbonArrow"
local ARROW_PACK = "Base.RadPinpointCarbonArrowPack"
local ARROW_CRATE = "Base.RadPinpointCarbonArrowCrate"

M.MOD_ID = MOD_ID
M.MOD_IDS = MOD_IDS
M.RETRY_EVERY = RETRY_EVERY

local function warn(text)
    if M.testing then return end
    print("[BridgeBowCompat] " .. tostring(text))
end

local function hasMod(mods)
    if mods == nil then return false end
    local function match(id)
        id = tostring(id)
        for _, modId in ipairs(MOD_IDS) do
            if id == modId or id == "\\" .. modId then return true end
        end
        return false
    end
    if type(mods) == "table" then
        for _, id in ipairs(mods) do
            if match(id) then return true end
        end
        return false
    end
    for _, modId in ipairs(MOD_IDS) do
        local ok, yes = pcall(function() return mods:contains(modId) end)
        if ok and yes then return true end
        ok, yes = pcall(function() return mods:contains("\\" .. modId) end)
        if ok and yes then return true end
    end
    local n = 0
    pcall(function() n = mods:size() end)
    for i = 0, n - 1 do
        local id = nil
        pcall(function() id = mods:get(i) end)
        if id ~= nil and match(id) then return true end
    end
    return false
end

function M.active()
    if M.modActive == true then return true end
    local on = false
    pcall(function() on = hasMod(getActivatedMods()) end)
    if on then M.modActive = true end
    return on
end

local function radArchery()
    local mod = rawget(_G, "RadArchery")
    if type(mod) == "table" then return mod end
    return nil
end

local function fletcher()
    local mod = rawget(_G, "Fletcher")
    if type(mod) == "table" then return mod end
    return nil
end

local function bowSet()
    local mod = radArchery()
    if mod == nil then return nil end
    local set = mod.Bows
    if type(set) == "table" then return set end
    return nil
end

function M.isFletcherBow(item)
    if item == nil then return false end
    local F = fletcher()
    if F == nil then return false end
    if type(F.isHandBow) == "function" then
        local ok, yes = pcall(F.isHandBow, item)
        if ok then return yes == true end
    end
    local full = nil
    pcall(function() full = item:getFullType() end)
    if type(full) ~= "string" then return false end
    if type(F.BOW_DEFS) == "table" then
        local def = F.BOW_DEFS[full]
        return type(def) == "table" and (def.kind or "bow") == "bow"
    end
    if type(F.isLauncher) == "function" and type(F.launcherKind) == "function" then
        local ok1, launch = pcall(F.isLauncher, item)
        local ok2, kind = pcall(F.launcherKind, item)
        return ok1 and launch == true and ok2 and kind == "bow"
    end
    return false
end

function M.isBow(item)
    if item == nil then return false end
    if M.isFletcherBow(item) then return true end
    local set = bowSet()
    if set == nil then return false end
    local t = nil
    pcall(function() t = item:getType() end)
    return type(t) == "string" and set[t] ~= nil
end

local function isFletcherBowDesc(desc)
    if type(desc) ~= "table" then return false end
    local F = fletcher()
    if F == nil or type(F.BOW_DEFS) ~= "table" then return false end
    local full = desc.fullType
    if type(full) ~= "string" then return false end
    local def = F.BOW_DEFS[full]
    return type(def) == "table" and (def.kind or "bow") == "bow"
end

function M.isBowDesc(desc)
    if type(desc) ~= "table" then return false end
    if isFletcherBowDesc(desc) then return true end
    local set = bowSet()
    if set == nil then return false end
    local full = desc.fullType
    if type(full) ~= "string" then return false end
    local module, t = string.match(full, "^([^%.]+)%.(.+)$")
    return module == "Base" and type(t) == "string" and set[t] ~= nil
end

local function fletcherArrowEntries()
    local F = fletcher()
    local out = {}
    if F == nil or type(F.arrowsByRank) ~= "function" or type(F.ARROW_DEFS) ~= "table" then return out end
    local ok, ranked = pcall(F.arrowsByRank, "arrow")
    if not ok or type(ranked) ~= "table" then return out end
    local seen = {}
    for _, t in ipairs(ranked) do
        local def = F.ARROW_DEFS[t]
        if type(t) == "string" and type(def) == "table" and (def.family or "arrow") == "arrow"
                and def.special ~= true and not seen[t] then
            seen[t] = true
            out[#out + 1] = t
        end
    end
    return out
end

function M.arrowEntries(desc)
    if isFletcherBowDesc(desc) or (desc == nil and radArchery() == nil and fletcher() ~= nil) then
        return fletcherArrowEntries()
    end
    local mod = radArchery()
    if mod == nil then return {} end
    local arrows = mod.BowArrows
    if type(arrows) ~= "table" then return {} end
    local out, seenKey, seenItem = {}, {}, {}
    local function add(key)
        if type(key) ~= "string" or key == "" or seenKey[key] then return end
        local entry = arrows[key]
        if type(entry) ~= "table" then return end
        local item = entry.item
        if type(item) ~= "string" or item == "" or seenItem[item] then return end
        seenKey[key] = true
        seenItem[item] = true
        out[#out + 1] = item
    end
    local pref = mod.BowArrowPreference
    if type(pref) == "table" then
        for _, key in ipairs(pref) do add(key) end
    end
    for key, entry in pairs(arrows) do
        if type(entry) == "table" and type(entry.item) == "string" then add(key) end
    end
    return out
end

function M.archeryLevel()
    if type(isServer) == "function" then
        local srv = false
        pcall(function() srv = isServer() == true end)
        if srv then return nil end
    end
    local skills = rawget(_G, "BridgeSkills")
    if type(skills) ~= "table" or type(skills.level) ~= "function" then return nil end
    local level = nil
    pcall(function() level = skills.level("Archery") end)
    if type(level) ~= "number" then return nil end
    return level
end

local function ensureSkillTracked()
    local data = rawget(_G, "BridgeData")
    local keys = type(data) == "table" and data.SKILL_KEYS or nil
    if type(keys) == "table" then
        local found = false
        for _, k in ipairs(keys) do
            if k == "Archery" then found = true break end
        end
        if not found then keys[#keys + 1] = "Archery" end
    end
    local skills = rawget(_G, "BridgeSkills")
    local tracked = type(skills) == "table" and skills.TRACKED or nil
    if type(tracked) == "table" and tracked ~= keys then
        local found = false
        for _, k in ipairs(tracked) do
            if k == "Archery" then found = true break end
        end
        if not found then tracked[#tracked + 1] = "Archery" end
    end
end

local loadedArrowKey

local function arrowEntryForKey(key)
    local mod = radArchery()
    if mod == nil or type(key) ~= "string" then return nil end
    if type(mod.ArrowByItemKey) == "table" and mod.ArrowByItemKey[key] ~= nil then
        return mod.ArrowByItemKey[key]
    end
    if type(mod.AmmoByItemKey) == "table" and mod.AmmoByItemKey[key] ~= nil then
        return mod.AmmoByItemKey[key]
    end
    return nil
end

local function isArrowType(full)
    if type(full) ~= "string" then return false end
    local F = fletcher()
    if F ~= nil and type(F.ARROW_DEFS) == "table" then
        local def = F.ARROW_DEFS[full]
        if type(def) == "table" and (def.family or "arrow") == "arrow" then return true end
    end
    return arrowEntryForKey(full) ~= nil
end

local function arrowDamageMulti(item)
    if item ~= nil and M.isFletcherBow(item) then
        local F = fletcher()
        local arrow = loadedArrowKey(item)
        if arrow == nil and F ~= nil and type(F.bowArrow) == "function" then
            local ok, found = pcall(F.bowArrow, item)
            if ok then arrow = found end
        end
        local def = F ~= nil and type(F.ARROW_DEFS) == "table" and type(arrow) == "string" and F.ARROW_DEFS[arrow] or nil
        local dmg = type(def) == "table" and tonumber(def.damage) or nil
        if dmg == nil or dmg ~= dmg or dmg <= 0 then return 1.0 end
        return dmg
    end
    local mod = radArchery()
    if mod == nil then return 1.0 end
    local entry = nil
    local key = loadedArrowKey(item)
    if key == nil and item ~= nil then
        local full = nil
        pcall(function() full = item:getFullType() end)
        if type(full) == "string" then key = lastArrowByBowType[full] end
    end
    entry = arrowEntryForKey(key)
    if entry == nil and type(mod.loadedArrow) == "function" then
        pcall(function() entry = mod.loadedArrow(item) end)
    end
    local mult = entry ~= nil and tonumber(entry.damageMulti) or nil
    if mult == nil or mult ~= mult or mult <= 0 then return 1.0 end
    return mult
end

local function applyBowFields(desc, item)
    if type(desc) ~= "table" then return desc end
    desc.sound = "BowRelease"
    desc.flash = false
    desc.smoke = false
    local mult = arrowDamageMulti(item)
    local minD, maxD = nil, nil
    local script = nil
    pcall(function() script = item:getScriptItem() end)
    if script ~= nil then
        pcall(function() minD = tonumber(script:getMinDamage()) end)
        pcall(function() maxD = tonumber(script:getMaxDamage()) end)
    end
    if minD == nil then minD = tonumber(desc.minDamage) or 0 end
    if maxD == nil then maxD = tonumber(desc.maxDamage) or 0 end
    desc.minDamage = minD * mult
    desc.maxDamage = maxD * mult
    return desc
end

local function inventoryItems(body)
    local scan = rawget(_G, "BridgeInventoryScan")
    if type(scan) == "table" and type(scan.items) == "function" then
        local ok, list = pcall(scan.items, body)
        if ok and type(list) == "table" then return list end
    end
    local out = {}
    pcall(function()
        local inv = body:getInventory()
        local items = inv:getItems()
        for i = 0, items:size() - 1 do
            out[#out + 1] = items:get(i)
        end
    end)
    return out
end

local function quiverItems(body)
    local out = {}
    local F = fletcher()
    if body == nil or F == nil or type(F.wornQuivers) ~= "function" then return out end
    local ok, list = pcall(F.wornQuivers, body)
    if not ok or type(list) ~= "table" then return out end
    for _, quiver in ipairs(list) do
        local inv = nil
        pcall(function() inv = quiver and quiver:getInventory() end)
        if inv ~= nil then
            local items = nil
            pcall(function() items = inv:getItems() end)
            if items ~= nil then
                for i = 0, items:size() - 1 do
                    local it = nil
                    pcall(function() it = items:get(i) end)
                    if it ~= nil then out[#out + 1] = it end
                end
            end
        end
    end
    return out
end

local function mergedItems(body, items)
    local out, seen = {}, {}
    local function add(it)
        if it ~= nil and not seen[it] then
            seen[it] = true
            out[#out + 1] = it
        end
    end
    if type(items) == "table" then
        for _, it in ipairs(items) do add(it) end
    else
        for _, it in ipairs(inventoryItems(body)) do add(it) end
    end
    for _, it in ipairs(quiverItems(body)) do add(it) end
    return out
end

local function findBowItem(body, desc)
    if body == nil or type(desc) ~= "table" then return nil end
    local full = desc.fullType
    if type(full) ~= "string" then return nil end
    local mark = nil
    local rules = rawget(_G, "BridgeGunRules")
    if type(rules) == "table" then mark = rules.MARK end
    local function matches(it)
        if not M.isBow(it) then return false end
        local itFull = nil
        pcall(function() itFull = it:getFullType() end)
        return itFull == full
    end
    local function isMarked(it)
        local marked = false
        if type(mark) == "string" then
            pcall(function()
                local md = it:getModData()
                marked = type(md) == "table" and md[mark] == true
            end)
        end
        return marked
    end
    local primary, secondary = nil, nil
    pcall(function() primary = body:getPrimaryHandItem() end)
    pcall(function() secondary = body:getSecondaryHandItem() end)
    if matches(primary) then return primary end
    if matches(secondary) then return secondary end
    local fallback = nil
    for _, it in ipairs(inventoryItems(body)) do
        if matches(it) then
            if isMarked(it) then return it end
            if fallback == nil then fallback = it end
        end
    end
    return fallback
end

local function setLoadedArrow(item, fullType)
    if item == nil or type(fullType) ~= "string" or fullType == "" then return end
    if M.isFletcherBow(item) then
        pcall(function()
            local md = item:getModData()
            if type(md) == "table" then md.fl_nocked = fullType end
        end)
        local F = fletcher()
        if F ~= nil and type(F.setBowArrow) == "function" then
            pcall(F.setBowArrow, item, fullType)
        end
        return
    end
    pcall(function()
        local md = item:getModData()
        if type(md) == "table" then md.RadArchery_loadedArrow = fullType end
    end)
end

loadedArrowKey = function(item)
    if item == nil then return nil end
    if M.isFletcherBow(item) then
        local key = nil
        pcall(function()
            local md = item:getModData()
            if type(md) == "table" and type(md.fl_nocked) == "string" then key = md.fl_nocked end
        end)
        if type(key) == "string" and key ~= "" then return key end
        local F = fletcher()
        if F ~= nil and type(F.bowArrow) == "function" then
            local ok, arrow = pcall(F.bowArrow, item)
            if ok and type(arrow) == "string" and arrow ~= "" then return arrow end
        end
        return nil
    end
    local key = nil
    pcall(function()
        local md = item:getModData()
        if type(md) == "table" and type(md.RadArchery_loadedArrow) == "string" then
            key = md.RadArchery_loadedArrow
        end
    end)
    if type(key) == "string" and key ~= "" then return key end
    return nil
end

local fletcherBowLocation
local function bowSlot()
    if fletcherBowLocation ~= nil then return fletcherBowLocation end
    if type(ItemBodyLocation) == "table" and type(ResourceLocation) == "table" then
        local ok, loc = pcall(function() return ItemBodyLocation.get(ResourceLocation.of("fletcher:bow")) end)
        if ok and loc ~= nil then fletcherBowLocation = loc end
    end
    return fletcherBowLocation
end

local function isBowVisual(F, full)
    if type(full) ~= "string" or type(F) ~= "table" then return false end
    if type(F.VISUALS) == "table" and F.VISUALS[full] then
        if type(F.ARROW_VISUALS) == "table" and F.ARROW_VISUALS[full] then return false end
        if type(F.LIGHT_VISUALS) == "table" and F.LIGHT_VISUALS[full] then return false end
        return true
    end
    if type(F.BOW_DEFS) == "table" then
        for _, def in pairs(F.BOW_DEFS) do
            if type(def) == "table" and (full == def.rest or full == def.drawVisual) then return true end
        end
    end
    return false
end

local function removeLookItem(body, item)
    if body == nil or item == nil then return end
    pcall(function() body:removeWornItem(item, false) end)
    pcall(function()
        local container = item:getContainer()
        if container ~= nil then container:Remove(item) end
    end)
end

function M.syncFletcherVisual(body, item)
    if body == nil then return false end
    local F = fletcher()
    if F == nil or type(F.BOW_DEFS) ~= "table" then return false end
    local held = nil
    pcall(function() held = body:getPrimaryHandItem() end)
    local handBow = nil
    if held ~= nil and M.isFletcherBow(held) then handBow = held end
    if handBow == nil and item ~= nil and M.isFletcherBow(item) then handBow = item end
    local loc = bowSlot()
    local inv = nil
    pcall(function() inv = body:getInventory() end)
    local changed = false
    if handBow ~= nil then
        local def = nil
        if type(F.bowDef) == "function" then
            local ok, d = pcall(F.bowDef, handBow)
            if ok then def = d end
        end
        if type(def) ~= "table" then
            local full = nil
            pcall(function() full = handBow:getFullType() end)
            if type(full) == "string" then def = F.BOW_DEFS[full] end
        end
        if type(def) == "table" then
            local state = nil
            pcall(function() state = BridgeGunfight and BridgeGunfight.state end)
            local reloadStage = nil
            pcall(function() reloadStage = BridgeGunfight and BridgeGunfight.reloadStage end)
            local aiming = state == "aim" or state == "backstep" or state == "peek" or state == "sidestep"
            local loading = reloadStage ~= nil or state == "reload" or state == "reload-flee"
            local want = nil
            if type(F.wantedVisual) == "function" then
                local ok, w = pcall(F.wantedVisual, body, handBow, def, loading, aiming)
                if ok then want = w end
            end
            if want == nil then want = (aiming and not loading) and def.drawVisual or def.rest end
            if loc ~= nil then
                local current = nil
                pcall(function() current = body:getWornItem(loc) end)
                local currentType = nil
                pcall(function() if current ~= nil then currentType = current:getFullType() end end)
                if want ~= nil and currentType ~= want then
                    if current ~= nil then removeLookItem(body, current); current = nil end
                    local added = nil
                    if inv ~= nil then pcall(function() added = inv:AddItem(want) end) end
                    if added ~= nil then
                        local setLoc = loc
                        pcall(function()
                            local bl = added:getBodyLocation()
                            if bl ~= nil then setLoc = bl end
                        end)
                        pcall(function() body:setWornItem(setLoc, added) end)
                        changed = true
                    end
                elseif want == nil and current ~= nil then
                    removeLookItem(body, current)
                    changed = true
                end
            end
            if inv ~= nil then
                local items = nil
                pcall(function() items = inv:getItems() end)
                if items ~= nil then
                    for i = items:size() - 1, 0, -1 do
                        local it = nil
                        pcall(function() it = items:get(i) end)
                        local full = nil
                        if it ~= nil then pcall(function() full = it:getFullType() end) end
                        if it ~= nil and isBowVisual(F, full) then
                            local wornNow = false
                            pcall(function() wornNow = loc ~= nil and body:getWornItem(loc) == it end)
                            if not wornNow then
                                local equipped = false
                                pcall(function() equipped = body:isEquippedClothing(it) == true end)
                                if equipped then pcall(function() body:removeWornItem(it, false) end) end
                                pcall(function()
                                    local c = it:getContainer()
                                    if c ~= nil then c:Remove(it) end
                                end)
                                changed = true
                            end
                        end
                    end
                end
            end
            if type(F.HELD_SPRITE) == "string" then
                local sprite = nil
                pcall(function() sprite = handBow:getWeaponSprite() end)
                if sprite ~= F.HELD_SPRITE then
                    pcall(function() handBow:setWeaponSprite(F.HELD_SPRITE) end)
                    changed = true
                end
            end
            if type(F.wantsArrow) == "function" and type(F.arrowVisualFor) == "function"
                    and type(F.syncArrowVisual) == "function" then
                local chambered = false
                pcall(function() chambered = handBow:isRoundChambered() == true end)
                local okW, wants = pcall(F.wantsArrow, body, handBow, nil, chambered)
                local wantArrow = nil
                if okW and wants == true then
                    local okV, vis = pcall(F.arrowVisualFor, handBow, body, chambered)
                    if okV then wantArrow = vis end
                end
                local okS, arrowChanged = pcall(F.syncArrowVisual, body, wantArrow, false)
                if okS and arrowChanged == true then changed = true end
            end
            if changed then pcall(function() body:resetModelNextFrame() end) end
            return changed
        end
    end
    if loc ~= nil then
        local current = nil
        pcall(function() current = body:getWornItem(loc) end)
        if current ~= nil then
            local full = nil
            pcall(function() full = current:getFullType() end)
            if isBowVisual(F, full) then
                removeLookItem(body, current)
                changed = true
            end
        end
    end
    if inv ~= nil then
        local items = nil
        pcall(function() items = inv:getItems() end)
        if items ~= nil then
            for i = items:size() - 1, 0, -1 do
                local it = nil
                pcall(function() it = items:get(i) end)
                local full = nil
                if it ~= nil then pcall(function() full = it:getFullType() end) end
                local arrowLook = type(F.ARROW_VISUALS) == "table" and F.ARROW_VISUALS[full] == true
                if it ~= nil and (isBowVisual(F, full) or arrowLook) then
                    local equipped = false
                    pcall(function() equipped = body:isEquippedClothing(it) == true end)
                    if not equipped then
                        pcall(function()
                            local c = it:getContainer()
                            if c ~= nil then c:Remove(it) end
                        end)
                        changed = true
                    end
                end
            end
        end
    end
    if type(F.syncArrowVisual) == "function" then
        local okS, arrowChanged = pcall(F.syncArrowVisual, body, nil, false)
        if okS and arrowChanged == true then changed = true end
    end
    if type(F.syncBowSprites) == "function" then
        local okSp, sp = pcall(F.syncBowSprites, body)
        if okSp and sp == true then changed = true end
    elseif type(F.syncAttachedSprites) == "function" then
        local okSp, sp = pcall(F.syncAttachedSprites, body, held)
        if okSp and sp == true then changed = true end
    end
    if changed then pcall(function() body:resetModelNextFrame() end) end
    return changed
end

local function installUnnockGuard()
    if M.unnockGuarded then return true end
    local mod = radArchery()
    if mod == nil or type(mod.unnockNow) ~= "function" then return false end
    local baseUnnockNow = mod.unnockNow
    mod.unnockNow = function(character, bow)
        local isPlayer = false
        pcall(function() isPlayer = instanceof(character, "IsoPlayer") == true end)
        if isPlayer then return baseUnnockNow(character, bow) end
        local ok, result = pcall(function()
            local arrow = mod.loadedArrow(bow)
            local landed = mod.stowArrow(character, arrow and arrow.item or "Base.RadCarvedArrow")
            if landed == nil then return false end
            bow:setCurrentAmmoCount(0)
            return true
        end)
        if ok then return result end
        return false
    end
    M.unnockGuarded = true
    return true
end

function M.install(quiet)
    if M.installed then return true end
    if not M.active() then return false end
    local rules = rawget(_G, "BridgeGunRules")
    if type(rules) ~= "table" then return false end
    if type(rules.describe) ~= "function" or type(rules.ammoTypesFor) ~= "function"
            or type(rules.setRounds) ~= "function" or type(rules.loadedRoundType) ~= "function"
            or type(rules.hitChance) ~= "function" or type(rules.aimTicks) ~= "function"
            or type(rules.effectiveRange) ~= "function" or type(rules.removeOneLooseRound) ~= "function"
            or type(rules.findLooseRounds) ~= "function"
            or type(rules.shotDesc) ~= "function" or type(rules.boxTypesFor) ~= "function"
            or type(rules.findAmmoBox) ~= "function" or type(rules.cartonBreakdown) ~= "function" then
        return false
    end
    ensureSkillTracked()
    installUnnockGuard()
    local baseDescribe = rules.describe
    local baseAmmoTypesFor = rules.ammoTypesFor
    local baseSetRounds = rules.setRounds
    local baseLoadedRoundType = rules.loadedRoundType
    local baseHitChance = rules.hitChance
    local baseAimTicks = rules.aimTicks
    local baseEffectiveRange = rules.effectiveRange
    local baseRemoveOneLooseRound = rules.removeOneLooseRound
    local baseFindLooseRounds = rules.findLooseRounds
    local baseShotDesc = rules.shotDesc
    local baseBoxTypesFor = rules.boxTypesFor
    local baseFindAmmoBox = rules.findAmmoBox
    local baseCartonBreakdown = rules.cartonBreakdown

    rules.describe = function(item)
        local desc = baseDescribe(item)
        if type(desc) == "table" and M.isBow(item) then applyBowFields(desc, item) end
        return desc
    end

    rules.ammoTypesFor = function(desc, owner)
        if M.isBowDesc(desc) then return M.arrowEntries(desc) end
        return baseAmmoTypesFor(desc, owner)
    end

    rules.setRounds = function(item, rounds, containsClip)
        if M.isBow(item) then
            if M.isFletcherBow(item) then
                local ok = baseSetRounds(item, rounds, false)
                local n = math.floor(tonumber(rounds) or 0)
                pcall(function() item:setRoundChambered(n > 0) end)
                local F = fletcher()
                if F ~= nil then
                    if n > 0 then
                        if type(F.afterLoadAmmo) == "function" then pcall(F.afterLoadAmmo, item) end
                    else
                        if type(F.afterUnload) == "function" then pcall(F.afterUnload, item) end
                    end
                end
                return ok
            end
            return baseSetRounds(item, rounds, false)
        end
        return baseSetRounds(item, rounds, containsClip)
    end

    rules.loadedRoundType = function(item)
        if M.isBow(item) then
            local key = loadedArrowKey(item)
            if key == nil and not M.isFletcherBow(item) then
                local full = nil
                pcall(function() full = item:getFullType() end)
                if type(full) == "string" then key = lastArrowByBowType[full] end
            end
            if key ~= nil then return key end
        end
        return baseLoadedRoundType(item)
    end

    rules.hitChance = function(gun, distance, moving, aimingLevel)
        if M.isBowDesc(gun) then
            local level = M.archeryLevel()
            if level ~= nil then aimingLevel = level end
        end
        return baseHitChance(gun, distance, moving, aimingLevel)
    end

    rules.aimTicks = function(desc, aimingLevel)
        if M.isBowDesc(desc) then
            local level = M.archeryLevel()
            if level ~= nil then aimingLevel = level end
        end
        return baseAimTicks(desc, aimingLevel)
    end

    rules.effectiveRange = function(desc, aimingLevel)
        if M.isBowDesc(desc) then
            local level = M.archeryLevel()
            if level ~= nil then aimingLevel = level end
        end
        return baseEffectiveRange(desc, aimingLevel)
    end

    rules.findLooseRounds = function(body, desc, need, items, owner)
        if isFletcherBowDesc(desc) then
            local list = mergedItems(body, items)
            return baseFindLooseRounds(body, desc, need, list, owner)
        end
        return baseFindLooseRounds(body, desc, need, items, owner)
    end

    rules.removeOneLooseRound = function(body, desc, items, owner)
        local list = items
        if isFletcherBowDesc(desc) then list = mergedItems(body, items) end
        local removed = baseRemoveOneLooseRound(body, desc, list, owner)
        if removed ~= nil and M.isBowDesc(desc) then
            local full = nil
            pcall(function() full = removed:getFullType() end)
            if isArrowType(full) then
                if type(desc.fullType) == "string" then lastArrowByBowType[desc.fullType] = full end
                local set = false
                local function try(it)
                    if it == nil or not M.isBow(it) then return end
                    local itFull = nil
                    pcall(function() itFull = it:getFullType() end)
                    if itFull == desc.fullType then
                        setLoadedArrow(it, full)
                        set = true
                    end
                end
                pcall(function() try(body:getPrimaryHandItem()) end)
                pcall(function() try(body:getSecondaryHandItem()) end)
                for _, it in ipairs(inventoryItems(body)) do try(it) end
                local gf = rawget(_G, "BridgeGunfight")
                if gf ~= nil and gf.gunItem ~= nil then try(gf.gunItem) end
                if not M.testing then
                    warn("loaded arrow " .. tostring(full) .. " set=" .. tostring(set))
                end
            end
        end
        return removed
    end

    rules.shotDesc = function(desc, item)
        local out = baseShotDesc(desc, item)
        if type(out) == "table" and M.isBowDesc(out) and M.isBow(item) then
            applyBowFields(out, item)
        end
        return out
    end

    rules.boxTypesFor = function(roundType, gun)
        local out = baseBoxTypesFor(roundType, gun)
        if M.isBowDesc(gun) and roundType == ARROW_ROUND then
            local seen = {}
            for _, t in ipairs(out) do seen[t] = true end
            if not seen[ARROW_PACK] then out[#out + 1] = ARROW_PACK end
        end
        return out
    end

    rules.findAmmoBox = function(body, gun, items, owner)
        local best = baseFindAmmoBox(body, gun, items, owner)
        if best ~= nil or not M.isBowDesc(gun) then return best end
        local list = items
        if type(list) ~= "table" then
            local ok, scanned = pcall(function() return BridgeInventoryScan.items(body) end)
            if ok and type(scanned) == "table" then list = scanned else list = {} end
        end
        for _, item in ipairs(list) do
            local full = nil
            pcall(function() full = item:getFullType() end)
            if full == ARROW_CRATE then
                local spec = BridgeGunRules.unpackOf(full)
                if spec ~= nil then
                    return { item = item, type = full, out = ARROW_PACK, amount = spec.amount, ticks = spec.ticks }
                end
            end
        end
        return nil
    end

    rules.cartonBreakdown = function(itemType)
        local bd, why, spec = baseCartonBreakdown(itemType)
        if bd ~= nil or itemType ~= ARROW_CRATE then return bd, why, spec end
        local s = BridgeGunRules.unpackOf(itemType)
        if s == nil then return bd, why, spec end
        local amount = math.floor(tonumber(s.amount) or 0)
        if amount <= 1 then return bd, why, spec end
        local out = s.exactOut
        if out == nil and type(s.out) == "table" and #s.out == 1 then out = s.out[1] end
        if out ~= ARROW_PACK then return bd, why, spec end
        return { out = out, amount = amount, ticks = s.ticks }, nil, s
    end

    M.installed = true
    M.lastFailure = nil
    if not quiet and not M.reported then
        M.reported = true
        warn("installed: bow integration")
    end
    return true
end

function M.status()
    return string.format("installed=%s mod=%s", tostring(M.installed == true), tostring(M.active() == true))
end

M.install(true)

if type(Events) == "table" and Events.OnGameStart ~= nil and Events.OnGameStart.Add ~= nil then
    Events.OnGameStart.Add(function()
        if M.active() then
            M.install(false)
            installUnnockGuard()
        end
    end)
end

if type(Events) == "table" and Events.OnTick ~= nil and Events.OnTick.Add ~= nil then
    Events.OnTick.Add(function()
        ticks = ticks + 1
        if ticks % RETRY_EVERY ~= 0 then return end
        if not M.active() then return end
        if not M.installed then pcall(M.install, false) end
        if not M.unnockGuarded then pcall(installUnnockGuard) end
    end)
end
