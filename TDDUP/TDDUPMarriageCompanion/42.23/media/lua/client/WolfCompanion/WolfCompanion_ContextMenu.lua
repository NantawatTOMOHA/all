-- polished: load banner removed

-- v28el: removed stale optional rescue-emotion dialogue require from the active-core build.

WolfCompanion = WolfCompanion or {}
WolfCompanion.Config = WolfCompanion.Config or {}
WolfCompanion.Config.showDebugContextOptions = WolfCompanion.Config.showDebugContextOptions == true

local function WCCM_addDebugOption(sub, label, target, callback)
    -- Polished build: debug/test context entries are permanently hidden.
    return nil
end

local function WCCM_tooltip(option, text)
    if not option or not text then return end
    option.toolTip = ISToolTip:new()
    option.toolTip:initialise()
    option.toolTip.description = tostring(text)
end


local function WCCM_asBool(value)
    if value == true or value == 1 or value == "1" then return true end
    if value == false or value == 0 or value == "0" then return false end
    local s = string.lower(tostring(value or ""))
    if s == "true" or s == "yes" or s == "on" or s == "enabled" then return true end
    if s == "false" or s == "no" or s == "off" or s == "disabled" then return false end
    return nil
end

local function WCCM_sandboxTDDUP()
    if not SandboxVars then return nil end
    return SandboxVars.TDDUP
        or SandboxVars.TDDUPMarriageCompanion
        or SandboxVars.TillDeathDoUsPart
        or SandboxVars.WolfBond
end

local function WCCM_normalizeCommandUIMode(value)
    if value == nil then return nil end
    local s = string.lower(tostring(value or ""))
    s = string.gsub(s, "%s+", "")
    if value == 1 or value == "1" or s == "radial" or s == "wheel" or s == "radialonly" or s == "wheelonly" then return "radial" end
    if value == 2 or value == "2" or s == "context" or s == "rightclick" or s == "contextonly" or s == "menu" then return "context" end
    if value == 3 or value == "3" or s == "both" or s == "radialandcontext" or s == "wheelandcontext" then return "both" end
    return nil
end

local function WCCM_commandSurfaceMode()
    if WolfBond and WolfBond.DialogueOptions and type(WolfBond.DialogueOptions.getCommandUIMode) == "function" then
        local ok, mode = pcall(function() return WolfBond.DialogueOptions.getCommandUIMode() end)
        if ok and mode then
            local parsed = WCCM_normalizeCommandUIMode(mode)
            if parsed then return parsed end
        end
    end

    WolfCompanion = WolfCompanion or {}
    WolfCompanion.Config = WolfCompanion.Config or {}
    local cfgMode = WCCM_normalizeCommandUIMode(WolfCompanion.Config.spouseCommandUIMode)
    if cfgMode then return cfgMode end

    local radialExplicitOff = WolfCompanion.Config.disableRadialSpouseCommands == true
        or WolfCompanion.Config.enableRadialSpouseCommands == false
    local contextExplicit = WCCM_asBool(WolfCompanion.Config.enableContextSpouseCommands)
    if contextExplicit == nil then contextExplicit = WCCM_asBool(WolfCompanion.Config.contextCommandMenuEnabled) end
    if radialExplicitOff == true and contextExplicit == true then return "context" end
    if contextExplicit == true then return "both" end

    local sv = WCCM_sandboxTDDUP()
    if sv then
        local mode = WCCM_normalizeCommandUIMode(sv.SpouseCommandUIMode or sv.CommandUIMode or sv.SpouseCommandsMode)
        if mode then return mode end
        local value = sv.EnableContextSpouseCommands
            or sv.ContextSpouseCommands
            or sv.SpouseCommandsInContextMenu
            or sv.ControllerContextCommands
        local parsed = WCCM_asBool(value)
        if parsed == true then return "both" end
    end

    if SandboxVars then
        local mode = WCCM_normalizeCommandUIMode(SandboxVars.TDDUPSpouseCommandUIMode or SandboxVars.TDDUPCommandUIMode)
        if mode then return mode end
        local value = SandboxVars.TDDUPEnableContextSpouseCommands
            or SandboxVars.TDDUPContextSpouseCommands
            or SandboxVars.TDDUPSpouseCommandsInContextMenu
        local parsed = WCCM_asBool(value)
        if parsed == true then return "both" end
    end

    return "radial"
