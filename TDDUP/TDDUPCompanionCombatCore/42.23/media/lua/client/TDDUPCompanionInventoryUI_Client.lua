print("[TDDUP HotbarOwnership v1.1.8] module loaded getPlayerHotbar(playerNum)=true physicalMemory=true uiSlotMemory=true")
-- TDDUP Companion Inventory UI 0.8.2
-- Spouse inventory trade, split amounts, and safe equip/wear support.
-- Supports weapons, clothing, accessories, and wedding rings without reintroducing switch/path/combat ownership.

require "ISUI/ISCollapsableWindow"
pcall(function() require "ISUI/ISInventoryPane" end)
pcall(function() require "ISUI/ISInventoryPaneContextMenu" end)
pcall(function() require "Hotbar/ISHotbar" end)
pcall(function() require "ISPlayerData" end)
require "ISUI/ISScrollingListBox"
require "ISUI/ISButton"
require "ISUI/ISPanel"
require "ISUI/ISTextBox"
pcall(function() require "RadioCom/ISUIRadio/ISSliderPanel" end)
pcall(function() require "ISUI/ISToolTip" end)

-- v28dq: optional NeatUI Framework integration stays quiet.
-- Do not require NeatUI files here: missing optional modules can log warnings before pcall returns.
local TDDUP_NEATUI_AVAILABLE = false
pcall(function()
    TDDUP_NEATUI_AVAILABLE =
        type(NeatUI) == "table"
        or type(NUI) == "table"
        or type(NeatTool) == "table"
        or (type(package) == "table" and type(package.loaded) == "table" and (
            package.loaded["neatui_framework/compat/nui_isuielement_compat"] ~= nil
            or package.loaded["neatui_framework/neattool/neattool_truncatetext"] ~= nil
        ))
end)

TDDUPCompanionCore = TDDUPCompanionCore or {}
TDDUPCompanionCore.AnimationTestUIEnabled = false
TDDUPCompanionCore.InventoryUIVersion = "0.8.6a-r13x6a-lockbox-safe-drag"

local function safeCall(fn, fallback)
    local ok, value = pcall(fn)
    if ok then return value end
    return fallback
end

local function uiScale()
    if TDDUPUILayout and type(TDDUPUILayout.getWindowTextScale) == "function" then
        local v = safeCall(function() return TDDUPUILayout.getWindowTextScale("inventory", 1.0) end, 1.0)
        return tonumber(v) or 1.0
    end
    if TDDUPUILayout and type(TDDUPUILayout.getTextScale) == "function" then
        local v = safeCall(function() return TDDUPUILayout.getTextScale(1.0) end, 1.0)
        return tonumber(v) or 1.0
    end
    return 1.0
end

local function uiScaled(value, minValue)
    if TDDUPUILayout and type(TDDUPUILayout.scaled) == "function" then
        local v = safeCall(function() return TDDUPUILayout.scaled(value, minValue, "inventory") end, nil)
        if tonumber(v) then return tonumber(v) end
    end
    local v = math.floor((tonumber(value) or 0) * uiScale())
    if minValue then v = math.max(tonumber(minValue) or 0, v) end
    return v
end

-- Button geometry must not grow just because text size grows.  Text scale affects
-- fonts; the separate Button Size slider affects button boxes.
local function uiButtonScaled(value, minValue)
    local v = math.floor(tonumber(value) or 0)
    if minValue then v = math.max(tonumber(minValue) or 0, v) end
    return v
end

local function uiFont(size)
    if TDDUPUILayout and type(TDDUPUILayout.getUIFont) == "function" then
        local f = safeCall(function() return TDDUPUILayout.getUIFont(size or "small", "inventory") end, nil)
        if f then return f end
    end
    if size == "large" then return UIFont.Large end
    if size == "medium" then return UIFont.Medium end
    return UIFont.Small
end

local function invPref(key, defaultValue)
    if TDDUPUILayout and type(TDDUPUILayout.getWindowPref) == "function" then
        return safeCall(function() return TDDUPUILayout.getWindowPref("inventory", key, defaultValue) end, defaultValue)
    end
    return defaultValue
end

local function setInvPref(key, value, reason)
    if TDDUPUILayout and type(TDDUPUILayout.setWindowPref) == "function" then
        return safeCall(function() return TDDUPUILayout.setWindowPref("inventory", key, value, reason or "inventory-toolbox") end, value)
    end
    return value
end

local function getPlayerSafe(playerNum)
    if getSpecificPlayer and playerNum ~= nil then
        local p = safeCall(function() return getSpecificPlayer(playerNum) end, nil)
        if p then return p end
    end
    return safeCall(function() return getPlayer() end, nil)
end

local TDDUP_INV_STATUS_TEXT = ""
local TDDUP_INV_STATUS_EXPIRE_MS = 0

local function nowMsInventory()
    if getTimestampMs then
        local ok, v = pcall(getTimestampMs)
        if ok and tonumber(v) then return tonumber(v) end
    end
    return math.floor(os.time() * 1000)
end

local function setInventoryStatus(msg)
    local text = tostring(msg or "")
    if text == "" then return end
    TDDUP_INV_STATUS_TEXT = text
    TDDUP_INV_STATUS_EXPIRE_MS = nowMsInventory() + 6500
    print("[TDDUP CompanionInventoryUI] " .. text)
end

local function currentInventoryStatus()
    if TDDUP_INV_STATUS_TEXT ~= "" and nowMsInventory() <= (TDDUP_INV_STATUS_EXPIRE_MS or 0) then
        return TDDUP_INV_STATUS_TEXT
    end
    return nil
end

local function say(player, msg)
    -- v28dz: inventory confirmations are UI status messages, not relationship dialogue.
    -- Do not route "Spouse equipped M16" / "Gave 1 item" through PairedDialogue.
    setInventoryStatus(msg)
end

local function itemName(item)
    if not item then return "item" end
    local name = safeCall(function() if item.getDisplayName then return item:getDisplayName() end end, nil)
    if name and tostring(name) ~= "" then return tostring(name) end
    name = safeCall(function() if item.getName then return item:getName() end end, nil)
    if name and tostring(name) ~= "" then return tostring(name) end
    name = safeCall(function() if item.getFullType then return item:getFullType() end end, nil)
    if name and tostring(name) ~= "" then return tostring(name) end
    return tostring(item)
end

local function itemFullType(item)
    if not item then return "unknown" end
    local ft = safeCall(function() if item.getFullType then return item:getFullType() end end, nil)
    if ft and tostring(ft) ~= "" then return tostring(ft) end
    local typ = safeCall(function() if item.getType then return item:getType() end end, nil)
    if typ and tostring(typ) ~= "" then return "Base." .. tostring(typ) end
    return itemName(item)
end

local function itemText(item)
    return string.lower(tostring(itemName(item)) .. " " .. tostring(itemFullType(item)))
end

local function enumBodyLocationFromText(text)
    text = string.lower(tostring(text or ""))
    if not ItemBodyLocation then return nil end

    if text:find("left_ringfinger", 1, true) or text:find("left ring finger", 1, true) or text:find("leftringfinger", 1, true) then
        return ItemBodyLocation.LEFT_RING_FINGER
    end
    if text:find("right_ringfinger", 1, true) or text:find("right ring finger", 1, true) or text:find("rightringfinger", 1, true) then
        return ItemBodyLocation.RIGHT_RING_FINGER
    end
    if text:find("left_middlefinger", 1, true) or text:find("left middle finger", 1, true) or text:find("leftmiddlefinger", 1, true) then
        return ItemBodyLocation.LEFT_MIDDLE_FINGER
    end
    if text:find("right_middlefinger", 1, true) or text:find("right middle finger", 1, true) or text:find("rightmiddlefinger", 1, true) then
        return ItemBodyLocation.RIGHT_MIDDLE_FINGER
    end
    return nil
end

local function bodyLocation(item)
    if not item then return nil end

    -- Build 42's getWornItem/setWornItem expect the Java ItemBodyLocation value,
    -- not a string. 0.7.12 converted it through tostring(), causing:
    -- "expected argument of type ItemBodyLocation, got String".
    local loc = safeCall(function() if item.getBodyLocation then return item:getBodyLocation() end end, nil)
    if loc and type(loc) ~= "string" then return loc end
    if loc then
        local mapped = enumBodyLocationFromText(loc)
        if mapped then return mapped end
    end

    loc = safeCall(function() if item.canBeEquipped then return item:canBeEquipped() end end, nil)
    if loc and type(loc) ~= "string" then return loc end
    if loc then
        local mapped = enumBodyLocationFromText(loc)
        if mapped then return mapped end
    end

    loc = safeCall(function() if item.getCanBeEquipped then return item:getCanBeEquipped() end end, nil)
    if loc and type(loc) ~= "string" then return loc end
    if loc then
        local mapped = enumBodyLocationFromText(loc)
        if mapped then return mapped end
    end

    return enumBodyLocationFromText(itemText(item))
end

local function bodyLocationLabel(loc)
    if not loc then return nil end
    local label = tostring(loc)
    label = label:gsub("^base:", "")
    label = label:gsub("_", " ")
    return label
end

local function isRangedWeapon(item)
    return safeCall(function() return item and item.isRanged and item:isRanged() end, false) == true
end

local function looksWeapon(item)
    if not item then return false end
    if isRangedWeapon(item) then return true end
    if safeCall(function() return item.IsWeapon and item:IsWeapon() end, false) == true then return true end
    local cat = safeCall(function() if item.getCategory then return item:getCategory() end end, nil)
    if cat and tostring(cat):lower():find("weapon", 1, true) then return true end
    local text = itemText(item)
    return text:find("axe", 1, true)
        or text:find("knife", 1, true)
        or text:find("bat", 1, true)
        or text:find("crowbar", 1, true)
        or text:find("machete", 1, true)
        or text:find("spear", 1, true)
        or text:find("pistol", 1, true)
        or text:find("revolver", 1, true)
        or text:find("shotgun", 1, true)
        or text:find("rifle", 1, true)
end

local function shouldEquipBothHands(item)
    if not item then return false end
    if safeCall(function() return item.isRequiresEquippedBothHands and item:isRequiresEquippedBothHands() end, false) == true then return true end
    if safeCall(function() return item.isTwoHandWeapon and item:isTwoHandWeapon() end, false) == true then return true end
    local text = itemText(item)
    return text:find("rifle", 1, true) or text:find("shotgun", 1, true) or text:find("sledge", 1, true) or text:find("spear", 1, true)
end

local function firearmStatus(item)
    if not isRangedWeapon(item) then return nil end
    local ammo = safeCall(function() if item.getCurrentAmmoCount then return item:getCurrentAmmoCount() end end, nil)
    local maxAmmo = safeCall(function() if item.getMaxAmmo then return item:getMaxAmmo() end end, nil)
    local chambered = safeCall(function() if item.isRoundChambered then return item:isRoundChambered() end end, nil)
    local bits = {}
    if ammo ~= nil or maxAmmo ~= nil then table.insert(bits, "ammo " .. tostring(ammo or "?") .. "/" .. tostring(maxAmmo or "?")) end
    if chambered ~= nil then table.insert(bits, chambered and "chambered" or "not chambered") end
    if #bits > 0 then return table.concat(bits, ", ") end
    return nil
end

local function itemLine(item)
    local text = itemName(item)
    local fs = firearmStatus(item)
    if fs then text = text .. " (" .. fs .. ")" end
    return text
end

local function inventoryItems(container)
    local out = {}
    if not container then return out end
    local items = safeCall(function() if container.getItems then return container:getItems() end end, nil)
    local size = safeCall(function() if items and items.size then return items:size() end end, 0) or 0
    for i = 0, math.min(size - 1, 499) do
        local item = safeCall(function() return items:get(i) end, nil)
        if item then table.insert(out, item) end
    end
    return out
end

local function characterInventory(character)
    return safeCall(function() if character and character.getInventory then return character:getInventory() end end, nil)
end

local function normalizePlayerNum(playerNum)
    local n = tonumber(playerNum) or 0
    if n < 0 or n > 3 then n = 0 end
    return n
end


local function characterLooksUsable(character)
    if not character then return false end
    if safeCall(function() return character.isDead and character:isDead() end, false) == true then return false end
    if safeCall(function() return character.getSquare and character:getSquare() end, nil) == nil then return false end
    return true
end

local function distSq(a, b)
    if not a or not b then return 999999 end
    local ax = safeCall(function() return a.getX and a:getX() end, nil)
    local ay = safeCall(function() return a.getY and a:getY() end, nil)
    local az = safeCall(function() return a.getZ and a:getZ() end, nil)
    local bx = safeCall(function() return b.getX and b:getX() end, nil)
    local by = safeCall(function() return b.getY and b:getY() end, nil)
    local bz = safeCall(function() return b.getZ and b:getZ() end, nil)
    if not ax or not ay or not bx or not by then return 999999 end
    if az ~= nil and bz ~= nil and math.floor(az) ~= math.floor(bz) then return 999999 end
    local dx = ax - bx
    local dy = ay - by
    return dx * dx + dy * dy
end

local function memberLooksLikeChild(member)
    if not member or not member.getModData then return false end
    local md = safeCall(function() return member:getModData() end, nil)
    if not md then return false end
    return md.WolfBondFamilyRole == "child"
        or md.familyRole == "child"
        or md.WolfBondChildActor == true
        or md.WolfBondDescendant == true
        or md.WolfBondP35JPartyStyleChild == true
        or md.WolfBondChildID ~= nil
        or md.WolfBondChildId ~= nil
        or md.TDDUPHF67GAutoChild == true
end

local function memberLooksLikeSpouse(member)
    if not member or not member.getModData then return false end
    local md = safeCall(function() return member:getModData() end, nil)
    if not md then return false end
    if md.wolfCompanionOriginalPlayer == true
            or md.tddupCompanionOriginalPlayer == true
            or tostring(md.wolfCompanionId or "") == "wolfcompanion_original_player" then return false end
    return md.TDDUP_AdoptedExternalSpouse == true
        or md.TDDUP_IsPartnerNPC == true
        or md.TDDUP_CompanionActor == true
        or md.wolfCompanionFrameworkAdopted == true
        or md.wolfCompanionMember == true
        or (md.wolfCompanionId ~= nil and tostring(md.wolfCompanionId) ~= "wolfcompanion_original_player")
        or md.tddupCompanionMember == true
end

local function currentSpouseTarget(playerNum, explicitTarget)
    if characterLooksUsable(explicitTarget) and memberLooksLikeSpouse(explicitTarget) then
        return explicitTarget
    end

    if characterLooksUsable(TDDUPCompanionCore._inventoryTarget) and memberLooksLikeSpouse(TDDUPCompanionCore._inventoryTarget) then
        return TDDUPCompanionCore._inventoryTarget
    end

    local stateNpc = TDDUPCompanionCore.state and TDDUPCompanionCore.state.npc or nil
    if characterLooksUsable(stateNpc) and memberLooksLikeSpouse(stateNpc) then
        return stateNpc
    end

    local player = getPlayerSafe(playerNum)
    local near = nil
    if WolfCompanion and type(WolfCompanion.findNearbyInactiveMember) == "function" then
        near = safeCall(function() return WolfCompanion.findNearbyInactiveMember(playerNum or 0) end, nil)
        if characterLooksUsable(near) and memberLooksLikeSpouse(near) then return near end
    end

    if WolfCompanion and type(WolfCompanion.members) == "table" then
        local best = nil
        local bestD = 999999
        for i = 1, #WolfCompanion.members do
            local member = WolfCompanion.members[i]
            if characterLooksUsable(member) and memberLooksLikeSpouse(member) and member ~= player then
                local d = distSq(player, member)
                if d < bestD then
                    best = member
                    bestD = d
                end
            end
        end
        -- World/inventory context menus should stay local. State-owned NPCs are allowed anywhere,
        -- but raw WolfCompanion table fallback requires the spouse to be close enough to trade.
        if best and bestD <= (8 * 8) then return best end
    end

    return nil
end

