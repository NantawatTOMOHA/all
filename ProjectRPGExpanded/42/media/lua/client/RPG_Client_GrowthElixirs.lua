-- Project RPG 1.10.00: inventory right-click UI only; never grants progression.
local Elixirs=require 'RPG_Shared_GrowthElixirs'
local Levels=require 'RPG_Client_LevelTable'
local Cure=require 'RPG_Shared_MythicElixir'
local Client={}
local pending={}
local function now()
    if getTimestampMs then return getTimestampMs()/1000 end
    if getTimeInMillis then return getTimeInMillis()/1000 end
    return 0
end
local function say(player,text)
    if player and player.Say then player:Say(text) end
end
local function effect(definition)
    if definition.kind=='cure' then return Elixirs.text('CureEffect','All injuries and conditions cured') end
    if definition.kind=='xp' then return '+'..definition.label..' XP' end
    if definition.kind=='level' then return Elixirs.text('LevelEffect','+1 level') end
    if definition.kind=='sp' then return '+1 SP' end
    return '+1 RP'
end
function Client.use(player,item)
    if not player or not item or (player.isDead and player:isDead()) then return false end
    local id=item.getID and item:getID()
    if not Elixirs.validId(id) then return false end
    if pending[id] and now()<pending[id] then return false end
    local held=Elixirs.findOwnedItem(player,id)
    if held~=item or not Elixirs.definition(item:getFullType()) then return false end
    pending[id]=now()+10
    if not Elixirs.inMP() then
        if not RPG_SP_UseGrowthElixir then pcall(require,'RPG_Server_GrowthElixirs') end
        if RPG_SP_UseGrowthElixir and RPG_SP_UseGrowthElixir(player,{itemId=id}) then return true end
        pending[id]=nil
        say(player,Elixirs.text('NotReady','RPG data is not ready. Try again after loading.'))
        return false
    end
    if sendClientCommand then
        sendClientCommand(player,Elixirs.MODULE,'UseElixir',{itemId=id})
        return true
    end
    pending[id]=nil
    return false
end
local function eachSelected(items,visit)
    if not items then return end
    local function inspect(value)
        if value and instanceof(value,'InventoryItem') then visit(value)
        elseif type(value)=='table' then
            if value.item and instanceof(value.item,'InventoryItem') then visit(value.item) end
            if type(value.items)=='table' then
                for _,item in ipairs(value.items) do
                    if instanceof(item,'InventoryItem') then visit(item) end
                end
            end
        end
    end
    if items.size and items.get then
        for i=0,items:size()-1 do inspect(items:get(i)) end
    elseif type(items)=='table' then
        for _,value in ipairs(items) do inspect(value) end
    end
end
function Client.fillMenu(playerNum,context,items)
    if not require('PRPGE_Settings').Get('SkillTreeEnabled') then return end   -- Survivor PDA 1.0.4: not while the skill tree is off
    local player=getSpecificPlayer(playerNum)
    if not player or not context or (player.isDead and player:isDead()) then return end
    local choices={}
    eachSelected(items,function(item)
        local fullType=item.getFullType and item:getFullType()
        local definition=Elixirs.definition(fullType)
        if definition and not choices[fullType] then
            local id=item:getID()
            if Elixirs.findOwnedItem(player,id)==item then
                choices[fullType]=true
                local option=context:addOption(Elixirs.text('Use','Use elixir')..' ('..effect(definition)..')',
                    player,Client.use,item)
                if pending[id] and now()<pending[id] then option.notAvailable=true end
                local st=RPG_ClientState and RPG_ClientState.state
                if definition.kind=='level' and st and (tonumber(st.level) or 1)>=Levels.MAX_LEVEL then
                    option.notAvailable=true
                end
            end
        end
    end)
end
Events.OnFillInventoryObjectContextMenu.Add(Client.fillMenu)
Events.OnServerCommand.Add(function(module,command,args)
    if module~=Elixirs.MODULE or command~='ElixirResult' or type(args)~='table' then return end
    if Elixirs.validId(args.itemId) then pending[args.itemId]=nil end
    local player=getSpecificPlayer(tonumber(args.playerNum) or 0)
    if args.ok==true then
        local definition=Elixirs.definition(args.fullType)
        if definition then
            -- The server has already consumed the real item and applied cure.
            -- B42 multiplayer additionally maintains character health locally.
            if definition.kind=='cure' and Elixirs.inMP() then Cure.apply(player) end
            say(player,effect(definition))
        end
    else
        local messages={
            Missing={'Missing','You no longer have that elixir.'},
            Invalid={'Invalid','This item is not a growth elixir.'},
            Dead={'Dead','A dead character cannot use elixirs.'},
            MaximumLevel={'MaximumLevel','Maximum level reached. Elixir was not consumed.'},
            NotReady={'NotReady','RPG data is not ready. Try again after loading.'},
            ConsumeFailed={'ConsumeFailed','Could not consume the elixir. No reward was granted.'},
            CureFailed={'CureFailed','Recovery failed. Elixir refund was attempted; check your inventory.'},
        }
        local message=messages[args.code]
        if message then say(player,Elixirs.text(message[1],message[2])) end
    end
end)
Events.OnGameStart.Add(function() pending={} end)
return Client
