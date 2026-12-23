require "WolfBondAffectionBridge/WBA_Core"

local WBA = WolfBondAffectionBridge

local function getPlayerSafe(index)
    return (getSpecificPlayer and getSpecificPlayer(index or 0)) or (getPlayer and getPlayer()) or nil
end

local function addSubMenu(context, label)
    local option = context:addOption(label, nil, nil)
    local submenu = ISContextMenu and ISContextMenu:getNew(context) or nil
    if submenu and context.addSubMenu then
        context:addSubMenu(option, submenu)
        return submenu
    end
    return context
end

local function addOption(menu, label, fn)
    if menu and menu.addOption then
        menu:addOption(label, nil, fn)
    end
end

local function onFillWorldObjectContextMenu(playerIndex, context, worldobjects, test)
    if test or not WBA.Config.ContextMenuEnabled then return end
    local player = getPlayerSafe(playerIndex)
    if not player or WBA.IsChildOrDescendant(player) then return end

    local partner = WBA.FindSpouse(player, WBA.Config.ScanRange or 3.2)
    if not partner then return end

    local name = WBA.Name(partner)
    local sub = addSubMenu(context, "WolfBond Affection: " .. name)

    local stage = WBA.GetRelationshipStage(player, partner)
    if WBA.RelationshipStageRank(stage) >= WBA.RelationshipStageRank("romantic_interest") then
        addOption(sub, "Kiss Cheek", function()
            WBA.DoAffection(player, partner, "cheek_kiss")
        end)
        addOption(sub, "Hold Hands", function()
            WBA.DoAffection(player, partner, "hold_hands")
        end)
    end

    if WBA.RelationshipStageRank(stage) >= WBA.RelationshipStageRank("friend") then
        addOption(sub, "Comfort Hug", function()
            WBA.DoAffection(player, partner, "comfort_hug")
        end)
    end

    addOption(sub, "Reassure", function()
        WBA.DoAffection(player, partner, "reassure")
    end)

    if WBA.Config.Debug == true then
        addOption(sub, "Print Affection Status", function()
            local pr = player:getModData().WolfBondAffectionBridge
            local tr = partner:getModData().WolfBondAffectionBridge
            print("[WolfBondAffection] player desireBoost=" .. tostring(pr and pr.desireBoost) .. " until=" .. tostring(pr and pr.desireBoostUntilHour))
            print("[WolfBondAffection] partner desireBoost=" .. tostring(tr and tr.desireBoost) .. " until=" .. tostring(tr and tr.desireBoostUntilHour))
        end)
    end
end

if Events and Events.OnFillWorldObjectContextMenu then
    Events.OnFillWorldObjectContextMenu.Add(onFillWorldObjectContextMenu)
end

print("[WolfBondAffection] context menu loaded v0.4-hf54 stage-aware")
