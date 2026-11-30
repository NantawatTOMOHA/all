local Balance=require 'PRPGE_Balance'
-- Project RPG Expanded Vanguard v0.9
-- Combat event bonuses: server in MP, local game in SP.
local V=require 'PRPGE_VanguardCore'
local SH=require 'PRPGE_ShadowCore'
local MD=require 'PRPGE_MedicCore'
local MK=require 'PRPGE_MarksmanCore'
local TC=require 'PRPGE_TacticianCore'
local E={}
local Runtime=require 'PRPGE_ReworkRuntime'   -- v0.10.89: all owned nodes, once
local W=require 'PRPGE_WeaponFamily'
local tracked=require('PRPGE_PlayerTables').New('VanguardEffects.tracked')   -- v0.10.86
local guardedDamage=setmetatable({}, {__mode='k'})
local warned={}
local function warnOnce(key,err)
    if not warned[key] then print('[PRPGE v0.9] '..key..': '..tostring(err)); warned[key]=true end
end
local function checked(fn)
    local ok,v=pcall(fn)
    if ok and type(v)=='number' and v==v then return v end
end
local function rec(p)
    local item=tracked[p]
    if not item then item={};tracked[p]=item end
    return item
end
local function endurance(p)
    if not CharacterStat or not CharacterStat.ENDURANCE then return nil end
    if not p or not p.getStats then return nil end
    local stats=p:getStats()
    if not stats then return nil end
    return checked(function() return stats:get(CharacterStat.ENDURANCE) end),stats
end

-- Called after a normal melee hit. The amount is the game's real hit-damage
-- argument (NOT weapon condition or an arbitrary item-base damage modifier).
-- The original attack remains responsible for hit animations and injury effects.
function E.OnWeaponHitXP(player,weapon,target,damage)
    if not player or not target or not target.isZombie or not target:isZombie() then return end
    if require('PRPGE_NPCs').IsNPC(target) then return end   -- 1.0.3: an NPC mod runs its people's health (and its safety rules)
    -- v0.10.89: damage by weapon family (axe, long / short blunt, long / short blade, spear, pistol, shotgun,
    -- rifle + precision / assault / carbine), from every owned node.
    local fields,capKey=W.DamageFields(weapon)
    if not fields then return end
    local amount=tonumber(damage)
    if not amount or amount<=0 then return end
    local nodes=V.GetNodes(player);local all=Runtime.Totals(nodes)
    local factor=0;for _,f in ipairs(fields) do factor=factor+(all[f] or 0) end
    if factor<=0 or guardedDamage[target] then return end
    if not target.getHealth or not target.setHealth then return end
    local hp=checked(function() return target:getHealth() end)
    if not hp or hp<=0 or (target.isDead and target:isDead()) then return end
    -- Shared expansion limits: 12% melee and 15% combined firearm damage.
    local additional=math.min(amount*factor,amount*Balance.Limited(factor,nodes,capKey,#fields==1 and fields[1] or fields))
    if additional<=0 then return end
    guardedDamage[target]=true
    -- Exactly one post-hit damage delta, without modifying shared weapon templates.
    local ok,err=pcall(function()
        if hp<=additional then
            -- 1.0.10 (player report: kill XP after a hit, the zombie still standing): never kill from inside the hit -
            -- on a server that kill was counted while the zombie the player's game moves kept going. The bonus leaves
            -- it nearly dead; the game's own next hit kills it and counts it the normal way.
            if hp>.01 then target:setHealth(.01) end
        else
            target:setHealth(hp-additional)
        end
    end)
    guardedDamage[target]=nil
    if not ok then warnOnce('bonus zombie damage',err) end
end

function E.OnWeaponSwing(player,weapon)
    if not player then return end
    local field=W.SwingField(weapon)   -- v0.10.89: axes / long blunts or blades (short and long)
    local bonus=field and (Runtime.Totals(V.GetNodes(player))[field] or 0) or 0
    if bonus<=0 then return end
    local cur=endurance(player)
    if cur==nil then return end
    local t=rec(player)
    t.startEndurance=cur
    t.swingEndurance=cur
    t.frames=22
    t.swingWeapon=weapon
end

function E.TickPlayer(p)
    if not p or not p.getModData or (p.isDead and p:isDead()) then return end
    local t=tracked[p]
    if not t or not t.frames or t.frames<=0 then return end
    t.frames=t.frames-1
    local cur,stats=endurance(p)
    if not cur or not stats then t.frames=0;return end
    local ok,attacking=pcall(function() return p:isActuallyAttackingWithMeleeWeapon() end)
    if not ok or not attacking then
        t.swingEndurance=cur
        return
    end
    local field=W.SwingField(p.getPrimaryHandItem and p:getPrimaryHandItem() or nil)
    if not field then t.frames=0; return end
    local savings=Runtime.Totals(V.GetNodes(p))[field] or 0
    if savings<=0 then t.frames=0;return end
    if t.swingEndurance and cur<t.swingEndurance then
        local spent=t.swingEndurance-cur
        savings=Balance.Field(savings,V.GetNodes(p),field)
        local adjusted=V.Clamp(cur+spent*savings,0,1)
        local success,err=pcall(function() stats:set(CharacterStat.ENDURANCE,adjusted) end)
        if success then cur=adjusted else warnOnce('swing stamina',err);t.frames=0 end
    end
    t.swingEndurance=cur
end

-- Only supplement positive general-health changes observed between samples.
-- Bleeding, infected wounds, body-part damage and infection are unchanged.
function E.HealthPlayer(p)
    if not p or not p.getBodyDamage or (p.isDead and p:isDead()) then return end
    local body=p:getBodyDamage()
    if not body or not body.getHealth then return end
    local now=checked(function() return body:getHealth() end)
    if now==nil then return end
    local t=rec(p)
    local previous=t.health
    local purchased=V.GetNodes(p)
    local buff=Balance.Limited(Runtime.Totals(purchased).healthRecovery or 0,purchased,'HEALING_CAP','healthRecovery')
    if previous and now>previous and now<100 and buff>0 then
        local extra=math.min((now-previous)*buff,0.5)
        if extra>0 and body.AddGeneralHealth then
            local ok,err=pcall(function() body:AddGeneralHealth(extra) end)
            if ok then now=checked(function() return body:getHealth() end) or now
            else warnOnce('health regen',err) end
        end
    end
    t.health=now
end
return E