end

local function WCCM_contextCommandMenuEnabled()
    local mode = WCCM_commandSurfaceMode()
    return mode == "context" or mode == "both"
end

local function WCCM_radialCommandMenuEnabled()
    local mode = WCCM_commandSurfaceMode()
    return mode == "radial" or mode == "both"
end

local function WCCM_contextCommandData(member, playerIndex, voice)
    return { member = member, playerIndex = playerIndex or 0, voice = voice or "talk" }
end

local function WCCM_issueContextCommand(data, command)
    data = data or {}
    local member = data.member
    local playerIndex = data.playerIndex or 0
    local voice = data.voice or "talk"

    local wheel = WolfCompanion and WolfCompanion.CommandWheel or nil
    if wheel and type(wheel.issueCommand) == "function" then
        return wheel.issueCommand({ playerNum = playerIndex, member = member, voice = voice }, command)
    end

    -- Safe fallback if CommandWheel has not exposed its helpers yet.
    if command == "follow" then
        if WolfCompanion and WolfCompanion.commandFollow then WolfCompanion.commandFollow(member) end
    elseif command == "hold" then
        if WolfCompanion and WolfCompanion.commandGuardPosition then
            WolfCompanion.commandGuardPosition(member)
        elseif WolfCompanion and WolfCompanion.commandStay then
            WolfCompanion.commandStay(member)
        end
    end
end

local function WCCM_issueContextStatus(data)
    data = data or {}
    local wheel = WolfCompanion and WolfCompanion.CommandWheel or nil
    if wheel and type(wheel.issueFlatStatus) == "function" then
        return wheel.issueFlatStatus({ playerNum = data.playerIndex or 0, member = data.member, voice = data.voice or "talk" })
    end
    if WolfCompanion and WolfCompanion.sayDialogue and data.member then
        WolfCompanion.sayDialogue(data.member, "status.report.manual", "I'm here.", { cooldownKey = "status.report.manual.context", cooldownTicks = 30 })
    end
end

local function WCCM_openContextGear(data)
    data = data or {}
    local wheel = WolfCompanion and WolfCompanion.CommandWheel or nil
    if wheel and type(wheel.openGear) == "function" then
        return wheel.openGear({ playerNum = data.playerIndex or 0, member = data.member })
    end
    if TDDUPCompanionCore and type(TDDUPCompanionCore.OpenSpouseInventory) == "function" then
        return TDDUPCompanionCore.OpenSpouseInventory(data.playerIndex or 0, data.member)
    end
end


local function WCCM_openRelationship(data)
    data = data or {}
    local wheel = WolfCompanion and WolfCompanion.CommandWheel or nil
    if wheel and type(wheel.openRelationship) == "function" then
        return wheel.openRelationship({
            playerNum = data.playerIndex or data.playerNum or 0,
            playerIndex = data.playerIndex or data.playerNum or 0,
            member = data.member,
        })
    end
    return false, "relationship_wheel_unavailable"
end

local function WCCM_issueHousehold(data, command)
    data = data or {}
    local member = data.member
    local playerIndex = tonumber(data.playerIndex or data.playerNum or 0) or 0
    if string.sub(tostring(command or ""),1,5)=="farm_" then
        if TDDUPFarmCommands and type(TDDUPFarmCommands.issue)=="function" then
            return TDDUPFarmCommands.issue(member,command)
        end
        return false,"farm_runtime_unavailable"
    end
    if TDDUPHousehold and type(TDDUPHousehold.issue) == "function" then
        return TDDUPHousehold.issue(member, command, playerIndex)
    end
    if TDDUPRelaxation and type(TDDUPRelaxation.issueHouseholdCommand) == "function" then
        return TDDUPRelaxation.issueHouseholdCommand(member, command, playerIndex)
    end
    return false, "household_runtime_unavailable"
end

