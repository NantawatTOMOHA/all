-------------------------------------------------
-- RPG_Randombox_DropOnKill.lua (SERVER)
-- 좀비 처치 시 낮은 확률로 랜덤박스 지급 (MP 안전)
-- ✅ 추가:
--   - Legendary 랜덤박스 드랍 시 전체 플레이어에게 말풍선(영어) 브로드캐스트
--     "Someone has obtained a Legendary Random Box."
--   - Ritual Scroll 드랍 (sandbox 0-100%, default 2% per kill)
-------------------------------------------------

local MODULE = "RPGSkillTree"
local BoxChance = require("RPG_Shared_RandomboxChance")
local Catalog = require("RPG_Shared_BoxCatalog")
local ItemFind = require("RPG_Shared_ItemFindChance")

local function dbg(msg)
    print("[RPG Randombox][Drop] " .. tostring(msg))
end

-- ✅ 서버 전용 가드
local function isServerSide()
    local c = (type(isClient) == "function") and isClient() or false
    local s = (type(isServer) == "function") and isServer() or false
    return s or (not c)  -- 전용서버/싱글 true
end

if not isServerSide() then
    return
end

-------------------------------------------------
-- Sandbox-controlled drop odds (default: 2.11%).
-- Single roll; at most one box is awarded per zombie kill.
-------------------------------------------------
local BOX_FULLTYPE = "RPGSkillTree.Randombox_Normal"

-------------------------------------------------
-- ✅ Ritual Scroll 드랍 설정
-------------------------------------------------
local RITUAL_SCROLL_FULLTYPE = "RPGSkillTree.Ritual_Scroll"
-- Default 2% per eligible zombie kill, matching previous releases.
-- Read the sandbox value on each roll (both SP and MP execute this server-side hook).
-- v0.10.101: Ritual Scrolls no longer drop from zombie kills (no world setting either).
local function getRitualScrollChance()
    if true then return 0 end
    local vars = SandboxVars and SandboxVars.RPGSkillTree
    local percent = tonumber(vars and vars.RitualScrollDropPercent)
    if not percent or percent ~= percent or percent == math.huge or percent == -math.huge then
        percent = 0.5
    end
    -- WIP migration: a saved 2% value was the old 1.10.00 default.
    if math.abs(percent - 2.0) < 0.00001 then percent = 0.5 end
    return math.max(0, math.min(100, percent)) / 100.0
end

-------------------------------------------------
-- ✅ 전체 플레이어에게 말풍선 보내기 (브로드캐스트)
-------------------------------------------------
local function sayToAllPlayers(text)
    if not text or text == "" then return end
    if not sendServerCommand then return end

    local plist = getOnlinePlayers and getOnlinePlayers() or nil
    if not plist then return end

    for i = 0, plist:size() - 1 do
        local p = plist:get(i)
        if p then
            sendServerCommand(p, MODULE, "RandomboxSay", { text = tostring(text) })
        end
    end
end

-------------------------------------------------
-- ✅ 인벤 지급 + 동기화 (랜덤박스)
-------------------------------------------------
local function giveBox(player, fullType, tier, boxId)
    if not player or not fullType then return end
    local inv = player:getInventory()
    if not inv then return end

    local item = inv:AddItem(fullType)
    dbg("Give "..tostring(fullType).." => "..tostring(item))

    -- MP 즉시 동기화 (B42.13)
    if item then
        Catalog.markItem(item,boxId or "default")
        if player.sendAddItemToContainer then
            player:sendAddItemToContainer(inv, item)
        elseif sendAddItemToContainer then
            sendAddItemToContainer(inv, item)
        end
    end

    -- ✅ 본인에게 말풍선
    if sendServerCommand then
        sendServerCommand(player, MODULE, "RandomboxSay", { text = "Random Box! Lucky day.", textKey = "UI_RPG_Randombox_Lucky" })
    end


end

-------------------------------------------------
-- ✅ 인벤 지급 + 동기화 (Ritual Scroll)
-------------------------------------------------
local function giveRitualScroll(player)
    if not player then return end
    local inv = player:getInventory()
    if not inv then return end

    local item = inv:AddItem(RITUAL_SCROLL_FULLTYPE)
    dbg("Give "..tostring(RITUAL_SCROLL_FULLTYPE).." => "..tostring(item))

    if item then
        if player.sendAddItemToContainer then
            player:sendAddItemToContainer(inv, item)
        elseif sendAddItemToContainer then
            sendAddItemToContainer(inv, item)
        end
    end

    -- 말풍선은 랜덤박스와 동일 라우터 사용
    if sendServerCommand then
        sendServerCommand(player, MODULE, "RandomboxSay", {
            text = "You obtained a Ritual Scroll.", textKey = "UI_RPG_Randombox_RitualScroll"
        })
    end
end

-------------------------------------------------
-- ✅ 이벤트: 좀비가 죽었을 때
-- (킬러가 IsoPlayer일 때만 처리)
-------------------------------------------------
local function onZombieDead(zombie)
    if not zombie then return end

    -- killer 찾기 (환경 따라 nil일 수 있어 방어)
    local killer = nil
    if zombie.getAttackedBy then killer = zombie:getAttackedBy() end
    if not killer and zombie.getLastHitBy then killer = zombie:getLastHitBy() end

    if not killer or not instanceof(killer, "IsoPlayer") then return end
    if killer.isDead and killer:isDead() then return end
    if not require('PRPGE_KillGuard').First(zombie, 'box') then return end   -- Survivor PDA 1.0.3: one roll per real death

    -------------------------------------------------
    -- Random boxes: MP owns OnZombieDead. In SP the client kill watcher
    -- uses the same shared roll, preventing duplicate drops.
    -------------------------------------------------
    if not (type(isMultiplayer) == "function" and not isMultiplayer()) then
        local tier = Catalog.rollDrop(nil,killer)
        if tier then
            local fullType = BOX_FULLTYPE
            dbg("DROP! tier="..tostring(tier).." to "..tostring(killer.getUsername and killer:getUsername()))
            giveBox(killer, fullType, tier, tier)
        end
    end

    -------------------------------------------------
    -- Ritual Scroll: independent sandbox-controlled chance per kill.
    -------------------------------------------------
    local scrollChance = ItemFind.boost(getRitualScrollChance(),killer)
    local scrollRollOK = false
    if scrollChance >= 1 then
        scrollRollOK = true
    elseif scrollChance > 0 then
        if ZombRandFloat then
            scrollRollOK = (ZombRandFloat(0.0, 1.0) < scrollChance)
        else
            scrollRollOK = (ZombRand(1000000) < math.floor(scrollChance * 1000000))
        end
    end

    if scrollRollOK then
        dbg("RITUAL_SCROLL DROP to "..tostring(killer.getUsername and killer:getUsername()))
        giveRitualScroll(killer)
    end
end

-- 이벤트 등록 (빌드별로 이벤트명이 다를 수 있어 방어적으로)
if Events then
    if Events.OnZombieDead and Events.OnZombieDead.Add then
        Events.OnZombieDead.Add(onZombieDead)
        dbg("Hooked Events.OnZombieDead")
    elseif Events.OnCharacterDeath and Events.OnCharacterDeath.Add then
        -- fallback: 좀비도 CharacterDeath로 들어오는 빌드가 있어 대체
        Events.OnCharacterDeath.Add(function(chr)
            if chr and instanceof(chr, "IsoZombie") then
                onZombieDead(chr)
            end
        end)
        dbg("Hooked Events.OnCharacterDeath (fallback)")
    else
        dbg("WARN: no suitable zombie death event found")
    end
end
