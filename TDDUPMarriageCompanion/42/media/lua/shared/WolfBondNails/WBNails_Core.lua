-- WolfBond Nails Hygiene Module
-- Build 42 cautious module: hidden nail stats, no risky sit/lie states, no animation ownership.
-- Public API table: WolfBondNails

WolfBondNails = WolfBondNails or {}
WolfBondNails.VERSION = "0.1.0"

WolfBondNails.Config = WolfBondNails.Config or {
    FingerGrowthPerDay = 3.5,
    ToeGrowthPerDay = 2.4,
    FingerDirtyGrowthPerDay = 5.0,
    ToeDirtyGrowthPerDay = 4.0,

    GloveBlockFingerGrowth = 85,
    SockWearToeGrowth = 70,
    ShoePainToeGrowth = 85,

    SockWearCooldownHours = 2.0,
    ToePainCooldownHours = 2.0,

    Debug = false,
}

local function wb_clamp(value, low, high)
    value = tonumber(value) or 0
    if value < low then return low end
    if value > high then return high end
    return value
end

function WolfBondNails.clamp(value, low, high)
    return wb_clamp(value, low, high)
end

function WolfBondNails.nowHours()
    if getGameTime then
        return getGameTime():getWorldAgeHours()
    end
    return 0
end

function WolfBondNails.nowDays()
    return WolfBondNails.nowHours() / 24.0
end

function WolfBondNails.say(playerObj, text)
    if not playerObj or not text then return false end
    text = tostring(text)
    if WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say then
        local ok, result = pcall(function() return WolfBond.PairedDialogue.say(playerObj, text, nil) end)
        if ok and result ~= false then return true end
    end
    if playerObj.Say then
        local ok = pcall(function() playerObj:Say(text) end)
        return ok == true
    end
    return false
end

function WolfBondNails.log(text)
    if WolfBondNails.Config.Debug then
        print("[WolfBondNails] " .. tostring(text))
    end
end

function WolfBondNails.ensureData(playerObj)
    if not playerObj then return nil end

    local md = playerObj:getModData()
    md.WolfBondNails = md.WolfBondNails or {}
    local data = md.WolfBondNails

    if data.version == nil then data.version = WolfBondNails.VERSION end
    if data.finger == nil then data.finger = 0 end
    if data.toe == nil then data.toe = 0 end
    if data.fingerDirty == nil then data.fingerDirty = 0 end
    if data.toeDirty == nil then data.toeDirty = 0 end
    if data.lastDay == nil then data.lastDay = WolfBondNails.nowDays() end
    if data.lastMoveX == nil and playerObj.getX then data.lastMoveX = playerObj:getX() end
    if data.lastMoveY == nil and playerObj.getY then data.lastMoveY = playerObj:getY() end
    if data.lastSockWearHour == nil then data.lastSockWearHour = WolfBondNails.nowHours() end
    if data.lastToePainHour == nil then data.lastToePainHour = WolfBondNails.nowHours() end

    return data
end

function WolfBondNails.transmit(playerObj)
    if playerObj then
        pcall(function() playerObj:transmitModData() end)
    end
end

function WolfBondNails.updateGrowth(playerObj)
    local data = WolfBondNails.ensureData(playerObj)
    if not data then return nil end

    local nowDay = WolfBondNails.nowDays()
    local delta = nowDay - (tonumber(data.lastDay) or nowDay)

    if delta <= 0 then return data end
    if delta > 7 then delta = 7 end -- avoid huge jumps after odd save/load states

    data.finger = wb_clamp(data.finger + (delta * WolfBondNails.Config.FingerGrowthPerDay), 0, 100)
    data.toe = wb_clamp(data.toe + (delta * WolfBondNails.Config.ToeGrowthPerDay), 0, 100)
    data.fingerDirty = wb_clamp(data.fingerDirty + (delta * WolfBondNails.Config.FingerDirtyGrowthPerDay), 0, 100)
    data.toeDirty = wb_clamp(data.toeDirty + (delta * WolfBondNails.Config.ToeDirtyGrowthPerDay), 0, 100)
    data.lastDay = nowDay

    WolfBondNails.transmit(playerObj)
    return data
end

function WolfBondNails.getFingerLevel(playerObj)
    local data = WolfBondNails.ensureData(playerObj)
    return data and data.finger or 0
end

function WolfBondNails.getToeLevel(playerObj)
    local data = WolfBondNails.ensureData(playerObj)
    return data and data.toe or 0
end

function WolfBondNails.getStateText(value)
    value = tonumber(value) or 0
    if value >= 96 then return "dangerous" end
    if value >= 85 then return "severe" end
    if value >= 70 then return "overgrown" end
    if value >= 35 then return "noticeable" end
    return "trimmed"
end

function WolfBondNails.getInspectionText(playerObj)
    local data = WolfBondNails.updateGrowth(playerObj)
    if not data then return "Nail condition unavailable." end

    local fingerState = WolfBondNails.getStateText(data.finger)
    local toeState = WolfBondNails.getStateText(data.toe)
    return string.format("Fingernails: %s (%d%%). Toenails: %s (%d%%).",
        fingerState, math.floor(data.finger + 0.5), toeState, math.floor(data.toe + 0.5))