local function WCCM_addHouseholdSubmenu(parent, member, playerIndex)
    if not parent or not member or not ISContextMenu then return false end
    local option = parent:addOption("Household...", nil, nil)
    local sub = ISContextMenu:getNew(parent)
    parent:addSubMenu(option, sub)
    local data = WCCM_contextCommandData(member, playerIndex, "talk")
    sub:addOption("Close doors", data, WCCM_issueHousehold, "close_doors")
    sub:addOption("Close windows", data, WCCM_issueHousehold, "close_windows")
    sub:addOption("Draw curtains", data, WCCM_issueHousehold, "draw_curtains")
    sub:addOption("Open curtains", data, WCCM_issueHousehold, "open_curtains")
    sub:addOption("Wash", data, WCCM_issueHousehold, "wash")
    sub:addOption("Watch TV", data, WCCM_issueHousehold, "watch_tv")
    sub:addOption("Listen to radio", data, WCCM_issueHousehold, "listen_radio")
    sub:addOption("Do laundry", data, WCCM_issueHousehold, "laundry")
    sub:addOption("Farm: Tend Animals (Simplified)", data, WCCM_issueHousehold, "farm_animals_simple")
    sub:addOption("Farm: Tend Crops (Simplified)", data, WCCM_issueHousehold, "farm_crops_simple")
    sub:addOption("Farm: Water Crops (Simplified)", data, WCCM_issueHousehold, "farm_water_simple")
    sub:addOption("Farm: Harvest Nearby Crops", data, WCCM_issueHousehold, "farm_harvest")
    sub:addOption("Farm: Refill Feed (Simplified)", data, WCCM_issueHousehold, "farm_feed_simple")
    sub:addOption("Farm: Refill Water (Simplified)", data, WCCM_issueHousehold, "farm_troughs_simple")
    sub:addOption("Farm: Pet Nearby Animals", data, WCCM_issueHousehold, "farm_pet")
    sub:addOption("Farm: Gather Nearby Eggs", data, WCCM_issueHousehold, "farm_eggs")
    sub:addOption("Farm: Milk Nearby Animals", data, WCCM_issueHousehold, "farm_milk")
    sub:addOption("Farm: Stay & Maintain (Simplified)", data, WCCM_issueHousehold, "farm_maintain_simple")
    sub:addOption("Farm: Stay & Collect (No Auto-Supplies)", data, WCCM_issueHousehold, "farm_maintain")
    sub:addOption("Farm: Stop Duties", data, WCCM_issueHousehold, "farm_stop")
    return true
end

-- v28dd: follow-distance context menu removed. Movement spacing is source-owned.
-- v28dd: old follow spacing context handlers removed; spacing is source-owned.

local function WCCM_addContextCommandMirror(parent, member, playerIndex)
    if not parent or not member then return end
    if WCCM_contextCommandMenuEnabled() ~= true then return end

    -- v28cz: keep spouse commands on this context layer. No nested "Spouse Commands"
    -- submenu and no talk/whisper/yell mode layer. The flat wheel helper owns
    -- state-aware hiding, hearing/radio gating, and stale save-state migration.
    local wheel = WolfCompanion and WolfCompanion.CommandWheel or nil
    if wheel and type(wheel.addFlatContextOptions) == "function" then
        wheel.addFlatContextOptions(parent, member, playerIndex or 0)
        return
    end

    -- Safe fallback if the flat wheel patch has not loaded yet.
    local talkData = WCCM_contextCommandData(member, playerIndex, "talk")
    parent:addOption("Follow me", talkData, WCCM_issueContextCommand, "follow")
    parent:addOption("Stay here", talkData, WCCM_issueContextCommand, "hold")
    WCCM_addHouseholdSubmenu(parent, member, playerIndex or 0)
    parent:addOption("How are you?", talkData, WCCM_issueContextStatus)
    parent:addOption("Relationship...", WCCM_contextCommandData(member, playerIndex, "talk"), WCCM_openRelationship)
    parent:addOption("Open inventory", WCCM_contextCommandData(member, playerIndex, "talk"), WCCM_openContextGear)


end


--------------------------------------------------
-- INVENTORY TRANSFER: GIVE CLICKED ITEM TO NEARBY FOLLOWER
--------------------------------------------------

local function WCCM_itemName(item)
    if not item then return "item" end
    local okName, name = pcall(function()
        if item.getDisplayName then return item:getDisplayName() end
        if item.getName then return item:getName() end
        if item.getFullType then return item:getFullType() end
        return tostring(item)
    end)
    if okName and name then return tostring(name) end
    return tostring(item)
end

local function WCCM_isInventoryItem(obj)
    if not obj then return false end
    if type(obj) ~= "userdata" and type(obj) ~= "table" then return false end
    local ok, result = pcall(function()
        return obj.getContainer ~= nil or obj.getFullType ~= nil or obj.getName ~= nil
    end)
    return ok == true and result == true
