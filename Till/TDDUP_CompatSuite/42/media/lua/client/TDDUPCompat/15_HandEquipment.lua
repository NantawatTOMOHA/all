-- P16.2: temporary, all-or-nothing hand-equipment transaction for stationary paired scenes.
-- BareHands is a Build 42 pseudo-equipment placeholder, not an InventoryItem.
-- Treat that slot as empty for clearing, checking, and subsequent restoration.
-- Uses the same Instant IsoPlayer hand-item setters as TDDUP; no timed-action queue
-- is cleared, and no held item is removed from inventory, dropped or duplicated.
require "TDDUPCompat/00_Core"
local C=TDDUPCompat
C.__P7LoadedModules=C.__P7LoadedModules or {}
if C.__P7LoadedModules["15_HandEquipment"] then return end
C.__P7LoadedModules["15_HandEquipment"]=true
local G={}
C.Gear=G
local function call(p,name,...)
    return C.call(p,name,...)
end
-- Build 42 can expose Base.BareHands through getPrimaryHandItem()/
-- getSecondaryHandItem(). It has no inventory container by design and must
-- NEVER be validated or restored like a real equipped weapon.
local function isBareHands(it)
    if not it then return false end
    local name=call(it,"getFullType") or call(it,"getType")
    return name=="Base.BareHands" or name=="BareHands"
end
local function physicalItem(it)
    return (it and not isBareHands(it)) and it or nil
end
local function inInventory(p,item)
    if item==nil then return true end
    local inv=call(p,"getInventory")
    if not inv then return false end
    if item.getContainer then
        local ok,container=pcall(item.getContainer,item)
        if ok and container==inv then return true end
    end
    if inv.contains then
        local ok,has=pcall(inv.contains,inv,item)
        if ok and has==true then return true end
    end
    return false
end
local function itemLabel(it)
    if not it then return "empty" end
    return tostring(call(it,"getFullType") or call(it,"getType") or "held item")
end
local function snapshot(p)
    return {p=p,primary=physicalItem(call(p,"getPrimaryHandItem")),secondary=physicalItem(call(p,"getSecondaryHandItem"))}
end
local function maybeProtected(it)
    local W=WolfBondAffectionBridge
    if not it or not W or type(W.IsBabyItem)~="function" then return false end
    local ok,value=pcall(W.IsBabyItem,it)
    return ok and value==true
end
local function restoreOne(h)
    local p=h and h.p
    if not p or call(p,"isDead")==true then return end
    local prim,sec=h.primary,h.secondary
    local curPrim=physicalItem(call(p,"getPrimaryHandItem"))
    local curSec=physicalItem(call(p,"getSecondaryHandItem"))
    if prim and prim==sec then
        -- The original was two-handed: never create a half-equip or overwrite a
        -- newer player choice. Re-equip both only if BOTH hands are still free.
        if curPrim==nil and curSec==nil and inInventory(p,prim) then
            pcall(function() p:setPrimaryHandItem(prim);p:setSecondaryHandItem(sec) end)
        end
    else
        if prim and curPrim==nil and inInventory(p,prim) then
            pcall(function() p:setPrimaryHandItem(prim) end)
        end
        if sec and curSec==nil and inInventory(p,sec) then
            pcall(function() p:setSecondaryHandItem(sec) end)
        end
    end
    pcall(function() if p.resetModelNextFrame then p:resetModelNextFrame() end end)
end
function G.restore(tx,reason)
    if not tx or tx.restored then return end
    tx.restored=true
    -- Restoration must not overwrite items equipped mid-interaction by another mod.
    for _,h in ipairs(tx.actors or {}) do restoreOne(h) end
    C.trace("GEAR RESTORE: "..tostring(reason or "interaction ended")
        .." player="..itemLabel(tx.actors[1] and tx.actors[1].primary)
        .." spouse="..itemLabel(tx.actors[2] and tx.actors[2].primary))
end
function G.clearPair(p,b,scene)
    if C.Config.AutoClearHandsForPaired==false then
        if physicalItem(call(p,"getPrimaryHandItem")) or physicalItem(call(p,"getSecondaryHandItem"))
            or physicalItem(call(b,"getPrimaryHandItem")) or physicalItem(call(b,"getSecondaryHandItem")) then
            return nil,"Paired animation needs empty hands (auto-clear disabled)"
        end
    end
    local tx={actors={snapshot(p),snapshot(b)},restored=false,scene=scene}
    for _,h in ipairs(tx.actors) do
        for slot=1,2 do
            local item=(slot==1) and h.primary or h.secondary
            if item and maybeProtected(item) then return nil,"Cannot put away a carried baby for affection" end
            if item and not inInventory(h.p,item) then
                return nil,"Cannot safely restore "..itemLabel(item).." (not in character inventory)"
            end
        end
    end
    local ok,err=pcall(function()
        for _,h in ipairs(tx.actors) do
            if h.primary then h.p:setPrimaryHandItem(nil) end
            if h.secondary then h.p:setSecondaryHandItem(nil) end
            if physicalItem(call(h.p,"getPrimaryHandItem")) or physicalItem(call(h.p,"getSecondaryHandItem")) then
                error("physical held item could not be released")
            end
        end
    end)
    if not ok then
        G.restore(tx,"rollback after clear error")
        return nil,"Unable to clear both hands safely: "..tostring(err)
    end
    C.trace("GEAR EMPTY: "..tostring(scene)
        .." player="..itemLabel(tx.actors[1].primary)
        .." spouse="..itemLabel(tx.actors[2].primary)
        .." (primary+secondary saved)")
    return tx
end
C.trace("GEAR TRANSACTION P16.2 READY: Base.BareHands recognized as empty; physical held items restored")