local function rememberInventoryTarget(target)
    if characterLooksUsable(target) then
        TDDUPCompanionCore._inventoryTarget = target
        return target
    end
    return nil
end

local function directControlState()
    return WolfBond and WolfBond.DirectControl or nil
end

local function currentPartnerTarget(playerNum, explicitTarget)
    local player = getPlayerSafe(playerNum)
    local D = directControlState()

    -- While Xiao is player-controlled, Baylon is the inactive partner.
    if D and D.active == true and characterLooksUsable(D.originalPlayer)
        and D.originalPlayer ~= player then
        return D.originalPlayer
    end

    if characterLooksUsable(explicitTarget) and explicitTarget ~= player then
        return explicitTarget
    end

    -- Outside direct control, the bonded spouse is the inactive partner.
    if D and characterLooksUsable(D.bondedSpouse) and D.bondedSpouse ~= player then
        return D.bondedSpouse
    end

    local spouse = currentSpouseTarget(playerNum, explicitTarget)
    if spouse and spouse ~= player then return spouse end
    return nil
end

local function looksLikeCurrentPartner(ch, playerNum)
    if not characterLooksUsable(ch) then return false end
    local player = getPlayerSafe(playerNum)
    if ch == player then return false end

    local D = directControlState()
    if D then
        if D.originalPlayer and ch == D.originalPlayer then return true end
        if D.controlledSpouse and ch == D.controlledSpouse then return true end
        if D.bondedSpouse and ch == D.bondedSpouse then return true end
    end

    return memberLooksLikeSpouse(ch)
end


local function heldItems(character)
    local primary = safeCall(function() if character and character.getPrimaryHandItem then return character:getPrimaryHandItem() end end, nil)
    local secondary = safeCall(function() if character and character.getSecondaryHandItem then return character:getSecondaryHandItem() end end, nil)
    return primary, secondary
end

local function isHeldBy(character, item)
    local primary, secondary = heldItems(character)
    return item ~= nil and (item == primary or item == secondary)
end

local function isWornBy(character, item)
    if not character or not item then return false end
    local loc = bodyLocation(item)
    if not loc then return false end
    local worn = safeCall(function() if character.getWornItem then return character:getWornItem(loc) end end, nil)
    return worn == item
end

local function clearHeldIfNeeded(character, item)
    if not character or not item then return end
    local primary, secondary = heldItems(character)
    if item == primary then pcall(function() character:setPrimaryHandItem(nil) end) end
    if item == secondary then pcall(function() character:setSecondaryHandItem(nil) end) end
end

local function clearWornIfNeeded(character, item)
    if not character or not item then return end
    local loc = bodyLocation(item)
    if not loc then return end
    local worn = safeCall(function() if character.getWornItem then return character:getWornItem(loc) end end, nil)
    if worn == item then
        pcall(function() if character.setWornItem then character:setWornItem(loc, nil) end end)
        pcall(function() if character.resetModel then character:resetModel() end end)
    end
end

local function groupInventory(character)
    local inv = characterInventory(character)
    local groups = {}
    local order = {}
    for _, item in ipairs(inventoryItems(inv)) do
        local key = itemFullType(item) .. "|" .. itemLine(item)
        if not groups[key] then
            groups[key] = { key = key, display = itemLine(item), fullType = itemFullType(item), items = {}, held = false, worn = false }
            table.insert(order, groups[key])
        end
        table.insert(groups[key].items, item)
        if isHeldBy(character, item) then groups[key].held = true end
        if isWornBy(character, item) then groups[key].worn = true end
    end
    table.sort(order, function(a, b) return tostring(a.display) < tostring(b.display) end)
    return order
end

local function actualItemContainer(item)
    if not item then return nil end
    return safeCall(function()
        if item.getContainer then return item:getContainer() end
        return nil
    end, nil)
end

local function containerBelongsToCharacter(container, character)
    if not container or not character then return false end

    local direct = safeCall(function()
        if container.getParent then return container:getParent() end
        return nil
    end, nil)
    if direct == character then return true end

    local inChar = safeCall(function()
        if container.isInCharacterInventory then
            return container:isInCharacterInventory(character)
        end
        return nil
    end, nil)
    if inChar == true then return true end

    -- Defensive parent-chain fallback for nested bags/pockets.
    local seen = {}
    local current = container
    for _ = 1, 12 do
        if not current or seen[current] then break end
        seen[current] = true

        local parent = safeCall(function()
            if current.getParent then return current:getParent() end
            return nil
        end, nil)

        if parent == character then return true end

        if parent and parent.getContainer then
            current = safeCall(function() return parent:getContainer() end, nil)
        else
            break
        end
    end

    return false
end

local function itemBelongsToCharacter(item, character)
    return containerBelongsToCharacter(actualItemContainer(item), character)
end

local function removeFromContainer(container, item)
    if not container or not item then return false end
    local okLookup, fn = pcall(function() return container.Remove end)
    if okLookup and type(fn) == "function" then
        local ok = pcall(function() fn(container, item) end)
        if ok then return true end
    end

    okLookup, fn = pcall(function() return container.removeItemOnServer end)
    if okLookup and type(fn) == "function" then
        local ok = pcall(function() fn(container, item) end)
        if ok then return true end
    end

    return false
end

local function addToContainer(container, item)
    if not container or not item then return false end
    local okLookup, fn = pcall(function() return container.AddItem end)
    if okLookup and type(fn) == "function" then
        local ok = pcall(function() fn(container, item) end)
        if ok then return true end
    end
    return false
end

local function isEvacuationLockboxItem(item)
    if not item or not item.getModData then return false end
    local ok, md = pcall(function() return item:getModData() end)
    return ok and md and md.WolfBondEvacuationLockbox == true
end

local function protectedLockboxHasContents(item)
    -- R13X6A: despite the historical helper name, the pair lockbox itself is
    -- never transferred directly between spouses. B42 has already crashed on
    -- this container-item handoff. Contents remain freely transferable.
    return isEvacuationLockboxItem(item)
end