end

function WolfBondNails.hasNailClippers(item)
    if not item then return false end
    return item.getFullType and item:getFullType() == "WolfBondNails.NailClippers"
end

function WolfBondNails.isScissors(item)
    if not item then return false end
    if item.isBroken and item:isBroken() then return false end
    if item.hasTag and ItemTag and ItemTag.SCISSORS and item:hasTag(ItemTag.SCISSORS) then return true end
    local t = item.getType and item:getType() or ""
    return t == "ScissorsBlunt" or t == "ScissorsBluntMedical" or t == "Scissors"
end

function WolfBondNails.isGroomingTool(item)
    return WolfBondNails.hasNailClippers(item) or WolfBondNails.isScissors(item)
end

function WolfBondNails.getToolKind(item)
    if WolfBondNails.hasNailClippers(item) then return "clippers" end
    if WolfBondNails.isScissors(item) then return "scissors" end
    return "unknown"
end

function WolfBondNails.isHandWear(item)
    if not item then return false end

    local loc = nil
    if item.getBodyLocation then loc = item:getBodyLocation() end
    if (loc == nil or tostring(loc) == "") and item.canBeEquipped then loc = item:canBeEquipped() end
    loc = string.lower(tostring(loc or ""))

    if string.find(loc, "hands", 1, true) or string.find(loc, "hand", 1, true) then
        return true
    end

    local typ = item.getType and string.lower(tostring(item:getType())) or ""
    if string.find(typ, "gloves", 1, true) or string.find(typ, "glove", 1, true) then
        return true
    end

    return false
end

function WolfBondNails.shouldBlockGloves(playerObj, item)
    if not playerObj or not item then return false end
    if not WolfBondNails.isHandWear(item) then return false end
    local data = WolfBondNails.updateGrowth(playerObj)
    if not data then return false end
    return data.finger >= WolfBondNails.Config.GloveBlockFingerGrowth
end

function WolfBondNails.getWornItemByLocation(playerObj, needle)
    if not playerObj or not needle then return nil end
    local wornItems = playerObj:getWornItems()
    if not wornItems then return nil end

    needle = string.lower(tostring(needle))

    for i = 0, wornItems:size() - 1 do
        local worn = wornItems:get(i)
        local item = worn and worn:getItem() or nil
        local loc = worn and worn:getLocation() or nil
        if item then
            local itemLoc = item.getBodyLocation and item:getBodyLocation() or nil
            local combined = string.lower(tostring(loc or "") .. " " .. tostring(itemLoc or ""))
            if string.find(combined, needle, 1, true) then
                return item
            end
        end
    end
    return nil
end

function WolfBondNails.getHandsItem(playerObj)
    return WolfBondNails.getWornItemByLocation(playerObj, "hands")
end

function WolfBondNails.getSocksItem(playerObj)
    return WolfBondNails.getWornItemByLocation(playerObj, "socks")
end

function WolfBondNails.getShoesItem(playerObj)
    return WolfBondNails.getWornItemByLocation(playerObj, "shoes")
end

function WolfBondNails.addPain(playerObj, partGroup, amount, scratchChance)
    if not playerObj or not playerObj.getBodyDamage then return end

    local bodyDamage = playerObj:getBodyDamage()
    if not bodyDamage then return end

    local bodyPart = nil

    if partGroup == "hand" then
        if ZombRand and ZombRand(2) == 0 then
            bodyPart = bodyDamage:getBodyPart(BodyPartType.Hand_L)
        else
            bodyPart = bodyDamage:getBodyPart(BodyPartType.Hand_R)
        end
    elseif partGroup == "foot" then
        if ZombRand and ZombRand(2) == 0 then
            bodyPart = bodyDamage:getBodyPart(BodyPartType.Foot_L)
        else
            bodyPart = bodyDamage:getBodyPart(BodyPartType.Foot_R)
        end
    end

    if not bodyPart then return end

    if bodyPart.getAdditionalPain and bodyPart.setAdditionalPain then
        bodyPart:setAdditionalPain(wb_clamp(bodyPart:getAdditionalPain() + (amount or 5), 0, 100))
        if syncBodyPart then syncBodyPart(bodyPart, 0x00400000) end
    end

    if scratchChance and scratchChance > 0 and ZombRand and ZombRand(100) < scratchChance then
        if bodyPart.SetScratchedWeapon then
            bodyPart:SetScratchedWeapon(true)
            if syncBodyPart then syncBodyPart(bodyPart, 0x000218ca) end
        elseif bodyPart.setScratched then
            bodyPart:setScratched(true, true)
            if syncBodyPart then syncBodyPart(bodyPart, 0x000218ca) end
        end
    end
end

