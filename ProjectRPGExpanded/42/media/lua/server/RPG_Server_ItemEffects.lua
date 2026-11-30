-------------------------------------------------
-- RPG_Server_ItemEffects.lua
-- 착용 장비 보너스를 "플레이어별"로 계산해서 st.itemFactors에 저장
-- (전역변수 사용 금지: MP에서 플레이어끼리 덮어씀)
-------------------------------------------------

local MODULE = "RPGSkillTree"
local RPG_State = require "RPG_Server_State"
local _pcall = pcall
local Equipment=require 'PRPGE_Equipment'

local function isServerSide()
    local c = (type(isClient) == "function") and isClient() or false
    local s = (type(isServer) == "function") and isServer() or false
    return s or (not c)
end

if not isServerSide() then
    return
end

local function dbg(msg)
    print("[RPG ItemEffects][SV] " .. tostring(msg))
end

-------------------------------------------------
-- 🔥 BoneCollector 관련 상수
-------------------------------------------------
local BONE_EARING_FULLTYPE = "RPGSkillTree.BoneCollectors_Earing" -- 아이템 스크립트 FullType에 맞게 필요시 수정
local BONE_ITEM_FULLTYPE   = "RPGSkillTree.Evil_Bone"
local BONE_DROP_CHANCE     = 0.10   -- 4%

-------------------------------------------------
-- 42.13 착용 아이템 가져오기
-------------------------------------------------
local function RPG_GetWornItem(player, bodyLocationId)
    if not player or not bodyLocationId then return nil end
    if not ItemBodyLocation or not ItemBodyLocation.get then return nil end
    if not ResourceLocation or not ResourceLocation.of then return nil end

    local rl = ResourceLocation.of(bodyLocationId)
    if not rl then return nil end

    local loc = ItemBodyLocation.get(rl)
    if not loc then return nil end

    if player.getWornItem then
        local item = player:getWornItem(loc)
        if item then return item end
    end

    if player.getWornItems then
        local worn = player:getWornItems()
        if worn and worn.getItem then
            local item = worn:getItem(loc)
            if item then return item end
        end
    end

    return nil
end

-------------------------------------------------
-- 🔥 BoneCollector's_Earing 착용 여부 체크
--   bodyLocationId = "Ears" (Forest_Earrings와 동일 슬롯 사용)
-------------------------------------------------
local function hasBoneEaringEquipped(player)
    if not player then return false end
    local ear = RPG_GetWornItem(player, "Ears")
    if not ear or not ear.getFullType then return false end

    local ft = ear:getFullType()
    return (ft == BONE_EARING_FULLTYPE)
end

-------------------------------------------------
-- ✅ 핵심: 플레이어별 itemFactors 계산해서 st.itemFactors에 저장
-- itemFactors:
--   xpMul         (기본 1.0)
--   carryMul      (기본 1.0)
--   hungerGainMul (기본 1.0)  < 1 이면 배고픔 감소
--   thirstGainMul (기본 1.0)  < 1 이면 목마름 감소
--   staminaDrainMul
--   painGainMul
--   boneDrop      (BoneCollector's_Earing 착용 여부 플래그)
-------------------------------------------------
local function RPG_RecalcItemFactors(player)
    if not player or (player.isDead and player:isDead()) then return end
    local types=Equipment.Types(player)
    if not types then return end
    local st=RPG_State.Ensure(player)
    if not st then return end
    local desired=Equipment.Factors(types)
    if Equipment.Same(st.itemFactors,desired) then return end
    st.itemFactors=desired
    -- Synchronize changed authoritative factors immediately, not every poll.
    require('RPG_Server_Commands').SyncPlayer(player)
    if player.transmitModData then player:transmitModData() end
end

-------------------------------------------------
-- ✅ 7틱마다 서버에서 온라인 플레이어 전부 갱신
-------------------------------------------------
local TICKS = 7
local tick = 0

local function OnTick()
    tick = (tick + 1) % TICKS
    if tick ~= 0 then return end

    local ops = getOnlinePlayers()
    if ops then
        for i = 0, ops:size()-1 do
            RPG_RecalcItemFactors(ops:get(i))
        end
    else
        RPG_RecalcItemFactors(getPlayer())
    end
end

require('PRPGE_Tick').Add(OnTick,1,'ServerItemEffects')

-- 생성 시 1회
Events.OnCreatePlayer.Add(function(_, player)
    RPG_RecalcItemFactors(player)
end)

-------------------------------------------------
-- 🔥 Evil_Bone 드랍용 공용 헬퍼들
-------------------------------------------------
local function rollChance(p)
    if ZombRandFloat then
        return ZombRandFloat(0.0, 1.0) < p
    end
    return (ZombRand(1000000) / 1000000) < p
end

local function giveItem(player, fullType)
    if not player or not fullType then return nil end
    local inv = player:getInventory()
    if not inv then return nil end

    local item = inv:AddItem(fullType)
    if item then
        -- MP 인벤토리 동기화
        if player.sendAddItemToContainer then
            player:sendAddItemToContainer(inv, item)
        elseif sendAddItemToContainer then
            sendAddItemToContainer(inv, item)
        end
    end
    return item
end

local function getKillerPlayer(zombie)
    if not zombie then return nil end

    local killer = nil
    if zombie.getAttackedBy then killer = zombie:getAttackedBy() end
    if not killer and zombie.getLastHitBy then killer = zombie:getLastHitBy() end

    if killer and instanceof(killer, "IsoPlayer") and (not (killer.isDead and killer:isDead())) then
        return killer
    end
    return nil
end

-------------------------------------------------
-- 🔥 BoneCollector's_Earing 효과:
--   - 귀(Ears)에 착용 중이면
--   - 좀비를 죽였을 때 70% 확률로 Evil_Bone 지급 + sync
-------------------------------------------------
local function OnZombieDead(zombie)
    if not zombie then return end

    local player = getKillerPlayer(zombie)
    if not player then return end
    if not require('PRPGE_KillGuard').First(zombie, 'effects') then return end   -- Survivor PDA 1.0.3: once per real death

    -- 장비 플래그 기반으로도 확인 가능:
    local md = player:getModData() or {}
    local st = md[MODULE] or {}
    local itf = st.itemFactors or {}

    local equippedByFlag = (itf.boneDrop == true)
    local equippedByCheck = hasBoneEaringEquipped(player)

    if not (equippedByFlag or equippedByCheck) then
        return
    end

    if not rollChance(BONE_DROP_CHANCE) then
        return
    end

    local item = giveItem(player, BONE_ITEM_FULLTYPE)
    if item then
        dbg("Evil_Bone DROP to " .. tostring(player:getUsername()))
        -- 원하면 말풍선도 추가 가능:
        -- if player.Say then
        --     player:Say("You obtained an Evil Bone.")
        -- end
    end
end

Events.OnZombieDead.Add(OnZombieDead)

dbg("loaded")
return true
