













BridgeData = BridgeData or {}
BridgeData.KEY = "NotAlone"
BridgeData.OLD_KEY = "BridgeRin"
BridgeData.LOCAL = "local"
BridgeData.DEFAULT_NAME = "Rin"
BridgeData.DEFAULT_MALE_NAME = "Ren"
BridgeData.NAME_MAX = 20
BridgeData.MODES = { follow = true, wait = true, rest = true, home = true }
BridgeData.MARKER_RANGES = { 250, 500, 750, 1000 }


BridgeData.SANDBOX_PAGE = "StayWithMe"

function BridgeData.sandbox()
    local t = nil
    pcall(function() t = (SandboxVars ~= nil) and SandboxVars[BridgeData.SANDBOX_PAGE] or nil end)
    return t
end

function BridgeData.sandboxNumber(key, default, min, max)
    local t = BridgeData.sandbox()
    local v = (t ~= nil) and tonumber(t[key]) or nil
    if v == nil or v ~= v then v = default end
    if min ~= nil and v < min then v = min end
    if max ~= nil and v > max then v = max end
    return v
end

function BridgeData.markerRangeFor(index)
    if type(index) ~= "number" then return 500 end
    local v = BridgeData.MARKER_RANGES[index]
    if type(v) ~= "number" then return 500 end
    return v
end

