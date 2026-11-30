-- Bags lent through Equip (server/.../HandGifts/Equip.lua) are worn, not carried: a backpack, satchel or fanny pack lent to
-- someone with no lent bag in that slot goes on them the way residents' store clothes do (Residents/Clothes.lua), through
-- A-Life's dressing plan, so every machine that dresses them (the server's copy, the client running them) puts the same
-- bag on, and it stays on through a respawn.
--   Lent    memory.jimmyEquip.items entries { k = "worn", t, loc (the location key), tint }; jimmyEquip goes with the relay
--           to the client running them.
--   Plan    what the profile wears in that slot (or one exclusive with it) is dropped and the lent bag added, marked
--           EW.slotPrefix .. loc.
--   Live    the server dresses its shell again as a bag is lent or taken back (EW.dressNow), and every game minute the
--           machine holding their shell does once what they were lent to wear changed (ClothingSlots.redress, which puts
--           what was in a bag that comes off into the one that goes on, or their inventory).
--   Back    the plan stops adding it and the bag is made again into your inventory as it was lent (Equip.lua): the one
--           you handed over was used up when it went on them, like any of A-Life's clothes.
--   Death   a bag still lent stops being A-Life's authored clothing, so its death drops treat it as a carried thing
--           (kept at its supplies chance, all of them by default) rather than armour.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/ClothingSlots"
local J = ProjectALifeJimmy
local S = J.ClothingSlots

local EW = { slotPrefix = "jimmyLent:", metrics = { planned = 0, redressed = 0, kept = 0 } }
J.EquipWear = EW

-- Bags worn on the body, by location key: what may be lent to wear (webbing and holsters stay carried).
EW.slots = { back = true, satchel = true, fannypackfront = true, fannypackback = true }

local function hydrator() return ProjectALife and ProjectALife.ProfileHydrator end

-- The location key a lent item is worn at, or nil when it is carried: a bag with a worn slot of EW.slots.
function EW.slotOf(item)
    if item == nil or not J.isa(item, "InventoryContainer") then return nil end
    local key = S.key(S.whereOfItem(item))
    return key ~= nil and EW.slots[key] and key or nil
end

