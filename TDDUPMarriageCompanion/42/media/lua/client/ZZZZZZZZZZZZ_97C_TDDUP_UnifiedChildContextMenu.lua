-- HF67G3L.3 Unified Child Context Menu
--
-- One player-facing world-context root for the live child.
-- Existing modules remain mechanics owners:
--   M5.2 ChildLocomotion -> Follow / Stay
--   ChildHouseholdNeeds -> inventory / clothing / Relax / activities / needs
--   ChildSafety -> zombie-evasion status only
--   ChildRetention -> persistence status only
--   GrowthMorph -> size/status only
--
-- Legacy diagnostic menus remain hidden by their own context-surface policy.
-- This file does not unregister Dev Tools or inventory-item context actions.

TDDUPUnifiedChildMenu = TDDUPUnifiedChildMenu or {}
local U = TDDUPUnifiedChildMenu

U.VERSION = "0.2-hf67g3l4-identity-integrated"
U.MAX_DISTANCE = 4.5

local function safe(label, fn, fallback)
    local ok,a,b,c = pcall(fn)
    if ok then
        if a == nil then return fallback,b,c end
        return a,b,c
    end
    print("[TDDUP ChildMenu] " .. tostring(label)
        .. " failed: " .. tostring(a))
    return fallback
end

local function num(value, fallback)
    if value == nil then return fallback end
    if type(value) == "number" then return value end
    local okText,text = pcall(tostring,value)
    if not okText or text == nil then return fallback end
    local okNum,n = pcall(tonumber,text)
    if okNum and n ~= nil then return n end
    return fallback
end

local function md(actor)
    if not actor or not actor.getModData then return nil end
    return safe("getModData", function() return actor:getModData() end, nil)
end

local function isChild(actor)
    local m = md(actor)
    if not m then return false end
    return m.WolfBondFamilyRole == "child"
        or m.familyRole == "child"
        or m.WolfBondChildActor == true
        or m.WolfBondDescendant == true
        or m.WolfBondP35JPartyStyleChild == true
        or m.WolfBondChildID ~= nil
        or m.WolfBondChildId ~= nil
        or m.TDDUPHF67GAutoChild == true
end

local function resolveChild()
    if TDDUPChildLocomotion
        and type(TDDUPChildLocomotion.ResolveChild) == "function" then
        local child = select(1,
            safe("ChildLocomotion.ResolveChild",
                function()
                    return TDDUPChildLocomotion.ResolveChild()
                end,nil))
        if child and isChild(child) then return child end
    end

    if TDDUPMorph and type(TDDUPMorph.GetLastActor) == "function" then
        local child = safe("TDDUPMorph.GetLastActor",
            function() return TDDUPMorph.GetLastActor() end,nil)
        if child and isChild(child) then return child end
    end

    if TDDUPChildRetention and TDDUPChildRetention._lastActor
        and isChild(TDDUPChildRetention._lastActor) then
        return TDDUPChildRetention._lastActor
    end

    return nil
end

local function displayName(actor)
    if not actor then return "Child" end
    if actor.getDescriptor then
        local d = safe("getDescriptor",
            function() return actor:getDescriptor() end,nil)
        if d then
            local f = d.getForename
                and safe("getForename",
                    function() return d:getForename() end,"")
                or ""
            local s = d.getSurname
                and safe("getSurname",
                    function() return d:getSurname() end,"")
                or ""
            f=tostring(f or "")
            s=tostring(s or "")
            if f ~= "" or s ~= "" then
                return f .. ((f ~= "" and s ~= "") and " " or "") .. s
            end
        end
    end
    return "Child"
end

