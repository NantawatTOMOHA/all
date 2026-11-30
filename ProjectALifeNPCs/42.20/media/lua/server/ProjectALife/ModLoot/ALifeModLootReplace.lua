require "ProjectALife/ModLoot/ALifeModLoot"

ProjectALife = ProjectALife or {}
if ProjectALife.ModLootReplace ~= nil then return ProjectALife.ModLootReplace end

local ModLoot = ProjectALife.ModLoot
local Replace = {
    classWords = { { "revolver", "revolver" }, { "shotgun", "shotgun" }, { "smg", "smg" }, { "hunting", "sniper" },
        { "sniper", "sniper" }, { "rifle", "rifle" }, { "carbine", "rifle" }, { "pistol", "handgun" },
        { "handgun", "handgun" } },
    slotClass = { primary = "rifle", secondary = "handgun" },
    maxTier = 3,
    metrics = { retired = 0, missing = 0, empty = 0 },
}
ProjectALife.ModLootReplace = Replace

function Replace.ready(slot)
    if slot ~= "primary" and slot ~= "secondary" then return false end
    local experiments = ProjectALife.Experiments
    if experiments == nil or experiments.enabled("compat_gun_replace") ~= true then return false end
    return ModLoot ~= nil and ModLoot.state == "done"
end

function Replace.retiredScript(full)
    local script = ModLoot.findScript(full)
    if script == nil then return false end
    return ModLoot.ask(script, "isHidden") == true or ModLoot.ask(script, "getObsolete") == true
end

function Replace.classFor(full, slot)
    local info = ModLoot.weapons[tostring(full or "")]
    if info ~= nil and info.ranged then return info.class end
    local low = string.lower(tostring(full or ""))
    for index = 1, #Replace.classWords do
        if string.find(low, Replace.classWords[index][1], 1, true) ~= nil then return Replace.classWords[index][2] end
    end
    return Replace.slotClass[slot]
end

function Replace.pool(class)
    local fit, low = {}, {}
    for _, info in ipairs(ModLoot.weaponList(class)) do
        if info.ranged and not ModLoot.isVanilla(info.mod) then
            low[#low + 1] = info
            if (tonumber(info.tier) or 99) <= Replace.maxTier then fit[#fit + 1] = info end
        end
    end
    if #fit > 0 then return fit end
    table.sort(low, function(a, b)
        if a.tier ~= b.tier then return a.tier < b.tier end
        return a.id < b.id
    end)
    if #low > 0 then return { low[1] } end
    return low
end

function Replace.pick(class, seed)
    if class == nil then return nil end
    local list = Replace.pool(class)
    if #list == 0 then
        Replace.metrics.empty = Replace.metrics.empty + 1
        return nil
    end
    return list[ModLoot.hash(tostring(seed) .. "|gunreplace") % #list + 1].id
end

function Replace.retired(choice, slot, where)
    if not Replace.ready(slot) or type(choice) ~= "string" or not Replace.retiredScript(choice) then return nil end
    local pick = Replace.pick(Replace.classFor(choice, slot), tostring(choice) .. "|" .. tostring(where))
    if pick ~= nil then Replace.metrics.retired = Replace.metrics.retired + 1 end
    return pick
end

function Replace.missing(choice, slot, where)
    if not Replace.ready(slot) then return nil end
    local pick = Replace.pick(Replace.classFor(choice, slot), tostring(choice) .. "|" .. tostring(where))
    if pick ~= nil then Replace.metrics.missing = Replace.metrics.missing + 1 end
    return pick
end

function Replace.qaLine()
    return "[ALIFE-QA] GunReplace: retired=" .. Replace.metrics.retired .. " missing=" .. Replace.metrics.missing
        .. " emptyPool=" .. Replace.metrics.empty
end

return Replace