-- The lent bags they wear: { { id, t, loc, tint } } in lend order, empty when none.
function EW.worn(actor)
    local memory = type(actor) == "table" and type(actor.memory) == "table" and actor.memory or nil
    local kit = memory and type(memory.jimmyEquip) == "table" and memory.jimmyEquip or nil
    local out = {}
    for _, e in ipairs(kit and type(kit.items) == "table" and kit.items or {}) do
        if type(e) == "table" and e.k == "worn" and type(e.t) == "string" and type(e.loc) == "string" then
            out[#out + 1] = { id = e.id, t = e.t, loc = e.loc, tint = e.tint }
        end
    end
    return out
end

-- Is a lent bag worn at this location key already?
function EW.taken(actor, loc)
    for _, w in ipairs(EW.worn(actor)) do if w.loc == loc then return true end end
    return false
end

-- A stable text of the lent bags: the live dressing's "has it changed" check.
function EW.signature(worn)
    local parts = {}
    for _, w in ipairs(worn or {}) do parts[#parts + 1] = w.loc .. "=" .. w.t .. "/" .. tostring(w.tint or "") end
    table.sort(parts)
    return table.concat(parts, ";")
end

-- The plan's clothing with the lent bags on: see the header. Returns the plan.
function EW.applyPlan(actor, plan)
    local worn = EW.worn(actor)
    if #worn == 0 or type(plan) ~= "table" or type(plan.clothing) ~= "table" then return plan end
    local wanted = {}
    for _, w in ipairs(worn) do wanted[#wanted + 1] = { loc = w.loc, t = w.t, tint = w.tint, where = S.whereOfType(w.t) or w.loc } end
    local out = {}
    for _, entry in ipairs(plan.clothing) do
        local where, key = S.whereOfType(type(entry) == "table" and entry.itemType or nil)
        local drop = false
        for _, w in ipairs(wanted) do
            if key ~= nil and (key == w.loc or S.clash(where, w.where)) then drop = true end
        end
        if not drop then out[#out + 1] = entry end
    end
    for _, w in ipairs(wanted) do
        out[#out + 1] = { slot = EW.slotPrefix .. w.loc, itemType = w.t, tint = w.tint, jimmyLent = true }
    end
    local h = hydrator()
    if h ~= nil and type(h.renderOrder) == "function" then
        local ok, sorted = pcall(h.renderOrder, out)
        if ok and type(sorted) == "table" then out = sorted end
    end
    plan.clothing = out
    EW.metrics.planned = EW.metrics.planned + 1
    return plan
end

-- Dress the shell this machine holds for them again now, by the whole plan. Returns true when it changed anything.
function EW.dressNow(uid)
    local registry = ProjectALife and ProjectALife.ActorRegistry
    local h = hydrator()
    local shell = S.shellOf(uid)
    local _, data = J.call(shell, "getModData")
    if registry == nil or h == nil or type(h.plan) ~= "function" or type(data) ~= "table" then return false end
    local record = registry.read(uid)
    if record == nil or record.lifecycle ~= "active" then return false end
    local ok, plan = pcall(h.plan, record)
    if not ok or type(plan) ~= "table" then return false end
    local okDress, changed = pcall(S.redress, shell, plan)
    if not okDress then return false end
    local sig = EW.signature(EW.worn(record))
    data.jimmyLentSig = sig ~= "" and sig or nil
    if changed then EW.metrics.redressed = EW.metrics.redressed + 1 end
    return changed == true
end

-- Every game minute: shells this machine holds whose lent bags changed since they were last dressed (data.jimmyLentSig)
-- dressed again by the whole plan (store clothes included). Returns how many were dressed.
function EW.tick()
    local registry = ProjectALife and ProjectALife.ActorRegistry
    local h = hydrator()
    if registry == nil or type(registry.read) ~= "function" or h == nil or type(h.plan) ~= "function" then return 0 end
    local n = 0
    for _, uid in ipairs(S.heldUids()) do
        local shell = S.shellOf(uid)
        local _, data = J.call(shell, "getModData")
        if type(data) == "table" then
            local record = registry.read(uid)
            local sig = record and EW.signature(EW.worn(record)) or ""
            if (sig ~= "" or data.jimmyLentSig ~= nil) and data.jimmyLentSig ~= (sig ~= "" and sig or nil) and record ~= nil and record.lifecycle == "active" then
                local ok, plan = pcall(h.plan, record)
                if ok and type(plan) == "table" then
                    local okDress, changed = pcall(S.redress, shell, plan)
                    if okDress then
                        data.jimmyLentSig = sig ~= "" and sig or nil
                        if changed then
                            n = n + 1
                            EW.metrics.redressed = EW.metrics.redressed + 1
                            J.log(string.format("equip: %s dressed again (%s)", tostring(uid), sig ~= "" and sig or "no lent bag"))
                        end
                    end
                end
            end
        end
    end
    return n
end

-- Before A-Life's death drops: bags on the body still lent to them (actor) stop being its authored clothes, so its armour
-- chance doesn't take them; one already taken back (and not yet off them) stays A-Life's. Returns how many.
function EW.keepOnDeath(shell, actor)
    local _, inventory = J.call(shell, "getInventory")
    local okItems, items = J.call(inventory, "getItems")
    local _, size = J.call(okItems and items or nil, "size")
    local n = 0
    for i = 0, (tonumber(size) or 0) - 1 do
        local item = items:get(i)
        local _, data = J.call(item, "getModData")
        local slot = type(data) == "table" and data.ProjectALifeClothingSlot or nil
        local loc = type(slot) == "string" and string.sub(slot, 1, #EW.slotPrefix) == EW.slotPrefix and string.sub(slot, #EW.slotPrefix + 1) or nil
        if loc ~= nil and data.ProjectALifeAuthoredClothing == true and (actor == nil or EW.taken(actor, loc)) then
            data.ProjectALifeAuthoredClothing = nil
            data.jimmyLentBag = true
            n = n + 1
        end
    end
    EW.metrics.kept = EW.metrics.kept + n
    return n
end

-- Equip's install (EquipKit.lua): the plan wears lent bags, the body keeps them at death.
function EW.install()
    J.wrap("equip", "ProjectALife.ProfileHydrator", "plan", function(original)
        return function(actor, ...)
            local plan, why = original(actor, ...)
            if type(plan) == "table" and J.enabled("equip") then
                local ok, dressed = pcall(EW.applyPlan, actor, plan)
                if ok and type(dressed) == "table" then plan = dressed end
            end
            return plan, why
        end
    end)
    J.wrap("equip", "ProjectALife.DeathDrops", "process", function(original)
        return function(shell, actor, ...)
            if J.enabled("equip") and shell ~= nil then pcall(EW.keepOnDeath, shell, actor) end
            return original(shell, actor, ...)
        end
    end)
end

if Events ~= nil and Events.EveryOneMinute then
    Events.EveryOneMinute.Add(function()
        if not J.enabled("equip") then return end
        local ok, err = pcall(EW.tick)
        if not ok then J.log("equip: dressing again failed: " .. tostring(err)) end
    end)
end

return EW