end

local function WCCM_pushInventoryItem(out, seen, obj)
    if not obj then return end

    if WCCM_isInventoryItem(obj) then
        if not seen[obj] then
            seen[obj] = true
            table.insert(out, obj)
        end
        return
    end

    if type(obj) == "table" then
        if obj.items and type(obj.items) == "table" then
            for _, child in ipairs(obj.items) do
                WCCM_pushInventoryItem(out, seen, child)
            end
        elseif obj[1] then
            for _, child in ipairs(obj) do
                WCCM_pushInventoryItem(out, seen, child)
            end
        elseif obj.item then
            WCCM_pushInventoryItem(out, seen, obj.item)
        end
    end
end

local function WCCM_flattenInventorySelection(items)
    local out = {}
    local seen = {}
    if not items then return out end

    if type(items) == "table" then
        for _, obj in ipairs(items) do
            WCCM_pushInventoryItem(out, seen, obj)
        end
    else
        WCCM_pushInventoryItem(out, seen, items)
    end

    return out
end

local function WCCM_isEquippedBy(player, item)
    if not player or not item then return false end
    local primary = nil
    local secondary = nil
    pcall(function()
        if player.getPrimaryHandItem then primary = player:getPrimaryHandItem() end
        if player.getSecondaryHandItem then secondary = player:getSecondaryHandItem() end
    end)
    return item == primary or item == secondary
end

function WolfCompanion.giveInventoryItemsToFollower(playerIndex, items, member)
    local player = getSpecificPlayer(playerIndex)
    if not player or not member then return 0 end

    local giveItems = WCCM_flattenInventorySelection(items)
    if #giveItems <= 0 then return 0 end

    local memberInv = nil
    local okMemberInv = pcall(function()
        if member.getInventory then memberInv = member:getInventory() end
    end)
    if okMemberInv ~= true or not memberInv then return 0 end

    local moved = 0
    for _, item in ipairs(giveItems) do
        if item and WCCM_isEquippedBy(player, item) ~= true then
            local ok = pcall(function()
                local container = nil
                if item.getContainer then container = item:getContainer() end

                if container and container.Remove then
                    container:Remove(item)
                elseif player.getInventory and player:getInventory() and player:getInventory().Remove then
                    player:getInventory():Remove(item)
                end

                if memberInv.AddItem then
                    memberInv:AddItem(item)
                end
            end)

            if ok == true then moved = moved + 1 end
        end
    end

    if WolfCompanion.log then
        WolfCompanion.log("Gave " .. tostring(moved) .. " item(s) to " .. tostring(WolfCompanion.getFullName and WolfCompanion.getFullName(member) or "follower"))
    end

    return moved
end

