-- Project RPG 1.10.00: fixed effects for six one-use growth elixirs.
-- No loot distributions, recipes, drop hooks or automatic grants are registered.
local Elixirs={MODULE='ProjectRPGElixirs'}
local definitions={
    ['RPGSkillTree.ExperienceElixir_Small']={kind='xp',amount=1000,label='1,000'},
    ['RPGSkillTree.ExperienceElixir_Medium']={kind='xp',amount=10000,label='10,000'},
    ['RPGSkillTree.ExperienceElixir_Large']={kind='xp',amount=100000,label='100,000'},
    ['RPGSkillTree.LevelUpElixir']={kind='level',amount=1},
    ['RPGSkillTree.SkillPointElixir']={kind='sp',amount=1},
    ['RPGSkillTree.ResetPointElixir']={kind='rp',amount=1},
    ['RPGSkillTree.MythicElixir']={kind='cure',amount=1},
}
function Elixirs.definition(fullType)
    return definitions[fullType]
end
function Elixirs.validId(id)
    return type(id)=='number' and id==id and id~=math.huge and id~=-math.huge
        and id==math.floor(id) and id>=-2147483648 and id<=2147483647
end
function Elixirs.inMP()
    return (isClient and isClient()) or (isServer and isServer())
        or (isMultiplayer and isMultiplayer()) or false
end
function Elixirs.text(key,fallback)
    local name='UI_RPG_Elixir_'..key
    local value=getText and getText(name)
    return value and value~=name and value or fallback
end
-- Search only containers reachable from this player's inventory. Bags are
-- supported, but ground items, nearby crates and other players are never used.
function Elixirs.findOwnedItem(player,id)
    if not player or not player.getInventory or not Elixirs.validId(id) then return nil end
    local visited={}
    local function find(container,depth)
        if not container or not container.getItems or visited[container] or depth>16 then return nil end
        visited[container]=true
        local items=container:getItems()
        if not items then return nil end
        for i=0,items:size()-1 do
            local item=items:get(i)
            if item and item.getID and item:getID()==id then return item,container end
        end
        for i=0,items:size()-1 do
            local item=items:get(i)
            if item and item.getItemContainer then
                local found,owner=find(item:getItemContainer(),depth+1)
                if found then return found,owner end
            end
        end
        return nil
    end
    return find(player:getInventory(),0)
end
return Elixirs
