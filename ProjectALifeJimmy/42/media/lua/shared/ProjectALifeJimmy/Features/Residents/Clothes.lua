-- Residents' clothes from the base's Clothing store (shared: the plan runs wherever A-Life dresses a shell).
--   Given     memory.jimmyResident.clothes = { [location key] = { t, tint, fromStore = true } | { none = true } }: the
--             server writes it (Residents/Dress.lua, the faction window's Clothes... picker); a slot left out wears what
--             the profile gives. The relay carries jimmyResident to the machine running them.
--   Plan      after A-Life's plan (its seasonal pass included) every entry whose location is a given slot, or clashes
--             with one (exclusive body locations: a hat and a full hat), is dropped and the given clothes added; a slot
--             taken off ({ none }) only drops what is worn there. So a given slot replaces the season's change for it.
--   Live      every game minute the machine holding a shell (single player: the game; multiplayer: the server's copy and
--             the client running them) dresses it again when what it wears isn't the plan: A-Life's authored clothes
--             swapped in place (items, visuals, the lists its presentation sync sends), the model reset. Only shells of
--             residents given clothes, or dressed by us before (data.jimmyClothesSig), are looked at.
--   Death     store clothes drop with the body: their items stop being A-Life's authored clothes before its death drops
--             run (which keep those at the profile's armour chance), so they stay on the corpse once, as they were.
-- Worn clothes protect them: A-Life's Armor reads what a shell wears (bite, scratch and bullet defense on the part hit)
-- and tears it when it blocks; it models no warmth. Dressing them again keeps an unchanged piece (its wear) as it is.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/Residents"
require "ProjectALifeJimmy/Services/ClothingSlots"
local J = ProjectALifeJimmy
local R = J.Residents
local S = J.ClothingSlots

local C = { slotPrefix = "jimmyStore:", metrics = { planned = 0, redressed = 0, kept = 0 } }
R.clothes = C

local function hydrator() return ProjectALife and ProjectALife.ProfileHydrator end

-- What they were given: the clothes table, or nil when nothing.
function C.given(actor)
    local resident = R.residentOf(actor)
    local clothes = resident and type(resident.clothes) == "table" and resident.clothes or nil
    if clothes == nil or J.isEmpty(clothes) then return nil end
    return clothes
end

-- A stable text of what they were given: the live dressing's "has it changed" check.
function C.signature(clothes)
    if type(clothes) ~= "table" then return "" end
    local keys = {}
    for k in pairs(clothes) do keys[#keys + 1] = tostring(k) end
    table.sort(keys)
    local parts = {}
    for _, k in ipairs(keys) do
        local v = clothes[k]
        if type(v) == "table" then parts[#parts + 1] = k .. "=" .. (v.none and "-" or (tostring(v.t) .. "/" .. tostring(v.tint or ""))) end
    end
    return table.concat(parts, ";")
end

-- The plan's clothing with what they were given: see the header. Returns the plan.
function C.applyPlan(actor, plan)
    local clothes = C.given(actor)
    if clothes == nil or type(plan) ~= "table" or type(plan.clothing) ~= "table" then return plan end
    local wanted, off = {}, {}
    local keys = {}
    for loc in pairs(clothes) do keys[#keys + 1] = tostring(loc) end
    table.sort(keys)
    for _, loc in ipairs(keys) do
        local v = clothes[loc]
        if type(v) == "table" and v.none == true then off[loc] = true
        elseif type(v) == "table" and type(v.t) == "string" and v.t ~= "" then
            local where = S.whereOfType(v.t)
            wanted[#wanted + 1] = { loc = loc, t = v.t, tint = v.tint, where = where or loc }
        end
    end
    local out = {}
    for _, entry in ipairs(plan.clothing) do
        local where, key = S.whereOfType(type(entry) == "table" and entry.itemType or nil)
        local drop = key ~= nil and off[key] == true
        for _, w in ipairs(wanted) do
            if not drop and key ~= nil and (key == w.loc or S.clash(where, w.where)) then drop = true end
        end
        if not drop then out[#out + 1] = entry end
    end
    for _, w in ipairs(wanted) do
        out[#out + 1] = { slot = C.slotPrefix .. w.loc, itemType = w.t, tint = w.tint, jimmyStore = true }
    end
    local h = hydrator()
    if h ~= nil and type(h.renderOrder) == "function" then
        local ok, sorted = pcall(h.renderOrder, out)
        if ok and type(sorted) == "table" then out = sorted end
    end
    plan.clothing = out
    C.metrics.planned = C.metrics.planned + 1
    return plan
end

-- Dressing a shell again lives in ClothingSlots (lent bags use it too).
C.wears, C.redress, C.heldUids = S.wears, S.redress, S.heldUids
local shellOf = S.shellOf

-- One resident's shell dressed again now, if this machine holds it (a lent piece taken back comes off at once, not at
-- the next minute's look). Returns true when what they wear changed.
function C.dressNow(uid)
    local registry = ProjectALife and ProjectALife.ActorRegistry
    local h = hydrator()
    local _, data = J.call(shellOf(uid), "getModData")
    if registry == nil or type(registry.read) ~= "function" or h == nil or type(h.plan) ~= "function" or type(data) ~= "table" then return false end
    local record = registry.read(uid)
    if record == nil or record.lifecycle ~= "active" then return false end
    local ok, plan = pcall(h.plan, record)
    if not ok or type(plan) ~= "table" then return false end
    local okDress, changed = pcall(C.redress, shellOf(uid), plan)
    if not okDress then return false end
    local clothes = C.given(record)
    data.jimmyClothesSig = clothes ~= nil and C.signature(clothes) or nil
    if changed then C.metrics.redressed = C.metrics.redressed + 1 end
    return changed == true
end

-- Every game minute: shells of residents given clothes (or dressed by us before) dressed again when what they were
-- given changed since. Returns how many were dressed.
function C.tick()
    local registry = ProjectALife and ProjectALife.ActorRegistry
    local h = hydrator()
    if registry == nil or type(registry.read) ~= "function" or h == nil or type(h.plan) ~= "function" then return 0 end
    local n = 0
    for _, uid in ipairs(C.heldUids()) do
        local shell = shellOf(uid)
        local _, data = J.call(shell, "getModData")
        if type(data) == "table" then
            local record = registry.read(uid)
            local clothes = record and C.given(record) or nil
            local sig = C.signature(clothes)
            if (clothes ~= nil or data.jimmyClothesSig ~= nil) and data.jimmyClothesSig ~= sig and record ~= nil and record.lifecycle == "active" then
                local ok, plan = pcall(h.plan, record)
                if ok and type(plan) == "table" then
                    local okDress, changed = pcall(C.redress, shell, plan)
                    if okDress then
                        data.jimmyClothesSig = clothes ~= nil and sig or nil
                        if changed then
                            n = n + 1
                            C.metrics.redressed = C.metrics.redressed + 1
                            J.log(string.format("residents: %s dressed again (%s)", tostring(uid), sig ~= "" and sig or "profile"))
                        end
                    end
                end
            end
        end
    end
    return n
end

-- ---------------------------------------------------------------- death
-- Before A-Life's death drops: store clothes on the body stop being its authored clothes (so its armour chance doesn't
-- take them) and are marked ours. Returns how many.
function C.keepOnDeath(shell)
    local _, inventory = J.call(shell, "getInventory")
    local okItems, items = J.call(inventory, "getItems")
    local _, size = J.call(okItems and items or nil, "size")
    local n = 0
    for i = 0, (tonumber(size) or 0) - 1 do
        local item = items:get(i)
        local _, data = J.call(item, "getModData")
        local slot = type(data) == "table" and data.ProjectALifeClothingSlot or nil
        if type(slot) == "string" and string.sub(slot, 1, #C.slotPrefix) == C.slotPrefix and data.ProjectALifeAuthoredClothing == true then
            data.ProjectALifeAuthoredClothing = nil
            data.jimmyStoreClothing = true
            n = n + 1
        end
    end
    C.metrics.kept = C.metrics.kept + n
    return n
end

-- Residents' install (Residents.lua): store clothes stay on the body, and so does the armour they came in
-- (Residents.keepArmourOnDeath: one wrap per feature and function).
function C.install()
    J.wrap("residents", "ProjectALife.DeathDrops", "process", function(original)
        return function(shell, actor, ...)
            if J.enabled("residents") and shell ~= nil then
                pcall(C.keepOnDeath, shell)
                local R = J.Residents
                if R ~= nil and type(R.keepArmourOnDeath) == "function" then pcall(R.keepArmourOnDeath, shell, actor) end
            end
            return original(shell, actor, ...)
        end
    end)
end

if Events ~= nil and Events.EveryOneMinute then
    Events.EveryOneMinute.Add(function()
        if not J.enabled("residents") then return end
        local ok, err = pcall(C.tick)
        if not ok then J.log("residents: dressing again failed: " .. tostring(err)) end
    end)
end

return C
