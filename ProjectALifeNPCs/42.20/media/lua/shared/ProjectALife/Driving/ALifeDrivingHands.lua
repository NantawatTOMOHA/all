require "ProjectALife/Driving/ALifeCarWindowPose"
ProjectALife=ProjectALife or {}
local H={entries=setmetatable({},{__mode="k"}),aiming=setmetatable({},{__mode="k"}),hooks={}}
ProjectALife.DrivingHands=H

local function matches(npc,entry)
    local data=npc:getModData()
    return data.ProjectALifeUID==entry.uid and data.ProjectALifeGeneration==entry.generation
end

local function change(npc,primary,secondary)
    if npc:getPrimaryHandItem()==primary and npc:getSecondaryHandItem()==secondary then return end
    local function apply()
        local changed=false
        if npc:getPrimaryHandItem()~=primary then npc:setPrimaryHandItem(primary) changed=true end
        if npc:getSecondaryHandItem()~=secondary then npc:setSecondaryHandItem(secondary) changed=true end
        if changed and type(npc.resetModelNextFrame)=="function" then npc:resetModelNextFrame() end
    end
    local shield=ProjectALife.EquipEventShield
    if shield and shield.withCleanup then shield.withCleanup(npc,apply) else apply() end
end

function H.stow(npc)
    if not npc or type(npc.getPrimaryHandItem)~="function" or type(npc.getSecondaryHandItem)~="function"
            or npc:isDead() or type(instanceof)=="function" and instanceof(npc,"IsoPlayer") then return false end
    local data=npc:getModData()
    if not data.ProjectALifeUID or data.ProjectALifeGeneration==nil then return false end
    local entry=H.entries[npc]
    if entry and not matches(npc,entry) then
        if ProjectALife.CarWindowPose then ProjectALife.CarWindowPose.clear(npc) end
        H.entries[npc],H.aiming[npc]=nil,nil
        H.aimVariable(npc,"")
        entry=nil
    end
    if not entry then
        local primary,secondary=npc:getPrimaryHandItem(),npc:getSecondaryHandItem()
        local traversal=ProjectALife.TraversalHands
        local held=traversal and traversal.entries and traversal.entries[npc]
        if held and held.held and matches(npc,held) then
            primary=primary or held.primary
            secondary=secondary or held.secondary
        end
        entry={uid=data.ProjectALifeUID,generation=data.ProjectALifeGeneration,primary=primary,secondary=secondary}
        H.entries[npc]=entry
    end
    if H.aiming[npc]==nil then change(npc,nil,nil) end
    return true
end

function H.aimVariable(npc,kind)
    if npc and type(npc.setVariable)=="function" then npc:setVariable("ALifeDrivingAim",kind or "") end
end

function H.aim(npc,item,kind)
    if not npc or item==nil or type(npc.getPrimaryHandItem)~="function" or npc:isDead() then return false end
    local data=npc:getModData()
    if not data.ProjectALifeUID or data.ProjectALifeGeneration==nil then return false end
    local window=ProjectALife.CarWindowPose
    if window and not window.allowed(npc) then return false end
    if H.entries[npc]==nil or not matches(npc,H.entries[npc]) then H.stow(npc) end
    H.aiming[npc]=kind
    if npc:getPrimaryHandItem()~=item then change(npc,item,nil) end
    H.aimVariable(npc,kind)
    if window then window.aim(npc,item,kind) end
    return true
end

function H.relaxNow(npc)
    if not npc or H.aiming[npc]==nil then return false end
    local entry=H.entries[npc]
    if not entry or not matches(npc,entry) then
        H.entries[npc],H.aiming[npc]=nil,nil
        return false
    end
    H.aiming[npc]=nil
    H.aimVariable(npc,"")
    if type(npc.getPrimaryHandItem)=="function" and not npc:isDead() and H.entries[npc] then change(npc,nil,nil) end
    return true
end

function H.relax(npc)
    if not npc or H.aiming[npc]==nil then return false end
    local window=ProjectALife.CarWindowPose
    if window and window.relax(npc) then return true end
    if window then window.clear(npc) end
    return H.relaxNow(npc)
end

function H.finishWindow(npc,state)
    local entry=H.entries[npc]
    if entry and entry.uid==state.uid and entry.generation==state.generation then H.relaxNow(npc) end
end

function H.restore(npc)
    local presentation=ProjectALife.CarFirePresentation
    if presentation then presentation.release(npc) end
    if ProjectALife.CarWindowPose then ProjectALife.CarWindowPose.clear(npc) end
    if H.aiming[npc]~=nil then H.relaxNow(npc) end
    local entry=H.entries[npc]
    if not entry then return end
    if H.aiming[npc]~=nil then H.aiming[npc]=nil H.aimVariable(npc,"") end
    H.entries[npc]=nil
    if not matches(npc,entry) or npc:isDead() then return end
    local inventory=npc:getInventory()
    if not inventory then return end
    local primary,secondary=npc:getPrimaryHandItem(),npc:getSecondaryHandItem()
    local function present(item) return item and inventory:contains(item) end
    if not primary and present(entry.primary) then primary=entry.primary end
    if not secondary and present(entry.secondary) and (entry.secondary~=entry.primary or primary==entry.primary) then
        secondary=entry.secondary
    end
    change(npc,primary,secondary)
end

function H.seated(npc)
    local D,P,S=ProjectALife.DrivingDemo,ProjectALife.DrivingProtection,ProjectALife.DrivingSeats
    local member=D and D.member(npc) or S and S.record(npc)
    return member and P and P.seated(member) or false
end

function H.block(npc)
    return H.seated(npc) and H.stow(npc)
end

function H.install()
    local function wrap(target,name,key)
        if not target or type(target[name])~="function" or H.hooks[key] then return end
        local original=target[name]
        H.hooks[key]=original
        target[name]=function(npc,...)
            if H.block(npc) then return true end
            return original(npc,...)
        end
    end
    for _,name in ipairs({"presentWeapon","repairGrip","holdProp","presentIdleProp"}) do
        wrap(ProjectALife.Animations,name,name)
    end
    wrap(ProjectALife.TraversalHands,"prepare","traversal")
    local animations=ProjectALife.Animations
    for _,name in ipairs({"apply","applyRemote"}) do
        local key="seated:"..name
        if animations and type(animations[name])=="function" and not H.hooks[key] then
            local original=animations[name]
            H.hooks[key]=original
            animations[name]=function(npc,...)
                if H.seated(npc) then return true end
                return original(npc,...)
            end
        end
    end
end

return H
