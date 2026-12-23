-- Standalone world-click interface. Does not splice into existing TDDUP wheels.
require "TDDUPCompat/00_Core"
require "TDDUPCompat/15_HandEquipment"
require "TDDUPCompat/10_Greetings"
require "TDDUPCompat/20_NativeActions"
require "TDDUPCompat/30_AffectionWheel"
require "TDDUPCompat/75_StationaryHands"
require "TDDUPCompat/40_PersonalCare"
require "TDDUPCompat/45_CareNavigation"
require "TDDUPCompat/48_HygieneSim"
require "TDDUPCompat/50_AutoCare"
require "TDDUPCompat/55_CareCycle"
require "TDDUPCompat/60_CoolSitStay"
require "TDDUPCompat/70_Bedtime"
require "TDDUPCompat/80_FamilyLeisure"
local C = TDDUPCompat
C.__P7LoadedModules = C.__P7LoadedModules or {}
if C.__P7LoadedModules["90_Menu"] then return end
C.__P7LoadedModules["90_Menu"] = true

-- Single manual shortcuts shared by the main context submenu and command wheel.
-- The original Nature's Call action owns toileting and a validated native
-- completion queues the original flush action (no invented flush animation).
function C.requestBathroom(player,spouse)
    player=player or C.getControl()
    spouse=spouse or (player and C.getPartner(player))
    if not player or not spouse or C.getPartner(player)~=spouse then return false,"Bonded spouse unavailable" end
    if not C.isSP() or not C.isLiveSpouse(spouse) then return false,"Spouse must be present and not directly controlled" end
    if not C.hasMod("NC_NaturesCall") or not NaturesCall or not NaturesCall.State then
        return false,"Nature's Call is required to use a bathroom"
    end
    if not C.stationaryMode(spouse) then
        return false,"Order spouse Stay Here first, then Use Bathroom"
    end
    local read=NaturesCall.State.getDetailedSnapshot
    if type(read)~="function" then return false,"Nature's Call needs data unavailable" end
    local ok,snap=pcall(read,spouse)
    if not ok or type(snap)~="table" or snap.reliefExempt then return false,"Bathroom need unavailable" end
    local bladder=tonumber(snap.bladderFill) or 0
    local bowel=tonumber(snap.bowelFill) or 0
    if bladder<=0 and bowel<=0 then return false,"Spouse does not need the bathroom" end
    local kind=(bowel>=bladder) and "feces" or "urine"
    if not C.nativeToilet then return false,"Nature's Call bridge unavailable" end
    return C.nativeToilet(kind,player,spouse,false)
end
function C.requestRest(player,spouse)
    player=player or C.getControl()
    spouse=spouse or (player and C.getPartner(player))
    if not player or not spouse or C.getPartner(player)~=spouse then return false,"Bonded spouse unavailable" end
    if not C.isSP() or not C.isLiveSpouse(spouse) then return false,"Spouse must be present and not directly controlled" end
    if not C.hasMod("CoolSit") or not C.hasMod("TTRPPosesB42") then
        return false,"CoolSit and TTRP Poses are required for nearby resting"
    end
    if not C.AmbientRest or type(C.AmbientRest.begin)~="function" then return false,"Rest bridge unavailable" end
    if C.AmbientRest.active and C.AmbientRest.active.spouse==spouse then
        return false,"Spouse is already resting"
    end
    if not C.stationaryMode(spouse) then
        -- Rest is explicitly a Stay activity. Do not silently change follow/guard
        -- and risk overwriting a different owner's movement intent.
        return false,"Order spouse Stay Here first, then Rest Nearby"
    end
    return C.AmbientRest.begin(player,spouse)
end

local function result(p,fn,...)
    local ok,succ,reason=pcall(fn,...)
    if not ok then C.warn("action exception: "..tostring(succ));C.msg(p,"Action error; see console")
    elseif not succ then C.warn("menu action rejected: "..tostring(reason)); C.msg(p,reason or "Interaction could not start") end
end
local function onNative(_w,p,b,fn,kind)
    if kind then result(p,fn,kind,p,b) else result(p,fn,p,b) end
