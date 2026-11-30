require "ProjectALife/Core/ALifeText"

ProjectALife = ProjectALife or {}

local Text = ProjectALife.Text

local Inv = { reach = 3, maxPerClick = 20, snapshotMax = 120, releaseHours = 0.05, gapMs = 500, fallbackCapacity = 50 }
ProjectALife.CompanionInventory = Inv

Inv.SECTIONS = { "weapon", "ammo", "food", "medical", "tools", "other" }
Inv.OPS = { take = true, give = true, drop = true, equip = true, unequip = true }
Inv.DISPLAY = {
    Weapon = "weapon", Ammo = "ammo", Food = "food", Water = "food", Cooking = "food",
    FirstAid = "medical", Medical = "medical",
    Tool = "tools", Tools = "tools", Instrument = "tools", Electronics = "tools", Camping = "tools", Fishing = "tools",
    Gardening = "tools", Mechanics = "tools", Light = "tools", Lighting = "tools",
}

function Inv.enabled()
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    if type(vars) == "table" and vars.Companion_SheetInventory == false then return false end
    return true
end

function Inv.sectionLabel(id)
    if id == "weapon" then return Text.ui("Weapons") end
    if id == "ammo" then return Text.ui("Ammo") end
    if id == "food" then return Text.ui("Food and water") end
    if id == "medical" then return Text.ui("Medical") end
    if id == "tools" then return Text.ui("Tools") end
    return Text.ui("Other")
end

function Inv.classify(display, category)
    local key = Inv.DISPLAY[tostring(display or "")]
    if key ~= nil then return key end
    if tostring(category or "") == "Weapon" then return "weapon" end
    if tostring(category or "") == "Food" then return "food" end
    return "other"
end

function Inv.reasonText(reason)
    if reason == "disabled" then return Text.ui("Inventory access is turned off") end
    if reason == "gone" then return Text.ui("They are not here") end
    if reason == "not_owner" then return Text.ui("Only their owner can do that") end
    if reason == "too_far" then return Text.ui("Stand closer to them") end
    if reason == "no_item" then return Text.ui("That item is no longer there") end
    if reason == "equipped_weapon" then return Text.ui("They are using that weapon. Unequip it first") end
    if reason == "worn" then return Text.ui("They are wearing that") end
    if reason == "too_heavy" then return Text.ui("Too heavy to carry") end
    if reason == "busy" then return Text.ui("One moment") end
    if reason == "barred" then return Text.ui("They will not use that weapon") end
    if reason == "not_weapon" then return Text.ui("That is not a weapon") end
    if reason == "bad_op" then return Text.ui("That is not possible") end
    return Text.ui("That did not work")
end

function Inv.okText(op)
    if op == "take" then return Text.ui("Taken") end
    if op == "give" then return Text.ui("Given") end
    if op == "drop" then return Text.ui("Dropped") end
    if op == "equip" then return Text.ui("Equipped") end
    if op == "unequip" then return Text.ui("Unequipped. You can take it now") end
    return Text.ui("Done")
end

function Inv.refuse(op, ctx)
    if Inv.OPS[op] ~= true then return "bad_op" end
    if ctx.enabled == false then return "disabled" end
    if ctx.alive ~= true then return "gone" end
    if ctx.owner ~= true and ctx.admin ~= true then return "not_owner" end
    if type(ctx.distance) ~= "number" or ctx.distance > Inv.reach then return "too_far" end
    if ctx.busy == true then return "busy" end
    if (ctx.count or 0) <= 0 then return "no_item" end
    if op == "equip" then
        if ctx.weapon ~= true then return "not_weapon" end
        if ctx.barred == true then return "barred" end
        return nil
    end
    if op == "unequip" then
        if ctx.weapon ~= true then return "not_weapon" end
        return nil
    end
    if op == "take" or op == "drop" then
        if ctx.worn == true then return "worn" end
        if ctx.current == true and ctx.released ~= true then return "equipped_weapon" end
    end
    if op == "give" and ctx.worn == true then return "worn" end
    if op == "give" or op == "take" then
        local room = tonumber(ctx.room)
        if room ~= nil and (tonumber(ctx.weight) or 0) > room + 0.0001 then return "too_heavy" end
    end
    return nil
end

function Inv.fit(count, unit, room)
    count = math.min(count, Inv.maxPerClick)
    unit = tonumber(unit) or 0
    room = tonumber(room)
    if room == nil or unit <= 0 then return count end
    return math.max(0, math.min(count, math.floor(room / unit + 0.0001)))
end

function Inv.compare(a, b)
    if a.sec ~= b.sec then return a.sec < b.sec end
    if a.n ~= b.n then return a.n < b.n end
    return tostring(a.t) < tostring(b.t)
end

function Inv.sectionIndex(id)
    for index, known in ipairs(Inv.SECTIONS) do
        if known == id then return index end
    end
    return #Inv.SECTIONS
end

function Inv.groups(list)
    local out = {}
    for _, row in ipairs(type(list) == "table" and list or {}) do
        if type(row) == "table" and type(row.t) == "string" and type(row.n) == "string" then
            local index = Inv.sectionIndex(row.cat)
            local section = out[index]
            if section == nil then
                section = { id = Inv.SECTIONS[index], label = Inv.sectionLabel(Inv.SECTIONS[index]), rows = {}, weight = 0 }
                out[index] = section
            end
            section.rows[#section.rows + 1] = row
            section.weight = section.weight + (tonumber(row.w) or 0) * (tonumber(row.c) or 1)
        end
    end
    local ordered = {}
    for index = 1, #Inv.SECTIONS do
        if out[index] ~= nil then ordered[#ordered + 1] = out[index] end
    end
    return ordered
end

function Inv.weightText(value)
    return string.format("%.1f", tonumber(value) or 0)
end

return Inv
