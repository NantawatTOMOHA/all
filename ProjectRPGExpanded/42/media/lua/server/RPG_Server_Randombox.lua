-------------------------------------------------
-- RPG_Randombox_Server.lua
-- 서버 전용: 박스 제거 + 랜덤 보상 지급
-- ✅ 변경사항:
--   1) LOOT.Normal 테이블에서 누락된 쉼표(,) 추가 (문법 오류 방지)
--   2) pickWeighted는 ipairs 기반(순서 고정)으로 안전하게 유지
-- ✅ 추가:
--   - Rare 랜덤박스 오픈 보상으로 Legendary 랜덤박스를 획득하면
--     모든 플레이어에게 말풍선(영어) 브로드캐스트
-------------------------------------------------

local MODULE = "RPGSkillTree"

local function dbg(msg)
    print("[RPG Randombox][SV] " .. tostring(msg))
end

-------------------------------------------------
-- All newly generated boxes use the shared equipment + mythic reward pool.
-- Existing Rare/Legendary box inventory items also open this pool.
-------------------------------------------------
local Loot = require("RPG_Shared_RandomboxLoot")
-- PRPGE v0.10.51: rewards are held until the scene is claimed.
local Delivery = require("PRPGE_BoxDelivery")
local Catalog = require("RPG_Shared_BoxCatalog")

local function syncAdd(player, container, item)
    if player.sendAddItemToContainer then
        player:sendAddItemToContainer(container, item)
    elseif sendAddItemToContainer then
        sendAddItemToContainer(container, item)
    end
end

local function syncRemove(player, container, item)
    if player.sendRemoveItemFromContainer then
        player:sendRemoveItemFromContainer(container, item)
    elseif sendRemoveItemFromContainer then
        sendRemoveItemFromContainer(container, item)
    end
end

-- PRPGE v0.10.49: boxes inside bags carried by the player count too
-- (root inventory first, then nested containers, at most 4 levels deep).
local function eachItem(inv, fn, depth)
    local items = inv and inv.getItems and inv:getItems()
    if not items then return false end
    depth = depth or 0
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        if it and fn(it, inv) then return true end
    end
    if depth >= 4 then return false end
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        local sub = it and it.IsInventoryContainer and it:IsInventoryContainer() and it.getInventory and it:getInventory()
        if sub and eachItem(sub, fn, depth + 1) then return true end
    end
    return false
end

local function findOneBoxByType(player, boxType, boxId)
    local inv = player and player:getInventory()
    local found, where = nil, nil
    eachItem(inv, function(it, container)
        if it.getFullType and it:getFullType() == boxType and Catalog.itemId(it) == boxId then
            found, where = it, container
            return true
        end
        return false
    end)
    return found, where
end

local function consumeBox(player, inv, item)
    if not item or not inv then return false end
    local ok=pcall(function() inv:Remove(item) end)
    if not ok then return false end
    local items=inv:getItems()
    if items and items.contains and items:contains(item) then return false end
    syncRemove(player,inv,item)
    return true
end

-- Count only boxes this handler can actually consume (inventory and carried bags).
local function countRemainingBoxes(player, boxType, boxId)
    local normal, rare, legendary = 0, 0, 0
    local inv = player and player:getInventory()
    local matching=0
    eachItem(inv, function(item)
        local ft = item.getFullType and item:getFullType()
        if Catalog.itemId(item)=='default' then
            if ft == "RPGSkillTree.Randombox_Normal" then normal = normal + 1
            elseif ft == "RPGSkillTree.Randombox_Rare" then rare = rare + 1
            elseif ft == "RPGSkillTree.Randombox_Legendary" then legendary = legendary + 1 end
        end
        if ft==boxType and Catalog.itemId(item)==boxId then matching=matching+1 end
        return false
    end)
    if boxId=='default' then matching=normal+rare+legendary end
    return normal, rare, legendary, matching
end

local function giveItem(player, fullType)
    local inv = player and player:getInventory()
    if not inv or type(fullType)~='string' then return nil end
    -- A catalog row alone does not create an item. Verify Build 42's
    -- registered game script before spending the player's box.
    local mgr=ScriptManager and ScriptManager.instance
    if mgr and mgr.FindItem then
        local found=false
        local ok,script=pcall(function() return mgr:FindItem(fullType) end)
        found=ok and script~=nil
        if not found then
            dbg('MISSING script item: '..fullType..'; box not consumed')
            return nil
        end
    end
    local ok,it=pcall(function() return inv:AddItem(fullType) end)
    if not ok or not it then
        dbg('FAILED to create reward item: '..fullType..'; box not consumed')
        return nil
    end
    syncAdd(player, inv, it)
    return it
end

local function rollbackReward(player, it)
    if not it then return end
    local inv=player and player:getInventory()
    if not inv then return end
    pcall(function() inv:Remove(it) end)
    syncRemove(player,inv,it)
end

-------------------------------------------------
-- ✅ 전체 플레이어에게 말풍선 브로드캐스트
-- (클라에서 OnServerCommand로 RandomboxSay 수신 후 player:Say 처리하는 구조 기준)
-------------------------------------------------
local function sayToAllPlayers(text, textKey)
    if not text or text == "" then return end
    if not sendServerCommand then return end

    local plist = getOnlinePlayers and getOnlinePlayers() or nil
    if not plist then return end

    for i = 0, plist:size() - 1 do
        local p = plist:get(i)
        if p then
            sendServerCommand(p, MODULE, "RandomboxSay", { text = tostring(text), textKey = textKey })
        end
    end
end