local function transferItems(fromCharacter, toCharacter, group, amount, allowClearHeldFrom, explicitDest)
    if not fromCharacter or not toCharacter or not group then return 0, 0, {}, 0 end
    local fromInv = characterInventory(fromCharacter)
    local toInv = explicitDest or characterInventory(toCharacter)
    if not fromInv or not toInv then return 0, 0, {}, 0 end

    amount = tonumber(amount) or 1
    amount = math.max(1, math.min(amount, #(group.items or {})))

    local moved = 0
    local skippedHeld = 0
    local skippedProtected = 0
    local movedItems = {}

    for _, item in ipairs(group.items or {}) do
        if moved >= amount then break end

        local source = actualItemContainer(item) or fromInv
        local sourceOwned = containerBelongsToCharacter(source, fromCharacter)

        if not sourceOwned then
            -- Never pull an item from an unrelated container merely because it was selected.
        elseif protectedLockboxHasContents(item) then
            -- B42 is unstable when a live InventoryContainer-with-contents is moved
            -- directly between two IsoPlayer inventories. Keep the box in place;
            -- move its contents instead.
            skippedProtected = skippedProtected + 1
        elseif (isHeldBy(fromCharacter, item) or isWornBy(fromCharacter, item))
            and allowClearHeldFrom ~= true then
            skippedHeld = skippedHeld + 1
        else
            if allowClearHeldFrom == true then
                clearHeldIfNeeded(fromCharacter, item)
                clearWornIfNeeded(fromCharacter, item)
            end

            local removed = removeFromContainer(source, item)
            if removed and addToContainer(toInv, item) then
                moved = moved + 1
                table.insert(movedItems, item)
            elseif removed then
                addToContainer(source, item)
            end
        end
    end

    return moved, skippedHeld, movedItems, skippedProtected
end

local function equipWeaponDirect(npc, item)
    if not npc or not item then return false, "No item selected." end

    if TDDUPCompanionCore and type(TDDUPCompanionCore.EquipExistingItem) == "function" then
        local ok, result = pcall(function() return TDDUPCompanionCore.EquipExistingItem(0, item, "inventory-ui-equip") end)
        if ok and result == true then return true, "Spouse equipped " .. itemName(item) .. "." end
    end

    local ok = pcall(function()
        npc:setPrimaryHandItem(item)
        if shouldEquipBothHands(item) then npc:setSecondaryHandItem(item) end
    end)

    if ok then return true, "Spouse equipped " .. itemName(item) .. "." end
    return false, "Could not equip " .. itemName(item) .. "."
end

local function wearItemDirect(npc, item)
    if not npc or not item then return false, "No spouse or item selected." end
    local loc = bodyLocation(item)
    if not loc then return false, "That item has no wearable body location." end

    local ok = pcall(function()
        if npc.setWornItem then npc:setWornItem(loc, item) end
    end)

    if ok then
        pcall(function() if npc.resetModel then npc:resetModel() end end)
        pcall(function()
            local md = npc:getModData()
            md.TDDUP_LastManualWearItem = itemFullType(item)
            md.TDDUP_LastManualWearLocation = tostring(loc)
        end)
        return true, "Spouse wore " .. itemName(item) .. " on " .. tostring(loc) .. "."
    end

    return false, "Could not wear " .. itemName(item) .. " on " .. tostring(loc) .. "."
end

local function equipOrWear(npc, item)
    if not npc or not item then return false, "No spouse or item selected." end

    if bodyLocation(item) then
        return wearItemDirect(npc, item)
    end

    if looksWeapon(item) then
        return equipWeaponDirect(npc, item)
    end

    -- Some back/belt/holster items expose CanBeEquipped rather than BodyLocation.
    local canEquip = safeCall(function() if item.getCanBeEquipped then return item:getCanBeEquipped() end end, nil)
    if canEquip and tostring(canEquip) ~= "" then
        return wearItemDirect(npc, item)
    end

    return false, "That item is not recognized as wearable or equipable."
end


local function unequipSelectedFromCharacter(character, item)
    if not character or not item then return false, "No item selected." end
    local changed = false
    local primary, secondary = heldItems(character)
    if item == primary then
        pcall(function() if character.setPrimaryHandItem then character:setPrimaryHandItem(nil) end end)
        changed = true
    end
    if item == secondary then
        pcall(function() if character.setSecondaryHandItem then character:setSecondaryHandItem(nil) end end)
        changed = true
    end
    if isWornBy(character, item) then
        clearWornIfNeeded(character, item)
        changed = true
    end
    if changed then
        pcall(function() if character.resetModel then character:resetModel() end end)
        return true, "Unequipped " .. itemName(item) .. "."
    end
    return false, itemName(item) .. " is not currently held or worn."
end

local function unequipHandsFromCharacter(character)
    if not character then return false, "No character selected." end
    local primary, secondary = heldItems(character)
    local changed = false
    if primary then
        pcall(function() if character.setPrimaryHandItem then character:setPrimaryHandItem(nil) end end)
        changed = true
    end
    if secondary and secondary ~= primary then
        pcall(function() if character.setSecondaryHandItem then character:setSecondaryHandItem(nil) end end)
        changed = true
    elseif secondary == primary then
        pcall(function() if character.setSecondaryHandItem then character:setSecondaryHandItem(nil) end end)
        changed = true
    end
    if changed then
        pcall(function() if character.resetModel then character:resetModel() end end)
        return true, "Cleared held item(s)."
    end
    return false, "No held item to unequip."
end

function TDDUPCompanionCore.UnequipSpouseItem(playerNum, item, explicitTarget)
    local player = getPlayerSafe(playerNum)
    local npc = currentSpouseTarget(playerNum, explicitTarget)
    if not npc then
        say(player, "No nearby spouse exists.")
        return false
    end
    local ok, msg = unequipSelectedFromCharacter(npc, item)
    say(player, msg)
    return ok
end

function TDDUPCompanionCore.UnequipSpouseHeldItems(playerNum, explicitTarget)
    local player = getPlayerSafe(playerNum)
    local npc = currentSpouseTarget(playerNum, explicitTarget)
    if not npc then
        say(player, "No nearby spouse exists.")
        return false
    end
    local ok, msg = unequipHandsFromCharacter(npc)
    say(player, msg == "Cleared held item(s)." and "Spouse cleared their hands." or msg)
    return ok
end

function TDDUPCompanionCore.UnequipPlayerSelectedItem(playerNum, item)
    local player = getPlayerSafe(playerNum)
    local ok, msg = unequipSelectedFromCharacter(player, item)
    say(player, msg)
    return ok
end

function TDDUPCompanionCore.EquipWearItem(playerNum, item, reason)
    local player = getPlayerSafe(playerNum)
    local npc = currentSpouseTarget(playerNum, nil)
    if not npc then
        say(player, "No spouse exists.")
        return false
    end
    if not item then
        say(player, "No item selected.")
        return false
    end

    local ok, msg = equipOrWear(npc, item)
    say(player, msg)
    return ok
end

local function flattenInventorySelection(items)
    local out = {}
    local function push(item)
        if not item then return end
        if item.items and type(item.items) == "table" then
            for _, child in ipairs(item.items) do push(child) end
            return
        end
        if item.item then
            push(item.item)
            return
        end
        if item.getFullType or item.getDisplayName or item.getType then
            table.insert(out, item)
        end
    end

    if type(items) == "table" then
        for _, entry in ipairs(items) do push(entry) end
    else
        push(items)
    end
    return out
end

function TDDUPCompanionCore.GiveAndEquipItems(playerNum, items)
    local player = getPlayerSafe(playerNum)
    local npc = currentSpouseTarget(playerNum, nil)
    if not player or not npc then return false end

    local flat = flattenInventorySelection(items)
    if #flat <= 0 then
        say(player, "No item selected.")
        return false
    end

    local playerInv = characterInventory(player)
    local npcInv = characterInventory(npc)
    if not playerInv or not npcInv then
        say(player, "Inventory unavailable.")
        return false
    end

    local movedItem = nil
    for _, item in ipairs(flat) do
        if item and not isHeldBy(player, item) and not isWornBy(player, item) then
            if removeFromContainer(playerInv, item) and addToContainer(npcInv, item) then
                movedItem = item
                break
            end
        end
    end

    if not movedItem then
        say(player, "Could not give the selected item. Unequip held items first.")
        return false
    end

    local ok, msg = equipOrWear(npc, movedItem)
    say(player, "Gave " .. itemName(movedItem) .. ". " .. tostring(msg))
    return ok
end


local function fitTextToWidth(text, font, width)
    text = tostring(text or "")
    width = tonumber(width) or 220
    if width <= 30 then return text end

    -- NeatUI's helper uses binary-search measurement with a small cache, which is
    -- cleaner and faster while scrolling long inventories.
    if NeatTool and type(NeatTool.truncateText) == "function" then
        local ok, value = pcall(function() return NeatTool.truncateText(text, width, font or UIFont.Small, "...") end)
        if ok and value ~= nil then return tostring(value) end
    end

    local tm = getTextManager and getTextManager() or nil
    local function measure(value)
        if tm and tm.MeasureStringX then
            local ok, w = pcall(function() return tm:MeasureStringX(font or UIFont.Small, tostring(value or "")) end)
            if ok and w then return tonumber(w) or 0 end
        end
        return string.len(tostring(value or "")) * 7
    end

    if measure(text) <= width then return text end
    local suffix = "..."
    local maxChars = math.max(8, math.floor(width / 7))
    local clipped = string.sub(text, 1, maxChars)
    while string.len(clipped) > 8 and measure(clipped .. suffix) > width do
        clipped = string.sub(clipped, 1, string.len(clipped) - 1)
    end
    return clipped .. suffix
end


local function measureTextWidth(text, font)
    local tm = getTextManager and getTextManager() or nil
    if tm and tm.MeasureStringX then
        local ok, w = pcall(function() return tm:MeasureStringX(font or UIFont.Small, tostring(text or "")) end)
        if ok and w then return tonumber(w) or 0 end
    end
    return string.len(tostring(text or "")) * 7
end

local function wrapTextToWidth(text, font, width, maxLines)
    text = tostring(text or "")
    width = tonumber(width) or 220
    maxLines = tonumber(maxLines) or 2
    local lines = {}
    local current = ""
    for word in text:gmatch("%S+") do
        local candidate = current == "" and word or (current .. " " .. word)
        if measureTextWidth(candidate, font) <= width or current == "" then
            current = candidate
        else
            table.insert(lines, current)
            current = word
            if #lines >= maxLines then break end
        end
    end
    if #lines < maxLines and current ~= "" then table.insert(lines, current) end
    if #lines > maxLines then
        while #lines > maxLines do table.remove(lines) end
    end
    if #lines == maxLines and measureTextWidth(lines[#lines], font) > width then
        lines[#lines] = fitTextToWidth(lines[#lines], font, width)
    elseif #lines == maxLines then
        -- If there is still undisplayed text, add an ellipsis to the final line.
        local used = table.concat(lines, " ")
        if string.len(used) < string.len(text) then
            lines[#lines] = fitTextToWidth(lines[#lines] .. " ...", font, width)
        end
    end
    if #lines == 0 then lines[1] = "" end
    return lines
end

local INVENTORY_HELP = {
    GIVE = "Give selected stack. Worn/held items stay put.",
    GIVE_AMOUNT = "Give a chosen amount.",
    GIVE_EQUIP = "Give one and ask spouse to equip/wear it.",
    TAKE = "Take selected spouse stack.",
    TAKE_AMOUNT = "Take a chosen amount.",
    EQUIP = "Equip/wear selected spouse item.",
    UNEQUIP_SELECTED = "Remove selected worn/held item.",
    CLEAR_HANDS = "Empty spouse hands only.",
    REFRESH = "Refresh both lists.",
    TOGGLE_TOOLS = "Layout tools: text, rows, columns, buttons.",
}

local function buttonLocalBounds(btn)
    if not btn then return 0, 0, 0, 0 end
    local x = safeCall(function() return btn:getX() end, btn.x or 0) or btn.x or 0
    local y = safeCall(function() return btn:getY() end, btn.y or 0) or btn.y or 0
    local w = safeCall(function() return btn:getWidth() end, btn.width or 0) or btn.width or 0
    local h = safeCall(function() return btn:getHeight() end, btn.height or 0) or btn.height or 0
    return tonumber(x) or 0, tonumber(y) or 0, tonumber(w) or 0, tonumber(h) or 0
end

local function pointInRect(x, y, rx, ry, rw, rh)
    return x >= rx and y >= ry and x <= rx + rw and y <= ry + rh
end

local function tddDrawInventoryListItem(listBox, y, item, alt)
    if not item.height then item.height = listBox.itemheight end
    if item.height <= 0 then return y + item.height end
    if (y + listBox:getYScroll() + listBox.itemheight < 0) or (y + listBox:getYScroll() >= listBox.height) then
        return y + item.height
    end

    local textColor = item.textColor or listBox.textColor
    if listBox.selected == item.index then
        listBox:drawSelection(0, y, listBox:getWidth(), item.height - 1)
        textColor = item.selectedTextColor or listBox.selectedTextColor
    elseif (listBox.mouseoverselected == item.index) and listBox:isMouseOver() and not listBox:isMouseOverScrollBar() then
        listBox:drawMouseOverHighlight(0, y, listBox:getWidth(), item.height - 1)
    end

    if listBox.selected ~= item.index then
        local bg = alt and 0.10 or 0.055
        listBox:drawRect(0, y, listBox:getWidth(), item.height - 1, bg, 0.03, 0.03, 0.035)
    end
    listBox:drawRectBorder(0, y, listBox:getWidth(), item.height, 0.22, listBox.borderColor.r, listBox.borderColor.g, listBox.borderColor.b)
    local itemPadY = listBox.itemPadY or math.max(3, math.floor((item.height - listBox.fontHgt) / 2))
    local raw = tostring(item.text or "")
    local label = fitTextToWidth(raw, listBox.font or UIFont.Small, listBox:getWidth() - uiScaled(30, 26))
    listBox:drawText(label, uiScaled(12, 10), y + itemPadY, textColor.r, textColor.g, textColor.b, textColor.a, listBox.font)
    return y + item.height
end

TDDUPCompanionInventoryWindow = ISCollapsableWindow:derive("TDDUPCompanionInventoryWindow")
TDDUPInventoryToolsPanel = ISPanel:derive("TDDUPInventoryToolsPanel")

local function setUIBounds(ui, x, y, w, h)
    if not ui then return end
    x, y, w, h = math.floor(x or 0), math.floor(y or 0), math.floor(w or 0), math.floor(h or 0)
    if ui.setX then pcall(function() ui:setX(x) end) else ui.x = x end
    if ui.setY then pcall(function() ui:setY(y) end) else ui.y = y end
    if w > 0 then
        if ui.setWidth then pcall(function() ui:setWidth(w) end) end
        ui.width = w
    end
    if h > 0 then
        if ui.setHeight then pcall(function() ui:setHeight(h) end) end
        ui.height = h
    end
end

function TDDUPInventoryToolsPanel:new(x, y, w, h, owner)
    local o = ISPanel.new(self, x, y, w, h)
    o.ownerWindow = owner
    o.background = true
    o.backgroundColor = { r = 0.015, g = 0.015, b = 0.018, a = 0.82 }
    o.borderColor = { r = 0.55, g = 0.62, b = 0.72, a = 0.88 }
    o.sliders = {}
    return o
end

local function sliderValue(key, defaultValue)
    if key == "textScale" and TDDUPUILayout and type(TDDUPUILayout.getWindowTextScale) == "function" then
        return TDDUPUILayout.getWindowTextScale("inventory", defaultValue)
    end
    return tonumber(invPref(key, defaultValue)) or defaultValue
end

function TDDUPInventoryToolsPanel:addSlider(label, key, minValue, maxValue, stepValue, y)
    if not ISSliderPanel then
        table.insert(self.sliders, { slider = nil, label = label, key = key, y = y, noSlider = true })
        return nil
    end
    local ok, slider = pcall(function()
        return ISSliderPanel:new(uiScaled(150, 120), y, math.max(uiScaled(230, 180), self.width - uiScaled(170, 140)), uiScaled(20, 18), self, TDDUPInventoryToolsPanel.onSlider)
    end)
    if not ok or not slider then
        table.insert(self.sliders, { slider = nil, label = label, key = key, y = y, noSlider = true })
        return nil
    end
    slider.key = key
    slider.label = label
    slider.minValue = tonumber(minValue) or 0
    slider.maxValue = tonumber(maxValue) or 1
    slider.stepValue = tonumber(stepValue) or 0.05
    slider.shiftValue = slider.stepValue * 5
    pcall(function() slider:setValues(slider.minValue, slider.maxValue, slider.stepValue, slider.shiftValue, true) end)
    pcall(function() slider:setCurrentValue(sliderValue(key, minValue), true) end)
    pcall(function() slider:initialise() end)
    pcall(function() slider:instantiate() end)
    pcall(function() self:addChild(slider) end)
    table.insert(self.sliders, { slider = slider, label = label, key = key, y = y })
    return slider
end

function TDDUPInventoryToolsPanel:createChildren()
    ISPanel.createChildren(self)
    local y = uiScaled(38, 34)
    self:addSlider("Text size", "textScale", 0.80, 1.75, 0.05, y)
    y = y + uiScaled(34, 30)
    self:addSlider("Row height", "rowHeight", 24, 56, 1, y)
    y = y + uiScaled(34, 30)
    self:addSlider("Column width", "columnSplit", 0.35, 0.65, 0.01, y)
    y = y + uiScaled(34, 30)
    self:addSlider("Button size", "buttonScale", 0.85, 1.35, 0.05, y)

    local by = self.height - uiScaled(32, 28)
    local bw = uiScaled(82, 74)
    self.saveButton = ISButton:new(uiScaled(150, 120), by, bw, uiScaled(24, 22), "Save", self, TDDUPInventoryToolsPanel.onButton)
    self.saveButton.internal = "SAVE_LAYOUT"
    self.saveButton:initialise()
    self:addChild(self.saveButton)

    self.loadButton = ISButton:new(uiScaled(150, 120) + bw + uiScaled(6, 5), by, bw, uiScaled(24, 22), "Load", self, TDDUPInventoryToolsPanel.onButton)
    self.loadButton.internal = "LOAD_LAYOUT"
    self.loadButton:initialise()
    self:addChild(self.loadButton)

    self.resetButton = ISButton:new(uiScaled(150, 120) + (bw + uiScaled(6, 5)) * 2, by, bw, uiScaled(24, 22), "Reset", self, TDDUPInventoryToolsPanel.onButton)
    self.resetButton.internal = "RESET_LAYOUT"
    self.resetButton:initialise()
    self:addChild(self.resetButton)
end

function TDDUPInventoryToolsPanel:syncSliders()
    if not self.sliders then return end
    for _, rec in ipairs(self.sliders) do
        if rec.slider and rec.slider.setCurrentValue then
            rec.slider:setCurrentValue(sliderValue(rec.key, rec.slider.currentValue or 1), true)
        end
    end
end

function TDDUPInventoryToolsPanel:layoutSelf()
    local x = uiScaled(150, 120)
    local w = math.max(uiScaled(230, 180), self.width - x - uiScaled(18, 14))
    for _, rec in ipairs(self.sliders or {}) do
        if rec.slider then
            setUIBounds(rec.slider, x, rec.y, w, uiScaled(20, 18))
            if rec.slider.paginate then rec.slider:paginate() end
        end
    end
    local by = self.height - uiScaled(32, 28)
    local bw = uiScaled(82, 74)
    setUIBounds(self.saveButton, x, by, bw, uiScaled(24, 22))
    setUIBounds(self.loadButton, x + bw + uiScaled(6, 5), by, bw, uiScaled(24, 22))
    setUIBounds(self.resetButton, x + (bw + uiScaled(6, 5)) * 2, by, bw, uiScaled(24, 22))
end

function TDDUPInventoryToolsPanel:onSlider(value, slider)
    local key = slider and slider.key or nil
    if not key then return end
    value = tonumber(value) or 1.0
    if key == "textScale" and TDDUPUILayout and type(TDDUPUILayout.setWindowTextScale) == "function" then
        TDDUPUILayout.setWindowTextScale("inventory", value, "inventory-slider")
    else
        setInvPref(key, value, "inventory-slider")
    end
    if self.ownerWindow then
        self.ownerWindow._lastLayoutW = nil
        self.ownerWindow._lastLayoutH = nil
        self.ownerWindow._lastLayoutScale = nil
        self.ownerWindow:layoutControls(true)
        if self.ownerWindow.refresh then self.ownerWindow:refresh() end
    end
end

function TDDUPInventoryToolsPanel:onButton(button)
    if not button then return end
    if button.internal == "SAVE_LAYOUT" then
        if TDDUPUILayout and type(TDDUPUILayout.saveAll) == "function" then TDDUPUILayout.saveAll("inventory-toolbox") end
    elseif button.internal == "LOAD_LAYOUT" then
        if TDDUPUILayout and type(TDDUPUILayout.loadAll) == "function" then TDDUPUILayout.loadAll("inventory-toolbox") end
        self:syncSliders()
        if self.ownerWindow then self.ownerWindow:layoutControls(true) end
    elseif button.internal == "RESET_LAYOUT" then
        if TDDUPUILayout and type(TDDUPUILayout.resetWindow) == "function" then TDDUPUILayout.resetWindow("inventory", "inventory-toolbox") end
        if TDDUPUILayout and type(TDDUPUILayout.setWindowTextScale) == "function" then TDDUPUILayout.setWindowTextScale("inventory", 1.0, "inventory-reset") end
        self:syncSliders()
        if self.ownerWindow then self.ownerWindow:layoutControls(true) end
    end
end

function TDDUPInventoryToolsPanel:prerender()
    ISPanel.prerender(self)
    local font = uiFont("small")
    self:drawRect(uiScaled(6, 5), uiScaled(6, 5), self.width - uiScaled(12, 10), uiScaled(24, 22), 0.32, 0.08, 0.09, 0.105)
    self:drawRectBorder(uiScaled(6, 5), uiScaled(6, 5), self.width - uiScaled(12, 10), uiScaled(24, 22), 0.45, 0.55, 0.62, 0.72)
    self:drawText("Inventory layout tools", uiScaled(12, 10), uiScaled(10, 8), 1, 1, 1, 1, font)
    for _, rec in ipairs(self.sliders or {}) do
        local value = rec.slider and rec.slider.currentValue or nil
        local label = tostring(rec.label or "")
        if rec.key == "columnSplit" then
            label = label .. "  " .. tostring(math.floor((tonumber(value) or 0.5) * 100)) .. "%"
        elseif rec.key == "textScale" or rec.key == "buttonScale" then
            label = label .. "  " .. string.format("%.2f", tonumber(value) or 1.0)
        else
            label = label .. "  " .. tostring(math.floor(tonumber(value) or 0))
        end
        self:drawText(label, uiScaled(10, 8), rec.y + uiScaled(2, 1), 0.95, 0.95, 0.95, 1, font)
    end
end

function TDDUPCompanionInventoryWindow:layoutControls(force)
    local scale = uiScale()
    if force ~= true and self._lastLayoutW == self.width and self._lastLayoutH == self.height and self._lastLayoutScale == scale and self._lastToolsVisible == (self.toolsVisible == true) then return end
    self._lastLayoutW = self.width
    self._lastLayoutH = self.height
    self._lastLayoutScale = scale
    self._lastToolsVisible = self.toolsVisible == true

    local pad = uiScaled(14, 12)
    local top = self:titleBarHeight() + pad
    local toolH = self.toolsVisible and uiScaled(226, 206) or 0
    local toolGap = self.toolsVisible and pad or 0
    local buttonScale = tonumber(invPref("buttonScale", 1.0)) or 1.0
    local rowHeight = math.floor(tonumber(invPref("rowHeight", uiScaled(32, 30))) or uiScaled(32, 30))
    rowHeight = math.max(26, math.min(60, rowHeight))
    local columnSplit = tonumber(invPref("columnSplit", 0.50)) or 0.50
    if columnSplit < 0.35 then columnSplit = 0.35 end
    if columnSplit > 0.65 then columnSplit = 0.65 end

    if self.toolsButton then
        setUIBounds(self.toolsButton, self.width - pad - uiButtonScaled(92, 82), uiButtonScaled(3, 3), uiButtonScaled(88, 78), uiButtonScaled(26, 24))
        self.toolsButton:setTitle(self.toolsVisible and "Hide tools" or "Tools")
    end
    if self.toolsPanel then
        setUIBounds(self.toolsPanel, pad, top, self.width - pad * 2, toolH)
        self.toolsPanel:setVisible(self.toolsVisible == true)
        if self.toolsPanel.layoutSelf then self.toolsPanel:layoutSelf() end
    end

    local availableW = self.width - pad * 3
    local gap = pad
    local listWLeft = math.floor(availableW * columnSplit)
    local listWRight = availableW - listWLeft - gap
    listWLeft = math.max(uiScaled(200, 180), listWLeft)
    listWRight = math.max(uiScaled(200, 180), listWRight)
    local rightX = pad + listWLeft + gap

    local buttons = {
        self.giveButton,
        self.giveAmountButton,
        self.giveEquipButton,
        self.takeButton,
        self.takeAmountButton,
        self.equipButton,
        self.unequipButton,
        self.clearHandsButton,
        self.refreshButton,
    }
    local buttonH = math.floor(uiButtonScaled(28, 26) * buttonScale)
    if buttonH < 24 then buttonH = 24 end
    local buttonW = math.floor(uiButtonScaled(96, 86) * buttonScale)
    local gapB = uiButtonScaled(8, 6)
    local x = pad
    local y = self.height - buttonH - pad
    local rows = 1
    for _, btn in ipairs(buttons) do
        if btn then
            local w = buttonW
            if btn == self.giveEquipButton then w = math.floor(buttonW * 1.30) end
            if btn == self.giveAmountButton or btn == self.takeAmountButton then w = math.floor(buttonW * 1.25) end
            if btn == self.clearHandsButton then w = math.floor(buttonW * 1.20) end
            if x + w > self.width - pad then
                rows = rows + 1
                x = pad
                y = y - buttonH - gapB
            end
            setUIBounds(btn, x, y, w, buttonH)
            x = x + w + gapB
        end
    end

    local helpH = uiScaled(44, 40)
    local helpGap = uiScaled(10, 8)
    self._buttonTop = y
    self._helpH = helpH
    self._helpY = math.max(top + toolH + toolGap + uiScaled(78, 68), y - helpGap - helpH)
    self._helpX = pad
    self._helpW = self.width - pad * 2

    local listTop = top + toolH + toolGap + uiScaled(34, 30)
    local listH = math.max(uiScaled(150, 130), self._helpY - listTop - helpGap)

    local listFont = uiFont("small")
    if self.playerList then
        setUIBounds(self.playerList, pad, listTop, listWLeft, listH)
        self.playerList.itemheight = rowHeight
        self.playerList.font = listFont
        self.playerList.fontHgt = math.max(uiScaled(18, 16), rowHeight - uiScaled(9, 8))
    end
    if self.spouseList then
        setUIBounds(self.spouseList, rightX, listTop, listWRight, listH)
        self.spouseList.itemheight = rowHeight
        self.spouseList.font = listFont
        self.spouseList.fontHgt = math.max(uiScaled(18, 16), rowHeight - uiScaled(9, 8))
    end
end
function TDDUPCompanionInventoryWindow:createChildren()
    ISCollapsableWindow.createChildren(self)

    local pad = 10
    local top = self:titleBarHeight() + pad
    local listH = self.height - top - 154
    local listW = math.floor((self.width - pad * 3) / 2)

    self.playerList = ISScrollingListBox:new(pad, top + 20, listW, listH)
    self.playerList:initialise()
    self.playerList:instantiate()
    self.playerList.itemheight = uiScaled(32, 30)
    self.playerList.font = uiFont("small")
    self.playerList.doDrawItem = tddDrawInventoryListItem
    self:addChild(self.playerList)

    self.spouseList = ISScrollingListBox:new(pad * 2 + listW, top + 20, listW, listH)
    self.spouseList:initialise()
    self.spouseList:instantiate()
    self.spouseList.itemheight = uiScaled(32, 30)
    self.spouseList.font = uiFont("small")
    self.spouseList.doDrawItem = tddDrawInventoryListItem
    self:addChild(self.spouseList)

    self.toolsButton = ISButton:new(self.width - 96, 3, 82, 24, "Tools", self, TDDUPCompanionInventoryWindow.onButton)
    self.toolsButton.internal = "TOGGLE_TOOLS"
    self.toolsButton:initialise()
    self:addChild(self.toolsButton)

    self.toolsPanel = TDDUPInventoryToolsPanel:new(pad, top, self.width - pad * 2, 226, self)
    self.toolsPanel:initialise()
    self.toolsPanel:instantiate()
    self.toolsPanel:setVisible(false)
    self:addChild(self.toolsPanel)

    self.giveButton = ISButton:new(0, 0, 90, 24, "Give", self, TDDUPCompanionInventoryWindow.onButton)
    self.giveButton.internal = "GIVE"
    self.giveButton:initialise()
    self:addChild(self.giveButton)

    self.giveAmountButton = ISButton:new(0, 0, 110, 24, "Give #", self, TDDUPCompanionInventoryWindow.onButton)
    self.giveAmountButton.internal = "GIVE_AMOUNT"
    self.giveAmountButton:initialise()
    self:addChild(self.giveAmountButton)

    self.giveEquipButton = ISButton:new(0, 0, 130, 24, "Give/Wear", self, TDDUPCompanionInventoryWindow.onButton)
    self.giveEquipButton.internal = "GIVE_EQUIP"
    self.giveEquipButton:initialise()
    self:addChild(self.giveEquipButton)

    self.takeButton = ISButton:new(0, 0, 90, 24, "Take", self, TDDUPCompanionInventoryWindow.onButton)
    self.takeButton.internal = "TAKE"
    self.takeButton:initialise()
    self:addChild(self.takeButton)

    self.takeAmountButton = ISButton:new(0, 0, 110, 24, "Take #", self, TDDUPCompanionInventoryWindow.onButton)
    self.takeAmountButton.internal = "TAKE_AMOUNT"
    self.takeAmountButton:initialise()
    self:addChild(self.takeAmountButton)

    self.equipButton = ISButton:new(0, 0, 100, 24, "Equip/Wear", self, TDDUPCompanionInventoryWindow.onButton)
    self.equipButton.internal = "EQUIP"
    self.equipButton:initialise()
    self:addChild(self.equipButton)

    self.unequipButton = ISButton:new(0, 0, 100, 24, "Unequip", self, TDDUPCompanionInventoryWindow.onButton)
    self.unequipButton.internal = "UNEQUIP_SELECTED"
    self.unequipButton:initialise()
    self:addChild(self.unequipButton)

    self.clearHandsButton = ISButton:new(0, 0, 100, 24, "Empty hands", self, TDDUPCompanionInventoryWindow.onButton)
    self.clearHandsButton.internal = "CLEAR_HANDS"
    self.clearHandsButton:initialise()
    self:addChild(self.clearHandsButton)

    self.refreshButton = ISButton:new(0, 0, 86, 24, "Refresh", self, TDDUPCompanionInventoryWindow.onButton)
    self.refreshButton.internal = "REFRESH"
    self.refreshButton:initialise()
    self:addChild(self.refreshButton)

    for _, btn in ipairs({ self.toolsButton, self.giveButton, self.giveAmountButton, self.giveEquipButton, self.takeButton, self.takeAmountButton, self.equipButton, self.unequipButton, self.clearHandsButton, self.refreshButton }) do
        if btn and btn.internal and INVENTORY_HELP[btn.internal] then
            btn.tooltip = INVENTORY_HELP[btn.internal]
        end
    end

    self:layoutControls(true)
    self:refresh()
end

function TDDUPCompanionInventoryWindow:hoverHelpText()
    local status = currentInventoryStatus()
    if status then return status end
    local mx = (getMouseX and getMouseX() or 0) - safeCall(function() return self:getAbsoluteX() end, self.x or 0)
    local my = (getMouseY and getMouseY() or 0) - safeCall(function() return self:getAbsoluteY() end, self.y or 0)
    for _, btn in ipairs({ self.toolsButton, self.giveButton, self.giveAmountButton, self.giveEquipButton, self.takeButton, self.takeAmountButton, self.equipButton, self.unequipButton, self.clearHandsButton, self.refreshButton }) do
        local bx, by, bw, bh = buttonLocalBounds(btn)
        if btn and pointInRect(mx, my, bx, by, bw, bh) then
            return INVENTORY_HELP[btn.internal] or tostring(btn.title or "")
        end
    end
    if self.toolsPanel and self.toolsVisible then
        local bx, by, bw, bh = buttonLocalBounds(self.toolsPanel)
        if pointInRect(mx, my, bx, by, bw, bh) then
            return "Layout tools: adjust, then Save."
        end
    end
    local selected = self:selectedGroup(self.playerList) or self:selectedGroup(self.spouseList)
    if selected and selected.fullDisplay then
        return "Selected: " .. tostring(selected.fullDisplay)
    end
    return "Select a stack. Hover a button for help."
end

function TDDUPCompanionInventoryWindow:drawHelpBand()
    local font = uiFont("small")
    local x = self._helpX or uiScaled(14, 12)
    local y = self._helpY or (self.height - uiScaled(96, 88))
    local w = self._helpW or (self.width - x * 2)
    local h = self._helpH or uiScaled(44, 40)
    self:drawRect(x, y, w, h, 0.38, 0.018, 0.020, 0.026)
    self:drawRectBorder(x, y, w, h, 0.58, 0.48, 0.58, 0.68)
    local title = "Info"
    self:drawText(title, x + uiScaled(10, 8), y + uiScaled(5, 4), 0.92, 0.94, 0.98, 0.95, font)
    local lines = wrapTextToWidth(self:hoverHelpText(), font, w - uiScaled(20, 16), 1)
    local lineY = y + uiScaled(22, 19)
    local lineH = uiScaled(17, 15)
    for i, line in ipairs(lines) do
        self:drawText(tostring(line or ""), x + uiScaled(10, 8), lineY + ((i - 1) * lineH), 0.82, 0.84, 0.84, 0.95, font)
    end
end

function TDDUPCompanionInventoryWindow:prerender()
    self:layoutControls()
    ISCollapsableWindow.prerender(self)
    local pad = uiScaled(14, 12)
    local top = self:titleBarHeight() + pad
    local toolH = self.toolsVisible and uiScaled(226, 206) or 0
    local toolGap = self.toolsVisible and pad or 0
    local font = uiFont("small")
    local columnSplit = tonumber(invPref("columnSplit", 0.50)) or 0.50
    if columnSplit < 0.35 then columnSplit = 0.35 end
    if columnSplit > 0.65 then columnSplit = 0.65 end
    local availableW = self.width - pad * 3
    local leftW = math.floor(availableW * columnSplit)
    local rightX = pad + leftW + pad
    local labelY = top + toolH + toolGap
    local headerH = uiScaled(26, 24)
    self:drawRect(pad, labelY, leftW, headerH, 0.24, 0.08, 0.09, 0.105)
    self:drawRectBorder(pad, labelY, leftW, headerH, 0.42, 0.55, 0.62, 0.72)
    self:drawRect(rightX, labelY, math.max(10, availableW - leftW - pad), headerH, 0.24, 0.08, 0.09, 0.105)
    self:drawRectBorder(rightX, labelY, math.max(10, availableW - leftW - pad), headerH, 0.42, 0.55, 0.62, 0.72)
    self:drawText("Player inventory", pad + uiScaled(10, 8), labelY + uiScaled(5, 4), 1, 1, 1, 1, font)
    self:drawText("Spouse inventory", rightX + uiScaled(10, 8), labelY + uiScaled(5, 4), 1, 1, 1, 1, font)
    self:drawHelpBand()
end
function TDDUPCompanionInventoryWindow:addGroups(list, groups)
    list:clear()
    for _, group in ipairs(groups or {}) do
        local label = tostring(group.display or "item")
        local count = #(group.items or {})
        if count > 1 then label = label .. " x" .. tostring(count) end
        if group.held then label = label .. " [held]" end
        if group.worn then label = label .. " [worn]" end
        group.fullDisplay = label
        list:addItem(label, group)
    end
end

function TDDUPCompanionInventoryWindow:refresh()
    self.player = getPlayerSafe(self.playerNum)
    self.npc = currentSpouseTarget(self.playerNum, TDDUPCompanionCore and TDDUPCompanionCore._inventoryTarget or nil)
    if not self.player or not self.npc then
        if self.playerList then self.playerList:clear() end
        if self.spouseList then self.spouseList:clear() end
        return
    end
    self:addGroups(self.playerList, groupInventory(self.player))
    self:addGroups(self.spouseList, groupInventory(self.npc))
end

function TDDUPCompanionInventoryWindow:selectedGroup(list)
    if not list or not list.items or not list.selected then return nil end
    local row = list.items[list.selected]
    return row and row.item or nil
end

function TDDUPCompanionInventoryWindow:promptAmount(direction, group)
    if not group then return end
    local maxCount = #(group.items or {})
    if maxCount <= 1 then
        self:move(direction, 1)
        return
    end

    -- 0.7.19a: ISTextBox is a modal. Do not call instantiate() manually and do
    -- not allow repeat-clicks to spawn stacked amount windows. Manual instantiate
    -- can leave the child text entry unfocused/uneditable in B42.
    if self.amountBox and self.amountBox.getIsVisible and self.amountBox:getIsVisible() then
        self.amountBox:bringToTop()
        pcall(function()
            if self.amountBox.entry then
                self.amountBox.entry:focus()
                self.amountBox.entry:selectAll()
            end
        end)
        return
    end

    local text = "Amount to " .. (direction == "give" and "give to spouse" or "take from spouse") .. " (1-" .. tostring(maxCount) .. "):"
    local box = ISTextBox:new(0, 0, 320, 140, text, tostring(maxCount), self, TDDUPCompanionInventoryWindow.onAmountEntered, self.playerNum, direction, group, maxCount)
    self.amountBox = box
    box:initialise()
    box:addToUIManager()
    box:setAlwaysOnTop(true)
    box:setOnlyNumbers(true)
    box:bringToTop()
    pcall(function()
        if box.entry then
            box.entry:focus()
            box.entry:selectAll()
        end
    end)
end

function TDDUPCompanionInventoryWindow:onAmountEntered(button, direction, group, maxCount)
    self.amountBox = nil
    if not button or button.internal ~= "OK" then return end
    local amount = maxCount or 1
    pcall(function()
        if button.parent and button.parent.entry and button.parent.entry.getText then
            amount = tonumber(button.parent.entry:getText()) or amount
        end
    end)
    amount = math.max(1, math.min(tonumber(amount) or 1, tonumber(maxCount) or 1))
    self:move(direction, amount, group)
end

function TDDUPCompanionInventoryWindow:move(direction, amount, explicitGroup)
    self.player = getPlayerSafe(self.playerNum)
    self.npc = currentSpouseTarget(self.playerNum, TDDUPCompanionCore and TDDUPCompanionCore._inventoryTarget or nil)
    if not self.player or not self.npc then return end

    local group = explicitGroup
    if not group then
        if direction == "give" or direction == "give_equip" then group = self:selectedGroup(self.playerList) else group = self:selectedGroup(self.spouseList) end
    end
    if not group then return end

    local moved = 0
    local skipped = 0
    local movedItems = {}
    if direction == "give" or direction == "give_equip" then
        moved, skipped, movedItems = transferItems(self.player, self.npc, group, amount or #(group.items or {}), false)
    else
        moved, skipped, movedItems = transferItems(self.npc, self.player, group, amount or #(group.items or {}), true)
    end

    if direction == "give_equip" and movedItems[1] then
        local ok, msg = equipOrWear(self.npc, movedItems[1])
        say(self.player, "Gave " .. itemName(movedItems[1]) .. ". " .. tostring(msg))
    elseif moved > 0 then
        say(self.player, (direction == "give" and "Gave " or "Took ") .. tostring(moved) .. " item(s).")
    elseif skipped > 0 then
        say(self.player, "Could not move equipped item(s). Unequip them first.")
    else
        say(self.player, "No items moved.")
    end

    self:refresh()
end

function TDDUPCompanionInventoryWindow:onButton(button)
    if not button then return end
    if button.internal == "TOGGLE_TOOLS" then
        self.toolsVisible = not self.toolsVisible
        if self.toolsPanel then
            self.toolsPanel:setVisible(self.toolsVisible == true)
            if self.toolsPanel.syncSliders then self.toolsPanel:syncSliders() end
        end
        self._lastLayoutW = nil
        self:layoutControls(true)
        return
    elseif button.internal == "REFRESH" then
        self:refresh()
    elseif button.internal == "GIVE" then
        local group = self:selectedGroup(self.playerList)
        if group then self:move("give", #(group.items or {}), group) end
    elseif button.internal == "TAKE" then
        local group = self:selectedGroup(self.spouseList)
        if group then self:move("take", #(group.items or {}), group) end
    elseif button.internal == "GIVE_AMOUNT" then
        self:promptAmount("give", self:selectedGroup(self.playerList))
    elseif button.internal == "TAKE_AMOUNT" then
        self:promptAmount("take", self:selectedGroup(self.spouseList))
    elseif button.internal == "GIVE_EQUIP" then
        local group = self:selectedGroup(self.playerList)
        if group then self:move("give_equip", 1, group) end
    elseif button.internal == "EQUIP" then
        local group = self:selectedGroup(self.spouseList)
        local item = group and group.items and group.items[1] or nil
        local ok, msg = equipOrWear(self.npc, item)
        say(self.player, msg)
        self:refresh()
    elseif button.internal == "UNEQUIP_SELECTED" then
        local group = self:selectedGroup(self.spouseList)
        local item = group and group.items and group.items[1] or nil
        local ok, msg = unequipSelectedFromCharacter(self.npc, item)
        say(self.player, msg)
        self:refresh()
    elseif button.internal == "CLEAR_HANDS" then
        local ok, msg = unequipHandsFromCharacter(self.npc)
        say(self.player, msg == "Cleared held item(s)." and "Spouse emptied their hands." or msg)
        self:refresh()
    end
end

function TDDUPCompanionInventoryWindow:new(x, y, width, height, playerNum)
    local o = ISCollapsableWindow.new(self, x, y, width, height)
    o.playerNum = normalizePlayerNum(playerNum)
    o.title = "Spouse Inventory / Gear"
    o.resizable = true
    o.minimumWidth = 820
    o.minimumHeight = 640
    o.toolsVisible = false
    return o
end

function TDDUPCompanionInventoryWindow:close()
    if TDDUPUILayout and type(TDDUPUILayout.captureWindow) == "function" then
        pcall(function() TDDUPUILayout.captureWindow("inventory", self) end)
    end
    if TDDUPUILayout and type(TDDUPUILayout.saveAll) == "function" then
        pcall(function() TDDUPUILayout.saveAll("inventory-close") end)
    end
    if self.amountBox then
        pcall(function()
            if self.amountBox.destroy then
                self.amountBox:destroy()
            else
                self.amountBox:setVisible(false)
                self.amountBox:removeFromUIManager()
            end
        end)
        self.amountBox = nil
    end
    ISCollapsableWindow.close(self)
end

-- HF59: expose the spouse ItemContainer through the real B42 loot inventory page.
-- Vanilla ISInventoryPane then owns sorting, multi-select, drag/drop and transfer actions.
pcall(function() require "ISUI/ISInventoryPage" end)
pcall(function() require "TimedActions/ISInventoryTransferAction" end)

TDDUPCompanionCore._vanillaSpouseInventory = TDDUPCompanionCore._vanillaSpouseInventory or { activeByPlayer = {} }
local VIN = TDDUPCompanionCore._vanillaSpouseInventory
VIN.partnerTargetByPlayer = VIN.partnerTargetByPlayer or {}
VIN.partnerWindowByPlayer = VIN.partnerWindowByPlayer or {}

local function spouseInventoryName(npc)
    local name = safeCall(function()
        local d = npc and npc.getDescriptor and npc:getDescriptor() or nil
        if d and d.getForename then return d:getForename() end
        return npc and npc.getUsername and npc:getUsername() or nil
    end, nil)
    if not name or tostring(name) == "" then name = "Spouse" end
    return tostring(name) .. " Inventory"
end

local function inventoryParent(container)
    return safeCall(function() return container and container.getParent and container:getParent() end, nil)
end

local function activeSpouseForContainer(container)
    if not container then return nil end
    for _, npc in pairs(VIN.activeByPlayer or {}) do
        if characterLooksUsable(npc) and characterInventory(npc) == container then return npc end
    end
    for _, npc in pairs(VIN.partnerTargetByPlayer or {}) do
        if characterLooksUsable(npc) and characterInventory(npc) == container then return npc end
    end
    local parent = inventoryParent(container)
    if characterLooksUsable(parent) then
        if memberLooksLikeSpouse(parent) then return parent end
        for pn, _ in pairs(VIN.partnerTargetByPlayer or {}) do
            if looksLikeCurrentPartner(parent, pn) then return parent end
        end
    end
    return nil
end

local function clearSpouseEquipmentBeforeTransfer(container, item)
    local npc = activeSpouseForContainer(container)
    if not npc or not item then return false end
    local changed = false
    if isHeldBy(npc, item) then clearHeldIfNeeded(npc, item); changed = true end
    if isWornBy(npc, item) then clearWornIfNeeded(npc, item); changed = true end
    if changed then
        pcall(function() if npc.resetModel then npc:resetModel() end end)
        print("[TDDUPSpouseInventory] auto-unequipped before vanilla transfer item=" .. tostring(itemName(item)))
    end
    return changed
end

local function installTransferGuard()
    if VIN.transferGuardInstalled == true then return true end
    if type(ISInventoryTransferAction) ~= "table" then return false end
    if type(ISInventoryTransferAction.start) == "function" then
        local raw = ISInventoryTransferAction.start
        ISInventoryTransferAction.start = function(self, ...)
            pcall(function() clearSpouseEquipmentBeforeTransfer(self.srcContainer, self.item) end)
            return raw(self, ...)
        end
    end
    if type(ISInventoryTransferAction.complete) == "function" then
        local rawComplete = ISInventoryTransferAction.complete
        ISInventoryTransferAction.complete = function(self, ...)
            pcall(function() clearSpouseEquipmentBeforeTransfer(self.srcContainer, self.item) end)
            return rawComplete(self, ...)
        end
    end
    VIN.transferGuardInstalled = true
    return true
end

local function pagePlayerNum(page)
    return normalizePlayerNum(page and page.player or 0)
end

local function isLootPage(page, pn)
    if not page or page.onCharacter == true then return false end
    local loot = safeCall(function() return getPlayerLoot and getPlayerLoot(pn) end, nil)
    return loot == page
end

local function closeEnoughForVanillaTrade(player, npc)
    if not player or not npc then return false end

    local ps = safeCall(function() return player:getCurrentSquare() end, nil)
    local ns = safeCall(function() return npc:getCurrentSquare() end, nil)
    if ps and ns and ps.DistToProper then
        local d = safeCall(function() return ps:DistToProper(ns) end, nil)
        if tonumber(d) then return tonumber(d) <= 3.0 end
    end
    return distSq(player, npc) <= 9.0
end


local function actorShortName(ch)
    local value = nil
    pcall(function()
        local d = ch and ch.getDescriptor and ch:getDescriptor() or nil
        if d and d.getForename then value = d:getForename() end
        if (not value or value == "") and ch and ch.getUsername then value = ch:getUsername() end
    end)
    return tostring(value or "Partner")
end

function TDDUPCompanionCore.RebindLocalPlayerInventoryUI(playerNum, actor, reason)
    playerNum = normalizePlayerNum(playerNum)
    actor = actor or getPlayerSafe(playerNum)
    if not actor then return false, "missing_active_actor" end

    local inv = characterInventory(actor)
    local playerPage = safeCall(function()
        return getPlayerInventory and getPlayerInventory(playerNum)
    end, nil)

    if not inv or not playerPage then
        print("[TDDUP InventoryOwnership R13X4] rebind failed player="
            .. tostring(playerNum)
            .. " actor=" .. actorShortName(actor)
            .. " reason=" .. tostring(reason)
            .. " inventory=" .. tostring(inv ~= nil)
            .. " page=" .. tostring(playerPage ~= nil))
        return false, "inventory_or_page_missing"
    end

    pcall(function()
        playerPage.player = playerNum
        playerPage.onCharacter = true
        playerPage.inventory = inv

        if playerPage.inventoryPane then
            playerPage.inventoryPane.player = playerNum
            playerPage.inventoryPane.inventory = inv
            playerPage.inventoryPane.lastinventory = inv
        end

        if playerPage.setForceSelectedContainer then
            playerPage:setForceSelectedContainer(inv, 5000)
        end
        if playerPage.refreshBackpacks then playerPage:refreshBackpacks() end
        if playerPage.inventoryPane and playerPage.inventoryPane.refreshContainer then
            playerPage.inventoryPane:refreshContainer()
        end
    end)

    local paneInv = safeCall(function()
        return playerPage.inventoryPane and playerPage.inventoryPane.inventory or nil
    end, nil)

    local ok = paneInv == inv
    print("[TDDUP InventoryOwnership R13X4] rebind player="
        .. tostring(playerNum)
        .. " active=" .. actorShortName(actor)
        .. " paneMatch=" .. tostring(ok)
        .. " reason=" .. tostring(reason or "unknown"))

    return ok, ok and "rebound" or "pane_mismatch"
end

-- v1.1.8: Direct Control hotbar memory has two distinct layers.
-- 1) IsoPlayer AttachedItems = the physical belt/holster/back attachment.
-- 2) ISHotbar.attachedItems = the UI slot-to-item assignment used by number keys.
-- v1.1.7 only preserved layer (1).  B42.21 kept the physical items attached while
-- the rebound ISHotbar rebuilt with attachedItems={}, so the visible/hotkey mapping
-- disappeared.  Preserve both layers per actor and restore the UI layer through
-- vanilla ISHotbar:attachItem() after refresh() has rebuilt that actor's slots.
TDDUPCompanionCore._hotbarAttachmentMemory = TDDUPCompanionCore._hotbarAttachmentMemory or {}

local function inventoryOwnsItem(actor, item)
    if not actor or not item or not actor.getInventory then return false end
    local inv = safeCall(function() return actor:getInventory() end, nil)
    if not inv then return false end
    if inv.containsRecursive then
        return safeCall(function() return inv:containsRecursive(item) end, false) == true
    end
    if inv.contains then
        return safeCall(function() return inv:contains(item) end, false) == true
    end
    return safeCall(function() return item:getContainer() ~= nil end, false) == true
end

local function actorAttachmentLocation(actor, wantedItem)
    if not actor or not wantedItem or not actor.getAttachedItems then return nil end
    local attached = safeCall(function() return actor:getAttachedItems() end, nil)
    if not attached or not attached.size or not attached.get then return nil end
    local count = tonumber(safeCall(function() return attached:size() end, 0)) or 0
    for i = 0, count - 1 do
        local entry = safeCall(function() return attached:get(i) end, nil)
        if entry then
            local item = safeCall(function() return entry:getItem() end, nil)
            if item == wantedItem then
                local location = safeCall(function() return entry:getLocation() end, nil)
                if location then return tostring(location) end
            end
        end
    end
    return nil
end

local function snapshotActorAttachments(actor)
    local snapshot = {}
    if not actor or not actor.getAttachedItems then return snapshot end
    local attached = safeCall(function() return actor:getAttachedItems() end, nil)
    if not attached or not attached.size or not attached.get then return snapshot end
    local count = tonumber(safeCall(function() return attached:size() end, 0)) or 0
    for i = 0, count - 1 do
        local entry = safeCall(function() return attached:get(i) end, nil)
        if entry then
            local location = safeCall(function() return entry:getLocation() end, nil)
            local item = safeCall(function() return entry:getItem() end, nil)
            if location and item then
                snapshot[#snapshot + 1] = { location = tostring(location), item = item }
            end
        end
    end
    return snapshot
end

local function snapshotHotbarSlots(hotbar, actor)
    local snapshot = {}
    if not hotbar or type(hotbar.attachedItems) ~= "table" then return snapshot end
    local available = hotbar.availableSlot
    for index, item in pairs(hotbar.attachedItems) do
        local numericIndex = tonumber(index)
        if numericIndex and item then
            local slot = type(available) == "table" and available[numericIndex] or nil
            local location = actorAttachmentLocation(actor, item)
            snapshot[#snapshot + 1] = {
                slotIndex = numericIndex,
                slotType = slot and tostring(slot.slotType or "") or "",
                slotName = slot and tostring(slot.name or "") or "",
                location = location,
                item = item,
            }
        end
    end
    table.sort(snapshot, function(a, b)
        return (tonumber(a.slotIndex) or 0) < (tonumber(b.slotIndex) or 0)
    end)
    return snapshot
end

local function memoryFor(actor)
    if not actor then return nil end
    local memory = TDDUPCompanionCore._hotbarAttachmentMemory[actor]
    if type(memory) ~= "table" then
        memory = { physical = {}, slots = {} }
        TDDUPCompanionCore._hotbarAttachmentMemory[actor] = memory
    elseif memory.physical == nil and memory.slots == nil then
        -- Migrate a v1.1.7 runtime-only array if Lua was hot-reloaded.
        memory = { physical = memory, slots = {} }
        TDDUPCompanionCore._hotbarAttachmentMemory[actor] = memory
    end
    memory.physical = type(memory.physical) == "table" and memory.physical or {}
    memory.slots = type(memory.slots) == "table" and memory.slots or {}
    return memory
end

function TDDUPCompanionCore.CaptureLocalPlayerHotbarAssignments(playerNum, actor, reason)
    playerNum = normalizePlayerNum(playerNum)
    local hotbar = safeCall(function()
        return getPlayerHotbar and getPlayerHotbar(playerNum)
    end, nil)
    actor = actor or (hotbar and (hotbar.chr or hotbar.character)) or getPlayerSafe(playerNum)
    if not actor then return false, "missing_actor" end

    local memory = memoryFor(actor)
    memory.physical = snapshotActorAttachments(actor)

    -- Only replace a known-good UI-slot snapshot when the active hotbar actually
    -- reports assignments.  This prevents a transient empty refresh from erasing
    -- the actor's last valid mapping during a Direct Control handoff.
    local slotSnapshot = snapshotHotbarSlots(hotbar, actor)
    if #slotSnapshot > 0 or #memory.slots == 0 then
        memory.slots = slotSnapshot
    end

    print("[TDDUP HotbarOwnership v1.1.8] captured active="
        .. actorShortName(actor)
        .. " physical=" .. tostring(#memory.physical)
        .. " uiSlotsNow=" .. tostring(#slotSnapshot)
        .. " uiSlotsSaved=" .. tostring(#memory.slots)
        .. " reason=" .. tostring(reason or "unknown"))
    return true, #memory.slots
end

local function restoreActorAttachments(actor)
    local memory = memoryFor(actor)
    local snapshot = memory and memory.physical or nil
    if type(snapshot) ~= "table" or #snapshot == 0 then return 0, 0 end
    local restored, skipped = 0, 0
    for _, saved in ipairs(snapshot) do
        local location = saved and saved.location or nil
        local item = saved and saved.item or nil
        if location and item and inventoryOwnsItem(actor, item) then
            local current = safeCall(function()
                return actor.getAttachedItem and actor:getAttachedItem(location) or nil
            end, nil)
            if current == nil then
                local ok = pcall(function() actor:setAttachedItem(location, item) end)
                if ok then restored = restored + 1 else skipped = skipped + 1 end
            elseif current == item then
                -- Already physically attached correctly.
            else
                -- Do not overwrite a newer attachment deliberately placed there.
                skipped = skipped + 1
            end
        else
            skipped = skipped + 1
        end
    end
    return restored, skipped
end

local function slotIdentityMatches(slot, saved)
    if not slot or not saved then return false end
    local savedType = tostring(saved.slotType or "")
    local savedName = tostring(saved.slotName or "")
    local slotType = tostring(slot.slotType or "")
    local slotName = tostring(slot.name or "")
    if savedType ~= "" and slotType == savedType then return true end
    if savedName ~= "" and slotName == savedName then return true end
    return false
end

local function resolveSavedSlotIndex(hotbar, saved)
    local available = hotbar and hotbar.availableSlot or nil
    if type(available) ~= "table" then return nil, nil end

    local preferred = tonumber(saved and saved.slotIndex)
    if preferred and available[preferred] and slotIdentityMatches(available[preferred], saved) then
        return preferred, available[preferred]
    end

    for i, slot in ipairs(available) do
        if slotIdentityMatches(slot, saved) then
            return i, slot
        end
    end

    -- If the clothing layout is unchanged but a mod does not expose slotType/name,
    -- the original numeric position is still a safer fallback than dropping it.
    if preferred and available[preferred] then
        return preferred, available[preferred]
    end
    return nil, nil
end

local function restoreHotbarSlots(hotbar, actor)
    local memory = memoryFor(actor)
    local slots = memory and memory.slots or nil
    if not hotbar or type(slots) ~= "table" or #slots == 0 then return 0, 0, 0 end

    hotbar.attachedItems = hotbar.attachedItems or {}
    local restored, already, skipped = 0, 0, 0

    for _, saved in ipairs(slots) do
        local item = saved and saved.item or nil
        local location = saved and saved.location or nil
        if item and location and inventoryOwnsItem(actor, item) then
            local slotIndex, slot = resolveSavedSlotIndex(hotbar, saved)
            if slotIndex and slot then
                local current = hotbar.attachedItems[slotIndex]
                if current == item then
                    already = already + 1
                elseif current == nil then
                    local ok = false
                    if type(hotbar.attachItem) == "function" and slot.def then
                        ok = pcall(function()
                            hotbar:attachItem(item, location, slotIndex, slot.def, false)
                        end)
                    end
                    if not ok then
                        -- Fallback is UI-only.  The item is already physically attached
                        -- to actor; this restores the visible/hotkey table if a modded
                        -- slot definition rejects the vanilla attachItem call.
                        hotbar.attachedItems[slotIndex] = item
                        ok = hotbar.attachedItems[slotIndex] == item
                    end
                    if ok then restored = restored + 1 else skipped = skipped + 1 end
                else
                    -- Never overwrite a different live assignment.
                    skipped = skipped + 1
                end
            else
                skipped = skipped + 1
            end
        else
            skipped = skipped + 1
        end
    end
    return restored, already, skipped
end

-- Direct Control owns the vanilla player slot, so the vanilla hotbar must follow
-- that ownership too.  Retarget the existing ISHotbar, restore physical attachments,
-- let vanilla rebuild the actor's available slots, then replay the actor's own
-- UI slot assignments through ISHotbar:attachItem().
function TDDUPCompanionCore.RebindLocalPlayerHotbar(playerNum, actor, reason)
    playerNum = normalizePlayerNum(playerNum)
    actor = actor or getPlayerSafe(playerNum)
    if not actor then return false, "missing_active_actor" end

    local hotbar = safeCall(function()
        return getPlayerHotbar and getPlayerHotbar(playerNum)
    end, nil)
    if not hotbar then
        return false, "hotbar_missing"
    end

    local restoredPhysical, skippedPhysical = restoreActorAttachments(actor)

    local okBind, bindErr = pcall(function()
        hotbar.playerNum = playerNum
        hotbar.character = actor
        hotbar.chr = actor
        hotbar.needsRefresh = true

        if ISHotbar and ISHotbar.onClothingUpdated then
            ISHotbar.onClothingUpdated(actor)
        end
        if hotbar.refresh then hotbar:refresh() end

        -- Important: restore UI mappings *after* refresh(), because refresh() owns
        -- availableSlot and can clear attachedItems during a character handoff.
        local restoredUI, alreadyUI, skippedUI = restoreHotbarSlots(hotbar, actor)
        hotbar._tddupRestoredUI = restoredUI
        hotbar._tddupAlreadyUI = alreadyUI
        hotbar._tddupSkippedUI = skippedUI

        if hotbar.reloadIcons then hotbar:reloadIcons() end
        if hotbar.setSizeAndPosition then hotbar:setSizeAndPosition() end
    end)

    if not okBind then
        print("[TDDUP HotbarOwnership v1.1.8] rebind failed player="
            .. tostring(playerNum)
            .. " actor=" .. actorShortName(actor)
            .. " reason=" .. tostring(reason)
            .. " err=" .. tostring(bindErr))
        return false, tostring(bindErr)
    end

    local bound = (hotbar.character == actor) or (hotbar.chr == actor)
    local availableCount = safeCall(function()
        if type(hotbar.availableSlot) == "table" then return #hotbar.availableSlot end
        if hotbar.availableSlot and hotbar.availableSlot.size then return hotbar.availableSlot:size() end
        return -1
    end, -1)
    local attachedCount = safeCall(function()
        if type(hotbar.attachedItems) == "table" then
            local c = 0
            for _, item in pairs(hotbar.attachedItems) do
                if item ~= nil then c = c + 1 end
            end
            return c
        end
        return -1
    end, -1)
    local actorAttachedCount = safeCall(function()
        local a = actor:getAttachedItems()
        return a and a:size() or 0
    end, -1)
    local memory = memoryFor(actor)
    local savedUICount = memory and memory.slots and #memory.slots or 0

    -- Capture the post-restore physical state, but do NOT replace the saved UI map
    -- from a transient empty table. CaptureLocalPlayerHotbarAssignments owns that.
    if bound and memory then
        memory.physical = snapshotActorAttachments(actor)
    end

    print("[TDDUP HotbarOwnership v1.1.8] rebind player="
        .. tostring(playerNum)
        .. " active=" .. actorShortName(actor)
        .. " bound=" .. tostring(bound)
        .. " slots=" .. tostring(availableCount)
        .. " hotbarAttached=" .. tostring(attachedCount)
        .. " actorAttached=" .. tostring(actorAttachedCount)
        .. " savedUISlots=" .. tostring(savedUICount)
        .. " restoredPhysical=" .. tostring(restoredPhysical)
        .. " skippedPhysical=" .. tostring(skippedPhysical)
        .. " restoredUI=" .. tostring(hotbar._tddupRestoredUI or 0)
        .. " alreadyUI=" .. tostring(hotbar._tddupAlreadyUI or 0)
        .. " skippedUI=" .. tostring(hotbar._tddupSkippedUI or 0)
        .. " reason=" .. tostring(reason or "unknown"))
    return bound, bound and "rebound" or "actor_mismatch"
end

TDDUPPartnerInventoryWindow = TDDUPPartnerInventoryWindow
    or ISCollapsableWindow:derive("TDDUPPartnerInventoryWindow")

local function finishPartnerDrag(sourcePane)
    pcall(function()
        if sourcePane and sourcePane.onMouseUp then sourcePane:onMouseUp(0, 0) end
    end)
    if ISMouseDrag then
        ISMouseDrag.draggingFocus = nil
        ISMouseDrag.dragging = nil
    end
end

local function partnerPaneCanPutIn(pane)
    local win = pane and pane.inventoryPage or nil
    if not win or not win.resolvePartner then return false end
    local player, partner = win:resolvePartner()
    if not player or not partner or not closeEnoughForVanillaTrade(player, partner) then
        return false
    end
    return true
end

local function refreshCrossCharacterInventory(win)
    if not win then return end

    pcall(function()
        if win.inventoryPane and win.inventoryPane.refreshContainer then
            win.inventoryPane:refreshContainer()
        end
    end)

    pcall(function()
        local page = getPlayerInventory and getPlayerInventory(win.playerNum or 0) or nil
        if page and page.refreshBackpacks then page:refreshBackpacks() end
        if page and page.inventoryPane and page.inventoryPane.refreshContainer then
            page.inventoryPane:refreshContainer()
        end
    end)

    pcall(function()
        if win.refreshPartner then win:refreshPartner(true) end
    end)
end

local function partnerPaneOnMouseUp(pane, x, y)
    if ISMouseDrag and ISMouseDrag.dragging
        and ISMouseDrag.draggingFocus ~= pane
        and ISMouseDrag.draggingFocus ~= nil then

        local win = pane.inventoryPage
        local player, partner = nil, nil
        if win and win.resolvePartner then
            player, partner = win:resolvePartner()
        end

        if not player or not partner then
            finishPartnerDrag(ISMouseDrag.draggingFocus)
            return true
        end

        if not closeEnoughForVanillaTrade(player, partner) then
            say(player, "Move within 3 tiles of your partner to trade.")
            finishPartnerDrag(ISMouseDrag.draggingFocus)
            return true
        end

        local dragging = {}
        pcall(function()
            dragging = ISInventoryPane.getActualItems(ISMouseDrag.dragging) or {}
        end)

        local owned = {}
        for _, item in ipairs(dragging or {}) do
            if itemBelongsToCharacter(item, player) then
                table.insert(owned, item)
            end
        end

        if #owned > 0 then
            local destination = pane.inventory or characterInventory(partner)
            local moved, skippedHeld, _, skippedProtected = transferItems(
                player, partner, {items=owned}, #owned, false, destination
            )

            if moved > 0 then
                say(player, "Gave partner " .. tostring(moved) .. " item(s).")
            elseif skippedProtected > 0 then
                say(player, "Keep the evacuation lockbox with its owner; move its contents instead.")
            elseif skippedHeld > 0 then
                say(player, "Unequip held or worn items before giving them.")
            else
                say(player, "No items moved.")
            end

            finishPartnerDrag(ISMouseDrag.draggingFocus)
            refreshCrossCharacterInventory(win)
            return true
        end
    end

    if ISInventoryPane and type(ISInventoryPane.onMouseUp) == "function" then
        return ISInventoryPane.onMouseUp(pane, x, y)
    end
    return false
end

local function itemTexture(item)
    if not item then return nil end
    return safeCall(function()
        if item.getTex then return item:getTex() end
        if item.getTexture then return item:getTexture() end
        return nil
    end, nil)
end

local function nestedContainerInventory(item)
    if not item then return nil end
    return safeCall(function()
        if item.getInventory then return item:getInventory() end
        return nil
    end, nil)
end

local function collectPartnerContainers(partner)
    local root = characterInventory(partner)
    local entries = {}
    if not root then return entries end

    entries[#entries + 1] = {
        inventory = root,
        item = nil,
        label = actorShortName(partner) .. " inventory",
        root = true,
        depth = 0,
    }

    local seenInv = {[root] = true}

    local function walk(inv, depth)
        if not inv or depth > 6 then return end
        local items = safeCall(function()
            if inv.getItems then return inv:getItems() end
            return nil
        end, nil)
        if not items then return end

        local size = safeCall(function() return items:size() end, 0) or 0
        for i = 0, size - 1 do
            local item = safeCall(function() return items:get(i) end, nil)
            if item then
                local sub = nestedContainerInventory(item)
                if sub and not seenInv[sub] then
                    seenInv[sub] = true
                    entries[#entries + 1] = {
                        inventory = sub,
                        item = item,
                        label = itemName(item),
                        root = false,
                        depth = depth,
                    }
                    walk(sub, depth + 1)
                end
            end
        end
    end

    walk(root, 1)
    return entries
end

function TDDUPPartnerInventoryWindow:onContainerButton(button)
    local entry = button and button.partnerContainerEntry or nil
    if not entry or not entry.inventory then return end

    self.selectedInventory = entry.inventory
    self.selectedContainerItem = entry.item
    self.inventory = entry.inventory

    if self.inventoryPane then
        self.inventoryPane.inventory = entry.inventory
        self.inventoryPane.selected = {}
        self.inventoryPane.collapsed = {}
        pcall(function() self.inventoryPane:refreshContainer() end)
    end

    self:refreshContainerRail(false)

    print("[TDDUP PartnerInventory R13X6A] container selected partner="
        .. actorShortName(self.partner)
        .. " label=" .. tostring(entry.label)
        .. " nested=" .. tostring(entry.root ~= true))
end

function TDDUPPartnerInventoryWindow:clearContainerRail()
    self.containerButtons = self.containerButtons or {}
    for _, button in ipairs(self.containerButtons) do
        pcall(function()
            if self.containerPanel and self.containerPanel.removeChild then
                self.containerPanel:removeChild(button)
            end
        end)
    end
    self.containerButtons = {}
end

function TDDUPPartnerInventoryWindow:refreshContainerRail(force)
    if not self.containerPanel then return end
    local _, partner = self:resolvePartner()
    if not partner then
        self:clearContainerRail()
        return
    end

    local entries = collectPartnerContainers(partner)
    local signatureParts = {}
    for _, entry in ipairs(entries) do
        signatureParts[#signatureParts + 1] =
            tostring(entry.inventory) .. ":" .. tostring(entry.item)
    end
    local signature = table.concat(signatureParts, "|")

    if force ~= true and signature == self._containerRailSignature then
        -- Update selection highlight only.
        for _, button in ipairs(self.containerButtons or {}) do
            local selected = button.partnerContainerEntry
                and button.partnerContainerEntry.inventory == self.selectedInventory
            button.backgroundColor.a = selected and 0.75 or 0.35
            button.borderColor.a = selected and 1.0 or 0.45
        end
        return
    end

    self._containerRailSignature = signature
    self:clearContainerRail()
    self.containerEntries = entries

    local maxButtons = math.max(1, math.floor((self.containerPanel.height - 4) / 44))
    local shown = math.min(#entries, maxButtons)

    for i = 1, shown do
        local entry = entries[i]
        local button = ISButton:new(
            3, 3 + (i - 1) * 44, 40, 40, "", self,
            TDDUPPartnerInventoryWindow.onContainerButton
        )
        button.partnerContainerEntry = entry
        button:initialise()
        button:instantiate()
        button.borderColor.a = 0.45
        button.backgroundColor.a =
            (entry.inventory == self.selectedInventory) and 0.75 or 0.35
        button.backgroundColorMouseOver.a = 0.7

        local tex = entry.item and itemTexture(entry.item) or nil
        if tex and button.setImage then
            pcall(function() button:setImage(tex) end)
        else
            button.title = entry.root and "INV" or tostring(i - 1)
        end

        button.tooltip = tostring(entry.label or "Container")
        pcall(function()
            if button.setUIName then button:setUIName(tostring(entry.label or "Container")) end
        end)

        self.containerPanel:addChild(button)
        self.containerButtons[#self.containerButtons + 1] = button
    end

    if #entries > shown then
        print("[TDDUP PartnerInventory R13X6A] container rail clipped shown="
            .. tostring(shown) .. " total=" .. tostring(#entries))
    end
end

function TDDUPPartnerInventoryWindow:new(x, y, width, height, playerNum)
    local o = ISCollapsableWindow.new(self, x, y, width, height)
    o.playerNum = normalizePlayerNum(playerNum)
    o.player = playerNum
    o.title = "Partner Inventory"
    o.resizable = true
    o.minimumWidth = 420
    o.minimumHeight = 340
    o._refreshClock = 0
    o.selectedInventory = nil
    o.selectedContainerItem = nil
    o.containerButtons = {}

    -- ISInventoryPane expects these page-style fields/methods.
    o.onCharacter = false
    o.isCollapsed = false
    o.render3DItems = {}
    o.selectedSqDrop = nil
    return o
end

function TDDUPPartnerInventoryWindow:isCycleContainerKeyDown()
    return false
end

function TDDUPPartnerInventoryWindow:resolvePartner()
    self.player = normalizePlayerNum(self.playerNum)
    local player = getPlayerSafe(self.playerNum)

    local target = VIN.partnerTargetByPlayer[self.playerNum]
    if not (characterLooksUsable(target) and target ~= player) then
        target = currentPartnerTarget(self.playerNum, nil)
    end

    self.activePlayer = player
    self.partner = target
    VIN.partnerTargetByPlayer[self.playerNum] = target
    return player, target
end

function TDDUPPartnerInventoryWindow:createChildren()
    ISCollapsableWindow.createChildren(self)

    local player, partner = self:resolvePartner()
    local partnerInv = partner and characterInventory(partner) or nil

    if type(ISInventoryPane) ~= "table" or not partnerInv then
        self.nativePaneUnavailable = true
        print("[TDDUP PartnerInventory R13X6A] native pane unavailable"
            .. " ISInventoryPane=" .. tostring(type(ISInventoryPane))
            .. " partnerInv=" .. tostring(partnerInv ~= nil))
        return
    end

    local pad = 8
    local railW = 48
    local top = self:titleBarHeight() + 30

    self.selectedInventory = partnerInv
    self.inventory = partnerInv

    self.containerPanel = ISPanel:new(
        pad, top, railW, self.height - top - pad
    )
    self.containerPanel:initialise()
    self.containerPanel:instantiate()
    self.containerPanel.backgroundColor.a = 0.18
    self:addChild(self.containerPanel)

    self.inventoryPane = ISInventoryPane:new(
        pad + railW + 4, top,
        self.width - (pad * 2) - railW - 4,
        self.height - top - pad,
        partnerInv, 1.0
    )
    self.inventoryPane.player = self.playerNum
    self.inventoryPane.inventoryPage = self
    self.inventoryPane.doController = false
    self.inventoryPane.onMouseUp = partnerPaneOnMouseUp
    self.inventoryPane.canPutIn = partnerPaneCanPutIn
    self.inventoryPane:initialise()
    self.inventoryPane:instantiate()
    self:addChild(self.inventoryPane)
    self.inventoryPane:refreshContainer()

    self._lastPartner = partner
    self._lastInventory = partnerInv
    self:refreshContainerRail(true)

    print("[TDDUP PartnerInventory R13X6A] native pane created"
        .. " player=" .. tostring(self.playerNum)
        .. " partner=" .. actorShortName(partner)
        .. " icons=true dragDrop=true context=true containerRail=true")
end

function TDDUPPartnerInventoryWindow:refreshPartner(force)
    local player, partner = self:resolvePartner()

    if not player or not partner then
        self.title = "Partner Inventory — unavailable"
        return false
    end

    local partnerInv = characterInventory(partner)
    if not partnerInv then
        self.title = "Partner Inventory — unavailable"
        return false
    end

    local partnerChanged = partner ~= self._lastPartner
    self.title = "Partner Inventory — " .. actorShortName(partner)

    if partnerChanged or not self.selectedInventory
        or not containerBelongsToCharacter(self.selectedInventory, partner) then
        self.selectedInventory = partnerInv
        self.selectedContainerItem = nil
    end

    self.inventory = self.selectedInventory or partnerInv

    if self.inventoryPane then
        self.inventoryPane.player = self.playerNum
        self.inventoryPane.inventoryPage = self

        if self.inventoryPane.inventory ~= self.inventory then
            self.inventoryPane.inventory = self.inventory
            self.inventoryPane.selected = {}
            self.inventoryPane.collapsed = {}
        end

        if force or partnerChanged then
            pcall(function() self.inventoryPane:refreshContainer() end)
        end
    end

    self._lastPartner = partner
    self._lastInventory = partnerInv
    self:refreshContainerRail(force == true or partnerChanged)
    return true
end

function TDDUPPartnerInventoryWindow:prerender()
    local player, partner = self:resolvePartner()

    self._refreshClock = (self._refreshClock or 0) + 1
    if partner ~= self._lastPartner or self._refreshClock >= 30 then
        self._refreshClock = 0
        self:refreshPartner(false)
    end

    local pad = 8
    local railW = 48
    local top = self:titleBarHeight() + 30

    if self.containerPanel then
        self.containerPanel:setX(pad)
        self.containerPanel:setY(top)
        self.containerPanel:setWidth(railW)
        self.containerPanel:setHeight(self.height - top - pad)
    end

    if self.inventoryPane then
        self.inventoryPane:setX(pad + railW + 4)
        self.inventoryPane:setY(top)
        self.inventoryPane:setWidth(self.width - (pad * 2) - railW - 4)
        self.inventoryPane:setHeight(self.height - top - pad)
        pcall(function() self.inventoryPane:onResize() end)
    end

    ISCollapsableWindow.prerender(self)

    local status = "No partner resolved"
    if player and partner then
        if closeEnoughForVanillaTrade(player, partner) then
            status = "Native inventory — container rail, drag/drop and right-click enabled"
        else
            status = "View only — move within 3 tiles to trade"
        end
    end

    self:drawText(status, pad, self:titleBarHeight() + 7,
        0.9, 0.9, 0.9, 1.0, UIFont.Small)

    if self.nativePaneUnavailable then
        self:drawText("Vanilla inventory pane unavailable in this UI state.",
            pad, top + 8, 1.0, 0.5, 0.5, 1.0, UIFont.Small)
    end
end

function TDDUPPartnerInventoryWindow:close()
    self:setVisible(false)
end

local function installActivePlayerDropBridge(playerNum)
    playerNum = normalizePlayerNum(playerNum)
    local page = getPlayerInventory and getPlayerInventory(playerNum) or nil
    local pane = page and page.inventoryPane or nil
    if not pane or pane._tddupPartnerDropBridge == true then return end

    pane._tddupPartnerDropBridge = true
    pane._tddupOriginalOnMouseUp = pane.onMouseUp

    pane.onMouseUp = function(self, x, y)
        local focus = ISMouseDrag and ISMouseDrag.draggingFocus or nil
        local partnerWin = VIN.partnerWindowByPlayer
            and VIN.partnerWindowByPlayer[playerNum] or nil

        if focus and partnerWin and partnerWin.inventoryPane
            and focus == partnerWin.inventoryPane
            and ISMouseDrag and ISMouseDrag.dragging then

            local active, partner = partnerWin:resolvePartner()
            if not active or not partner then
                finishPartnerDrag(focus)
                return true
            end

            if not closeEnoughForVanillaTrade(active, partner) then
                say(active, "Move within 3 tiles of your partner to trade.")
                finishPartnerDrag(focus)
                return true
            end

            local dragging = {}
            pcall(function()
                dragging = ISInventoryPane.getActualItems(ISMouseDrag.dragging) or {}
            end)

            local owned = {}
            for _, item in ipairs(dragging or {}) do
                if itemBelongsToCharacter(item, partner) then
                    table.insert(owned, item)
                end
            end

            if #owned > 0 then
                local destination = self.inventory or characterInventory(active)
                local moved, skippedHeld, _, skippedProtected = transferItems(
                    partner, active, {items=owned}, #owned, false, destination
                )

                if moved > 0 then
                    say(active, "Took " .. tostring(moved) .. " partner item(s).")
                elseif skippedProtected > 0 then
                    say(active, "Keep the evacuation lockbox with its owner; move its contents instead.")
                elseif skippedHeld > 0 then
                    say(active, "Unequip the partner item before taking it.")
                else
                    say(active, "No items moved.")
                end

                finishPartnerDrag(focus)
                refreshCrossCharacterInventory(partnerWin)
                return true
            end
        end

        local original = self._tddupOriginalOnMouseUp
        if type(original) == "function" then
            return original(self, x, y)
        end
        if ISInventoryPane and type(ISInventoryPane.onMouseUp) == "function" then
            return ISInventoryPane.onMouseUp(self, x, y)
        end
        return false
    end

    print("[TDDUP PartnerInventory R13X6A] active-player drag bridge installed player="
        .. tostring(playerNum))
end

local function openPartnerInventoryWindow(playerNum, target)
    playerNum = normalizePlayerNum(playerNum)
    VIN.partnerTargetByPlayer[playerNum] = target

    local win = VIN.partnerWindowByPlayer[playerNum]
    if win and win.getIsVisible and win:getIsVisible() then
        win:refreshPartner(true)
        win:bringToTop()
        return win
    end

    if win then
        win:setVisible(true)
        win:refreshPartner(true)
        win:bringToTop()
        return win
    end

    local sw = getCore and getCore():getScreenWidth() or 1280
    local sh = getCore and getCore():getScreenHeight() or 720
    local w = math.min(440, math.max(360, math.floor(sw * 0.23)))
    local h = math.min(620, math.max(380, math.floor(sh * 0.62)))
    local x = math.max(10, sw - w - 24)
    local y = math.max(40, math.floor((sh - h) * 0.48))

    win = TDDUPPartnerInventoryWindow:new(x, y, w, h, playerNum)
    win:initialise()
    win:instantiate()
    win:addToUIManager()
    win:setVisible(true)
    win:refreshPartner(true)
    win:bringToTop()

    VIN.partnerWindowByPlayer[playerNum] = win
    return win
end

function TDDUPCompanionCore.RetargetPartnerInventory(playerNum, partner, reason)
    playerNum = normalizePlayerNum(playerNum)
    if characterLooksUsable(partner) then
        VIN.partnerTargetByPlayer[playerNum] = partner
    end

    local win = VIN.partnerWindowByPlayer[playerNum]
    if win then pcall(function() win:refreshPartner(true) end) end

    print("[TDDUP PartnerInventory R13X5] retarget player="
        .. tostring(playerNum)
        .. " partner=" .. actorShortName(partner)
        .. " visible=" .. tostring(win and win.getIsVisible and win:getIsVisible() or false)
        .. " reason=" .. tostring(reason or "unknown"))
    return true
end

function TDDUPCompanionCore.OpenPartnerInventory(playerNum, explicitTarget)
    playerNum = normalizePlayerNum(playerNum)
    local player = getPlayerSafe(playerNum)
    local target = currentPartnerTarget(playerNum, explicitTarget)

    if not player or not target then
        say(player, "No partner is available.")
        return false
    end

    VIN.partnerTargetByPlayer[playerNum] = target
    installTransferGuard()
    installActivePlayerDropBridge(playerNum)

    -- The vanilla player window must always show the character currently controlled.
    TDDUPCompanionCore.RebindLocalPlayerInventoryUI(
        playerNum, player, "open-partner-window"
    )

    local win = openPartnerInventoryWindow(playerNum, target)
    setInventoryStatus("Opened " .. actorShortName(target)
        .. " in the separate Partner Inventory window.")

    print("[TDDUP PartnerInventory R13X5] opened player="
        .. tostring(playerNum)
        .. " active=" .. actorShortName(player)
        .. " partner=" .. actorShortName(target)
        .. " separateWindow=true lootPaneHijack=false")
    return win ~= nil
end

local function injectSpouseContainer(page, stage)
    local perf = rawget(_G, "WolfBondPerf")
    if perf and perf.Count then perf.Count("ui.inventoryRefresh.spouseHook", 1) end
    if stage ~= "buttonsAdded" then return end
    local pn = pagePlayerNum(page)
    if not isLootPage(page, pn) then return end
    local npc = VIN.activeByPlayer[pn]
    if not characterLooksUsable(npc) then
        VIN.activeByPlayer[pn] = nil
        return
    end
    local player = getPlayerSafe(pn)
    if not closeEnoughForVanillaTrade(player, npc) then
        VIN.activeByPlayer[pn] = nil
        setInventoryStatus("Move next to your family member to trade.")
        return
    end
    local inv = characterInventory(npc)
    if not inv or not page.addContainerButton then return end
    local button = page:addContainerButton(inv, page.invbasic, spouseInventoryName(npc), spouseInventoryName(npc))
    if button then button.capacity = safeCall(function() return inv:getMaxWeight() end, 0) or 0 end
    if page.inventoryPane then
        page.inventoryPane.inventory = inv
        page.inventoryPane.lastinventory = inv
    end
    page.inventory = inv
end

if Events and Events.OnRefreshInventoryWindowContainers and VIN.refreshHookInstalled ~= true then
    Events.OnRefreshInventoryWindowContainers.Add(injectSpouseContainer)
    VIN.refreshHookInstalled = true
end

local function installLootCloseGuard()
    if VIN.closeGuardInstalled == true or type(ISInventoryPage) ~= "table" or type(ISInventoryPage.close) ~= "function" then return end
    local rawClose = ISInventoryPage.close
    ISInventoryPage.close = function(self, ...)
        for pn, _ in pairs(VIN.activeByPlayer or {}) do
            if isLootPage(self, pn) then VIN.activeByPlayer[pn] = nil end
        end
        return rawClose(self, ...)
    end
    VIN.closeGuardInstalled = true
end

function TDDUPCompanionCore.OpenSpouseInventory(playerNum, explicitTarget)
    -- R13X4: spouse/partner inventory no longer steals the vanilla loot page.
    return TDDUPCompanionCore.OpenPartnerInventory(playerNum, explicitTarget)
end

function TDDUPCompanionCore.OpenChildInventory(playerNum, explicitTarget)
    playerNum = normalizePlayerNum(playerNum)
    local player = getPlayerSafe(playerNum)
    local target = explicitTarget
    if not (characterLooksUsable(target) and memberLooksLikeChild(target)) then
        if TDDUPChildHousehold and type(TDDUPChildHousehold.ResolveChild) == "function" then
            target = select(1, TDDUPChildHousehold.ResolveChild())
        end
    end
    if not (characterLooksUsable(target) and memberLooksLikeChild(target)) then
        say(player, "No nearby child exists.")
        return false
    end
    if not closeEnoughForVanillaTrade(player, target) then
        say(player, "Move next to your child to trade.")
        return false
    end

    VIN.activeByPlayer[playerNum] = target
    installTransferGuard()
    installLootCloseGuard()

    local playerPage = safeCall(function() return getPlayerInventory and getPlayerInventory(playerNum) end, nil)
    local lootPage = safeCall(function() return getPlayerLoot and getPlayerLoot(playerNum) end, nil)
    if not playerPage or not lootPage then
        VIN.activeByPlayer[playerNum] = nil
        say(player, "Vanilla inventory windows are not ready.")
        return false
    end

    local childInv = characterInventory(target)
    pcall(function()
        playerPage:setVisible(true)
        if playerPage.isCollapsed == true then playerPage.isCollapsed = false end
        if playerPage.clearMaxDrawHeight then playerPage:clearMaxDrawHeight() end
        playerPage:bringToTop()
    end)
    pcall(function()
        lootPage:setVisible(true)
        if lootPage.isCollapsed == true then lootPage.isCollapsed = false end
        if lootPage.clearMaxDrawHeight then lootPage:clearMaxDrawHeight() end
        if lootPage.setForceSelectedContainer then lootPage:setForceSelectedContainer(childInv, 5000) end
        if lootPage.inventoryPane then
            lootPage.inventoryPane.inventory = childInv
            lootPage.inventoryPane.lastinventory = childInv
        end
        lootPage.inventory = childInv
        lootPage:refreshBackpacks()
        if lootPage.setForceSelectedContainer then lootPage:setForceSelectedContainer(childInv, 5000) end
        lootPage:bringToTop()
    end)

    setInventoryStatus("Opened " .. spouseInventoryName(target) .. " in the vanilla loot window. Drag items normally.")
    print("[TDDUPChildInventory] vanilla container opened player=" .. tostring(playerNum)
        .. " target=" .. tostring(spouseInventoryName(target))
        .. " dragDrop=true autoUnequipOnTake=true")
    return true
end

function TDDUPCompanionCore.HF59SpouseInventoryStatus(playerNum)
    playerNum = normalizePlayerNum(playerNum)
    local npc = VIN.activeByPlayer[playerNum]
    local inv = npc and characterInventory(npc) or nil
    local status = {active=npc ~= nil, target=npc, inventory=inv, transferGuard=VIN.transferGuardInstalled == true, refreshHook=VIN.refreshHookInstalled == true}
    print("[TDDUPSpouseInventory] active=" .. tostring(status.active)
        .. " target=" .. tostring(npc and spouseInventoryName(npc) or "none")
        .. " transferGuard=" .. tostring(status.transferGuard)
        .. " refreshHook=" .. tostring(status.refreshHook))
    return status
end

local function addContextOption(context, label, fn)
    if context and context.addOption then return context:addOption(label, nil, fn) end
    return nil
end

function TDDUPCompanionCore.OnFillWorldObjectContextMenu_InventoryUI(playerNum, context, worldobjects, test)
    -- Public first-layer world context entry removed in 0.7.14.
    -- The same gear window remains available inside the spouse submenu and the spouse command wheel.
    return
end

VIN.amountBoxByPlayer = VIN.amountBoxByPlayer or {}

local function contextItemContainer(item)
    return actualItemContainer(item)
end

local function refreshVanillaTradePages(playerNum)
    playerNum = normalizePlayerNum(playerNum)
    local playerPage = safeCall(function() return getPlayerInventory and getPlayerInventory(playerNum) end, nil)
    local lootPage = safeCall(function() return getPlayerLoot and getPlayerLoot(playerNum) end, nil)

    pcall(function()
        if playerPage and playerPage.refreshBackpacks then playerPage:refreshBackpacks() end
    end)
    pcall(function()
        if lootPage and lootPage.refreshBackpacks then lootPage:refreshBackpacks() end
    end)
    pcall(function()
        if playerPage and playerPage.inventoryPane and playerPage.inventoryPane.refreshContainer then
            playerPage.inventoryPane:refreshContainer()
        end
    end)
    pcall(function()
        if lootPage and lootPage.inventoryPane and lootPage.inventoryPane.refreshContainer then
            lootPage.inventoryPane:refreshContainer()
        end
    end)
    pcall(function()
        local win = VIN.partnerWindowByPlayer and VIN.partnerWindowByPlayer[playerNum] or nil
        if win and win.inventoryPane and win.inventoryPane.refreshContainer then
            win.inventoryPane:refreshContainer()
        end
    end)
end

local function spouseContextSelection(playerNum, items)
    playerNum = normalizePlayerNum(playerNum)
    local player = getPlayerSafe(playerNum)
    local npc = VIN.partnerTargetByPlayer[playerNum] or VIN.activeByPlayer[playerNum]

    if not (characterLooksUsable(npc) and looksLikeCurrentPartner(npc, playerNum)) then
        return nil, nil, nil
    end
    if not closeEnoughForVanillaTrade(player, npc) then
        return nil, nil, nil
    end

    local spouseInv = characterInventory(npc)
    if not spouseInv then return nil, nil, nil end

    local flat = flattenInventorySelection(items)
    local owned = {}
    for _, item in ipairs(flat) do
        if itemBelongsToCharacter(item, npc) then
            table.insert(owned, item)
        end
    end

    if #owned <= 0 then return nil, nil, nil end
    return player, npc, owned
end

local function contextTakeItems(playerNum, npc, selectedItems, amount)
    local player = getPlayerSafe(playerNum)
    if not player or not characterLooksUsable(npc) or not closeEnoughForVanillaTrade(player, npc) then
        say(player, "Move next to your spouse to trade.")
        return false
    end

    local group = { items = selectedItems or {} }
    local maxCount = #(group.items or {})
    if maxCount <= 0 then return false end

    amount = math.max(1, math.min(tonumber(amount) or maxCount, maxCount))
    local moved, skipped = transferItems(npc, player, group, amount, true)

    refreshVanillaTradePages(playerNum)
    if moved > 0 then
        say(player, "Took " .. tostring(moved) .. " item(s) from spouse.")
        return true
    end
    if skipped > 0 then
        say(player, "Could not move the selected equipped item(s).")
    else
        say(player, "No spouse items moved.")
    end
    return false
end

local function contextEquipOne(playerNum, npc, item)
    local player = getPlayerSafe(playerNum)
    if not player or not characterLooksUsable(npc) or not item then return false end
    if not closeEnoughForVanillaTrade(player, npc) then
        say(player, "Move next to your spouse to change equipment.")
        return false
    end

    -- Active firearm equip/firing remains intentionally retired in the current
    -- combat baseline.  Do not re-enable it through the inventory context menu.
    if isRangedWeapon(item) then
        say(player, "Spouse firearm equip is disabled in the current combat profile.")
        return false
    end

    local ok, msg = equipOrWear(npc, item)
    say(player, msg)
    refreshVanillaTradePages(playerNum)
    return ok
end

local function contextUnequipSelected(playerNum, npc, selectedItems)
    local player = getPlayerSafe(playerNum)
    if not player or not characterLooksUsable(npc) then return false end
    if not closeEnoughForVanillaTrade(player, npc) then
        say(player, "Move next to your spouse to change equipment.")
        return false
    end

    local changed = 0
    for _, item in ipairs(selectedItems or {}) do
        if isHeldBy(npc, item) or isWornBy(npc, item) then
            local ok = select(1, unequipSelectedFromCharacter(npc, item))
            if ok then changed = changed + 1 end
        end
    end

    refreshVanillaTradePages(playerNum)
    if changed > 0 then
        say(player, "Unequipped " .. tostring(changed) .. " spouse item(s).")
        return true
    end
    say(player, "Selected item is not currently held or worn.")
    return false
end

local function onSpouseContextAmountEntered(target, button, playerNum, npc, selectedItems, maxCount)
    playerNum = normalizePlayerNum(playerNum)
    target.amountBoxByPlayer[playerNum] = nil
    if not button or button.internal ~= "OK" then return end

    local amount = tonumber(maxCount) or 1
    pcall(function()
        if button.parent and button.parent.entry and button.parent.entry.getText then
            amount = tonumber(button.parent.entry:getText()) or amount
        end
    end)

    amount = math.max(1, math.min(tonumber(amount) or 1, tonumber(maxCount) or 1))
    contextTakeItems(playerNum, npc, selectedItems, amount)
end

local function promptSpouseContextAmount(playerNum, npc, selectedItems)
    playerNum = normalizePlayerNum(playerNum)
    local maxCount = #(selectedItems or {})
    if maxCount <= 1 then
        return contextTakeItems(playerNum, npc, selectedItems, 1)
    end

    local existing = VIN.amountBoxByPlayer[playerNum]
    if existing and existing.getIsVisible and existing:getIsVisible() then
        existing:bringToTop()
        pcall(function()
            if existing.entry then
                existing.entry:focus()
                existing.entry:selectAll()
            end
        end)
        return true
    end

    local box = ISTextBox:new(
        0, 0, 330, 140,
        "Amount to take from spouse (1-" .. tostring(maxCount) .. "):",
        tostring(maxCount),
        VIN,
        onSpouseContextAmountEntered,
        playerNum,
        npc,
        selectedItems,
        maxCount
    )
    VIN.amountBoxByPlayer[playerNum] = box
    box:initialise()
    box:addToUIManager()
    box:setAlwaysOnTop(true)
    box:setOnlyNumbers(true)
    box:bringToTop()
    pcall(function()
        if box.entry then
            box.entry:focus()
            box.entry:selectAll()
        end
    end)
    return true
end

local function playerContextSelection(playerNum, items)
    playerNum = normalizePlayerNum(playerNum)
    local player = getPlayerSafe(playerNum)
    local npc = currentPartnerTarget(playerNum, nil)

    if not player or not characterLooksUsable(npc)
        or not looksLikeCurrentPartner(npc, playerNum) then
        return nil,nil,nil
    end
    if not closeEnoughForVanillaTrade(player,npc) then
        return nil,nil,nil
    end

    local playerInv = characterInventory(player)
    if not playerInv then return nil,nil,nil end

    local flat = flattenInventorySelection(items)
    local owned = {}
    for _, item in ipairs(flat) do
        if itemBelongsToCharacter(item, player) then
            table.insert(owned,item)
        end
    end
    if #owned <= 0 then return nil,nil,nil end
    return player,npc,owned
end

local function contextGiveItems(playerNum,npc,selectedItems,amount)
    local player = getPlayerSafe(playerNum)
    if not player or not characterLooksUsable(npc)
        or not closeEnoughForVanillaTrade(player,npc) then
        say(player,"Move next to your spouse to trade.")
        return false
    end

    local group={items=selectedItems or {}}
    local maxCount=#(group.items or {})
    if maxCount<=0 then return false end
    amount=math.max(1,math.min(tonumber(amount) or maxCount,maxCount))

    local moved,skipped=transferItems(player,npc,group,amount,false)
    refreshVanillaTradePages(playerNum)

    if moved>0 then
        say(player,"Gave spouse "..tostring(moved).." item(s).")
        return true
    end
    if skipped>0 then
        say(player,"Unequip held or worn items before giving them.")
    else
        say(player,"No items moved.")
    end
    return false
end

local function contextGiveAndEquip(playerNum,npc,item)
    local player=getPlayerSafe(playerNum)
    if not player or not characterLooksUsable(npc) or not item then return false end
    if not closeEnoughForVanillaTrade(player,npc) then
        say(player,"Move next to your spouse to trade.")
        return false
    end
    if isRangedWeapon(item) then
        say(player,"Spouse firearm equip is disabled in the current combat profile.")
        return false
    end

    local moved,skipped,movedItems=transferItems(player,npc,{items={item}},1,false)
    if moved<=0 then
        say(player,skipped>0
            and "Unequip that item before giving it."
            or "Could not give the selected item.")
        return false
    end

    local given=movedItems and movedItems[1] or item
    local ok,msg=equipOrWear(npc,given)
    say(player,"Gave "..itemName(given)..". "..tostring(msg))
    refreshVanillaTradePages(playerNum)
    return ok
end

local function firstContextEquipCandidate(npc, selectedItems)
    local equipped = nil
    local equipable = nil

    for _, item in ipairs(selectedItems or {}) do
        if isHeldBy(npc, item) or isWornBy(npc, item) then
            equipped = equipped or item
        elseif not isRangedWeapon(item) then
            local canEquip = bodyLocation(item) ~= nil or looksWeapon(item)
            if canEquip ~= true then
                local loc = safeCall(function()
                    if item.getCanBeEquipped then return item:getCanBeEquipped() end
                    return nil
                end, nil)
                canEquip = loc ~= nil and tostring(loc) ~= ""
            end
            if canEquip then equipable = equipable or item end
        end
    end

    return equipped, equipable
end

function TDDUPCompanionCore.OnFillInventoryObjectContextMenu_InventoryEquip(playerNum, context, items)
    -- R13X3: bidirectional vanilla inventory context.
    -- Player-owned selected items may be given directly to a nearby spouse.
    -- Spouse-owned selected items keep the existing take/equip actions.

    local player, npc, playerItems = playerContextSelection(playerNum, items)
    if player and npc and playerItems then
        local _, equipCandidate = firstContextEquipCandidate(npc, playerItems)

        if equipCandidate then
            addContextOption(context, "Spouse: Give & Equip", function()
                contextGiveAndEquip(playerNum,npc,equipCandidate)
            end)
        end

        addContextOption(context,
            #playerItems > 1
                and ("Spouse: Give Selected ("..tostring(#playerItems)..")")
                or "Spouse: Give Selected",
            function()
                contextGiveItems(playerNum,npc,playerItems,#playerItems)
            end)

        return
    end

    local spousePlayer, spouseNpc, selectedItems = spouseContextSelection(playerNum, items)
    if not spousePlayer or not spouseNpc or not selectedItems then return end

    local count = #selectedItems
    local equippedItem, equipCandidate = firstContextEquipCandidate(spouseNpc, selectedItems)

    if equippedItem then
        addContextOption(context, "Spouse: Unequip Selected", function()
            contextUnequipSelected(playerNum, spouseNpc, selectedItems)
        end)
    elseif equipCandidate then
        addContextOption(context, "Spouse: Equip / Wear", function()
            contextEquipOne(playerNum, spouseNpc, equipCandidate)
        end)
    end

    addContextOption(context, "Spouse: Take 1", function()
        contextTakeItems(playerNum, spouseNpc, selectedItems, 1)
    end)

    if count > 1 then
        local half = math.max(1, math.floor(count / 2))
        addContextOption(context, "Spouse: Take Half (" .. tostring(half) .. ")", function()
            contextTakeItems(playerNum, spouseNpc, selectedItems, half)
        end)

        addContextOption(context, "Spouse: Take Amount...", function()
            promptSpouseContextAmount(playerNum, spouseNpc, selectedItems)
        end)

        addContextOption(context, "Spouse: Take All (" .. tostring(count) .. ")", function()
            contextTakeItems(playerNum, spouseNpc, selectedItems, count)
        end)
    end
end

local function currentLocalActor()
    return getPlayerSafe(0)
end

local function partnerOwnedActionItem(item)
    local partner = currentPartnerTarget(0, nil)
    if not partner or not item then return false end
    return itemBelongsToCharacter(item, partner)
end

local function correctPartnerActionActor(playerObj, item, actionName)
    local active = currentLocalActor()
    if not active or not item then return playerObj end

    if partnerOwnedActionItem(item) and playerObj ~= active then
        print("[TDDUP PartnerInventory R13X6A] ACTION_ACTOR corrected action="
            .. tostring(actionName)
            .. " from=" .. actorShortName(playerObj)
            .. " to=" .. actorShortName(active)
            .. " item=" .. itemName(item))
        return active
    end

    return playerObj
end

local function installPartnerActionOwnerGuards()
    if TDDUPCompanionCore._r13x6ActionOwnerGuards == true then return end
    if type(ISInventoryPaneContextMenu) ~= "table" then return end
    TDDUPCompanionCore._r13x6ActionOwnerGuards = true

    local function wrap(name, itemArg)
        local original = ISInventoryPaneContextMenu[name]
        if type(original) ~= "function" then return end

        ISInventoryPaneContextMenu[name] = function(...)
            local args = {...}
            local playerObj = args[1]
            local item = args[itemArg or 2]
            args[1] = correctPartnerActionActor(playerObj, item, name)
            return original(unpack(args))
        end
    end

    -- These are the firearm maintenance/context paths most likely to create a
    -- visible timed action on the wrong spouse when invoked from Partner Inventory.
    wrap("onLoadBulletsInMagazine", 2)
    wrap("onUnloadBulletsFromMagazine", 2)
    wrap("onLoadBulletsIntoFirearm", 2)
    wrap("onUnloadBulletsFromFirearm", 2)
    wrap("onInsertMagazine", 2)
    wrap("onEjectMagazine", 2)
    wrap("onRackGun", 2)

    print("[TDDUP PartnerInventory R13X6A] action-owner guards installed firearmMaintenance=true")
end

pcall(installPartnerActionOwnerGuards)

local function findEvacuationLockboxes(character)
    local result = {}
    if not character then return result end
    local root = characterInventory(character)
    if not root then return result end

    local seenInv = {}
    local function walk(container, depth)
        if not container or seenInv[container] or depth > 6 then return end
        seenInv[container] = true

        local items = safeCall(function() return container:getItems() end, nil)
        local size = safeCall(function() return items and items:size() or 0 end, 0) or 0

        for i = 0, size - 1 do
            local item = safeCall(function() return items:get(i) end, nil)
            if item then
                if isEvacuationLockboxItem(item) then
                    result[#result + 1] = item
                end
                local sub = safeCall(function()
                    if item.getInventory then return item:getInventory() end
                    return nil
                end, nil)
                if sub then walk(sub, depth + 1) end
            end
        end
    end

    walk(root, 0)
    return result
end

local function injectActiveLockboxContainer(page, stage)
    local perf = rawget(_G, "WolfBondPerf")
    if perf and perf.Count then perf.Count("ui.inventoryRefresh.lockboxHook", 1) end
    if stage ~= "buttonsAdded" then return end
    if not page or page.onCharacter ~= true or not page.addContainerButton then return end

    local playerNum = normalizePlayerNum(page.player or 0)
    local actor = getPlayerSafe(playerNum)
    if not actor then return end

    for _, box in ipairs(findEvacuationLockboxes(actor)) do
        pcall(function()
            if box.setFavorite then box:setFavorite(false) end
        end)

        local boxInv = safeCall(function()
            if box.getInventory then return box:getInventory() end
            return nil
        end, nil)

        if boxInv then
            local already = false
            for _, button in ipairs(page.backpacks or {}) do
                if button.inventory == boxInv then
                    already = true
                    break
                end
            end

            if not already then
                local tex = itemTexture(box)
                local name = itemName(box)
                page:addContainerButton(boxInv, tex, name, name)
                print("[TDDUP PartnerInventory R13X6A] active lockbox injected player="
                    .. tostring(playerNum)
                    .. " actor=" .. actorShortName(actor)
                    .. " favoriteCleared=true")
            end
        end
    end
end

if Events and Events.OnRefreshInventoryWindowContainers
    and TDDUPCompanionCore._r13x6aLockboxContainerHook ~= true then
    TDDUPCompanionCore._r13x6aLockboxContainerHook = true
    Events.OnRefreshInventoryWindowContainers.Add(injectActiveLockboxContainer)
end

if Events and Events.OnFillWorldObjectContextMenu and TDDUPCompanionCore._inventoryUIContextHooked ~= true then
    Events.OnFillWorldObjectContextMenu.Add(TDDUPCompanionCore.OnFillWorldObjectContextMenu_InventoryUI)
    TDDUPCompanionCore._inventoryUIContextHooked = true
end

if Events and Events.OnFillInventoryObjectContextMenu and TDDUPCompanionCore._inventoryEquipContextHooked ~= true then
    Events.OnFillInventoryObjectContextMenu.Add(TDDUPCompanionCore.OnFillInventoryObjectContextMenu_InventoryEquip)
    TDDUPCompanionCore._inventoryEquipContextHooked = true
end

print("[TDDUP CompanionInventoryUI] Loaded 0.8.6a-r13x6a-lockbox-safe-drag partnerWindow=nativeISInventoryPane containerRail=true nestedDrag=true actionOwnerGuard=true vanillaPlayerRebind=true vanillaLootUntouched=true icons=true dragDrop=true context=true tradeRadius=3 take1=true takeHalf=true takeAmount=true takeAll=true autoUnequipOnTake=true firearmEquip=false quietOptionalNeatUI=" .. tostring(TDDUP_NEATUI_AVAILABLE))