function WolfBondNails.trim(playerObj, target, tool)
    local data = WolfBondNails.ensureData(playerObj)
    if not data then return false end

    local toolKind = WolfBondNails.getToolKind(tool)
    local dirtyReduction = toolKind == "clippers" and 80 or 55

    if target == "finger" then
        data.finger = 0
        data.fingerDirty = wb_clamp(data.fingerDirty - dirtyReduction, 0, 100)
        if toolKind == "scissors" and ZombRand and ZombRand(100) < 4 then
            WolfBondNails.say(playerObj, "Ow. Nicked my finger.")
            WolfBondNails.addPain(playerObj, "hand", 8, 3)
        end
    elseif target == "toe" then
        data.toe = 0
        data.toeDirty = wb_clamp(data.toeDirty - dirtyReduction, 0, 100)
        if toolKind == "scissors" and ZombRand and ZombRand(100) < 6 then
            WolfBondNails.say(playerObj, "Ow. That was too close.")
            WolfBondNails.addPain(playerObj, "foot", 8, 3)
        end
    else
        return false
    end

    data.lastDay = WolfBondNails.nowDays()

    -- A tiny stress reward for body-care maintenance.
    if playerObj and playerObj.getStats then
        local stats = playerObj:getStats()
        if stats and stats.getStress and stats.setStress then
            stats:setStress(wb_clamp(stats:getStress() - 0.015, 0, 1))
        end
    end

    WolfBondNails.transmit(playerObj)
    triggerEvent("OnWolfBondNailsChanged", playerObj, data)
    return true
end

function WolfBondNails.getHygienePressure(playerObj)
    -- Future WolfBond hygiene bridge can call this.
    local data = WolfBondNails.updateGrowth(playerObj)
    if not data then return 0 end

    local longPenalty = ((data.finger or 0) * 0.25) + ((data.toe or 0) * 0.15)
    local dirtPenalty = ((data.fingerDirty or 0) * 0.35) + ((data.toeDirty or 0) * 0.25)
    return wb_clamp(longPenalty + dirtPenalty, 0, 100)
end

function WolfBondNails.forEachLocalPlayer(callback)
    if not callback then return end
    for i = 0, 3 do
        local p = getSpecificPlayer and getSpecificPlayer(i) or nil
        if p then callback(p, i) end
    end
end

function WolfBondNails.hourlyUpdate()
    WolfBondNails.forEachLocalPlayer(function(playerObj)
        WolfBondNails.updateGrowth(playerObj)
    end)
end

function WolfBondNails.tenMinuteMovementUpdate()
    WolfBondNails.forEachLocalPlayer(function(playerObj)
        local data = WolfBondNails.updateGrowth(playerObj)
        if not data or not playerObj.getX then return end

        local x = playerObj:getX()
        local y = playerObj:getY()
        local oldX = tonumber(data.lastMoveX) or x
        local oldY = tonumber(data.lastMoveY) or y
        local moved = math.abs(x - oldX) + math.abs(y - oldY)

        data.lastMoveX = x
        data.lastMoveY = y

        if moved < 10 then
            WolfBondNails.transmit(playerObj)
            return
        end

        local nowHour = WolfBondNails.nowHours()

        if data.toe >= WolfBondNails.Config.SockWearToeGrowth then
            local sock = WolfBondNails.getSocksItem(playerObj)
            if sock and sock.getCondition and sock.setCondition then
                local since = nowHour - (tonumber(data.lastSockWearHour) or 0)
                if since >= WolfBondNails.Config.SockWearCooldownHours then
                    local chance = math.floor((data.toe - WolfBondNails.Config.SockWearToeGrowth) * 0.75)
                    if ZombRand and ZombRand(100) < chance then
                        sock:setCondition(math.max(0, sock:getCondition() - 1))
                        if sendItemStats then sendItemStats(sock) end
                        data.lastSockWearHour = nowHour
                    end
                end
            end
        end

        if data.toe >= WolfBondNails.Config.ShoePainToeGrowth then
            local shoes = WolfBondNails.getShoesItem(playerObj)
            if shoes then
                local sincePain = nowHour - (tonumber(data.lastToePainHour) or 0)
                if sincePain >= WolfBondNails.Config.ToePainCooldownHours then
                    local chance = math.floor(8 + ((data.toe - WolfBondNails.Config.ShoePainToeGrowth) * 1.5))
                    if ZombRand and ZombRand(100) < chance then
                        WolfBondNails.say(playerObj, "My toes hurt in these shoes.")
                        WolfBondNails.addPain(playerObj, "foot", 6 + math.floor((data.toe - 80) / 5), 0)
                        data.lastToePainHour = nowHour
                    end
                end
            end
        end

        WolfBondNails.transmit(playerObj)
    end)
end

function WolfBondNails.onCreatePlayer(playerNum, playerObj)
    if not playerObj and getSpecificPlayer then
        playerObj = getSpecificPlayer(playerNum)
    end
    if playerObj then
        WolfBondNails.ensureData(playerObj)
    end
end

Events.OnCreatePlayer.Add(WolfBondNails.onCreatePlayer)
Events.EveryHours.Add(WolfBondNails.hourlyUpdate)
Events.EveryTenMinutes.Add(WolfBondNails.tenMinuteMovementUpdate)