function BridgeData.markerRange()
    local index = BridgeData.sandboxNumber("MeetMarkerRange", 2, 1, #BridgeData.MARKER_RANGES)
    return BridgeData.markerRangeFor(index)
end

function BridgeData.sandboxFlag(key, default)
    local t = BridgeData.sandbox()
    local v = (t ~= nil) and t[key] or nil
    if v == nil then return default == true end
    return v == true or v == "true"
end


BridgeData.HORSE_ACTIVE = nil

function BridgeData.horseModActive()
    local cached = BridgeData.HORSE_ACTIVE
    if cached ~= nil then return cached end
    if getActivatedMods == nil then return false end
    local ok, active = pcall(function()
        local mods = getActivatedMods()
        if mods == nil then return nil end
        return mods:contains("Horse") or mods:contains("\\Horse")
    end)
    if not ok or active == nil then return false end
    BridgeData.HORSE_ACTIVE = active == true
    return BridgeData.HORSE_ACTIVE
end


function BridgeData.horseRidingEnabled()
    return BridgeData.horseModActive()
end


BridgeData.KTO_ACTIVE = nil

function BridgeData.ktoActive()
    local cached = BridgeData.KTO_ACTIVE
    if cached ~= nil then return cached end
    if getActivatedMods == nil then return false end
    local ok, active = pcall(function()
        local mods = getActivatedMods()
        if mods == nil then return nil end
        return mods:contains("KeepThemOut") or mods:contains("\\KeepThemOut")
    end)
    if not ok or active == nil then return false end
    BridgeData.KTO_ACTIVE = active == true
    return BridgeData.KTO_ACTIVE
end


BridgeData.DWVF_ACTIVE = nil

function BridgeData.dwvfActive()
    local cached = BridgeData.DWVF_ACTIVE
    if cached ~= nil then return cached end
    if getActivatedMods == nil then return false end
    local ok, active = pcall(function()
        local mods = getActivatedMods()
        if mods == nil then return nil end
        return mods:contains("DeadWorksVehicleFramework") or mods:contains("\\DeadWorksVehicleFramework")
    end)
    if not ok or active == nil then return false end
    if not active then
        BridgeData.DWVF_ACTIVE = false
        return false
    end
    local ready = false
    pcall(function()
        ready = DWVF ~= nil and type(DWVF.ready) == "function" and DWVF.ready() == true
            and DWVCabin ~= nil
    end)
    if ready then BridgeData.DWVF_ACTIVE = true end
    return ready
end











function BridgeData.owner()
    local p = nil
    if getSpecificPlayer ~= nil then p = getSpecificPlayer(0) end
    if p == nil then p = getPlayer() end
    return p
end









function BridgeData.isZombie(z)
    if z == nil then return false end
    local ok, yes = pcall(instanceof, z, "IsoZombie")
    return ok and yes == true
end

function BridgeData.dragged(z)
    local yes = false
    if BridgeData.isZombie(z) then
        pcall(function() yes = z:isReanimatedForGrappleOnly() == true end)
    end
    return yes
end








BridgeData.FRIENDLY_VARS = BridgeData.FRIENDLY_VARS or { "RNPCFriendly" }

function BridgeData.friendlyNpc(z)
    local yes = false
    pcall(function()
        local vars = BridgeData.FRIENDLY_VARS
        for i = 1, #vars do
            if z:getVariableBoolean(vars[i]) then yes = true return end
        end
    end)
    if yes then return true end
    if BridgeQuestSurvivors ~= nil
        and type(BridgeQuestSurvivors.peaceful) == "function"
        and BridgeQuestSurvivors.peaceful(z) then
        return true
    end
    return yes
end








BridgeData.GIRLFRIEND_MARK = "WPCompanion"

function BridgeData.girlfriendPeaceful(z)
    if z == nil then return false end
    local yes = false
    pcall(function()
        if z:getVariableBoolean(BridgeData.GIRLFRIEND_MARK) then yes = true return end
    end)
    if yes then return true end
    pcall(function()
        if z.hasModData == nil or not z:hasModData() then return end
        local data = z:getModData()
        if data ~= nil and data[BridgeData.GIRLFRIEND_MARK] == true then yes = true end
    end)
    return yes
end


BridgeData.FOREIGN_MODDATA = BridgeData.FOREIGN_MODDATA or { "ProjectALifeOwned", "ProjectALifeActor" }





BridgeData.SURVIVOR_MODDATA = "PS_NPC_ID"

function BridgeData.survivorBody(z)
    local yes = false
    pcall(function()
        if z == nil or z.hasModData == nil or not z:hasModData() then return end
        local data = z:getModData()
        if data == nil then return end
        if data[BridgeData.SURVIVOR_MODDATA] ~= nil then yes = true end
    end)
    return yes
end

local function markedForeign(z)
    if BridgeData.survivorBody(z) then return true end
    local yes = false
    pcall(function()
        local data = z:getModData()
        if data == nil then return end
        local keys = BridgeData.FOREIGN_MODDATA
        for i = 1, #keys do
            if data[keys[i]] == true then yes = true return end
        end
    end)
    if yes then return true end
    if BridgeKnoxComp ~= nil and type(BridgeKnoxComp.peaceful) == "function"
        and BridgeKnoxComp.peaceful(z) then return true end
    return false
end











function BridgeData.banditBrain(z, deep)
    if type(BanditBrain) ~= "table" or type(BanditBrain.Get) ~= "function" then return false, nil end
    local npc, brain = false, nil
    pcall(function()
        if z:getVariableBoolean("Bandit") then
            npc = true
            brain = BanditBrain.Get(z)
        end
        if type(brain) ~= "table" and (deep or isServer()) and type(GetBanditClusterData) == "function"
            and type(BanditUtils) == "table" and type(BanditUtils.GetZombieID) == "function" then
            local id = BanditUtils.GetZombieID(z)
            local gmd = GetBanditClusterData(id)
            if type(gmd) == "table" and type(gmd[id]) == "table" then
                npc = true
                brain = gmd[id]
            end
        end
    end)
    if type(brain) ~= "table" then brain = nil end
    return npc, brain
end




function BridgeData.bandit(z, deep)
    local npc, brain = BridgeData.banditBrain(z, deep)
    local hostile = nil
    if brain ~= nil then hostile = brain.hostile == true or brain.hostileP == true end
    return npc, hostile
end



function BridgeData.foreign(z)
    local lw = rawget(_G, "BridgeLivingWorld")
    if type(lw) == "table" and type(lw.isBody) == "function" then
        local ok, yes = pcall(lw.isBody, z)
        if ok and yes == true then return true end
    end
    if markedForeign(z) then return true end
    local npc = BridgeData.banditBrain(z, true)
    return npc
end









function BridgeData.alifeHostile(z)
    local answer = nil
    pcall(function()
        local mod = ProjectALife
        if type(mod) ~= "table" then return end
        local player = BridgeData.owner()
        local data = z:getModData()
        local uid = data ~= nil and data.ProjectALifeUID or nil
        if type(uid) == "string" and type(mod.ActorRegistry) == "table" and type(mod.Relations) == "table"
            and type(mod.Relations.hostileToPlayer) == "function" then
            local read = mod.ActorRegistry.peek or mod.ActorRegistry.read
            local actor = type(read) == "function" and read(uid) or nil
            if type(actor) == "table" then
                answer = mod.Relations.hostileToPlayer(actor, player) == true
                return
            end
        end
        if type(mod.Reputation) == "table" and type(mod.Reputation.statusFor) == "function" then
            local status = mod.Reputation.statusFor(player, z)
            if type(status) == "string" then answer = status == "hostile" end
        end
    end)
    return answer
end







function BridgeData.foreignPeaceful(z, player)
    local dt = rawget(_G, "BridgeDT")
    if type(dt) == "table" and type(dt.peaceful) == "function" then
        local ok, answer = pcall(dt.peaceful, z, player)
        if ok and answer ~= nil then return answer end
    end
    local lw = rawget(_G, "BridgeLivingWorld")
    if type(lw) == "table" and type(lw.peaceful) == "function" then
        local ok, answer = pcall(lw.peaceful, z, player)
        if ok and answer ~= nil then return answer end
    end
    local npc, hostile = BridgeData.bandit(z)
    if npc then return hostile ~= true end
    if not markedForeign(z) then return false end
    return BridgeData.alifeHostile(z) ~= true
end





BridgeData.NPCFW_ACTIVE = nil

function BridgeData.npcfwActive()
    local cached = BridgeData.NPCFW_ACTIVE
    if cached ~= nil then return cached end
    if getActivatedMods == nil then return false end
    local ok, active = pcall(function()
        local mods = getActivatedMods()
        if mods == nil then return nil end
        return mods:contains("ProjectRemnants") or mods:contains("\\ProjectRemnants")
    end)
    if not ok or active == nil then return false end
    BridgeData.NPCFW_ACTIVE = active == true
    return BridgeData.NPCFW_ACTIVE
end

function BridgeData.npcfwNpc(z)
    if z == nil or type(npcfwIsNPC) ~= "function" then return false, nil end
    local isNpc = false
    pcall(function() isNpc = npcfwIsNPC(z) == true end)
    if not isNpc then return false, nil end
    local classification = nil
    if type(npcfwGetClassificationOf) == "function" then
        pcall(function() classification = npcfwGetClassificationOf(z) end)
    end
    return true, classification
end

function BridgeData.npcfwPeaceful(z)
    if not BridgeData.npcfwActive() then return false end
    if z == nil then return false end
    if type(npcfwIsPlayerFactionMember) == "function" then
        local member = false
        pcall(function() member = npcfwIsPlayerFactionMember(z) == true end)
        if member then return true end
    end
    local isNpc, classification = BridgeData.npcfwNpc(z)
    if not isNpc then return false end
    if classification == "COMPANION" or classification == "FACTION"
            or classification == "BASE_RESIDENT" or classification == "NEUTRAL" then
        return true
    end
    if type(npcfwGetAssignmentOf) == "function" then
        local assignment = nil
        pcall(function() assignment = npcfwGetAssignmentOf(z) end)
        if assignment == "BASE_RESIDENT" then return true end
    end
    return false
end

local harmlessAt = setmetatable({}, { __mode = "k" })
local harmlessVal = setmetatable({}, { __mode = "k" })

local function harmlessTick()
    if Bridge ~= nil and tonumber(Bridge.tick) ~= nil then return tonumber(Bridge.tick) end
    if BridgeServer ~= nil and tonumber(BridgeServer.tick) ~= nil then return tonumber(BridgeServer.tick) end
    return nil
end

function BridgeData.harmless(z)
    if z == nil then return false end
    local tick = harmlessTick()
    if tick ~= nil and tick > 0 and harmlessAt[z] == tick then return harmlessVal[z] == true end
    local yes = false
    if BridgeSeatPuppet ~= nil and type(BridgeSeatPuppet.is) == "function" and BridgeSeatPuppet.is(z) then
        yes = true
    else
        yes = BridgeData.dragged(z) or BridgeData.friendlyNpc(z) or BridgeData.girlfriendPeaceful(z)
            or BridgeData.foreignPeaceful(z) or BridgeData.npcfwPeaceful(z)
    end
    if tick ~= nil and tick > 0 then
        harmlessAt[z] = tick
        harmlessVal[z] = yes
    end
    return yes
end


function BridgeData.me()
    if isClient() then
        local p = BridgeData.owner()
        if p == nil then return nil end
        return p:getUsername()
    end
    return BridgeData.LOCAL
end



function BridgeData.cleanName(text)
    if text == nil then return nil end
    text = tostring(text)
    local out = {}
    for i = 1, #text do
        local c = string.byte(text, i)
        if c >= 32 and c ~= 127 then out[#out + 1] = string.sub(text, i, i) end
    end
    text = table.concat(out)
    text = string.gsub(text, "^%s+", "")
    text = string.gsub(text, "%s+$", "")
    if #text > BridgeData.NAME_MAX then text = string.sub(text, 1, BridgeData.NAME_MAX) end
    if text == "" then return nil end
    return text
end

function BridgeData.nameOf(rec)
    if type(rec) ~= "table" then return BridgeData.DEFAULT_NAME end
    if BridgeData.isMale(rec) then
        if rec.maleName ~= nil and rec.maleName ~= "" then return rec.maleName end
        return BridgeData.DEFAULT_MALE_NAME
    end
    if rec.name ~= nil and rec.name ~= "" then return rec.name end
    return BridgeData.DEFAULT_NAME
end

function BridgeData.modeOf(rec)
    if rec ~= nil and BridgeData.MODES[rec.mode] then return rec.mode end
    return "follow"
end





BridgeData.KEEP_SIDES = { behind = true, left = true, right = true }











BridgeData.KEEP_SIDES_ON = false






BridgeData.KEEP_ON = true
BridgeData.FOLLOW_CLOSE_MIN = 1.3
BridgeData.FOLLOW_CLOSE_MAX = 2.3
BridgeData.FOLLOW_FAR_MIN = 2.3
BridgeData.FOLLOW_FAR_MAX = 5.0
BridgeData.FOLLOW_DIST_STEP = 0.1
BridgeData.DEFAULT_FOLLOW_CLOSE_DIST = 1.3
BridgeData.DEFAULT_FOLLOW_FAR_DIST = 2.3

function BridgeData.cleanFollowDist(value, min, max, fallback)
    local n = tonumber(value)
    if n == nil then return fallback end
    if n < min then n = min end
    if n > max then n = max end
    local step = BridgeData.FOLLOW_DIST_STEP
    local factor = math.floor(1 / step + 0.5)
    n = math.floor(n * factor + 0.5) / factor
    if n < min then n = min end
    if n > max then n = max end
    return n
end

function BridgeData.followCloseDistOf(rec)
    return BridgeData.cleanFollowDist(rec ~= nil and rec.followCloseDist or nil,
        BridgeData.FOLLOW_CLOSE_MIN, BridgeData.FOLLOW_CLOSE_MAX, BridgeData.DEFAULT_FOLLOW_CLOSE_DIST)
end

function BridgeData.followFarDistOf(rec)
    return BridgeData.cleanFollowDist(rec ~= nil and rec.followFarDist or nil,
        BridgeData.FOLLOW_FAR_MIN, BridgeData.FOLLOW_FAR_MAX, BridgeData.DEFAULT_FOLLOW_FAR_DIST)
end

function BridgeData.keepAllowed(side)
    if side == "behind" then return true end
    return BridgeData.KEEP_SIDES_ON == true and BridgeData.KEEP_SIDES[side] == true
end

function BridgeData.keepOf(rec)
    if BridgeData.KEEP_ON and rec ~= nil and BridgeData.keepAllowed(rec.keep) then return rec.keep end
    return "behind"
end

function BridgeData.farOf(rec)
    if BridgeData.KEEP_ON ~= true then return false end
    if rec == nil then return true end
    return rec.far ~= false
end


BridgeData.COMBAT_MODES = { bodyguard = true, escort = true, aggressive = true, backup = true, stayback = true }
BridgeData.DEFAULT_COMBAT = "bodyguard"


BridgeData.COMBAT = {
    bodyguard = { rank = "player", engageSelf = 2.5, engageRed = 3.0, targetMax = 6.0, approach = 4.5, leash = 4.0, gunRangePct = 0.35 },
    escort = { rank = "self", engageSelf = 3.0, engageRed = 5.5, targetMax = 9.0, approach = 7.0, leash = 7.0, gunRangePct = 0.55 },
    aggressive = { rank = "self", engageSelf = 4.5, engageRed = 11.0, targetMax = 13.0, approach = 12.0, leash = 12.0, gunRangePct = 1.0 },
    backup = { rank = "player", engageSelf = 2.5, engageRed = 3.0, targetMax = 6.0, approach = 4.5, leash = 4.0, assist = true, gunRangePct = 0.35 },
    stayback = { rank = "self", engageSelf = 0, engageRed = 0, targetMax = 0, approach = 0, leash = 99, passive = true, gunRangePct = 0 },
}

function BridgeData.combatOf(rec)
    if rec ~= nil and BridgeData.COMBAT_MODES[rec.combat] then return rec.combat end
    return BridgeData.DEFAULT_COMBAT
end



















BridgeData.GUN_USES = { always = true, off = true }
BridgeData.DEFAULT_GUN_USE = "always"
BridgeData.AMMO_RESERVES = { free = true, conserve = true, emergency = true }
BridgeData.DEFAULT_AMMO_RESERVE = "free"

BridgeData.OPTIONS = { autoHeal = true, gifts = true, redKit = true, mood = true, sitWithRed = true, xpPopups = false,
    relPopups = false, romance = true, fatigueBar = false, torch = "auto", equipScale = 1, exerciseWithMe = false, homeResources = true,
    homeAmmo = false, homeAllFloors = false, startUnarmed = false,
    gunMelee = true, gunReloadIdle = true, gunMagCare = false, gunUse = "always",
    ammoReserve = "free", lootMenu = true,
    storeMatch = true, storeKeepTools = true, storeKeepMeds = true, storeKeepLight = true,
    storeKeepSeeds = false }
BridgeData.HAIR_MAX = 40
BridgeData.GENDER_SWAP_COOLDOWN = 60
BridgeData.GENDER_COMBAT_GRACE = 15

function BridgeData.optionOf(rec, key)
    if BridgeData.OPTIONS[key] == nil then return false end
    if rec ~= nil and rec[key] ~= nil then return rec[key] == true end
    if key == "romance" then return not BridgeData.sameSex(rec) end
    return BridgeData.OPTIONS[key] == true
end


BridgeData.DOOR_MODES = { off = true, opened = true, all = true }
BridgeData.DEFAULT_FOLLOW_DOOR_MODE = "opened"
BridgeData.DEFAULT_WORK_DOOR_MODE = "all"

function BridgeData.cleanDoorMode(value)
    if type(value) == "string" then value = string.lower(value) end
    if BridgeData.DOOR_MODES[value] then return value end
    return nil
end

function BridgeData.followDoorModeOf(rec)
    if rec ~= nil then
        local mode = BridgeData.cleanDoorMode(rec.followDoorMode)
        if mode ~= nil then return mode end
        if rec.followCloseDoors == true then return "opened" end
        if rec.followCloseDoors == false then return "off" end
    end
    return BridgeData.DEFAULT_FOLLOW_DOOR_MODE
end

function BridgeData.workDoorModeOf(rec)
    if rec ~= nil then
        local mode = BridgeData.cleanDoorMode(rec.workDoorMode)
        if mode ~= nil then return mode end
    end
    return BridgeData.DEFAULT_WORK_DOOR_MODE
end


function BridgeData.cleanGunUse(value)
    if type(value) == "string" then value = string.lower(value) end
    if BridgeData.GUN_USES[value] then return value end
    return nil
end


function BridgeData.gunUseOf(rec)
    if rec ~= nil then
        local mode = BridgeData.cleanGunUse(rec.gunUse)
        if mode ~= nil then return mode end
    end
    return BridgeData.cleanGunUse(BridgeData.OPTIONS.gunUse) or BridgeData.DEFAULT_GUN_USE
end


function BridgeData.cleanAmmoReserve(value)
    if type(value) == "string" then value = string.lower(value) end
    if BridgeData.AMMO_RESERVES[value] then return value end
    return nil
end


function BridgeData.ammoReserveOf(rec)
    if rec ~= nil then
        local mode = BridgeData.cleanAmmoReserve(rec.ammoReserve)
        if mode ~= nil then return mode end
    end
    return BridgeData.cleanAmmoReserve(BridgeData.OPTIONS.ammoReserve) or BridgeData.DEFAULT_AMMO_RESERVE
end


function BridgeData.homeResources(rec)
    return BridgeData.optionOf(rec, "homeResources")
end




BridgeData.TORCH_MODES = { off = true, auto = true }
BridgeData.DEFAULT_TORCH = "off"

function BridgeData.cleanTorchMode(value)
    if type(value) == "string" then value = string.lower(value) end
    if BridgeData.TORCH_MODES[value] then return value end
    return nil
end

function BridgeData.torchMode(rec)
    if rec ~= nil then
        local mode = BridgeData.cleanTorchMode(rec.torch)
        if mode ~= nil then return mode end
    end
    local def = BridgeData.cleanTorchMode(BridgeData.OPTIONS.torch)
    return def or BridgeData.DEFAULT_TORCH
end


BridgeData.EQUIP_SCALES = { 0.75, 1, 1.25, 1.5, 2 }
BridgeData.DEFAULT_EQUIP_SCALE = 1

function BridgeData.cleanEquipScale(value)
    local n = tonumber(value)
    if n == nil or n ~= n then return nil end
    for _, v in ipairs(BridgeData.EQUIP_SCALES) do
        if math.abs(v - n) < 0.001 then return v end
    end
    return nil
end

function BridgeData.equipScale(rec)
    if rec ~= nil then
        local v = BridgeData.cleanEquipScale(rec.equipScale)
        if v ~= nil then return v end
    end
    local def = BridgeData.cleanEquipScale(BridgeData.OPTIONS.equipScale)
    return def or BridgeData.DEFAULT_EQUIP_SCALE
end


BridgeData.AIM_LEVELS = {
    { value = 0, label = "AimSensOff", tip = "AimSensOffTip" },
    { value = 0.5, label = "AimSensLow", tip = "AimSensLowTip" },
    { value = 1, label = "AimSensNormal", tip = "AimSensNormalTip" },
    { value = 2, label = "AimSensHigh", tip = "AimSensHighTip" },
}
BridgeData.AIM_SENSES = {}
for _, lvl in ipairs(BridgeData.AIM_LEVELS) do BridgeData.AIM_SENSES[#BridgeData.AIM_SENSES + 1] = lvl.value end
BridgeData.DEFAULT_AIM_SENSE = 1

function BridgeData.cleanAimSense(value)
    local n = tonumber(value)
    if n == nil or n ~= n then return nil end
    for _, v in ipairs(BridgeData.AIM_SENSES) do
        if math.abs(v - n) < 0.001 then return v end
    end
    return nil
end

function BridgeData.aimSense(rec)
    if rec ~= nil then
        local v = BridgeData.cleanAimSense(rec.aimSense)
        if v ~= nil then return v end
    end
    return BridgeData.DEFAULT_AIM_SENSE
end


BridgeData.LOOT_CATS = {
    { id = "ReceiveTool", label = "LootCatTool" },
    { id = "ReceiveWeapon", label = "LootCatWeapon" },
    { id = "ReceiveGun", label = "LootCatGun" },
    { id = "ReceiveAmmo", label = "LootCatAmmo" },
    { id = "ReceiveMeds", label = "LootCatMeds" },
    { id = "ReceiveFood", label = "LootCatFood" },
    { id = "ReceiveRead", label = "LootCatRead" },
    { id = "ReceiveCloth", label = "LootCatCloth" },
    { id = "ReceiveMaterial", label = "LootCatMaterial" },
    { id = "ReceiveElectronics", label = "LootCatElectronics" },
    { id = "ReceiveContainer", label = "LootCatContainer" },
    { id = "ReceiveFurniture", label = "LootCatFurniture" },
    { id = "ReceiveCigs", label = "LootCatCigs" },
    { id = "ReceiveBooze", label = "LootCatBooze" },
    { id = "ReceiveFuel", label = "LootCatFuel" },
    { id = "ReceiveCleaner", label = "LootCatCleaner" },
    { id = "ReceiveJunk", label = "LootCatJunk" },
    { id = "ReceiveHeavy", label = "LootCatHeavy" },
    { id = "ReceiveItem", label = "LootCatItem" },
}
BridgeData.LOOT_CAT_SET = {}
for _, e in ipairs(BridgeData.LOOT_CATS) do BridgeData.LOOT_CAT_SET[e.id] = true end

BridgeData.LOOT_DEFAULTS = { lootCorpses = true, lootVehicles = true, lootMaxWeight = 0 }

function BridgeData.cleanLootCats(value)
    if type(value) ~= "table" then return nil end
    local out = {}
    for k, v in pairs(value) do
        if BridgeData.LOOT_CAT_SET[k] and v == false then out[k] = false end
    end
    return out
end

function BridgeData.lootCatsOf(rec)
    if type(rec) ~= "table" then return {} end
    if type(rec.lootCats) ~= "table" then rec.lootCats = {} end
    return rec.lootCats
end

function BridgeData.lootCatOn(rec, pool)
    if pool == nil or type(rec) ~= "table" or type(rec.lootCats) ~= "table" then return true end
    return rec.lootCats[pool] ~= false
end

BridgeData.LOOT_POOL_GROUP = {
    ReceiveRotten = "ReceiveFood", ReceiveCanned = "ReceiveFood", ReceiveTreat = "ReceiveFood",
    ReceiveRaw = "ReceiveFood", ReceiveWater = "ReceiveFood", ReceiveTainted = "ReceiveFood",
    ReceiveCooking = "ReceiveFood", ReceiveBait = "ReceiveFood",
    ReceiveCleaning = "ReceiveCleaner", ReceiveCleanWeapon = "ReceiveCleaner",
    ReceiveFireSource = "ReceiveTool", ReceiveTorch = "ReceiveTool", ReceiveTorchEmpty = "ReceiveTool",
    ReceiveBattery = "ReceiveElectronics",
    ReceiveMeleePart = "ReceiveWeapon", ReceiveGun = "ReceiveGun",
    ReceiveGunPart = "ReceiveGun", ReceiveAmmoParts = "ReceiveAmmo",
    DressDirty = "ReceiveCloth", DressBroken = "ReceiveCloth", ReceiveUndies = "ReceiveCloth",
    ReceiveMap = "ReceiveRead",
    ReceiveComic = "ReceiveRead", ReceiveMagazine = "ReceiveRead", ReceiveNewspaper = "ReceiveRead",
    ReceiveSkillBook = "ReceiveRead", ReceiveHottieZ = "ReceiveRead", ReceiveFavoriteBook = "ReceiveRead",
    ReceiveSmokes = "ReceiveCigs",
    ReceiveHousehold = "ReceiveItem",
}

BridgeData.LOOT_CAT_PREFIX = {
    food = "ReceiveFood", cooking = "ReceiveFood", cook = "ReceiveFood", drink = "ReceiveFood",
    beverage = "ReceiveFood", water = "ReceiveFood", perishable = "ReceiveFood",
    med = "ReceiveMeds", medical = "ReceiveMeds", firstaid = "ReceiveMeds", drug = "ReceiveMeds",
    wep = "ReceiveWeapon", weapon = "ReceiveWeapon", gun = "ReceiveGun", ammo = "ReceiveAmmo",
    cloth = "ReceiveCloth", apparel = "ReceiveCloth",
    read = "ReceiveRead", lit = "ReceiveRead",
    cont = "ReceiveContainer", container = "ReceiveContainer",
    tool = "ReceiveTool", craft = "ReceiveMaterial", material = "ReceiveMaterial",
    elec = "ReceiveElectronics", electronics = "ReceiveElectronics",
    fuel = "ReceiveFuel", clean = "ReceiveCleaner", furn = "ReceiveFurniture", junk = "ReceiveJunk",
}

function BridgeData.lootCatPrefix(item)
    if item == nil then return nil end
    local disp = nil
    pcall(function() disp = item:getDisplayCategory() end)
    if type(disp) ~= "string" or disp == "" then return nil end
    local head = string.lower(disp)
    local best, bestLen = nil, 0
    for key, cat in pairs(BridgeData.LOOT_CAT_PREFIX) do
        local n = #key
        if n > bestLen and string.sub(head, 1, n) == key then best, bestLen = cat, n end
    end
    return best
end

function BridgeData.lootPoolAllowed(rec, pool, item)
    if item ~= nil then
        local food, water, booze = false, false, false
        pcall(function() food = item:IsFood() == true end)
        pcall(function() water = item:isWaterSource() == true end)
        pcall(function() booze = item:isAlcoholic() == true end)
        if food or water or booze then
            return BridgeData.lootCatOn(rec, booze and "ReceiveBooze" or "ReceiveFood")
        end
    end
    local cat = nil
    if pool ~= nil and pool ~= "ReceiveItem" then
        cat = BridgeData.LOOT_POOL_GROUP[pool]
        if cat == nil and BridgeData.LOOT_CAT_SET[pool] then cat = pool end
    end
    if cat == nil and item ~= nil then cat = BridgeData.lootCatPrefix(item) end
    if cat == nil and pool ~= nil and BridgeData.LOOT_CAT_SET[pool] then cat = pool end
    if cat == nil then return true end
    return BridgeData.lootCatOn(rec, cat)
end

function BridgeData.storeCatsOf(rec)
    if type(rec) ~= "table" then return {} end
    if type(rec.storeCats) ~= "table" then rec.storeCats = {} end
    return rec.storeCats
end

function BridgeData.storeCatOn(rec, pool)
    if pool == nil or type(rec) ~= "table" or type(rec.storeCats) ~= "table" then return true end
    return rec.storeCats[pool] ~= false
end

function BridgeData.storePoolAllowed(rec, pool, item)
    if item ~= nil then
        local food, water, booze = false, false, false
        pcall(function() food = item:IsFood() == true end)
        pcall(function() water = item:isWaterSource() == true end)
        pcall(function() booze = item:isAlcoholic() == true end)
        if food or water or booze then
            return BridgeData.storeCatOn(rec, booze and "ReceiveBooze" or "ReceiveFood")
        end
    end
    local cat = nil
    if pool ~= nil and pool ~= "ReceiveItem" then
        cat = BridgeData.LOOT_POOL_GROUP[pool]
        if cat == nil and BridgeData.LOOT_CAT_SET[pool] then cat = pool end
    end
    if cat == nil and item ~= nil then cat = BridgeData.lootCatPrefix(item) end
    if cat == nil and pool ~= nil and BridgeData.LOOT_CAT_SET[pool] then cat = pool end
    if cat == nil then return true end
    return BridgeData.storeCatOn(rec, cat)
end

function BridgeData.storeRefKey(ref)
    if type(ref) ~= "table" then return nil end
    local kind = ref.kind
    if kind ~= "obj" and kind ~= "veh" then return nil end
    local x, y, z = tonumber(ref.x), tonumber(ref.y), tonumber(ref.z)
    if x == nil or y == nil or z == nil then return nil end
    if kind == "obj" then
        local o, c = tonumber(ref.o), tonumber(ref.c)
        if o == nil or c == nil or o < 0 or c < -1 then return nil end
        return string.format("obj:%d:%d:%d:%d:%d", math.floor(x), math.floor(y), math.floor(z), math.floor(o), math.floor(c))
    end
    if ref.v == nil or ref.p == nil or tostring(ref.p) == "" then return nil end
    return string.format("veh:%s:%s", tostring(ref.v), tostring(ref.p))
end

function BridgeData.objAtIndex(objs, index)
    if objs == nil then return nil end
    local i = tonumber(index)
    if i == nil or i ~= i then return nil end
    i = math.floor(i)
    if i < 0 then return nil end
    local n = 0
    pcall(function() n = objs:size() end)
    if i >= n then return nil end
    local o = nil
    pcall(function() o = objs:get(i) end)
    return o
end

function BridgeData.containerAtIndex(o, index)
    if o == nil then return nil end
    local i = tonumber(index)
    if i == nil or i ~= i then return nil end
    i = math.floor(i)
    if i < 0 then return nil end
    local n = 0
    pcall(function() n = o:getContainerCount() end)
    if i >= n then return nil end
    local c = nil
    pcall(function() c = o:getContainerByIndex(i) end)
    return c
end

function BridgeData.cleanStoreRefs(value)
    if type(value) ~= "table" then return nil end
    local out, seen = {}, {}
    for i = 1, #value do
        local ref = value[i]
        local key = BridgeData.storeRefKey(ref)
        if key ~= nil and not seen[key] then
            seen[key] = true
            local clean = {
                kind = ref.kind,
                x = math.floor(tonumber(ref.x)),
                y = math.floor(tonumber(ref.y)),
                z = math.floor(tonumber(ref.z)),
            }
            if ref.kind == "obj" then
                clean.o = math.floor(tonumber(ref.o))
                clean.c = math.floor(tonumber(ref.c))
            else
                clean.v = ref.v
                clean.p = tostring(ref.p)
            end
            out[#out + 1] = clean
            if #out >= 128 then break end
        end
    end
    return out
end

function BridgeData.storeRefInList(rec, ref)
    local key = BridgeData.storeRefKey(ref)
    if key == nil or type(rec) ~= "table" or type(rec.storeRefs) ~= "table" then return false end
    for i = 1, #rec.storeRefs do
        if BridgeData.storeRefKey(rec.storeRefs[i]) == key then return true end
    end
    return false
end

function BridgeData.lootOption(rec, key)
    if type(rec) == "table" and rec[key] ~= nil then return rec[key] == true end
    return BridgeData.LOOT_DEFAULTS[key] == true
end

function BridgeData.cleanLootMaxWeight(value)
    local n = tonumber(value)
    if n == nil or n ~= n or n < 0 then return 0 end
    if n > 50 then n = 50 end
    return n
end

function BridgeData.lootMaxWeight(rec)
    if type(rec) == "table" and rec.lootMaxWeight ~= nil then
        return BridgeData.cleanLootMaxWeight(rec.lootMaxWeight)
    end
    return 0
end


BridgeData.MENU_ORDER_IDS = { "cancel", "mind", "talk", "heal", "equip", "wait", "actions", "fight", "guns", "torch", "jobs", "home" }
BridgeData.MENU_ORDER_SET = {}
for _, id in ipairs(BridgeData.MENU_ORDER_IDS) do BridgeData.MENU_ORDER_SET[id] = true end

BridgeData.LEGACY_MENU_ORDERS = {
    { "talk", "heal", "equip", "wait", "actions", "affection", "fight", "guns", "torch", "jobs", "cancel" },
    { "cancel", "talk", "heal", "equip", "wait", "actions", "affection", "fight", "guns", "torch", "jobs" },
    { "talk", "heal", "equip", "wait", "actions", "fight", "guns", "torch", "jobs", "cancel" },
}

function BridgeData.isLegacyMenuOrder(clean)
    if type(clean) ~= "table" then return false end
    for i = 1, #BridgeData.LEGACY_MENU_ORDERS do
        local legacy = {}
        for _, id in ipairs(BridgeData.LEGACY_MENU_ORDERS[i]) do
            if BridgeData.MENU_ORDER_SET[id] then legacy[#legacy + 1] = id end
        end
        if #legacy == #clean then
            local same = true
            for j = 1, #legacy do
                if legacy[j] ~= clean[j] then same = false break end
            end
            if same then return true end
        end
    end
    return false
end

function BridgeData.cleanMenuOrder(value)
    if type(value) ~= "table" then return nil end
    local seen, out = {}, {}
    for _, id in ipairs(value) do
        if type(id) == "string" and BridgeData.MENU_ORDER_SET[id] and not seen[id] then
            seen[id] = true
            out[#out + 1] = id
            if #out >= #BridgeData.MENU_ORDER_IDS then break end
        end
    end
    if #out == 0 then return nil end
    return out
end

function BridgeData.cleanMenuHidden(value)
    if type(value) ~= "table" then return nil end
    local seen = {}
    for _, id in ipairs(value) do
        if type(id) == "string" and BridgeData.MENU_ORDER_SET[id] then seen[id] = true end
    end
    local out = {}
    for _, id in ipairs(BridgeData.MENU_ORDER_IDS) do
        if seen[id] then out[#out + 1] = id end
    end
    return out
end


function BridgeData.menuHidden(rec)
    if type(rec) ~= "table" then return {} end
    local clean = BridgeData.cleanMenuHidden(rec.menuHidden)
    if clean == nil then return {} end
    return clean
end


function BridgeData.menuShown(rec, id)
    local hidden = BridgeData.menuHidden(rec)
    for i = 1, #hidden do
        if hidden[i] == id then return false end
    end
    return true
end


function BridgeData.menuOrder(rec)
    local out, seen = {}, {}
    local clean = nil
    if rec ~= nil then clean = BridgeData.cleanMenuOrder(rec.menuOrder) end
    if clean ~= nil and BridgeData.isLegacyMenuOrder(clean) then clean = nil end
    if clean ~= nil then
        for _, id in ipairs(clean) do
            if not seen[id] then seen[id] = true out[#out + 1] = id end
        end
    end
    for _, id in ipairs(BridgeData.MENU_ORDER_IDS) do
        if not seen[id] then seen[id] = true out[#out + 1] = id end
    end
    return out
end


BridgeData.WORK_ORDER_IDS = { "loot", "animals", "gardening", "doors", "lights", "cleanUp", "clearPlants", "chopTree", "moveCorpses" }
BridgeData.WORK_ORDER_SET = {}
for _, id in ipairs(BridgeData.WORK_ORDER_IDS) do BridgeData.WORK_ORDER_SET[id] = true end


function BridgeData.cleanWorkOrder(value)
    if type(value) ~= "table" then return nil end
    local seen, out = {}, {}
    for _, id in ipairs(value) do
        if type(id) == "string" and BridgeData.WORK_ORDER_SET[id] and not seen[id] then
            seen[id] = true
            out[#out + 1] = id
            if #out >= #BridgeData.WORK_ORDER_IDS then break end
        end
    end
    if #out == 0 then return nil end
    return out
end


function BridgeData.cleanWorkHidden(value)
    if type(value) ~= "table" then return nil end
    local seen = {}
    for _, id in ipairs(value) do
        if type(id) == "string" and BridgeData.WORK_ORDER_SET[id] then seen[id] = true end
    end
    local out = {}
    for _, id in ipairs(BridgeData.WORK_ORDER_IDS) do
        if seen[id] then out[#out + 1] = id end
    end
    return out
end


function BridgeData.workHidden(rec)
    if type(rec) ~= "table" then return {} end
    local clean = BridgeData.cleanWorkHidden(rec.workHidden)
    if clean == nil then return {} end
    return clean
end


function BridgeData.workShown(rec, id)
    local hidden = BridgeData.workHidden(rec)
    for i = 1, #hidden do
        if hidden[i] == id then return false end
    end
    return true
end


function BridgeData.workOrder(rec)
    local out, seen = {}, {}
    local clean = nil
    if rec ~= nil then clean = BridgeData.cleanWorkOrder(rec.workOrder) end
    if clean ~= nil then
        for _, id in ipairs(clean) do
            if not seen[id] then seen[id] = true out[#out + 1] = id end
        end
    end
    for _, id in ipairs(BridgeData.WORK_ORDER_IDS) do
        if not seen[id] then seen[id] = true out[#out + 1] = id end
    end
    return out
end


BridgeData.CHORE_IDS = {
    "tend", "harvest", "animals", "troughs", "clean", "yard", "chop", "deposit",
    "closeWindows", "closeCurtains", "lightsOn", "lightsOff", "corpses",
    "wash", "shower", "bath", "exercise", "sit", "read", "brush", "smoke", "roam",
}
BridgeData.CHORE_SET = {}
for _, id in ipairs(BridgeData.CHORE_IDS) do BridgeData.CHORE_SET[id] = true end

BridgeData.CHORE_DEFAULT_ON = {
    clean = true, wash = true, shower = true, bath = true, exercise = true,
    sit = true, roam = true, deposit = true, closeWindows = true,
    corpses = true, read = true, brush = true,
}

BridgeData.CHORE_LABELS = {
    tend = "ChoreTend", harvest = "ChoreHarvest", animals = "ChoreAnimals",
    troughs = "ChoreTroughs", clean = "ChoreClean", yard = "ChoreYard",
    chop = "ChoreChop", deposit = "ChoreDeposit", wash = "ChoreWash", shower = "ChoreShower",
    bath = "ChoreBath",
    exercise = "ChoreExercise", sit = "ChoreSit", roam = "ChoreRoam",
    closeWindows = "ChoreCloseWindows",
    closeCurtains = "ChoreCloseCurtains",
    lightsOn = "ChoreLightsOn", lightsOff = "ChoreLightsOff",
    corpses = "ChoreCorpses", read = "ChoreRead", brush = "ChoreBrush", smoke = "ChoreSmoke",
}


function BridgeData.cleanChores(value)
    if type(value) ~= "table" then return nil end
    local out = {}
    for k, v in pairs(value) do
        if BridgeData.CHORE_SET[k] and (v == true or v == false) then out[k] = v end
    end
    return out
end


function BridgeData.choresOf(rec)
    if type(rec) ~= "table" then return {} end
    if type(rec.chores) ~= "table" then rec.chores = {} end
    return rec.chores
end


function BridgeData.choreOn(rec, id)
    if id == nil or not BridgeData.CHORE_SET[id] then return false end
    if type(rec) == "table" and type(rec.chores) == "table" then
        local v = rec.chores[id]
        if v == true or v == false then return v end
    end
    return BridgeData.CHORE_DEFAULT_ON[id] == true
end


BridgeData.LIGHT_DEFAULT = { lightsOn = { from = 19, to = 7 }, lightsOff = { from = 7, to = 19 } }


local function cleanHour(v)
    local n = tonumber(v)
    if n == nil or n ~= n then return nil end
    n = math.floor(n)
    if n < 0 then n = 0 end
    if n > 23 then n = 23 end
    return n
end


function BridgeData.cleanLightHours(value)
    if type(value) ~= "table" then return nil end
    local out = {}
    for _, id in ipairs({ "lightsOn", "lightsOff" }) do
        local sub = value[id]
        if type(sub) == "table" then
            local from = cleanHour(sub.from)
            local to = cleanHour(sub.to)
            if from ~= nil and to ~= nil then out[id] = { from = from, to = to } end
        end
    end
    if out.lightsOn == nil and out.lightsOff == nil then return nil end
    return out
end


function BridgeData.lightHoursOf(rec)
    local out = {}
    for _, id in ipairs({ "lightsOn", "lightsOff" }) do
        local def = BridgeData.LIGHT_DEFAULT[id]
        out[id] = { from = def.from, to = def.to }
    end
    local clean = nil
    if type(rec) == "table" then clean = BridgeData.cleanLightHours(rec.lightHours) end
    if clean ~= nil then
        for id, sub in pairs(clean) do out[id] = { from = sub.from, to = sub.to } end
    end
    return out
end


function BridgeData.lightWindowOf(rec, id)
    if id ~= "lightsOn" and id ~= "lightsOff" then return nil, nil end
    local hours = BridgeData.lightHoursOf(rec)
    local sub = hours[id]
    if sub == nil then return nil, nil end
    return sub.from, sub.to
end


BridgeData.HUTCH_FERT_CAP_DEFAULT = 5
BridgeData.HUTCH_FERT_CAP_MAX = 5


function BridgeData.cleanHutchFertCap(value)
    local n = tonumber(value)
    if n == nil or n ~= n then return nil end
    n = math.floor(n)
    if n < 0 then n = 0 end
    if n > BridgeData.HUTCH_FERT_CAP_MAX then n = BridgeData.HUTCH_FERT_CAP_MAX end
    return n
end


function BridgeData.hutchFertCap(rec)
    if type(rec) == "table" and rec.hutchFertCap ~= nil then
        local v = BridgeData.cleanHutchFertCap(rec.hutchFertCap)
        if v ~= nil then return v end
    end
    return BridgeData.HUTCH_FERT_CAP_DEFAULT
end


function BridgeData.hutchEggPlan(entries, cap)
    local out = {}
    if type(entries) ~= "table" then return out end
    local keep = BridgeData.cleanHutchFertCap(cap)
    if keep == nil then keep = BridgeData.HUTCH_FERT_CAP_DEFAULT end
    local left = 0
    for i = 1, #entries do
        local e = entries[i]
        if type(e) == "table" then
            if e.fert == true then
                if left < keep then
                    left = left + 1
                else
                    out[#out + 1] = e
                end
            else
                out[#out + 1] = e
            end
        end
    end
    return out
end


BridgeData.HOME_MIN = 4
BridgeData.HOME_MAX = 50
BridgeData.HOME_MIN_FLOOR = 2
BridgeData.HOME_MAX_CEILING = 100
BridgeData.HOME_MAX_FLOORS = 6
BridgeData.HOME_BLD_MAX = 64
BridgeData.CORPSE_MAX = 40


function BridgeData.homeLimits()
    local minSide = BridgeData.sandboxNumber("HomeMinSize", BridgeData.HOME_MIN,
        BridgeData.HOME_MIN_FLOOR, BridgeData.HOME_MAX_CEILING)
    local maxSide = BridgeData.sandboxNumber("HomeMaxSize", BridgeData.HOME_MAX,
        BridgeData.HOME_MIN_FLOOR, BridgeData.HOME_MAX_CEILING)
    minSide = math.floor(minSide)
    maxSide = math.floor(maxSide)
    if minSide < BridgeData.HOME_MIN_FLOOR then minSide = BridgeData.HOME_MIN_FLOOR end
    if maxSide > BridgeData.HOME_MAX_CEILING then maxSide = BridgeData.HOME_MAX_CEILING end
    if maxSide < minSide then maxSide = minSide end
    return minSide, maxSide
end


function BridgeData.cleanHome(t)
    if type(t) ~= "table" then return nil end
    local out = {}
    for _, k in ipairs({ "x", "y", "z", "w", "h" }) do
        local v = tonumber(t[k])
        if v == nil or v ~= v then return nil end
        out[k] = math.floor(v)
    end
    local minSide, maxSide = BridgeData.HOME_MIN_FLOOR, BridgeData.HOME_MAX_CEILING
    if out.w < minSide or out.w > maxSide then return nil end
    if out.h < minSide or out.h > maxSide then return nil end
    local hasLow = t.z1 ~= nil
    local hasHigh = t.z2 ~= nil
    if hasLow ~= hasHigh then return nil end
    if hasLow then
        local z1 = tonumber(t.z1)
        local z2 = tonumber(t.z2)
        if z1 == nil or z2 == nil or z1 ~= z1 or z2 ~= z2 then return nil end
        z1, z2 = math.floor(z1), math.floor(z2)
        if z1 > out.z or out.z > z2 then return nil end
        if z2 - z1 + 1 > BridgeData.HOME_MAX_FLOORS then return nil end
        out.z1, out.z2 = z1, z2
    end
    if type(t.bld) == "string" and #t.bld > 0 and #t.bld <= BridgeData.HOME_BLD_MAX then
        out.bld = t.bld
    end
    return out
end


function BridgeData.homeRange(h, allFloors)
    if type(h) ~= "table" then return nil, nil end
    if allFloors and type(h.z1) == "number" and type(h.z2) == "number" then return h.z1, h.z2 end
    return h.z, h.z
end


function BridgeData.homeHas(h, x, y, z, margin, allFloors)
    if type(h) ~= "table" or x == nil or y == nil or z == nil then return false end
    margin = tonumber(margin) or 0
    local z1, z2 = BridgeData.homeRange(h, allFloors)
    if z1 == nil then return false end
    local fz = math.floor(z)
    if fz < z1 or fz > z2 then return false end
    return x >= (h.x - margin) and x <= (h.x + h.w - 1 + margin)
        and y >= (h.y - margin) and y <= (h.y + h.h - 1 + margin)
end


function BridgeData.buildingIdOf(sq)
    if sq == nil then return nil end
    local b = nil
    local doors = rawget(_G, "BridgeDoors")
    if type(doors) == "table" and type(doors.buildingOf) == "function" then
        local ok, found = pcall(doors.buildingOf, sq)
        if ok then b = found end
    end
    if b == nil then pcall(function() b = sq:getBuilding() end) end
    if b == nil then return nil end
    local id = nil
    pcall(function()
        local def = b:getDef()
        if def ~= nil and type(def.getIDString) == "function" then id = tostring(def:getIDString()) end
        if id == nil or id == "" then id = tostring(b:getID()) end
    end)
    if id == nil or id == "" or id == "0" or id == "nil" then return nil end
    return id
end


function BridgeData.homeBuildingOk(h, sq)
    if type(h) ~= "table" then return false end
    local want = h.bld
    if want == nil then return true end
    local got = BridgeData.buildingIdOf(sq)
    if got == nil then return true end
    return got == want
end


function BridgeData.homeOf(rec)
    if type(rec) ~= "table" then return nil end
    return rec.home
end


function BridgeData.cleanCorpseSpot(t)
    if type(t) ~= "table" then return nil end
    local out = {}
    for _, k in ipairs({ "x", "y", "z" }) do
        local v = tonumber(t[k])
        if v == nil or v ~= v then return nil end
        out[k] = math.floor(v)
    end
    local w = tonumber(t.w)
    local h = tonumber(t.h)
    out.w = (w ~= nil and w == w) and math.floor(w) or 1
    out.h = (h ~= nil and h == h) and math.floor(h) or 1
    if out.w < 1 then out.w = 1 end
    if out.h < 1 then out.h = 1 end
    if out.w > BridgeData.CORPSE_MAX then out.w = BridgeData.CORPSE_MAX end
    if out.h > BridgeData.CORPSE_MAX then out.h = BridgeData.CORPSE_MAX end
    return out
end


function BridgeData.cleanBed(t)
    if type(t) ~= "table" then return nil end
    local out = {}
    for _, k in ipairs({ "x", "y", "z" }) do
        local v = tonumber(t[k])
        if v == nil or v ~= v then return nil end
        out[k] = math.floor(v)
    end
    return out
end


function BridgeData.corpseHas(spot, x, y, z, margin)
    if type(spot) ~= "table" or x == nil or y == nil or z == nil then return false end
    if math.floor(z) ~= spot.z then return false end
    margin = tonumber(margin) or 0
    local w = tonumber(spot.w) or 1
    local h = tonumber(spot.h) or 1
    return x >= (spot.x - margin) and x <= (spot.x + w - 1 + margin)
        and y >= (spot.y - margin) and y <= (spot.y + h - 1 + margin)
end


function BridgeData.corpseSpotOf(rec)
    if type(rec) ~= "table" then return nil end
    return rec.corpseSpot
end


function BridgeData.sameSex(rec)
    local fem = nil
    pcall(function() fem = BridgeData.owner():isFemale() end)
    if fem == nil then return false end
    return fem == BridgeData.isFemale(rec)
end







BridgeData.GENDERS = { female = true, male = true }
BridgeData.DEFAULT_GENDER = "female"

function BridgeData.cleanGender(value)
    if value == "male" then return "male" end
    return "female"
end

function BridgeData.genderOf(rec)
    if type(rec) == "table" and rec.gender == "male" then return "male" end
    return "female"
end

function BridgeData.isFemale(rec)
    return BridgeData.genderOf(rec) == "female"
end

function BridgeData.isMale(rec)
    return BridgeData.genderOf(rec) == "male"
end

BridgeData.VOICE_TYPE_MAX = 15
BridgeData.VOICE_PITCH_MIN = -100
BridgeData.VOICE_PITCH_MAX = 100
BridgeData.VOICE_NAME_MAX = 48
BridgeData.VOICE_PREFIX_MAX = 48

local function voiceGender(value)
    if value == "male" or value == "female" then return value end
    return BridgeData.genderOf(value)
end

function BridgeData.defaultVoice(rec)
    if voiceGender(rec) == "male" then
        return { name = "Bob", prefix = "VoiceMale", type = 0, pitch = 0 }
    end
    return { name = "Kate", prefix = "VoiceFemale", type = 0, pitch = 0 }
end

function BridgeData.cleanVoice(value, gender)
    if type(value) ~= "table" then return nil end
    local def = BridgeData.defaultVoice(gender or "female")
    local out = { name = def.name, prefix = def.prefix, type = 0, pitch = 0 }

    if value.name ~= nil then
        if type(value.name) ~= "string" then return nil end
        if value.name ~= "" then
            if #value.name > BridgeData.VOICE_NAME_MAX then return nil end
            if string.find(value.name, "[%z\1-\31]") ~= nil then return nil end
            out.name = value.name
        end
    end

    if value.prefix ~= nil then
        if type(value.prefix) ~= "string" then return nil end
        if value.prefix ~= "" then
            if #value.prefix > BridgeData.VOICE_PREFIX_MAX then return nil end
            if string.find(value.prefix, "[^%w_]") ~= nil then return nil end
            out.prefix = value.prefix
        end
    end

    if value.type ~= nil then
        local v = tonumber(value.type)
        if v == nil or v ~= v then return nil end
        v = math.floor(v)
        if v < 0 then v = 0 end
        if v > BridgeData.VOICE_TYPE_MAX then v = BridgeData.VOICE_TYPE_MAX end
        out.type = v
    end

    if value.pitch ~= nil then
        local v = tonumber(value.pitch)
        if v == nil or v ~= v then return nil end
        v = math.floor(v + 0.5)
        if v < BridgeData.VOICE_PITCH_MIN then v = BridgeData.VOICE_PITCH_MIN end
        if v > BridgeData.VOICE_PITCH_MAX then v = BridgeData.VOICE_PITCH_MAX end
        out.pitch = v
    end

    return out
end

function BridgeData.voiceOf(rec)
    local app = BridgeData.appearanceOf(rec)
    local voice = nil
    if app ~= nil then voice = BridgeData.cleanVoice(app.voice, BridgeData.genderOf(rec)) end
    if voice ~= nil then return voice end
    return BridgeData.defaultVoice(rec)
end

function BridgeData.voiceText(rec)
    local voice = BridgeData.voiceOf(rec)
    return string.format("name=%s prefix=%s type=%d pitch=%d",
        tostring(voice.name), tostring(voice.prefix), voice.type, voice.pitch)
end

function BridgeData.voicePrefix(rec)
    return BridgeData.voiceOf(rec).prefix
end




BridgeData.GENDERED_KEYS = {
    Need_Axe = true, Need_CleanImplement = true, Need_Cleaner = true, Need_CleanSupplies = true,
    Talk_Thanks = true, Talk_Comfort = true, Rel_Crush = true, InvAssign = true, LookDefault = true,
    TalkCantBusy = true, TalkCantRepeat = true, TalkCantFull = true, TalkCantAfterFight = true,
    TalkCantPhysicalFull = true,
    CombatAggressive = true, CombatAggressiveTip = true, CombatGuardTip = true,
    OptAutoHeal = true, OptAutoHealTip = true, OptGifts = true,
    OptGiftsTip = true, OptRedKitTip = true, OptMoodTip = true, OptXpPopupsTip = true, OptRelPopupsTip = true, OptRomanceTip = true,
    OptFatigueBar = true, OptFatigueBarTip = true,
    OptSitWithRed = true, OptSitWithRedTip = true,
    OptExerciseWithMe = true, OptExerciseWithMeTip = true,
    ExerciseCombatTip = true, ExerciseTiredTip = true, ExerciseNotice = true,
    OptHomeResources = true, OptHomeResourcesTip = true,
    OptTorchTip = true,
    OptEquipScale = true, OptEquipScaleTip = true,
    SetBed = true, ClearBed = true, HerBed = true,
}

function BridgeData.text(key, a, b)
    local full = key
    if BridgeData.GENDERED_KEYS[key] and type(Bridge) == "table" and BridgeData.isMale(Bridge.store) then
        local alt = nil
        pcall(function() alt = getTextOrNull("IGUI_NotAlone_" .. key .. "Male") end)
        if type(alt) == "string" and alt ~= "" and alt ~= ("IGUI_NotAlone_" .. key .. "Male") then full = key .. "Male" end
    end
    local out = key
    pcall(function()
        if b ~= nil then out = getText("IGUI_NotAlone_" .. full, a, b)
        elseif a ~= nil then out = getText("IGUI_NotAlone_" .. full, a)
        else out = getText("IGUI_NotAlone_" .. full) end
    end)
    return out
end



function BridgeData.appearanceOf(rec)
    if type(rec) ~= "table" then return {} end
    if rec.gender == "male" then
        if type(rec.male) ~= "table" then rec.male = {} end
        return rec.male
    end
    return rec
end


function BridgeData.cleanHair(text)
    if type(text) ~= "string" or text == "" or #text > BridgeData.HAIR_MAX then return nil end
    if string.find(text, "[^%w_]") ~= nil then return nil end
    return text
end

BridgeData.DEFAULT_HAIR = "Grungey02"
BridgeData.DEFAULT_MALE_HAIR = "Bald"

function BridgeData.hairOf(rec)
    local app = BridgeData.appearanceOf(rec)
    local hair = app ~= nil and BridgeData.cleanHair(app.hair) or nil
    local male = BridgeData.isMale(rec)
    local fallback = male and BridgeData.DEFAULT_MALE_HAIR or BridgeData.DEFAULT_HAIR
    if hair == nil then return fallback end
    if type(BridgeWindow) == "table" and type(BridgeWindow.hairStyles) == "function" then
        local ok, list = pcall(BridgeWindow.hairStyles, male and "male" or "female")
        if ok and type(list) == "table" and #list > 0 then
            for _, entry in ipairs(list) do
                if entry.id == hair then return hair end
            end
            return fallback
        end
    end
    return hair
end

BridgeData.DEFAULT_SKIN = "FemaleBody01"
BridgeData.SKINS = { "FemaleBody01", "FemaleBody02", "FemaleBody03", "FemaleBody04", "FemaleBody05" }
BridgeData.DEFAULT_MALE_SKIN = "MaleBody01"
BridgeData.MALE_SKINS = { "MaleBody01", "MaleBody02", "MaleBody03", "MaleBody04", "MaleBody05" }
BridgeData.DEFAULT_HAIR_COLOR = { r = 0.55, g = 0.12, b = 0.12 }
BridgeData.DEFAULT_MALE_HAIR_COLOR = { r = 0.16, g = 0.09, b = 0.05 }


function BridgeData.cleanSkinFor(text, gender)
    if type(text) ~= "string" then return nil end
    local list = (gender == "male") and BridgeData.MALE_SKINS or BridgeData.SKINS
    for i = 1, #list do
        if list[i] == text then return text end
    end
    return nil
end


function BridgeData.cleanSkin(text)
    return BridgeData.cleanSkinFor(text, "female") or BridgeData.cleanSkinFor(text, "male")
end

function BridgeData.skinOf(rec)
    local gender = BridgeData.genderOf(rec)
    local app = BridgeData.appearanceOf(rec)
    local skin = app ~= nil and BridgeData.cleanSkinFor(app.skin, gender) or nil
    if skin ~= nil then return skin end
    return gender == "male" and BridgeData.DEFAULT_MALE_SKIN or BridgeData.DEFAULT_SKIN
end

function BridgeData.skinsFor(gender)
    return (gender == "male") and BridgeData.MALE_SKINS or BridgeData.SKINS
end

BridgeData.ANIM_SETS = {
    { id = "default", label = "Default", mod = nil },
    { id = "female_idle", label = "Female Idle", mod = "SauceFemaleIdle" },
    { id = "female_anim", label = "Female Animations", mod = "SauceFemaleIdleWalkRun" },
    { id = "female_animations", label = "Female Animations (Full Set)", mod = "Female animations" },
}

BridgeData.ANIM_SET_VARS = {
    "SWMFemaleIdle",
    "SWMFemaleBobWalkSlow",
    "SWMFemaleKateWalk",
    "SWMFemaleKateRun",
    "SWMFemaleKateWalkSlow",
}

function BridgeData.cleanAnimSet(text)
    if type(text) ~= "string" or text == "" then return nil end
    for _, entry in ipairs(BridgeData.ANIM_SETS) do
        if entry.id == text then return text end
    end
    return nil
end

function BridgeData.animSetOf(rec)
    local app = BridgeData.appearanceOf(rec)
    local id = app ~= nil and BridgeData.cleanAnimSet(app.animSet) or nil
    if id == nil then return "default" end
    if id ~= "default" then
        local entry = nil
        for _, item in ipairs(BridgeData.ANIM_SETS) do
            if item.id == id then entry = item break end
        end
        if entry ~= nil and entry.mod ~= nil and not BridgeData.animSetModActive(entry.mod) then
            return "default"
        end
    end
    return id
end

function BridgeData.animSetVars(id)
    local vars = {}
    if id == "female_idle" then
        vars.SWMFemaleIdle = true
    elseif id == "female_anim" then
        vars.SWMFemaleIdle = true
        vars.SWMFemaleKateWalk = true
        vars.SWMFemaleKateRun = true
    elseif id == "female_animations" then
        vars.SWMFemaleIdle = true
        vars.SWMFemaleKateWalk = true
        vars.SWMFemaleKateRun = true
    end
    return vars
end

function BridgeData.animSetModActive(id)
    if type(id) ~= "string" or id == "" then return false end
    BridgeData.ANIM_MOD_ACTIVE = BridgeData.ANIM_MOD_ACTIVE or {}
    local cached = BridgeData.ANIM_MOD_ACTIVE[id]
    if cached ~= nil then return cached end
    if getActivatedMods == nil then return false end
    local ok, active = pcall(function()
        local mods = getActivatedMods()
        if mods == nil then return nil end
        if type(mods) == "table" and type(mods.contains) ~= "function" then
            for _, value in ipairs(mods) do
                if value == id or value == "\\" .. id then return true end
            end
            return false
        end
        return mods:contains(id) or mods:contains("\\" .. id)
    end)
    if not ok or active == nil then return false end
    BridgeData.ANIM_MOD_ACTIVE[id] = active == true
    return BridgeData.ANIM_MOD_ACTIVE[id]
end

function BridgeData.cleanHairColor(t)
    if type(t) ~= "table" then return nil end
    local out = {}
    for _, k in ipairs({ "r", "g", "b" }) do
        local v = tonumber(t[k])
        if v == nil or v ~= v then return nil end
        if v < 0 then v = 0 end
        if v > 1 then v = 1 end
        out[k] = v
    end
    return out
end

function BridgeData.hairColorOf(rec)
    local app = BridgeData.appearanceOf(rec)
    local color = app ~= nil and BridgeData.cleanHairColor(app.hairColor) or nil
    if color ~= nil then return color end
    return BridgeData.isMale(rec) and BridgeData.DEFAULT_MALE_HAIR_COLOR or BridgeData.DEFAULT_HAIR_COLOR
end



BridgeData.MUSCLE_MAX = 2


local function spnccData()
    if BridgeData._spnccData ~= nil then return BridgeData._spnccData or nil end
    local ok, mod = pcall(require, "CharacterCustomisation/SPNCC_Data")
    BridgeData._spnccData = (ok and type(mod) == "table") and mod or false
    return BridgeData._spnccData or nil
end


function BridgeData.skinIndex(rec)
    local n = tonumber(string.match(BridgeData.skinOf(rec), "(%d+)$")) or 1
    return n - 1
end


function BridgeData.spnccFaces(gender)
    BridgeData._faces = BridgeData._faces or {}
    local key = (gender == "male") and "male" or (gender == "female") and "female" or "all"
    if BridgeData._faces[key] ~= nil then return BridgeData._faces[key] or nil end
    local d = spnccData()
    local out = {}
    local function add(src)
        if type(src) ~= "table" then return end
        for _, v in pairs(src) do
            if type(v) == "table" and type(v.name) == "string" and v.name ~= "" then out[#out + 1] = v end
        end
    end
    if d ~= nil then
        if gender == "male" then add(d.MaleFaces)
        elseif gender == "female" then add(d.FemaleFaces)
        else add(d.MaleFaces) add(d.FemaleFaces) end
    end
    if #out == 0 then
        BridgeData._faces[key] = false
        return nil
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    BridgeData._faces[key] = out
    return out
end


function BridgeData.spnccDetails(gender)
    BridgeData._details = BridgeData._details or {}
    local key = (gender == "male") and "male" or (gender == "female") and "female" or "all"
    if BridgeData._details[key] ~= nil then return BridgeData._details[key] or nil end
    local d = spnccData()
    if d == nil or type(d.BodyDetails) ~= "table" then
        BridgeData._details[key] = false
        return nil
    end
    local out = {}
    for _, v in pairs(d.BodyDetails) do
        if type(v) == "table" and type(v.name) == "string" and v.name ~= "" then
            local female = (v.female ~= false)
            local male = (v.male ~= false)
            local ok
            if gender == "male" then ok = male
            elseif gender == "female" then ok = female
            else ok = (male or female) end
            if ok then out[#out + 1] = v end
        end
    end
    if #out == 0 then
        BridgeData._details[key] = false
        return nil
    end
    table.sort(out, function(a, b) return (a.sort or "b") .. a.name < (b.sort or "b") .. b.name end)
    BridgeData._details[key] = out
    return out
end


function BridgeData.spnccMuscle(gender)
    local d = spnccData()
    if d == nil or type(d.Muscle) ~= "table" then return nil end
    if gender == "male" then return d.Muscle[1] end
    return d.Muscle[2]
end


function BridgeData.spnccMuscleTypes()
    local d = spnccData()
    if d == nil or type(d.Muscle) ~= "table" then return nil end
    return d.Muscle
end


function BridgeData.spnccOn(gender)
    return BridgeData.spnccFaces(gender) ~= nil or BridgeData.spnccDetails(gender) ~= nil
end


function BridgeData.makeupList()
    if BridgeData._makeup ~= nil then return BridgeData._makeup or nil end
    local defs = rawget(_G, "MakeUpDefinitions")
    if defs == nil or type(defs.makeup) ~= "table" then
        BridgeData._makeup = false
        return nil
    end
    local out = {}
    for _, m in ipairs(defs.makeup) do
        if type(m.item) == "string" and m.item ~= "" then
            out[#out + 1] = { item = m.item, category = m.category or "FullFace", name = m.name }
        end
    end
    if #out == 0 then
        BridgeData._makeup = false
        return nil
    end
    BridgeData._makeup = out
    return out
end


function BridgeData.makeupMeta(itemType)
    for _, m in ipairs(BridgeData.makeupList() or {}) do
        if m.item == itemType then return m end
    end
    return nil
end


local function asList(t)
    if type(t) ~= "table" then return nil end
    local out = {}
    local n = #t
    if n > 0 then
        for i = 1, n do out[i] = t[i] end
        return out
    end
    local i = 1
    while true do
        local v = t[i]
        if v == nil then v = t[tostring(i)] end
        if v == nil then break end
        out[i] = v
        i = i + 1
    end
    return out
end


local function tokenOk(name)
    return type(name) == "string" and name ~= "" and #name <= 64 and string.find(name, "[^%w_]") == nil
end


function BridgeData.cleanMakeup(list)
    list = asList(list)
    if list == nil then return nil end
    local out, seen = {}, {}
    if BridgeData.makeupList() == nil then
        for _, itemType in ipairs(list) do
            if type(itemType) == "string" and string.find(itemType, "^[%w_]+%.[%w_]+$") ~= nil and not seen[itemType] then
                seen[itemType] = true
                out[#out + 1] = itemType
            end
        end
        return out
    end
    for _, itemType in ipairs(list) do
        local m = BridgeData.makeupMeta(itemType)
        if m ~= nil and not seen[m.category] then
            seen[m.category] = true
            out[#out + 1] = itemType
        end
    end
    return out
end


function BridgeData.makeupOf(rec)
    local app = BridgeData.appearanceOf(rec)
    return BridgeData.cleanMakeup(app ~= nil and app.makeup or nil) or {}
end


function BridgeData.spnccTexture(entry, skinIndex)
    if type(entry) ~= "table" then return skinIndex or 0 end
    if type(entry.textures) == "table" then
        if #entry.textures == 1 then return entry.textures[1] end
        if #entry.textures >= 5 then return entry.textures[(skinIndex or 0) + 1] end
    end
    local off = tonumber(entry.textureOffset) or 0
    if off < 0 then off = 0 end
    return (skinIndex or 0) + off
end


function BridgeData.faceEntry(rec)
    local gender = BridgeData.genderOf(rec)
    local app = BridgeData.appearanceOf(rec)
    local name = app ~= nil and app.face or nil
    if type(name) ~= "string" or name == "" then return nil end
    local function findIn(list)
        for _, e in ipairs(list or {}) do
            if e.name == name then return e end
        end
        return nil
    end
    return findIn(BridgeData.spnccFaces(gender)) or findIn(BridgeData.spnccFaces(nil))
end


function BridgeData.detailEntries(rec)
    local out = {}
    local app = BridgeData.appearanceOf(rec)
    local wanted = asList(app ~= nil and app.details or nil) or {}
    for _, e in ipairs(BridgeData.spnccDetails(BridgeData.genderOf(rec)) or {}) do
        for _, n in ipairs(wanted) do
            if n == e.name then out[#out + 1] = e break end
        end
    end
    return out
end


function BridgeData.cleanFace(name, gender)
    if name == nil or name == "" then return nil end
    if type(name) ~= "string" then return nil end
    local faces = BridgeData.spnccFaces(gender)
    if faces == nil then
        if tokenOk(name) then return name end
        return nil
    end
    for _, e in ipairs(faces) do
        if e.name == name then return name end
    end
    if gender ~= nil then
        for _, e in ipairs(BridgeData.spnccFaces(nil) or {}) do
            if e.name == name then return name end
        end
    end
    return nil
end


function BridgeData.cleanDetails(list, gender)
    list = asList(list)
    if list == nil then return nil end
    local catalog = BridgeData.spnccDetails(gender)
    local seen, out = {}, {}
    if catalog == nil then
        for _, n in ipairs(list) do
            if tokenOk(n) and not seen[n] then
                seen[n] = true
                out[#out + 1] = n
            end
        end
        return out
    end
    local ok = {}
    for _, e in ipairs(catalog) do ok[e.name] = true end
    for _, n in ipairs(list) do
        if type(n) == "string" and ok[n] and not seen[n] then
            seen[n] = true
            out[#out + 1] = n
        end
    end
    return out
end


function BridgeData.muscleOf(rec)
    local app = BridgeData.appearanceOf(rec)
    local n = app ~= nil and tonumber(app.muscle) or 0
    if n == nil or n ~= n or n < 0 then n = 0 end
    if n > BridgeData.MUSCLE_MAX then n = BridgeData.MUSCLE_MAX end
    return math.floor(n)
end


BridgeData.DEFAULT_BEARD = ""
BridgeData.DEFAULT_MALE_BEARD = "Full"

function BridgeData.cleanBeard(name)
    if name == nil or name == "" then return "" end
    if type(name) ~= "string" then return nil end
    if not tokenOk(name) then return nil end
    return name
end

function BridgeData.beardOf(rec)
    if BridgeData.isFemale(rec) then return "" end
    local app = BridgeData.appearanceOf(rec)

    if app == nil or app.beard == nil then return BridgeData.DEFAULT_MALE_BEARD end
    local b = BridgeData.cleanBeard(app.beard)
    if b ~= nil then return b end
    return BridgeData.DEFAULT_MALE_BEARD
end



function BridgeData.beardColorOf(rec)
    local app = BridgeData.appearanceOf(rec)
    local c = app ~= nil and BridgeData.cleanHairColor(app.beardColor) or nil
    if c ~= nil then return c end
    return BridgeData.hairColorOf(rec)
end







BridgeData.STARTER = {
    female = {

        { t = "Base.Tshirt_WhiteTINT", tint = { 0.13, 0.10, 0.11 } },
        { t = "Base.Trousers_Denim", tc = 1 },
        { t = "Base.Shoes_CowboyBoots_Black" },

        { t = "Base.Belt2" },
        { t = "Base.Jacket_SheepSkin_Navy", alt = "Base.Jacket_PaddedDOWN", altTint = { 0.10, 0.13, 0.25 }, first = true },
    },
    male = {
        { t = "Base.Shirt_Denim", bt = 1 },
        { t = "Base.Trousers_Denim", tc = 1 },
        { t = "Base.Shoes_WorkBoots", bt = 0 },
        { t = "Base.Glasses_Normal", tc = 0 },
        { t = "Base.Belt2" },
    },
}
BridgeData.STARTER_WEAPON = { female = "Base.WoodAxe", male = "Base.PipeWrench" }



function BridgeData.neverSpawned(rec)
    if type(rec) ~= "table" then return false end
    for _, k in ipairs({ "gender", "outfitGiven", "items", "saved", "bodyId", "oldBodyId", "male", "name", "maleName",
        "skin", "hair", "hairColor", "face", "details", "muscle", "makeup", "beltGiven", "armsSet" }) do
        if rec[k] ~= nil then return false end
    end

    if type(rec.rel) == "table" then
        for _, v in pairs(rec.rel) do
            if type(v) == "number" and v ~= 0 then return false end
        end
    end
    return true
end

local function sameColor(a, b)
    return type(a) == "table" and type(b) == "table" and math.abs((a.r or 0) - (b.r or 0)) < 0.01
        and math.abs((a.g or 0) - (b.g or 0)) < 0.01 and math.abs((a.b or 0) - (b.b or 0)) < 0.01
end


function BridgeData.lookUntouched(rec)
    if type(rec) ~= "table" then return false end
    local male = BridgeData.isMale(rec)
    local app = BridgeData.appearanceOf(rec)
    if BridgeData.skinOf(rec) ~= (male and BridgeData.DEFAULT_MALE_SKIN or BridgeData.DEFAULT_SKIN) then return false end
    if BridgeData.hairOf(rec) ~= (male and BridgeData.DEFAULT_MALE_HAIR or BridgeData.DEFAULT_HAIR) then return false end
    if not sameColor(BridgeData.hairColorOf(rec), male and BridgeData.DEFAULT_MALE_HAIR_COLOR or BridgeData.DEFAULT_HAIR_COLOR) then return false end

    if app.hair ~= nil and BridgeData.cleanHair(app.hair) == nil then return false end
    if male and app.beard ~= nil and BridgeData.cleanBeard(app.beard) == nil then return false end
    if app.face ~= nil and app.face ~= "" then return false end
    if type(app.details) == "table" and #app.details > 0 then return false end
    if BridgeData.muscleOf(rec) ~= 0 then return false end
    if #BridgeData.makeupOf(rec) > 0 then return false end
    if male then
        if BridgeData.beardOf(rec) ~= BridgeData.DEFAULT_MALE_BEARD then return false end
        if not sameColor(BridgeData.beardColorOf(rec), BridgeData.hairColorOf(rec)) then return false end
    end
    return true
end




function BridgeData.itemsUntouched(rec, gender)
    if type(rec) ~= "table" then return false end

    if rec.saved ~= 1 or rec.items == nil then return rec.items == nil and rec.outfitGiven == nil end
    if type(BridgeItems) ~= "table" or type(BridgeItems.decode) ~= "function" then return false end
    local g = (gender == "male" or gender == "female") and gender or BridgeData.genderOf(rec)
    local have = {}
    for _, r in ipairs(BridgeItems.decode(rec.items)) do
        if r.p ~= nil then return false end
        have[r.t] = (have[r.t] or 0) + 1
    end
    local function take(t)
        if t ~= nil and (have[t] or 0) > 0 then have[t] = have[t] - 1 return true end
        return false
    end
    for _, e in ipairs(BridgeData.STARTER[g]) do
        if not e.first and not take(e.t) then return false end
    end

    local extra = 0
    for _, e in ipairs(BridgeData.STARTER[g]) do
        if e.first and (take(e.t) or take(e.alt)) then extra = extra + 1 end
    end
    if take(BridgeData.STARTER_WEAPON[g]) then extra = extra + 1 end
    for _, n in pairs(have) do if n > 0 then return false end end
    local full = 1
    for _, e in ipairs(BridgeData.STARTER[g]) do if e.first then full = full + 1 end end
    return extra == 0 or extra == full
end




function BridgeData.untouched(rec)
    return BridgeData.itemsUntouched(rec) and BridgeData.lookUntouched(rec)
end


function BridgeData.wants(rec)
    return rec ~= nil and rec.want ~= false
end



function BridgeData.world(owner)
    local md = ModData.getOrCreate(BridgeData.KEY)
    if md.players == nil then md.players = {} end

    if not md.migrated and not isClient() then
        md.migrated = true
        pcall(function()
            if not ModData.exists(BridgeData.OLD_KEY) then return end
            local old = ModData.get(BridgeData.OLD_KEY)
            if old == nil then return end
            local who = old.owner or owner
            if who == nil then return end
            local rec = md.players[who] or {}
            if rec.items == nil and old.items ~= nil then
                BridgeItems.set(rec, old.items)
                rec.saved = old.saved
            end
            if rec.want == nil and old.want ~= nil then rec.want = old.want end
            rec.lastX, rec.lastY, rec.lastZ = old.lastX, old.lastY, old.lastZ

            rec.oldBodyId = old.bodyId
            md.players[who] = rec
        end)
    end
    return md
end


function BridgeData.ownerOf(md, pid)
    if md == nil or md.players == nil or pid == nil then return nil, nil end
    for who, rec in pairs(md.players) do
        if rec.bodyId == pid then return who, rec end
    end
    return nil, nil
end


BridgeData.PREV_MAX = 4
BridgeData.PREV_TTL = 72


function BridgeData.prevNow()
    local h = 0
    pcall(function() h = getGameTime():getWorldAgeHours() end)
    h = tonumber(h)
    if h == nil or h ~= h then h = 0 end
    return h
end


function BridgeData.notePrevBody(rec, pid, x, y, z, restart)
    if rec == nil or type(pid) ~= "number" or pid == 0 then return nil end
    x = tonumber(x) or tonumber(rec.lastBodyX) or tonumber(rec.x)
    y = tonumber(y) or tonumber(rec.lastBodyY) or tonumber(rec.y)
    z = tonumber(z) or tonumber(rec.lastBodyZ) or tonumber(rec.z) or 0
    if x == nil or y == nil then return nil end
    if type(rec.prevBodies) ~= "table" then rec.prevBodies = {} end
    local e = { pid = pid, x = x, y = y, z = z, h = BridgeData.prevNow() }
    if restart == true then e.s = true end
    table.insert(rec.prevBodies, e)
    while #rec.prevBodies > BridgeData.PREV_MAX do table.remove(rec.prevBodies, 1) end
    return e
end


function BridgeData.prevIndex(recs, now)
    local prev, spots = {}, {}
    if type(recs) ~= "table" then return prev, spots end
    now = tonumber(now) or BridgeData.prevNow()
    for who, rec in pairs(recs) do
        if type(rec) == "table" and type(rec.prevBodies) == "table" then
            local keep = {}
            for _, e in ipairs(rec.prevBodies) do
                if type(e) == "table" and type(e.pid) == "number" and type(e.h) == "number"
                        and (e.h <= 0 or now - e.h <= BridgeData.PREV_TTL) then
                    keep[#keep + 1] = e
                    local list = prev[e.pid]
                    if list == nil then list = {} prev[e.pid] = list end
                    list[#list + 1] = { rec = rec, who = who, e = e }
                    spots[#spots + 1] = { rec = rec, who = who, e = e }
                end
            end
            rec.prevBodies = keep
        end
    end
    return prev, spots
end










BridgeData.REL_KEYS = { f = { -100, 100 }, r = { 0, 100 }, days = { 0, 100000 }, hours = { 0, 24 },
    day = { 0, 1000000 }, gainF = { -100, 100 }, gainR = { -100, 100 }, giftAt = { 0, 100000000 },
    seen = { 0, 100000000 }, askAt = { 0, 100000000 }, healAt = { 0, 100000000 },
    valuedAt = { 0, 100000000 },
    dressF = { 0, 100 }, dressR = { 0, 100 },
    giftF = { 0, 100 }, giftR = { 0, 100 },
    llmNegF = { 0, 50 } }


function BridgeData.relOf(rec)
    if rec == nil then return nil end
    if type(rec.rel) ~= "table" then rec.rel = {} end
    local rel = rec.rel
    for k, _ in pairs(BridgeData.REL_KEYS) do
        if type(rel[k]) ~= "number" then rel[k] = 0 end
    end
    return rel
end



function BridgeData.cleanRel(t)
    if type(t) ~= "table" then return nil end
    local out = {}
    for k, range in pairs(BridgeData.REL_KEYS) do
        local v = tonumber(t[k])
        if v ~= nil and v == v then
            if v < range[1] then v = range[1] end
            if v > range[2] then v = range[2] end
            out[k] = v
        else
            out[k] = 0
        end
    end
    return out
end


BridgeData.VISITED_MAX = 200
BridgeData.VISITED_KEY_MAX = 32
BridgeData.VISITED_NAME_MAX = 32

BridgeData.CITIES_MAX = 32
BridgeData.CITY_KEY_MAX = 32

BridgeData.DOOR_IGNORE_MAX = 64


function BridgeData.cleanCities(t)
    if type(t) ~= "table" then return nil end
    local out = {}
    local n = 0
    for k, e in pairs(t) do
        if type(k) == "string" and #k > 0 and #k <= BridgeData.CITY_KEY_MAX and type(e) == "table" then
            local rec = {}
            if e.seen == true then rec.seen = true end
            local a = tonumber(e.lastAge)
            if a ~= nil and a == a and a >= 0 then rec.lastAge = a end
            out[k] = rec
            n = n + 1
        end
    end
    while n > BridgeData.CITIES_MAX do
        local drop = nil
        for k in pairs(out) do drop = k break end
        if drop == nil then break end
        out[drop] = nil
        n = n - 1
    end
    return out
end


function BridgeData.cleanVisited(t)
    if type(t) ~= "table" then return nil end
    local out = {}
    local n = 0
    for k, e in pairs(t) do
        if type(k) == "string" and #k > 0 and #k <= BridgeData.VISITED_KEY_MAX and type(e) == "table" then
            local s = tonumber(e.s)
            if s ~= nil and s == s and s >= 0 then
                local rec = { s = s }
                if e.t == true then rec.t = true end
                if type(e.n) == "string" and #e.n > 0 and #e.n <= BridgeData.VISITED_NAME_MAX then rec.n = e.n end
                out[k] = rec
                n = n + 1
            end
        end
    end
    while n > BridgeData.VISITED_MAX do
        local oldestKey, oldestS = nil, nil
        for k, e in pairs(out) do
            local s = tonumber(e.s) or 0
            if oldestS == nil or s < oldestS then oldestKey, oldestS = k, s end
        end
        if oldestKey == nil then break end
        out[oldestKey] = nil
        n = n - 1
    end
    return out
end


function BridgeData.cleanDoorIgnore(t)
    if type(t) ~= "table" then return nil end
    local out = {}
    local n = 0
    for k, v in pairs(t) do
        if type(k) == "string" and v == true and string.match(k, "^%-?%d+,%-?%d+,%-?%d+[NW]$") ~= nil then
            out[k] = true
            n = n + 1
        end
    end
    while n > BridgeData.DOOR_IGNORE_MAX do
        local drop = nil
        for k in pairs(out) do drop = k break end
        if drop == nil then break end
        out[drop] = nil
        n = n - 1
    end
    return out
end


function BridgeData.cleanCount(n)
    n = tonumber(n)
    if n == nil or n ~= n then return 0 end
    n = math.floor(n)
    if n < 0 then n = 0 end
    if n > 1000000000 then n = 1000000000 end
    return n
end


function BridgeData.cleanLastFight(t)
    if type(t) ~= "table" then return nil end
    local out = {}
    local d = tonumber(t.d)
    if d == nil or d ~= d then d = 0 end
    if d < 0 then d = 0 end
    if d > 3600 then d = 3600 end
    out.d = d
    local p = tonumber(t.p)
    if p == nil or p ~= p then p = 0 end
    p = math.floor(p)
    if p < 0 then p = 0 end
    if p > 200 then p = 200 end
    out.p = p
    out.m = (t.m == "gun") and "gun" or "melee"
    out.h = (t.h == 1 or t.h == true) and 1 or 0
    local a = tonumber(t.a)
    if a == nil or a ~= a then a = 0 end
    if a < 0 then a = 0 end
    if a > 100000000 then a = 100000000 end
    out.a = a
    return out
end


BridgeData.DAY_MAX = 60
BridgeData.DAY_JOB_MAX = 24
BridgeData.DAY_COUNT_MAX = 1000000
BridgeData.JOBS_MAX = 64

function BridgeData.cleanDays(t)
    if type(t) ~= "table" then return nil end
    local out, n = {}, 0
    for k, e in pairs(t) do
        local day = tonumber(k)
        if day ~= nil and day == day and day >= 0 and type(e) == "table" then
            local rec = {}
            for _, f in ipairs({ "kills", "loot", "deposit", "places", "home", "sleep", "care", "gifts" }) do
                local v = tonumber(e[f])
                if v == nil or v ~= v or v < 0 then v = 0 end
                if v > BridgeData.DAY_COUNT_MAX then v = BridgeData.DAY_COUNT_MAX end
                rec[f] = math.floor(v)
            end
            local jobs = {}
            if type(e.jobs) == "table" then
                local jn = 0
                for kind, c in pairs(e.jobs) do
                    if type(kind) == "string" and #kind > 0 and #kind <= 32 then
                        local v = tonumber(c)
                        if v ~= nil and v == v and v > 0 then
                            jobs[kind] = math.min(BridgeData.DAY_COUNT_MAX, math.floor(v))
                            jn = jn + 1
                            if jn >= BridgeData.DAY_JOB_MAX then break end
                        end
                    end
                end
            end
            rec.jobs = jobs
            out[tostring(math.floor(day))] = rec
            n = n + 1
        end
    end
    while n > BridgeData.DAY_MAX do
        local oldestKey, oldestDay = nil, nil
        for k in pairs(out) do
            local d = tonumber(k) or 0
            if oldestDay == nil or d < oldestDay then oldestKey, oldestDay = k, d end
        end
        if oldestKey == nil then break end
        out[oldestKey] = nil
        n = n - 1
    end
    return out
end

function BridgeData.cleanJobs(t)
    if type(t) ~= "table" then return nil end
    local out, n = {}, 0
    for k, v in pairs(t) do
        if type(k) == "string" and #k > 0 and #k <= 32 and v == true then
            out[k] = true
            n = n + 1
            if n >= BridgeData.JOBS_MAX then break end
        end
    end
    return out
end

function BridgeData.cleanFirsts(t)
    if type(t) ~= "table" then return nil end
    local out = {}
    if t.fight == true then out.fight = true end
    if t.kill == true then out.kill = true end
    return out
end

function BridgeData.daysOf(rec)
    if type(rec) ~= "table" then return {} end
    if type(rec.days) ~= "table" then rec.days = {} end
    return rec.days
end

function BridgeData.jobsOf(rec)
    if type(rec) ~= "table" then return {} end
    if type(rec.jobs) ~= "table" then rec.jobs = {} end
    return rec.jobs
end

function BridgeData.firstsOf(rec)
    if type(rec) ~= "table" then return {} end
    if type(rec.firsts) ~= "table" then rec.firsts = {} end
    return rec.firsts
end

function BridgeData.relTier(rel)
    local f = rel and rel.f or 0
    if f < 0 then return "Cold" end
    if f < 20 then return "Known" end
    if f < 45 then return "Pal" end
    if f < 75 then return "Friend" end
    return "Close"
end

if BridgeLog ~= nil and BridgeLog.on() then print("[BridgeData] loaded") end




BridgeData.SKILL_KEYS = { "Strength", "Axe", "Blunt", "SmallBlunt", "LongBlade", "SmallBlade", "Spear", "Maintenance", "Fitness", "Aiming", "Reloading", "Doctor", "Agriculture", "Husbandry" }

BridgeData.SKILL_PERK = { Agriculture = "Farming" }

function BridgeData.perkKey(k)
    local alias = BridgeData.SKILL_PERK[k]
    return alias or k
end

function BridgeData.skillCap(k)
    local cap = nil
    local perk = BridgeData.perkKey(k)
    pcall(function() cap = PerkFactory.getPerk(Perks[perk]):getTotalXpForLevel(10) end)
    return tonumber(cap)
end

function BridgeData.cleanSkills(t)
    if type(t) ~= "table" then return nil end
    local out = {}
    for i = 1, #BridgeData.SKILL_KEYS do
        local k = BridgeData.SKILL_KEYS[i]
        local v = tonumber(t[k])
        if v == nil or v ~= v or v < 0 then v = 0 end
        local cap = BridgeData.skillCap(k)
        if cap ~= nil and v > cap then v = cap end
        out[k] = v
    end
    return out
end


function BridgeData.cleanBookXp(t)
    if type(t) ~= "table" then return nil end
    local out = {}
    for i = 1, #BridgeData.SKILL_KEYS do
        local k = BridgeData.SKILL_KEYS[i]
        local rec = t[k]
        if type(rec) == "table" then
            local m = tonumber(rec.m)
            local max = tonumber(rec.max)
            if m ~= nil and m == m and m >= 1 and m <= 100
                    and max ~= nil and max == max and max >= 0 and max <= 10 then
                out[k] = { m = m, max = max }
            end
        end
    end
    return out
end


function BridgeData.bookXpOf(rec)
    if rec == nil then return nil end
    if type(rec.bookXp) ~= "table" then rec.bookXp = {} end
    return rec.bookXp
end


BridgeData.READ_CATEGORIES = { "fiction", "romance", "horror", "scifi", "crime",
    "religious", "occult", "comic", "magazine", "newspaper", "hottiez", "skill",
    "adventure", "classic", "fantasy", "thriller", "western", "sad",
    "art", "history", "military", "science", "nature", "medical", "cooking", "craft",
    "general", "biography", "business", "cinema", "computer", "diet", "fashion", "golf",
    "legal", "music", "philosophy", "politics", "quackery", "relationship", "self_help",
    "sports", "travel" }
BridgeData.READ_CATEGORY_SET = {}
for i = 1, #BridgeData.READ_CATEGORIES do
    BridgeData.READ_CATEGORY_SET[BridgeData.READ_CATEGORIES[i]] = true
end
BridgeData.BOOKS_READ_MAX = 400


function BridgeData.cleanBooksRead(t)
    if type(t) ~= "table" then return nil end
    local out, n = {}, 0
    for k, v in pairs(t) do
        if type(k) == "string" and #k > 0 and #k <= 96 and type(v) == "table" then
            local p = tonumber(v.p)
            local at = tonumber(v.at)
            if p ~= nil and p == p and p >= 0 and p <= 100000 then
                out[k] = { p = math.floor(p), at = (at ~= nil and at == at and at >= 0) and at or 0,
                    done = v.done == true }
                n = n + 1
            end
        end
        if n >= BridgeData.BOOKS_READ_MAX then break end
    end
    return out
end


function BridgeData.booksReadOf(rec)
    if rec == nil then return nil end
    if type(rec.booksRead) ~= "table" then rec.booksRead = {} end
    return rec.booksRead
end


function BridgeData.cleanFavBook(value)
    if type(value) ~= "string" then return nil end
    if BridgeData.READ_CATEGORY_SET[value] == true then return value end
    return nil
end


function BridgeData.defaultFavBook(gender)
    if gender == "male" then return "general" end
    return "romance"
end


function BridgeData.favBookOf(rec)
    local v = BridgeData.cleanFavBook(rec ~= nil and rec.favBook or nil)
    if v ~= nil then return v end
    return BridgeData.defaultFavBook(BridgeData.genderOf(rec))
end


function BridgeData.skillsOf(rec)
    if rec == nil then return nil end
    if type(rec.skills) ~= "table" then rec.skills = {} end
    local s = rec.skills
    for i = 1, #BridgeData.SKILL_KEYS do
        local k = BridgeData.SKILL_KEYS[i]
        local v = tonumber(s[k])
        if v == nil or v ~= v or v < 0 then s[k] = 0 end
    end
    return s
end




BridgeData.STRENGTH_CARRY = { 15, 16, 17, 18, 20, 21, 23, 24, 25, 27, 29 }

function BridgeData.carryForStrengthLevel(level)
    level = math.max(0, math.min(10, math.floor(tonumber(level) or 0)))
    local bonus = BridgeData.sandboxNumber("CarryCapacityBonus", 0, 0, 20)
    return BridgeData.STRENGTH_CARRY[level + 1] + bonus
end



function BridgeData.levelFromXp(perkKey, xp)
    local p = nil
    local key = BridgeData.perkKey(perkKey)
    pcall(function() p = PerkFactory.getPerk(Perks[key]) end)
    if p == nil then return 0 end
    xp = tonumber(xp) or 0
    local lvl = 0
    for n = 1, 10 do
        local total = nil
        pcall(function() total = p:getTotalXpForLevel(n) end)
        if total == nil or xp < total then break end
        lvl = n
    end
    return lvl
end


function BridgeData.selftest()
    local checks, fails = 0, {}
    local function check(name, got, want)
        checks = checks + 1
        if got ~= want then
            fails[#fails + 1] = string.format("%s got=%s want=%s", name, tostring(got), tostring(want))
        end
    end
    local function markStub(varMark, dataMark, bodyMark)
        local bodyVar = (Bridge ~= nil and Bridge.BODY_VAR) or "NotAloneBody"
        local data = {}
        if dataMark then data[BridgeData.GIRLFRIEND_MARK] = true end
        return {
            getVariableBoolean = function(_, name)
                if name == BridgeData.GIRLFRIEND_MARK then return varMark == true end
                if name == bodyVar then return bodyMark == true end
                return false
            end,
            hasModData = function() return true end,
            getModData = function() return data end,
            isReanimatedForGrappleOnly = function() return false end,
        }
    end
    local okAll, errAll = pcall(function()
        local plain = markStub(false, false, false)
        check("plain girlfriend", BridgeData.girlfriendPeaceful(plain), false)
        check("plain harmless", BridgeData.harmless(plain), false)
        local varOnly = markStub(true, false, false)
        check("variable girlfriend", BridgeData.girlfriendPeaceful(varOnly), true)
        check("variable harmless", BridgeData.harmless(varOnly), true)
        local dataOnly = markStub(false, true, false)
        check("moddata girlfriend", BridgeData.girlfriendPeaceful(dataOnly), true)
        check("moddata harmless", BridgeData.harmless(dataOnly), true)
        local ownBody = markStub(false, false, true)
        check("own body girlfriend", BridgeData.girlfriendPeaceful(ownBody), false)
        check("nil girlfriend", BridgeData.girlfriendPeaceful(nil), false)
        check("bare stub girlfriend", BridgeData.girlfriendPeaceful({}), false)
        check("marker range 1", BridgeData.markerRangeFor(1), 250)
        check("marker range 2", BridgeData.markerRangeFor(2), 500)
        check("marker range 3", BridgeData.markerRangeFor(3), 750)
        check("marker range 4", BridgeData.markerRangeFor(4), 1000)
        check("marker range nil", BridgeData.markerRangeFor(nil), 500)
        check("marker range out of range", BridgeData.markerRangeFor(9), 500)
        check("fert cap nil", BridgeData.cleanHutchFertCap(nil), nil)
        check("fert cap -1", BridgeData.cleanHutchFertCap(-1), 0)
        check("fert cap 6", BridgeData.cleanHutchFertCap(6), 5)
        check("fert cap 3.7", BridgeData.cleanHutchFertCap(3.7), 3)
        check("fert cap x", BridgeData.cleanHutchFertCap("x"), nil)
        check("fert cap default", BridgeData.hutchFertCap({}), 5)
        check("fert cap stored", BridgeData.hutchFertCap({ hutchFertCap = 2 }), 2)
        check("work order default", #BridgeData.workOrder(nil), 9)
        check("work order clean", #BridgeData.cleanWorkOrder({ "doors", "bogus", "loot" }), 2)
        check("work hidden clean", #BridgeData.cleanWorkHidden({ "doors", "bogus" }), 1)
        local function eggEntries(fertCount, normCount)
            local t = {}
            for i = 1, fertCount do t[#t + 1] = { fert = true, index = i } end
            for i = 1, normCount do t[#t + 1] = { fert = false, index = fertCount + i } end
            return t
        end
        check("plan 5 of 6", #BridgeData.hutchEggPlan(eggEntries(6, 0), 5), 1)
        check("plan cap 0", #BridgeData.hutchEggPlan(eggEntries(3, 2), 0), 5)
        check("plan 5 fert 2 norm", #BridgeData.hutchEggPlan(eggEntries(5, 2), 5), 2)
        check("plan cap 3", #BridgeData.hutchEggPlan(eggEntries(5, 0), 3), 2)
    end)
    if not okAll then fails[#fails + 1] = "selftest error: " .. tostring(errAll) end
    if #fails == 0 then return string.format("dataselftest PASS (%d checks)", checks) end
    return string.format("dataselftest FAIL (%d of %d): %s", #fails, checks, table.concat(fails, "; "))
end
