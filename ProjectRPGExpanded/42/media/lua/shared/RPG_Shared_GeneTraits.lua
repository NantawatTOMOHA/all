-- Project RPG v51 - B42.21 trait definitions and safe editing policy.
-- Creation-only XP boosts, granted recipes/traits, profession traits and free
-- status traits are deliberately excluded; they cannot be applied reliably
-- by simply toggling a runtime trait on Build 42.
local Gene = {}

local function javaSize(v)
    if v == nil then return 0 end
    local ok, n = pcall(function() return v:size() end)
    if ok then return tonumber(n) or 0 end
    return 0
end

function Gene.catalog(multiplayer)
    local out = {}
    if not CharacterTraitDefinition or not CharacterTraitDefinition.getTraits then return out end
    local ok, defs = pcall(function() return CharacterTraitDefinition.getTraits() end)
    if not ok or not defs then return out end
    for i = 0, javaSize(defs)-1 do
        local good, row = pcall(function()
            local def = defs:get(i)
            if not def or def:isFree() or (multiplayer and def:isDisabledInMultiplayer()) then return nil end
            if javaSize(def:getGrantedTraits()) > 0 or javaSize(def:getGrantedRecipes()) > 0 then return nil end
            if javaSize(def:getXpBoosts()) > 0 then return nil end -- Java Map:size()
            local cost = tonumber(def:getCost()) or 0
            if cost == 0 or math.abs(cost) > 50 then return nil end
            local trait = def:getType()
            if not trait or not trait:getName() then return nil end
            local id = tostring(trait:getName())
            if #id < 3 or #id > 100 then return nil end
            return {id=id, trait=trait, definition=def,
                    name=tostring(def:getUIName() or id), cost=math.abs(cost),
                    action=cost > 0 and 'add' or 'remove'}
        end)
        if good and row then out[#out+1] = row end
    end
    table.sort(out, function(a,b)
        return a.name == b.name and a.id < b.id or a.name < b.name
    end)
    return out
end

function Gene.find(id, action, multiplayer)
    if type(id) ~= 'string' or #id > 100 then return nil end
    for _,e in ipairs(Gene.catalog(multiplayer)) do
        if e.id == id and e.action == action then return e end
    end
    return nil
end

function Gene.has(player, trait)
    if not player or not player.getCharacterTraits then return false end
    local ok,result = pcall(function() return player:getCharacterTraits():get(trait) end)
    return ok and result == true
end

function Gene.conflicts(player, def)
    local others = def:getMutuallyExclusiveTraits()
    for i = 0, javaSize(others)-1 do
        if Gene.has(player,others:get(i)) then return true end
    end
    return false
end

return Gene