-------------------------------------------------
-- 핵심 처리
-------------------------------------------------
-- Only the server selects and grants rewards. The client receives display data.
local function sendReveal(player, payload)
    if isMultiplayer and not isMultiplayer() then
        if triggerEvent then triggerEvent("OnServerCommand", MODULE, "RandomboxReveal", payload) end
    elseif sendServerCommand then
        sendServerCommand(player, MODULE, "RandomboxReveal", payload)
    end
end

local function handleOpen(player, args)
    if not player then return end

    local tier    = tostring(args and args.tier or "")
    local boxType = tostring(args and args.boxType or "")
    local count   = Catalog.finite(args and args.count) or 1
    local boxId = tostring(args and args.boxId or 'default')
    if not boxId:match('^[%w_%-]+$') or #boxId > 36 then return end
    -- Deleted custom definitions fall back to the original prize pool, so
    -- existing inventory items never become permanently unusable.
    local prizeId = Catalog.get(boxId) and boxId or 'default' 

    -- Treat the inventory item type as authority; clients cannot choose a loot tier.
    local VALID_BOX_TYPES = {
        ["RPGSkillTree.Randombox_Normal"] = true,
        ["RPGSkillTree.Randombox_Rare"] = true,       -- legacy save items
        ["RPGSkillTree.Randombox_Legendary"] = true,  -- legacy save items
    }
    -- Never trust the client-supplied tier; consume only a real inventory box.
    if not VALID_BOX_TYPES[boxType] then
        dbg("ABORT: invalid boxType " .. tostring(boxType))
        return
    end

    count=math.floor(count)
    if count < 1 then count = 1 end
    if count > 200 then count = 200 end

    dbg("OPEN tier=" .. tier .. " boxType=" .. boxType .. " count=" .. count)

    local opened = 0
    local awarded = {}
    local claimId = Delivery.NewId(args)
    local awardedTiers = {}
    local awardedCounts = {}   -- Survivor PDA 1.0.12: Zombie Blood x5

    for i = 1, count do
        local boxItem, inv=findOneBoxByType(player,boxType,boxId)
        if not boxItem then
            dbg('No more boxes. opened='..opened)
            break
        end
        -- Roll before consumption. Catalog reward definitions are not proof
        -- that an item actually exists in the Build 42 script registry.
        -- PRPGE v0.10.52: Rare/Legendary boxes roll the same pool with higher odds.
        local entry=Catalog.rollRewardEntry(prizeId,nil,boxType)
        local reward=entry and entry.type
        if not reward then
            dbg('ABORT: prize table empty, box not consumed')
            break
        end
        if not Delivery.CanCreate(reward) then
            dbg('MISSING script item: '..tostring(reward)..'; box not consumed')
            break
        end
        if not consumeBox(player,inv,boxItem) then
            dbg('ABORT: box removal failed')
            break
        end
        opened=opened+1
        -- Added to the inventory when the player claims this scene (or after 2 minutes).
        Delivery.Hold(player,claimId,opened,reward,{box=boxType,boxId=boxId,n=Catalog.Count(entry)})
        awarded[#awarded+1]=reward
        awardedCounts[#awarded]=Catalog.Count(entry) or 1
        local rewardTier=Catalog.rewardTier(entry)
        awardedTiers[#awardedTiers+1]=rewardTier
        if rewardTier=='Mythic' then
            sayToAllPlayers('Someone has obtained MYTHIC RPG equipment!','UI_RPG_Randombox_AnnounceMythic')
        elseif rewardTier=='Legendary' then
            sayToAllPlayers('Someone has obtained legendary RPG equipment!','UI_RPG_Randombox_AnnounceLegendary')
        end
    end

    dbg("DONE opened=" .. opened)
    -- One packet per request, even when opening up to 200 boxes.
    -- No roll information is trusted from the client.
    local requestId = tostring(args and args.requestId or "")
    if #requestId > 48 then requestId = "" end
    local remainingNormal, remainingRare, remainingLegendary, matching = countRemainingBoxes(player, boxType, boxId)
    local candidates = {}
    local previewEntries = {}
    local box = Catalog.get(prizeId)
    local Balance = require('PRPGE_BoxBalance')
    local shown = box and (prizeId=='default' and Balance.Reweight(box.rewards,boxType) or box.rewards) or {}
    for _,entry in ipairs(shown) do
        if #candidates>=Catalog.MAX_REWARDS then break end
        candidates[#candidates+1] = entry.type
        previewEntries[#previewEntries+1] = {type=entry.type, tier=Catalog.rewardTier(entry),chance=tonumber(entry.chance) or 0,n=Catalog.Count(entry)}
    end
    sendReveal(player, {
        requestId = requestId,
        claimId = claimId,
        tier = "Normal",
        boxType = boxType,
        boxId = boxId,
        opened = opened,
        rewards = awarded,
        rewardTiers = awardedTiers,
        rewardCounts = awardedCounts,
        previewItems = candidates,
        previewEntries = previewEntries,
        remainingNormal = remainingNormal,
        remainingRare = remainingRare,
        remainingLegendary = remainingLegendary,
        remainingTotal = matching,
        remainingMatching = matching,
    })
end

-- Shared timed actions need this local bridge in singleplayer (there is no
-- remote server connection to receive sendClientCommand).
RPG_SP_OpenRandombox = function(player, args)
    if not isMultiplayer or isMultiplayer() then return false end
    handleOpen(player, args or {})
    return true
end

-------------------------------------------------
-- 커맨드 수신
-------------------------------------------------
Events.OnClientCommand.Add(function(module, command, player, args)
    if module ~= MODULE then return end
    if command ~= "RandomboxOpen" then return end
    handleOpen(player, args)
end)

dbg("server loaded")
