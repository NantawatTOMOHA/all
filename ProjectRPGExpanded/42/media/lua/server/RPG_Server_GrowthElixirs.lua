-- Project RPG 1.10.00: the server owns item validation, consumption and rewards.
local Elixirs=require 'RPG_Shared_GrowthElixirs'
local State=require 'RPG_Server_State'
local Commands=require 'RPG_Server_Commands'
local Levels=require 'RPG_Server_LevelTable'
local Cure=require 'RPG_Shared_MythicElixir'
local Server={}

local function reply(player,args)
    if not Elixirs.inMP() then
        if triggerEvent then triggerEvent('OnServerCommand',Elixirs.MODULE,'ElixirResult',args) end
    elseif player and sendServerCommand then
        sendServerCommand(player,Elixirs.MODULE,'ElixirResult',args)
    end
end
local function fail(player,id,code)
    reply(player,{ok=false,itemId=id,code=code,
        playerNum=player and player.getPlayerNum and player:getPlayerNum() or 0})
    return false
end
local function syncRemove(player,container,item)
    if not Elixirs.inMP() then return end
    local ok=false
    if player.sendRemoveItemFromContainer then
        ok=pcall(function() player:sendRemoveItemFromContainer(container,item) end)
    end
    if not ok and sendRemoveItemFromContainer then
        pcall(function() sendRemoveItemFromContainer(container,item) end)
    end
end
function Server.use(player,args)
    -- This handler never runs on an MP client's local inventory/state.
    if isClient and isClient() and not (isServer and isServer()) then return false end
    if not player or type(args)~='table' or not Elixirs.validId(args.itemId) then return false end
    local id=args.itemId
    if player.isDead and player:isDead() then return fail(player,id,'Dead') end
    local item,container=Elixirs.findOwnedItem(player,id)
    if not item then return fail(player,id,'Missing') end
    local fullType=item.getFullType and item:getFullType()
    local definition=Elixirs.definition(fullType)
    if not definition then return fail(player,id,'Invalid') end
    -- Unlike growth items, a mythic cure never requires progression data.
    local d=nil
    if definition.kind=='cure' then
        if not Cure.isSupported(player) then return fail(player,id,'NotReady') end
    else
        d=State.Ensure(player)
        if not d then return fail(player,id,'NotReady') end
    end
    if definition.kind=='level' and d.level>=Levels.MAX_LEVEL then
        return fail(player,id,'MaximumLevel')
    end
    -- Consume this exact instance first; a replay of its ID cannot grant a
    -- second reward. A failed removal never grants XP/levels/points.
    local removed=pcall(function() container:Remove(item) end)
    if not removed or Elixirs.findOwnedItem(player,id) then return fail(player,id,'ConsumeFailed') end
    syncRemove(player,container,item)
    if definition.kind=='cure' then
        local ok,cured=pcall(Cure.apply,player)
        if not ok or cured~=true then
            -- Never permanently consume an elixir if recovery failed.
            -- Reinsert the original item object, retaining its metadata.
            local refunded=pcall(function() container:AddItem(item) end)
            if refunded and Elixirs.inMP() and player.sendAddItemToContainer then
                pcall(function() player:sendAddItemToContainer(container,item) end)
            end
            print('[Project RPG][MythicElixir] Recovery failed, refund attempted: '..tostring(cured))
            return fail(player,id,'CureFailed')
        end
    elseif definition.kind=='xp' then
        -- Fixed amounts, no skill/equipment XP multipliers. Reuse normal
        -- progression, level rollover and cumulative-XP RP calculations.
        Commands.GiveXP(player,definition.amount)
    else
        if definition.kind=='level' then
            d.level=d.level+1
            d.skillPoints=d.skillPoints+1 -- same SP reward as a normal level-up
            d.xpNext=Levels.GetRequiredXP(d.level)
        elseif definition.kind=='sp' then
            d.skillPoints=d.skillPoints+1
        elseif definition.kind=='rp' then
            d.resetPoints=d.resetPoints+1
        end
        -- Level/SP/RP elixirs do not modify current XP or cumulative XP.
        Commands.RequestSync(player)
    end
    reply(player,{ok=true,itemId=id,fullType=fullType,
        playerNum=player.getPlayerNum and player:getPlayerNum() or 0})
    return true
end
Events.OnClientCommand.Add(function(module,command,player,args)
    if module==Elixirs.MODULE and command=='UseElixir' and require('PRPGE_Settings').Get('SkillTreeEnabled') then Server.use(player,args) end   -- Survivor PDA 1.0.4: not while the skill tree is off
end)
-- SP has no network server. Use the identical handler without a client grant.
RPG_SP_UseGrowthElixir=function(player,args)
    if Elixirs.inMP() then return false end
    Server.use(player,args)
    return true
end
return Server
