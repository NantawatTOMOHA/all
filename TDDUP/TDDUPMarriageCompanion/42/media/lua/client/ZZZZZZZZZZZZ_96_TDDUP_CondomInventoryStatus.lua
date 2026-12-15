pcall(require, "WolfBondPrivatePlatform/WBP_Protection")

local function safe(fn, fallback)
    local ok,a,b,c = pcall(fn)
    if ok then
        if a == nil then return fallback,b,c end
        return a,b,c
    end
    return fallback
end

local function player0()
    if getSpecificPlayer then
        return safe(function() return getSpecificPlayer(0) end, nil)
    end
    return getPlayer and safe(getPlayer, nil) or nil
end

local function spouse()
    local child = nil
    if TDDUPMorph and TDDUPMorph.GetLastActor then
        child = safe(function() return TDDUPMorph.GetLastActor() end, nil)
    end

    if WolfCompanion and type(WolfCompanion.members) == "table" then
        for i=1,#WolfCompanion.members do
            local actor = WolfCompanion.members[i]
            if actor and actor ~= child then
                local lp = actor.isLocalPlayer
                    and safe(function() return actor:isLocalPlayer() end, false)
                    or false
                if lp ~= true then return actor end
            end
        end
    end
    return nil
end

function TDDUP_CondomStatus()
    local P = WolfBondPrivatePlatform
        and WolfBondPrivatePlatform.Protection or nil

    if not P then
        print("[TDDUP Condom] STATUS protection module missing")
        return false
    end

    local a,b = player0(),spouse()
    local s = P.Status(a,b)

    print("[TDDUP Condom] STATUS"
        .. " version=" .. tostring(P.VERSION)
        .. " playerCount=" .. tostring(s.primaryCount)
        .. " spouseCount=" .. tostring(s.partnerCount)
        .. " legacyPlayerReady=" .. tostring(s.primaryLegacyReady)
        .. " legacySpouseReady=" .. tostring(s.partnerLegacyReady)
        .. " oralConsumes=false"
        .. " onePerEligibleScene=true"
        .. " partnerInventoryFallback=true"
        .. " sceneTokenDedup=true")

    return s
end

function TDDUP_GiveCondoms(count)
    count = math.max(1, math.min(
        20, math.floor(tonumber(count) or 3)))

    local actor = player0()
    local inv = actor and actor.getInventory
        and safe(function() return actor:getInventory() end, nil)
        or nil

    if not inv or not inv.AddItem then
        return false,"inventory_missing"
    end

    for i=1,count do
        safe(function()
            inv:AddItem("WolfBondPrivatePlatform.Condom")
            return true
        end, false)
    end

    print("[TDDUP Condom] debug added count=" .. tostring(count))
    return TDDUP_CondomStatus()
end

print("[TDDUP Condom] helper loaded HF67G3J"
    .. " physical=true"
    .. " automaticUse=true"
    .. " oralConsumes=false")
