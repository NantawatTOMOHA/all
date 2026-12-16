-- TDDUP v1.1.1: restore the explicit world-context spouse recall surface.
-- This delegates to the existing BringMeAlong implementation; it does not add a
-- second movement owner or passive teleport/catch-up behavior.

WolfCompanion = WolfCompanion or {}

local function TDDUP_CallSpouse_player(playerNum)
    local p = nil
    if getSpecificPlayer then
        pcall(function() p = getSpecificPlayer(tonumber(playerNum) or 0) end)
    end
    if not p and getPlayer then pcall(function() p = getPlayer() end) end
    return p
end

local function TDDUP_CallSpouse_known(playerNum)
    local player = TDDUP_CallSpouse_player(playerNum)
    local spouse = nil

    pcall(function()
        if TDDUPCompanionCore and TDDUPCompanionCore.state then
            spouse = TDDUPCompanionCore.state.npc
        end
    end)
    if spouse and spouse ~= player then return spouse end

    local Bring = WolfCompanion and WolfCompanion.BringMeAlong or nil
    if Bring and type(Bring.findKnownSpouse) == "function" then
        local ok, found = pcall(Bring.findKnownSpouse, tonumber(playerNum) or 0)
        if ok and found and found ~= player then return found end
    end

    return nil
end

local function TDDUP_CallSpouse_issue(data)
    data = data or {}
    local playerNum = tonumber(data.playerNum or 0) or 0
    local Bring = WolfCompanion and WolfCompanion.BringMeAlong or nil
    if not Bring or type(Bring.perform) ~= "function" then return end
    local spouse = data.member or TDDUP_CallSpouse_known(playerNum)
    pcall(Bring.perform, playerNum, spouse)
end

local function TDDUP_CallSpouse_context(playerNum, context, worldobjects, test)
    if test then return end
    if not context or type(context.addOption) ~= "function" then return end

    local Bring = WolfCompanion and WolfCompanion.BringMeAlong or nil
    if not Bring or type(Bring.perform) ~= "function" then return end

    local spouse = TDDUP_CallSpouse_known(playerNum)
    if not spouse then return end

    context:addOption("Call Spouse To Me", {
        playerNum = tonumber(playerNum) or 0,
        member = spouse,
    }, TDDUP_CallSpouse_issue)
end

if Events and Events.OnFillWorldObjectContextMenu then
    Events.OnFillWorldObjectContextMenu.Add(TDDUP_CallSpouse_context)
end

print("[TDDUP CallSpouseContext] loaded v1.1.1 explicitManualRecall=true passiveCatchup=false")