function WolfCompanion.onFillInventoryObjectContextMenu(playerIndex, context, items)
    if not context or not items then return end

    local member = WolfCompanion.findNearbyInactiveMember and WolfCompanion.findNearbyInactiveMember(playerIndex) or nil
    if not member then return end

    local player = getSpecificPlayer(playerIndex)
    if not player then return end

    local giveItems = WCCM_flattenInventorySelection(items)
    if #giveItems <= 0 then return end

    local equippedBlocked = false
    for _, item in ipairs(giveItems) do
        if WCCM_isEquippedBy(player, item) == true then
            equippedBlocked = true
            break
        end
    end

    local name = WolfCompanion.getFullName and WolfCompanion.getFullName(member) or "Follower"
    local label = "Give "
    if #giveItems == 1 then
        label = label .. WCCM_itemName(giveItems[1]) .. " to " .. tostring(name)
    else
        label = label .. tostring(#giveItems) .. " items to " .. tostring(name)
    end

    local opt = context:addOption(label, { playerIndex = playerIndex, items = giveItems, member = member }, function(data)
        if data then
            WolfCompanion.giveInventoryItemsToFollower(data.playerIndex, data.items, data.member)
        end
    end)

    if opt and equippedBlocked == true then
        opt.notAvailable = true
        opt.toolTip = ISToolTip:new()
        opt.toolTip:initialise()
        opt.toolTip.description = "Unequip held items before handing them to a follower. This avoids cancelling weapon equip animations."
    end
end



-- HF72: the old integrated cleanup removed this function but left its event registration.
-- Build the submenu only while the sandbox selects Context Menu or Both.
local function WCCM_findSpouseForContext(playerIndex)
    local player = getSpecificPlayer and getSpecificPlayer(playerIndex or 0) or nil
    if not player then return nil, nil end
    if WolfBond and WolfBond.DirectControl and WolfBond.DirectControl.active == true then
        -- Direct control reverses the inactive/active bodies. The mirror handles
        -- Player Follow / Stay / Switch Back without requiring spouse proximity.
        local D = WolfBond.DirectControl
        return player, (D.originalPlayer or (TDDUPCompanionCore and TDDUPCompanionCore.state and TDDUPCompanionCore.state.npc) or D.bondedSpouse or player)
    end
    local member
    if WolfCompanion.findNearbyInactiveMember then
        local ok, result = pcall(WolfCompanion.findNearbyInactiveMember, playerIndex or 0)
        if ok then member = result end
    end
    if not member and TDDUPCompanionCore and TDDUPCompanionCore.state then
        member = TDDUPCompanionCore.state.npc
    end
    if not member and WolfCompanion.BringMeAlong
        and type(WolfCompanion.BringMeAlong.findKnownSpouse) == 'function' then
        local ok, result = pcall(WolfCompanion.BringMeAlong.findKnownSpouse, playerIndex or 0)
        if ok then member = result end
    end
    -- When the combat-core NPC pointer has not populated yet, resolve only
    -- the other adult in the established bond. Never expose child commands.
    if not member and WolfBond and WolfBond.BondIdentity and WolfBond.getCharacterKey then
        local bi = WolfBond.BondIdentity
        if type(bi.getActivePairRecord) == "function" and type(bi.findCharacterByKey) == "function" then
            local ok, result = pcall(function()
                local pair = bi.getActivePairRecord()
                if not pair then return nil end
                local key = tostring(WolfBond.getCharacterKey(player) or "")
                local other = nil
                if key == tostring(pair.spouseAKey or "") then other=pair.spouseBKey end
                if key == tostring(pair.spouseBKey or "") then other=pair.spouseAKey end
                return other and bi.findCharacterByKey(other) or nil
            end)
            if ok then member = result end
        end
    end
    if not member or member == player then return player, nil end
    local ok, nearby = pcall(function()
        if player:getVehicle() and player:getVehicle() == member:getVehicle() then return true end
        if not member:getCurrentSquare() or not player:getCurrentSquare() then return false end
        if math.floor(member:getZ()) ~= math.floor(player:getZ()) then return false end
        local dx,dy=player:getX()-member:getX(),player:getY()-member:getY()
        return dx*dx+dy*dy <= 25 -- only offer when physically near spouse
    end)
    if not ok or not nearby then return player, nil end
    return player, member
end

function WolfCompanion.onFillWorldObjectContextMenu(playerIndex, context, worldobjects, test)
    if test or not context then return end
    local player, member = WCCM_findSpouseForContext(playerIndex)
    if not player or not member then return end

    -- Appearance is always available directly on the world right-click menu.
    -- It must not depend on the optional spouse-command context-menu setting.
    if TDDUPAppearanceEditor and type(TDDUPAppearanceEditor.open) == "function" then
        context:addOption("Change Appearance", member, function(target)
            local ok, err = pcall(function() TDDUPAppearanceEditor.open(target) end)
            if not ok then print("[TDDUP Appearance] open failed: " .. tostring(err)) end
        end)
    end

    -- Keep the existing spouse command submenu governed by its own setting.
    if WCCM_contextCommandMenuEnabled() ~= true then return end
    if not ISContextMenu or type(ISContextMenu.getNew) ~= 'function' then return end
    local root = context:addOption('TDDUP Spouse', worldobjects, nil)
    if not root then return end
    local sub = ISContextMenu:getNew(context)
    if not sub then return end
    context:addSubMenu(root, sub)
    WCCM_addContextCommandMirror(sub, member, playerIndex or 0)
end

if Events and Events.OnFillWorldObjectContextMenu then
    Events.OnFillWorldObjectContextMenu.Add(WolfCompanion.onFillWorldObjectContextMenu)
end

if Events and Events.OnFillInventoryObjectContextMenu then
    Events.OnFillInventoryObjectContextMenu.Add(WolfCompanion.onFillInventoryObjectContextMenu)
end