end
local function onStop(_w)
    C.stop("Interaction stopped",true)
end
local function addMenu(playerNum,context,worldobjects,test)
    if test or not C.isSP() or not context then return end
    -- Only single local control body is supported. Swapping spouses is fine;
    -- compare against the control body *at the time of the right click*.
    local p=getSpecificPlayer(playerNum)
    if not p or p ~= C.getControl() then return end
    local b=C.getPartner(p)
    if not b then return end
    local dx,dy=p:getX()-b:getX(),p:getY()-b:getY()
    if dx*dx+dy*dy>9 then return end
    -- Appearance editor is a direct spouse action, independent of the optional
    -- compatibility submenu setting. BridgeAppearance edits Bridge.body, so
    -- only expose it when Stay With Me is controlling this exact spouse.
    local bridge=rawget(_G,"Bridge")
    local appearance=rawget(_G,"BridgeAppearance")
    if bridge ~= nil and bridge.body == b and appearance ~= nil
        and type(appearance.open) == "function" then
        context:addOption("Change Appearance",worldobjects,function()
            local ok,window=pcall(appearance.open,"body")
            if not ok or window == nil then
                C.msg(p,"Could not open spouse appearance editor; check Stay With Me / Bridge")
                C.warn("spouse appearance editor open failed: "..tostring(window))
            end
        end)
    end
    if not (C.showCompatibilityContextMenu and C.showCompatibilityContextMenu()) then return end
    -- Remove duplicate third-party PlayerGreetings spouse context entry only.
    -- The original PG code has already registered its menu callback; keep all
    -- other players' interactions intact. Never modify PG.MENU globally.
    if C.hasMod("PlayerGreetings") then
        local spouseName=C.call(b,"getDisplayName")
        local duplicate=spouseName and ("Interact with "..tostring(spouseName)) or nil
        if duplicate and type(context.removeOptionByName)=="function" then
            pcall(function() context:removeOptionByName(duplicate) end)
        elseif duplicate and type(context.options)=="table" then
            for i=#context.options,1,-1 do
                if context.options[i] and context.options[i].name==duplicate then
                    table.remove(context.options,i)
                end
            end
        end
    end
    local root=context:addOption("TDDUP: Spouse mod interactions",worldobjects,nil)
    local menu=ISContextMenu:getNew(context)
    context:addSubMenu(root,menu)
    if C.active then
        menu:addOption("Stop current interaction",worldobjects,onStop)
    end
    if C.hasMod("LifestyleHobbies") and C.FamilyLeisure then
        local opt=menu:addOption("Lifestyle: family leisure",worldobjects,nil)
        local ls=ISContextMenu:getNew(menu);menu:addSubMenu(opt,ls)
        ls:addOption("Play with carried plush toy",worldobjects,function(_,actor,spouse)
            local ok,why=C.FamilyLeisure.start(actor,spouse,"toy",false)
            if not ok then C.msg(actor,why) end
        end,p,b)
        ls:addOption("Dance a little (stationary)",worldobjects,function(_,actor,spouse)
            local ok,why=C.FamilyLeisure.start(actor,spouse,"dance",false)
            if not ok then C.msg(actor,why) end
        end,p,b)
        ls:addOption(C.Config.LifestyleFamilyAutoSpouse and "Disable spouse autonomous hobbies" or "Enable spouse autonomous hobbies",worldobjects,function()
            C.Config.LifestyleFamilyAutoSpouse=not C.Config.LifestyleFamilyAutoSpouse
            C.trace("Spouse autonomous hobbies "..(C.Config.LifestyleFamilyAutoSpouse and "enabled" or "disabled"))
        end)
        if C.FamilyLeisure.active and C.FamilyLeisure.active.actor==b then
            ls:addOption("Stop spouse's current hobby",worldobjects,function() C.FamilyLeisure.stop("manual stop") end)
        end
    end
    if C.hasMod("LifestyleHobbies") then
        local opt=menu:addOption("Lifestyle: spouse activities",worldobjects,nil)
        local sub=ISContextMenu:getNew(menu);menu:addSubMenu(opt,sub)
        sub:addOption("Yoga (spouse standing)",worldobjects,onNative,p,b,C.nativeYoga)
        sub:addOption("Meditate (spouse sitting on ground)",worldobjects,onNative,p,b,C.nativeMeditation)
    end
    if C.hasMod("NC_NaturesCall") then
        local opt=menu:addOption("Nature's Call: outdoor relief",worldobjects,nil)
        local sub=ISContextMenu:getNew(menu);menu:addSubMenu(opt,sub)
        sub:addOption("Urinate on ground (if needed)",worldobjects,onNative,p,b,C.nativeRelief,"urine")
        sub:addOption("Defecate on ground (if needed)",worldobjects,onNative,p,b,C.nativeRelief,"feces")
    end
    local careOpt=menu:addOption("Spouse personal care (nearby fixtures)",worldobjects,nil)
    local care=ISContextMenu:getNew(menu); menu:addSubMenu(careOpt,care)
    if C.hasMod("NC_NaturesCall") then
        care:addOption("Use nearby toilet: urinate",worldobjects,onNative,p,b,C.nativeToilet,"urine")
        care:addOption("Use nearby toilet: defecate",worldobjects,onNative,p,b,C.nativeToilet,"feces")
    end
    if C.hasMod("LifestyleHobbies") then
        care:addOption("Brush teeth at nearby sink",worldobjects,onNative,p,b,C.nativeBrushTeeth)
    end
    if C.CareCycle and C.CareCycle.requestHouseholdWash then
        care:addOption("Wash at water source (TDDUP Household)",worldobjects,function(_,actor,partner)
            local ok,why=C.CareCycle.requestHouseholdWash(actor,partner)
            if not ok then C.warn("manual wash refused: "..tostring(why));C.msg(actor,why or "Wash failed") end
        end,p,b)
    end
    if C.hasMod("TakeABathAndShowerNew") then
        care:addOption("Shower (TABAS light, wash & dry)",worldobjects,function(_,actor,spouse)
            local ok,why=C.simBath(actor,spouse,'shower',false)
            if not ok then C.msg(actor,why or 'Could not shower') end
        end,p,b)
        care:addOption("Bath (TABAS light, wash & dry)",worldobjects,function(_,actor,spouse)
            local ok,why=C.simBath(actor,spouse,'bath',false)
            if not ok then C.msg(actor,why or 'Could not bathe') end
        end,p,b)
    end
    if C.hasMod("CoolSit") and C.hasMod("TTRPPosesB42") then
        local restOpt=menu:addOption("Spouse Stay resting",worldobjects,nil)
        local rest=ISContextMenu:getNew(menu);menu:addSubMenu(restOpt,rest)
        if C.AmbientRest.active then
            rest:addOption("Stop spouse resting",worldobjects,function()
                C.AmbientRest.stop("manually stopped")
            end)
        else
            rest:addOption("Find a nearby spot and rest now",worldobjects,function(_,actor,partner)
                local ok,why=C.AmbientRest.begin(actor,partner)
                if not ok then C.warn("CoolSit manual attempt refused: "..tostring(why)); C.msg(actor,why or "Could not find rest spot") end
            end,p,b)
        end
        rest:addOption(C.Config.AutoCoolSitStay and "Disable auto-rest on Stay" or "Enable auto-rest on Stay",worldobjects,function()
            C.Config.AutoCoolSitStay=not C.Config.AutoCoolSitStay
            if not C.Config.AutoCoolSitStay and C.AmbientRest.active then C.AmbientRest.stop("auto-rest disabled") end
            C.AmbientRest._lastSpouse=nil
            C.AmbientRest._retryAfter=0
            C.trace("Automatic spouse Stay resting "..(C.Config.AutoCoolSitStay and "enabled" or "disabled"))
        end)
    end
end
Events.OnFillWorldObjectContextMenu.Add(function(playerNum,context,worldobjects,test)
    local ok,err=pcall(addMenu,playerNum,context,worldobjects,test)
    if not ok then C.warn("menu error: "..tostring(err)) end
end)