local function distance(a,b)
    if not a or not b then return 999999 end
    local ax=num(a.getX and safe("aX",function() return a:getX() end,nil) or nil,nil)
    local ay=num(a.getY and safe("aY",function() return a:getY() end,nil) or nil,nil)
    local bx=num(b.getX and safe("bX",function() return b:getX() end,nil) or nil,nil)
    local by=num(b.getY and safe("bY",function() return b:getY() end,nil) or nil,nil)
    local az=num(a.getZ and safe("aZ",function() return a:getZ() end,0) or 0,0)
    local bz=num(b.getZ and safe("bZ",function() return b:getZ() end,0) or 0,0)
    if not ax or not ay or not bx or not by then return 999999 end
    if math.floor(az) ~= math.floor(bz) then return 999999 end
    local dx,dy=ax-bx,ay-by
    return math.sqrt(dx*dx+dy*dy)
end

local function halo(player,text)
    if player and HaloTextHelper and HaloTextHelper.addText then
        safe("HaloTextHelper.addText",function()
            HaloTextHelper.addText(player,tostring(text))
            return true
        end,false)
    end
end

local function followMode(child)
    local m=md(child) or {}
    return tostring(m.TDDUPHF67G3FollowMode or "spouse")
end

local function callGlobal(name,...)
    local fn=rawget(_G,name)
    if type(fn)~="function" then
        return false,"missing:"..tostring(name)
    end
    local args={...}
    return safe(name,function()
        return fn(unpack(args))
    end,false)
end

local function addSub(parent,option)
    if not ISContextMenu or not ISContextMenu.getNew then return nil end
    local sub=ISContextMenu:getNew(parent)
    parent:addSubMenu(option,sub)
    return sub
end

local function addCommands(menu,player,child)
    local opt=menu:addOption("Commands",nil,nil)
    local sub=addSub(menu,opt)
    if not sub then return end

    local mode=followMode(child)
    if mode=="stay" then
        sub:addOption("Follow Spouse",nil,function()
            local ok,why=callGlobal("TDDUP_ChildPathing_Follow")
            halo(player,ok~=false
                and (displayName(child).." will stay close to spouse.")
                or ("Could not start Follow: "..tostring(why)))
        end)
    else
        sub:addOption("Stay Here",nil,function()
            local ok,why=callGlobal("TDDUP_ChildPathing_Stay")
            halo(player,ok~=false
                and (displayName(child).." will stay here.")
                or ("Could not set Stay: "..tostring(why)))
        end)
    end

    sub:addOption("Come to Spouse",nil,function()
        -- M5 Follow is the authoritative "come" pathing mechanism.
        local ok,why=callGlobal("TDDUP_ChildPathing_Follow")
        halo(player,ok~=false
            and (displayName(child).." is coming to spouse.")
            or ("Could not call child: "..tostring(why)))
    end)
end

local function addCare(menu,playerNum,player,child)
    local opt=menu:addOption("Care & Inventory",nil,nil)
    local sub=addSub(menu,opt)
    if not sub then return end

    sub:addOption("Open Inventory",nil,function()
        local ok,why=callGlobal("TDDUP_ChildInventory_Open")
        if ok==false then halo(player,"Child inventory unavailable: "..tostring(why)) end
    end)

    sub:addOption("Dress From Inventory",nil,function()
        local ok,why=callGlobal("TDDUP_ChildDressFromInventory")
        if ok==false then halo(player,"Could not dress child: "..tostring(why)) end
    end)

    sub:addOption("Needs / Carry Status",nil,function()
        callGlobal("TDDUP_ChildNeeds_Status")
        halo(player,"Child needs/carry status printed to console.")
    end)
end

local function addIdentity(menu,player)
    menu:addOption("Identity & Nicknames...",nil,function()
        local ok,why=callGlobal("TDDUP_ChildIdentity_OpenEditor")
        if ok==false then halo(player,"Child identity editor unavailable: "..tostring(why)) end
    end)
end

local function addActivities(menu,player,child)
    local opt=menu:addOption("Activities",nil,nil)
    local sub=addSub(menu,opt)
    if not sub then return end

    local entries={
        {"Eat Carried Food","eat"},
        {"Drink Water","drink"},
        {"Wash Self","wash"},
        {"Wash Clothing","wash_clothes"},
        {"Read","read"},
        {"Watch TV","tv"},
        {"Listen to Radio","radio"},
        {"Quiet Rest","rest"},
        {"Draw","draw"},
        {"Simple Chores","chores"},
        {"Sort Supplies","sort"},
    }

    for _,entry in ipairs(entries) do
        local label,kind=entry[1],entry[2]
        sub:addOption(label,nil,function()
            local ok,why=callGlobal("TDDUP_ChildActivity",kind)
            if ok==false then
                halo(player,"Could not start "..label..": "..tostring(why))
            end
        end)
    end
end

local function addRelax(menu,player)
    local enabled = TDDUPChildHousehold
        and TDDUPChildHousehold.state
        and TDDUPChildHousehold.state.relaxEnabled == true

    menu:addOption(enabled and "Relax: Turn Off" or "Relax: Turn On",
        nil,function()
            if enabled then
                callGlobal("TDDUP_ChildRelax_Off")
                halo(player,"Child Relax turned off.")
            else
                callGlobal("TDDUP_ChildRelax_On")
                halo(player,"Child Relax turned on.")
            end
        end)
end

local function addStatus(menu,player)
    local opt=menu:addOption("Status & Safety",nil,nil)
    local sub=addSub(menu,opt)
    if not sub then return end

    sub:addOption("Movement Status",nil,function()
        callGlobal("TDDUP_ChildPathing_Status")
        halo(player,"Child movement status printed to console.")
    end)

    sub:addOption("Zombie Safety Status",nil,function()
        callGlobal("TDDUP_ChildSafety_Status")
        halo(player,"Child safety status printed to console.")
    end)

    sub:addOption("Retention / Save Status",nil,function()
        callGlobal("TDDUP_ChildRetention_Status")
        halo(player,"Child retention status printed to console.")
    end)

    sub:addOption("Reapply Child Size",nil,function()
        local ok,why=callGlobal("TDDUP_HF67G3_ChildScale")
        halo(player,ok~=false
            and "Child size reapplied."
            or ("Child size could not be reapplied: "..tostring(why)))
    end)
end

function U.OnWorldContext(playerNum,context,worldObjects,test)
    if test or not context or not context.addOption then return end

    local child=resolveChild()
    if not child then return end

    local player=getSpecificPlayer
        and safe("getSpecificPlayer",
            function() return getSpecificPlayer(playerNum or 0) end,nil)
        or nil
    if not player then return end

    if distance(player,child) > U.MAX_DISTANCE then return end

    local root=context:addOption(
        "Child — "..displayName(child),nil,nil)
    local sub=addSub(context,root)
    if not sub then return end

    addCommands(sub,player,child)
    addCare(sub,playerNum,player,child)
    addIdentity(sub,player)
    addActivities(sub,player,child)
    addRelax(sub,player)
    addStatus(sub,player)
end

function TDDUP_ChildMenu_Status()
    local child=resolveChild()
    local player=getSpecificPlayer
        and safe("getSpecificPlayer",
            function() return getSpecificPlayer(0) end,nil)
        or nil

    print("[TDDUP ChildMenu] STATUS"
        .." version="..U.VERSION
        .." child="..tostring(child)
        .." name="..tostring(child and displayName(child) or "nil")
        .." distance="..tostring(child and player and distance(player,child) or "nil")
        .." maxDistance="..tostring(U.MAX_DISTANCE)
        .." root=single"
        .." legacyHouseholdRoot=false"
        .." legacyScaleFollowRoot=false")

    return child
end

if Events and Events.OnFillWorldObjectContextMenu then
    Events.OnFillWorldObjectContextMenu.Add(U.OnWorldContext)
end

print("[TDDUP ChildMenu] loaded "..U.VERSION
    .." singleRoot=true"
    .." commands=true"
    .." careInventory=true"
    .." activities=true"
    .." relax=true"
    .." statusSafety=true"
    .." mechanicsDuplicated=false")
