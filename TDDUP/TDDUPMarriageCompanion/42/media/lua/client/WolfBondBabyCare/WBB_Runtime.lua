-- TDDUP HF24 Baby Care integrated client runtime
-- HF24 mechanical consolidation: original auto-load chunks are wrapped independently
-- so top-level locals/returns remain isolated while execution order is preserved.
-- Do not split this file back into Z/ZZZ hotfix filenames.

-- ===== BEGIN ABSORBED SOURCE 001: WBB_ClientBabyCare.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- WolfBondBabyCare client baby-care loop v1.8
        -- Adds baby identity/naming, gender-color baby chatter, natural status lines, birth handoff prompts, and Lua-driven baby cry audio.
        -- Baby needs simulation, feeding, diapering, cleaning, temperature stress, and carrier/hand-hold behavior are preserved.
        
        require "WolfBondBabyCare/WBB_API"
        
        WolfBondBabyCare = WolfBondBabyCare or {}
        WolfBondBabyCare.Client = WolfBondBabyCare.Client or {}
        
        local function now()
            if getGametimeTimestamp then return getGametimeTimestamp() end
            return 0
        end
        
        local function clamp(v, lo, hi)
            v = tonumber(v) or 0
            if v < lo then return lo end
            if v > hi then return hi end
            return v
        end
        
        local function getActualItems(items)
            if ISInventoryPane and ISInventoryPane.getActualItems then
                return ISInventoryPane.getActualItems(items)
            end
            return items or {}
        end
        
        local function getFullTypeSafe(item)
            if not item then return "" end
            if item.getFullType then
                local ok, ft = pcall(function() return item:getFullType() end)
                if ok and ft then return tostring(ft) end
            end
            return ""
        end
        
        local function getDisplayNameSafe(item)
            if not item then return "item" end
            if item.getDisplayName then
                local ok, name = pcall(function() return item:getDisplayName() end)
                if ok and name then return tostring(name) end
            end
            local ft = getFullTypeSafe(item)
            if ft ~= "" then return ft end
            return "item"
        end
        
        local function inventoryHasItem(inv, item)
            if not inv or not item then return false end
            local items = inv:getItems()
            if not items then return false end
            for i = 0, items:size() - 1 do
                if items:get(i) == item then return true end
            end
            return false
        end
        
        local function scriptItemExists(fullType)
            if not fullType or fullType == "" then return false end
            local sm = getScriptManager and getScriptManager() or nil
            if not sm then return true end
            if sm.FindItem then
                local ok, result = pcall(function() return sm:FindItem(fullType) end)
                if ok and result ~= nil then return true end
            end
            if sm.getItem then
                local ok, result = pcall(function() return sm:getItem(fullType) end)
                if ok and result ~= nil then return true end
            end
            return false
        end
        
        local function addReplacement(inv, fullType)
            if not inv or not fullType or fullType == "" then return end
            if not scriptItemExists(fullType) then return end
            pcall(function() inv:AddItem(fullType) end)
        end
        
        local function removeItemSafe(inv, item)
            if inv and item and inventoryHasItem(inv, item) then
                pcall(function() inv:Remove(item) end)
                return true
            end
            return false
        end
        
        local function getCrySoundNames()
            local cfg = WolfBondBabyCare and WolfBondBabyCare.Config or {}
            local primary = tostring(cfg.crySoundName or "WolfBondBabyCry")
            local fallback = tostring(cfg.crySoundFallbackName or "Cry")
            if primary == fallback then
                return { primary }
            end
            return { primary, fallback }
        end
        
        local function stopCrySound(player, baby)
            local emitter = player and player.getEmitter and player:getEmitter() or nil
            if emitter then
                for _, soundName in ipairs(getCrySoundNames()) do
                    if emitter.isPlaying and emitter:isPlaying(soundName) then
                        pcall(function() emitter:stopSoundByName(soundName) end)
                    end
                end
            end
            -- Defensive only: clean old test/debug alarm-clock babies if they exist.
            if baby and baby.isRinging and baby:isRinging() and baby.stopRinging then
                pcall(function() baby:stopRinging() end)
            end
        end
        
        local function playCrySound(player, baby)
            local emitter = player and player.getEmitter and player:getEmitter() or nil
            if not emitter or not emitter.playSound then return end
        
            local state = baby and WolfBondBabyCare and WolfBondBabyCare.GetState and WolfBondBabyCare.GetState(baby) or nil
            local currentTime = now()
            local cooldown = tonumber(WolfBondBabyCare.Config and WolfBondBabyCare.Config.crySoundCooldownSeconds) or 55
            if state and tonumber(state.lastCrySoundAt) and (currentTime - tonumber(state.lastCrySoundAt)) < cooldown then
                return
            end
        
            for _, soundName in ipairs(getCrySoundNames()) do
                if emitter.isPlaying and emitter:isPlaying(soundName) then
                    if state then state.lastCrySoundAt = currentTime end
                    return
                end
            end
        
            local played = false
            for _, soundName in ipairs(getCrySoundNames()) do
                local ok = pcall(function() emitter:playSound(soundName) end)
                if ok then
                    played = true
                    break
                end
            end
            if played and state then
                state.lastCrySoundAt = currentTime
            end
        end
        
        local function applyParentStress(player, amount)
            if not player or not player.getStats then return end
            local stats = player:getStats()
            if not stats or not stats.getStress or not stats.setStress then return end
            local ok, cur = pcall(function() return stats:getStress() end)
            if not ok then return end
            local nextValue = clamp((tonumber(cur) or 0) + (tonumber(amount) or 0), 0, 1)
            pcall(function() stats:setStress(nextValue) end)
        end
        
        local function sayThroughWolfBond(player, text, role)
            if not player or not text then return false end
            text = tostring(text)
            if WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say then
                local ok, result = pcall(function() return WolfBond.PairedDialogue.say(player, text, role) end)
                if ok and result ~= false then return true end
            end
            if player.Say then
                local ok = pcall(function() player:Say(text) end)
                return ok == true
            end
            return false
        end
        
        local function sayOnce(player, key, text, cooldownHours)
            if not player then return end
            cooldownHours = tonumber(cooldownHours) or 1.0
            local md = player.getModData and player:getModData() or nil
            if not md then return end
            md.WolfBondBabyCareDialogue = md.WolfBondBabyCareDialogue or {}
            local last = tonumber(md.WolfBondBabyCareDialogue[key] or -999999) or -999999
            local t = now()
            if (t - last) >= cooldownHours * 3600 then
                md.WolfBondBabyCareDialogue[key] = t
                sayThroughWolfBond(player, text, nil)
            end
        end
        
        local function getPlayerDisplayName(player)
            if WolfBond and WolfBond.getDisplayName then
                local ok, name = pcall(function() return WolfBond.getDisplayName(player) end)
                if ok and name and tostring(name) ~= "" then return tostring(name) end
            end
            if player and player.getDescriptor then
                local ok, desc = pcall(function() return player:getDescriptor() end)
                if ok and desc then
                    if desc.getForename then
                        local ok2, name = pcall(function() return desc:getForename() end)
                        if ok2 and name and tostring(name) ~= "" then return tostring(name) end
                    end
                end
            end
            if player and player.getUsername then
                local ok, name = pcall(function() return player:getUsername() end)
                if ok and name and tostring(name) ~= "" then return tostring(name) end
            end
            return "Parent"
        end
        
        local function getSpouseDisplayName(player)
            if WolfBond and WolfBond.ChatterFramework and WolfBond.ChatterFramework.getActivePair then
                local ok, pair = pcall(function() return WolfBond.ChatterFramework.getActivePair() end)
                if ok and pair then
                    local playerName = getPlayerDisplayName(player)
                    local a = tostring(pair.spouseAName or "")
                    local b = tostring(pair.spouseBName or "")
                    if b ~= "" and b ~= playerName then return b end
                    if a ~= "" and a ~= playerName then return a end
                    if b ~= "" then return b end
                    if a ~= "" then return a end
                end
            end
            return "Spouse"
        end
        
        local function getPartnerActor(actor)
            if not actor then return nil end
            local reg = WolfBond and WolfBond.FamilyLifecycleRegistry or nil
            if reg and reg.GetPartnerFor then
                local ok, partner = pcall(function() return reg.GetPartnerFor(actor) end)
                if ok and partner and partner ~= actor then return partner end
            end
            if WolfCompanion and WolfCompanion.getInactiveMember then
                local ok, partner = pcall(function() return WolfCompanion.getInactiveMember() end)
                if ok and partner and partner ~= actor then return partner end
            end
            return nil
        end

        local function getFamilyActorsForBabyCare()
            local out, seen = {}, {}
            local function add(actor)
                if not actor then return end
                local key = tostring(actor)
                if seen[key] then return end
                seen[key] = true
                out[#out + 1] = actor
            end
            local reg = WolfBond and WolfBond.FamilyLifecycleRegistry or nil
            if reg and reg.GetFamilyActors then
                local ok, actors = pcall(function() return reg.GetFamilyActors() end)
                if ok and type(actors) == "table" then
                    for _, rec in ipairs(actors) do add(rec and rec.actor or nil) end
                end
            end
            add(getPlayer and getPlayer() or nil)
            if WolfCompanion and WolfCompanion.getInactiveMember then
                local ok, actor = pcall(function() return WolfCompanion.getInactiveMember() end)
                if ok then add(actor) end
            end
            return out
        end

        local function pushSubtitle(name, text, color, ticks)
            text = tostring(text or "")
            if text == "" then return false end
            if WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.subtitles then
                local c = color or { r = 0.94, g = 0.94, b = 0.90 }
                table.insert(WolfBond.PairedDialogue.subtitles, 1, {
                    key = "WolfBondBabyCare:" .. tostring(name or "speaker"),
                    name = tostring(name or "Speaker"),
                    text = text,
                    role = "baby_family_care",
                    ticks = tonumber(ticks) or 72,
                    maxTicks = tonumber(ticks) or 72,
                    color = { r = tonumber(c.r) or 1, g = tonumber(c.g) or 1, b = tonumber(c.b) or 1 }
                })
                local maxLines = 4
                if WolfBond.Config and WolfBond.Config.subtitlePanelMaxVisibleLines then
                    maxLines = tonumber(WolfBond.Config.subtitlePanelMaxVisibleLines) or maxLines
                    if maxLines < 3 then maxLines = 3 end
                    if maxLines > 5 then maxLines = 5 end
                end
                while #WolfBond.PairedDialogue.subtitles > maxLines do
                    table.remove(WolfBond.PairedDialogue.subtitles)
                end
                if WolfBond.PairedDialogue.ensureSubtitlePanel then
                    pcall(function() WolfBond.PairedDialogue.ensureSubtitlePanel() end)
                end
                return true
            end
            return false
        end
        
        local function parentColor()
            return { r = 1.00, g = 0.74, b = 0.32 }
        end
        
        local function spouseColor()
            return { r = 0.32, g = 0.64, b = 1.00 }
        end
        
        local function showParentLine(player, text)
            -- HF67B: real character dialogue is primary; subtitle insertion is fallback.
            if sayThroughWolfBond(player, text, nil) then return true end
            return pushSubtitle(getPlayerDisplayName(player), text, parentColor(), 76)
        end

        local function showSpouseLine(player, text)
            local partner = getPartnerActor(player)
            if partner and sayThroughWolfBond(partner, text, nil) then return true end
            return pushSubtitle(getSpouseDisplayName(player), text, spouseColor(), 76)
        end

        local function showBabyLine(player, baby, text)
            local name = "Baby"
            local color = { r = 0.72, g = 0.78, b = 1.00 }
            if WolfBondBabyCare.GetBabyDisplayName then name = WolfBondBabyCare.GetBabyDisplayName(baby) end
            if WolfBondBabyCare.GetBabyColor then color = WolfBondBabyCare.GetBabyColor(baby) end
            -- Babies have no speaking IsoPlayer actor; their cue remains a named subtitle.
            return pushSubtitle(name, text, color, 84)
        end

        local function showBabyCareLines(player, baby, lines, includeSpouse)
            if not lines then return end
            if lines.parent then showParentLine(player, lines.parent) end
            if lines.baby then showBabyLine(player, baby, lines.baby) end
            if includeSpouse ~= false and lines.spouse then showSpouseLine(player, lines.spouse) end
        end
        
        local function babyDialogueOnce(player, baby, key, lines, cooldownHours, includeSpouse)
            if not baby or not baby.getModData then return false end
            local state = WolfBondBabyCare.GetBabyState(baby)
            if not state then return false end
            state.dialogueCooldowns = state.dialogueCooldowns or {}
            local t = now()
            local last = tonumber(state.dialogueCooldowns[key] or -999999) or -999999
            cooldownHours = tonumber(cooldownHours) or tonumber(WolfBondBabyCare.Config.babyDialogueCooldownHours) or 0.75
            if (t - last) < cooldownHours * 3600 then return false end
            state.dialogueCooldowns[key] = t
            showBabyCareLines(player, baby, lines, includeSpouse)
            return true
        end
        
        
        function WolfBondBabyCare.EmitCareEvent(category, player, baby, data)
            data = data or {}
            local state = baby and WolfBondBabyCare.GetBabyState and WolfBondBabyCare.GetBabyState(baby) or nil
            if state then
                state.lastCareEvent = tostring(category or "unknown")
                state.lastCareEventTime = now()
            end
        
            -- Chatter framework hook is deliberately loose because WolfCompanion/WolfBond chatter APIs
            -- are evolving. The event is logged and can be picked up by later bridge modules.
            print("[WolfBondBabyCare] care event=" .. tostring(category)
                .. " baby=" .. tostring(baby and baby.getFullType and baby:getFullType() or "nil")
                .. " reason=" .. tostring(data.reason or ""))
        
            local WB = _G.WolfBond or _G.WolfBond_ChatterFramework
            if WB and type(WB) == "table" then
                local ok = pcall(function()
                    if WB.EmitEvent then
                        WB.EmitEvent("baby_" .. tostring(category), player, baby, data)
                    elseif WB.QueueScene then
                        WB.QueueScene("baby_" .. tostring(category), player, data)
                    end
                end)
                if not ok then
                    -- Non-fatal. Chatter remains optional.
                end
            end
        end
        
        local FEED_REPLACEMENTS = {
            ["WolfBond.BottleMilk"] = "WolfBond.BottleEmpty",
            ["WolfBond.BabyFoodJar"] = "Base.EmptyJar",
            ["WolfBondBabyCare.Biberon_milk"] = "WolfBondBabyCare.Empty_Biberon",
            ["WolfBondBabyCare.Biberon_strawberry"] = "WolfBondBabyCare.Empty_Biberon",
            ["WolfBondBabyCare.Biberon_blueberry"] = "WolfBondBabyCare.Empty_Biberon",
            ["WolfBondBabyCare.Biberon_carrot"] = "WolfBondBabyCare.Empty_Biberon",
        
            ["WolfBondBabyCare.Baby_OpenFoodJarApple"] = "Base.EmptyJar",
            ["WolfBondBabyCare.Baby_OpenFoodJarBanana"] = "Base.EmptyJar",
            ["WolfBondBabyCare.Baby_OpenFoodJarPear"] = "Base.EmptyJar",
            ["WolfBondBabyCare.Baby_OpenFoodJarPeas"] = "Base.EmptyJar",
            ["WolfBondBabyCare.Baby_OpenFoodJarCarrot"] = "Base.EmptyJar",
            ["WolfBondBabyCare.Baby_OpenFoodJarSalmon"] = "Base.EmptyJar",
            ["WolfBondBabyCare.Baby_OpenFoodJarVeal"] = "Base.EmptyJar",
            ["WolfBondBabyCare.Baby_OpenFoodJarHamburger"] = "Base.EmptyJar",
        
            ["WolfBondBabyCare.Baby_ClosedFoodJarApple"] = "Base.EmptyJar",
            ["WolfBondBabyCare.Baby_ClosedFoodJarBanana"] = "Base.EmptyJar",
            ["WolfBondBabyCare.Baby_ClosedFoodJarPear"] = "Base.EmptyJar",
            ["WolfBondBabyCare.Baby_ClosedFoodJarPeas"] = "Base.EmptyJar",
            ["WolfBondBabyCare.Baby_ClosedFoodJarCarrot"] = "Base.EmptyJar",
            ["WolfBondBabyCare.Baby_ClosedFoodJarSalmon"] = "Base.EmptyJar",
            ["WolfBondBabyCare.Baby_ClosedFoodJarVeal"] = "Base.EmptyJar",
            ["WolfBondBabyCare.Baby_ClosedFoodJarHamburger"] = "Base.EmptyJar",
        
            ["WolfBondBabyCare.Baby_foodBowlBlueberry"] = "Base.Bowl",
            ["WolfBondBabyCare.Baby_foodBowlCarrot"] = "Base.Bowl",
            ["WolfBondBabyCare.Baby_foodBowlStrawberry"] = "Base.Bowl",
            ["WolfBondBabyCare.Baby_foodBowlBroccoli"] = "Base.Bowl",
            ["WolfBondBabyCare.Baby_foodBowlMeat"] = "Base.Bowl",
            ["WolfBondBabyCare.Baby_foodBowlFish"] = "Base.Bowl",
        }
        
        local function isFeedItem(item)
            return item and FEED_REPLACEMENTS[getFullTypeSafe(item)] ~= nil
        end
        
        local function foodKind(item)
            local ft = getFullTypeSafe(item):lower()
            if ft:find("biberon") or ft:find("milk") then return "biberon_milk" end
            if ft:find("jar") then return "jar_food" end
            if ft:find("bowl") then return "bowl_food" end
            return "food"
        end
        
        local function consumeFeedItem(player, feedItem)
            if not player or not player.getInventory or not feedItem then return end
            local inv = player:getInventory()
            local replacement = FEED_REPLACEMENTS[getFullTypeSafe(feedItem)]
            removeItemSafe(inv, feedItem)
            addReplacement(inv, replacement)
        end
        
        local function feedBabyNow(player, baby, feedItem)
            if not player or not baby or not feedItem then return end
            WolfBondBabyCare.InitBabyState(baby, { source = "manual_feed" })
            local hours = WolfBondBabyCare.HoursSinceFed(baby)
            local kind = foodKind(feedItem)
            WolfBondBabyCare.MarkFed(baby, player, "manual_inventory_feed", kind)
            consumeFeedItem(player, feedItem)
            stopCrySound(player, baby)
            applyParentStress(player, -WolfBondBabyCare.Config.parentStressRelief)
            WolfBondBabyCare.EmitCareEvent("fed", player, baby, { reason = kind })
        
            if hours < 4 then
                showParentLine(player, "They spit up a little.")
                showBabyLine(player, baby, "*frowns and squirms*")
            else
                local pet = WolfBondBabyCare.GetBabyPetName and WolfBondBabyCare.GetBabyPetName(baby) or "little one"
                showParentLine(player, "There we go, " .. tostring(pet) .. ". Fed and calmer.")
                showBabyLine(player, baby, WolfBondBabyCare.GetBabyCueText and WolfBondBabyCare.GetBabyCueText(baby, "fed", true) or "*coos*")
            end
            print("[WolfBondBabyCare] manual feed baby=" .. tostring(getFullTypeSafe(baby)) .. " food=" .. tostring(getFullTypeSafe(feedItem)) .. " kind=" .. tostring(kind))
        end
        
        local function holdBaby(player, baby, hand)
            if not player or not baby then return end
            WolfBondBabyCare.InitBabyState(baby, { source = "manual_hold" })
            local ok = false
            if hand == "primary" and player.setPrimaryHandItem then
                ok = pcall(function() player:setPrimaryHandItem(baby) end)
            elseif hand == "secondary" and player.setSecondaryHandItem then
                ok = pcall(function() player:setSecondaryHandItem(baby) end)
            end
            if ok then
                print("[WolfBondBabyCare] hold baby hand=" .. tostring(hand) .. " item=" .. tostring(getFullTypeSafe(baby)))
            else
                print("[WolfBondBabyCare] hold baby failed hand=" .. tostring(hand) .. " item=" .. tostring(getFullTypeSafe(baby)))
            end
        end
        
        local function getInventoryItems(player)
            if not player or not player.getInventory then return nil end
            local inv = player:getInventory()
            return inv and inv:getItems() or nil
        end
        
        local function firstBabyInInventory(player)
            local items = getInventoryItems(player)
            if not items then return nil end
            for i = 0, items:size() - 1 do
                local item = items:get(i)
                if WolfBondBabyCare.IsBabyOrCarrier(item) then return item end
            end
            return nil
        end
        
        local function firstFeedInInventory(player)
            local items = getInventoryItems(player)
            if not items then return nil end
            for i = 0, items:size() - 1 do
                local item = items:get(i)
                if isFeedItem(item) then return item end
            end
            return nil
        end
        
        local function scanInventoryForBaby(player)
            local items = getInventoryItems(player)
            if not items then return nil, 0 end
            local firstBaby = nil
            local count = 0
            for i = 0, items:size() - 1 do
                local item = items:get(i)
                if WolfBondBabyCare.IsBabyOrCarrier(item) then
                    count = count + 1
                    firstBaby = firstBaby or item
                    WolfBondBabyCare.InitBabyState(item)
                end
            end
            return firstBaby, count
        end
        
        local function clearBabyAlarmClockState(player)
            local baby, count = scanInventoryForBaby(player)
            if not baby then return end
            local items = getInventoryItems(player)
            if not items then
                WolfBondBabyCare.DisableAlarmClockBehavior(baby)
                return
            end
            for i = 0, items:size() - 1 do
                local item = items:get(i)
                if WolfBondBabyCare.IsBabyOrCarrier(item) then
                    WolfBondBabyCare.DisableAlarmClockBehavior(item)
                end
            end
        end
        
        local function getMoodleLevel(player, moodleName)
            if not player or not player.getMoodles or not _G.MoodleType then return 0 end
            local mtype = _G.MoodleType[moodleName]
            if not mtype then return 0 end
            local moodles = player:getMoodles()
            if not moodles or not moodles.getMoodleLevel then return 0 end
            local ok, level = pcall(function() return moodles:getMoodleLevel(mtype) end)
            if ok then return tonumber(level) or 0 end
            return 0
        end
        
        local function ambientTemperatureF(player)
            local cm = getClimateManager and getClimateManager() or nil
            if not cm then return nil end
            local c = nil
            if cm.getAirTemperatureForCharacter and player then
                local ok, value = pcall(function() return cm:getAirTemperatureForCharacter(player, true) end)
                if ok and type(value) == "number" then c = value end
            end
            if not c and cm.getAirTemperatureForSquare and player and player.getCurrentSquare then
                local sq = player:getCurrentSquare()
                if sq then
                    local ok, value = pcall(function() return cm:getAirTemperatureForSquare(sq) end)
                    if ok and type(value) == "number" then c = value end
                end
            end
            if not c and cm.getTemperature then
                local ok, value = pcall(function() return cm:getTemperature() end)
                if ok and type(value) == "number" then c = value end
            end
            if not c then return nil end
            return (c * 9 / 5) + 32
        end
        
        local function isIndoor(player)
            if not player or not player.getCurrentSquare then return false end
            local sq = player:getCurrentSquare()
            if not sq then return false end
            if sq.getRoom then
                local ok, room = pcall(function() return sq:getRoom() end)
                if ok and room ~= nil then return true end
            end
            if sq.isInARoom then
                local ok, inside = pcall(function() return sq:isInARoom() end)
                if ok and inside then return true end
            end
            return false
        end
        
        local function temperatureStateForBaby(player)
            local coldMoodle = getMoodleLevel(player, "Hypothermia")
            local hotMoodle = getMoodleLevel(player, "Hyperthermia")
            if coldMoodle > 0 then return "cold", nil, "parent_cold" end
            if hotMoodle > 0 then return "hot", nil, "parent_hot" end
        
            local f = ambientTemperatureF(player)
            local indoor = isIndoor(player)
            if f then
                if f < (WolfBondBabyCare.Config.coldF or 64) then return "cold", f, indoor and "indoor_temp" or "outdoor_temp" end
                if f > (WolfBondBabyCare.Config.hotF or 98) then return "hot", f, indoor and "indoor_temp" or "outdoor_temp" end
            end
            return "safe", f, indoor and "indoors" or "ambient_safe"
        end
        
        local function updateBabyNeedsForItem(player, baby)
            if not baby then return end
            local state = WolfBondBabyCare.InitBabyState(baby, { source = "needs_loop" })
            if not state then return end
        
            local t = now()
            local last = tonumber(state.lastCareUpdateTime or t) or t
            local elapsedHours = clamp((t - last) / 3600, 0, 4)
            if elapsedHours <= 0 then return end
            state.lastCareUpdateTime = t
        
            -- Feeding and digestion loop.
            state.hunger = clamp((tonumber(state.hunger) or 0) + elapsedHours * 18, 0, 100)
        
            local digestion = tonumber(state.digestion) or 0
            if digestion > 0 then
                local moved = math.min(digestion, elapsedHours * 24)
                state.digestion = clamp(digestion - moved, 0, 100)
                state.bladder = clamp((tonumber(state.bladder) or 0) + moved * 0.70, 0, 150)
                state.bowel = clamp((tonumber(state.bowel) or 0) + moved * 0.35, 0, 150)
            end
        
            -- Baseline wetness: roughly 10-12 changes per day if cared for.
            state.bladder = clamp((tonumber(state.bladder) or 0) + elapsedHours * 42, 0, 150)
            state.bowel = clamp((tonumber(state.bowel) or 0) + elapsedHours * 5, 0, 150)
        
            if (tonumber(state.bladder) or 0) >= 100 then
                state.diaperWetness = 100
            else
                state.diaperWetness = clamp(math.max(tonumber(state.diaperWetness) or 0, tonumber(state.bladder) or 0), 0, 100)
            end
        
            if (tonumber(state.bowel) or 0) >= 100 then
                state.diaperSoiled = true
                state.diaperWetness = 100
            end
        
            -- Hygiene and comfort impacts.
            if state.diaperSoiled then
                state.hygiene = clamp((tonumber(state.hygiene) or 100) - elapsedHours * 14, 0, 100)
                state.comfort = clamp((tonumber(state.comfort) or 100) - elapsedHours * 12, 0, 100)
            elseif (tonumber(state.diaperWetness) or 0) >= 70 then
                state.hygiene = clamp((tonumber(state.hygiene) or 100) - elapsedHours * 5, 0, 100)
                state.comfort = clamp((tonumber(state.comfort) or 100) - elapsedHours * 6, 0, 100)
            end
        
            local tempState, tempF, tempReason = temperatureStateForBaby(player)
            state.temperatureState = tempState
            state.lastTemperatureF = tempF
            if tempState == "cold" or tempState == "hot" then
                state.temperatureExposureHours = clamp((tonumber(state.temperatureExposureHours) or 0) + elapsedHours, 0, 24)
                state.comfort = clamp((tonumber(state.comfort) or 100) - elapsedHours * 10, 0, 100)
                if (tonumber(state.temperatureExposureHours) or 0) > 2 then
                    state.health = clamp((tonumber(state.health) or 100) - elapsedHours * 1.5, 0, 100)
                end
                if tempState == "cold" then
                    babyDialogueOnce(player, baby, "temperature_cold", {
                        parent = (WolfBondBabyCare.GetBabyDisplayName and WolfBondBabyCare.GetBabyDisplayName(baby) or "Baby") .. " feels too cold.",
                        baby = WolfBondBabyCare.GetBabyCueText and WolfBondBabyCare.GetBabyCueText(baby, "cold") or "*whimpers*",
                        spouse = "Let's get them somewhere warm."
                    }, 1.0, true)
                else
                    babyDialogueOnce(player, baby, "temperature_hot", {
                        parent = (WolfBondBabyCare.GetBabyDisplayName and WolfBondBabyCare.GetBabyDisplayName(baby) or "Baby") .. " feels too hot.",
                        baby = WolfBondBabyCare.GetBabyCueText and WolfBondBabyCare.GetBabyCueText(baby, "hot") or "*fusses*",
                        spouse = "We should cool them down."
                    }, 1.0, true)
                end
                WolfBondBabyCare.EmitCareEvent("temperature_" .. tempState, player, baby, { reason = tempReason, tempF = tempF })
            else
                state.temperatureExposureHours = clamp((tonumber(state.temperatureExposureHours) or 0) - elapsedHours * 2, 0, 24)
            end
        
            -- Care quality controls random crying tendency later and is affected by basic care.
            if state.hunger < 40 and (tonumber(state.diaperWetness) or 0) < 60 and not state.diaperSoiled and state.hygiene > 70 and tempState == "safe" then
                state.careQuality = clamp((tonumber(state.careQuality) or 60) + elapsedHours * 1.5, 0, 100)
            else
                state.careQuality = clamp((tonumber(state.careQuality) or 60) - elapsedHours * 2.5, 0, 100)
            end
        
            local reason = WolfBondBabyCare.DecideCryingReason(state)
            state.cryingReason = reason
            state.crying = reason ~= "none"
        
            if state.crying then
                playCrySound(player, baby)
                applyParentStress(player, (reason == "cold" or reason == "hot") and WolfBondBabyCare.Config.parentStressMedium or WolfBondBabyCare.Config.parentStressSmall)
                if state.lastAnnouncedCryingReason ~= reason then
                    state.lastAnnouncedCryingReason = reason
                    local lines = WolfBondBabyCare.GetStatusLines and WolfBondBabyCare.GetStatusLines(baby) or { parent = "The baby needs something.", baby = "*fusses*" }
                    babyDialogueOnce(player, baby, "need_" .. tostring(reason), lines, WolfBondBabyCare.Config.babyDialogueCooldownHours, true)
                end
                WolfBondBabyCare.EmitCareEvent("crying", player, baby, { reason = reason })
            else
                stopCrySound(player, baby)
                if state.lastAnnouncedCryingReason and state.lastAnnouncedCryingReason ~= "none" then
                    state.lastAnnouncedCryingReason = "none"
                    if (tonumber(state.careQuality) or 60) >= 70 then
                        babyDialogueOnce(player, baby, "calm_content", {
                            parent = (WolfBondBabyCare.GetBabyDisplayName and WolfBondBabyCare.GetBabyDisplayName(baby) or "Baby") .. " seems settled now.",
                            baby = WolfBondBabyCare.GetBabyCueText and WolfBondBabyCare.GetBabyCueText(baby, "calm", true) or "*coos softly*",
                            spouse = "That's better."
                        }, WolfBondBabyCare.Config.babyHappyDialogueCooldownHours, true)
                    end
                end
                if tempState == "safe" and isIndoor(player) then
                    applyParentStress(player, -(WolfBondBabyCare.Config.parentStressRelief or 0.006))
                end
            end
        end
        
        local function updateAllBabyNeeds()
            -- HF67B: the newborn normally lives in the carrier spouse's inventory,
            -- not necessarily the active player's. Update every bonded adult's
            -- baby items so needs, crying, temperature, and care dialogue stay live.
            for _, owner in ipairs(getFamilyActorsForBabyCare()) do
                local items = getInventoryItems(owner)
                if items then
                    for i = 0, items:size() - 1 do
                        local item = items:get(i)
                        if WolfBondBabyCare.IsBabyOrCarrier(item) then
                            updateBabyNeedsForItem(owner, item)
                        end
                    end
                end
            end
        end

        local function findAnyBabyInInventory(player)
            return firstBabyInInventory(player)
        end
        
        local function initPackUses(item, defaultUses)
            if not item or not item.getModData then return 0 end
            local md = item:getModData()
            md.WBBC_Uses = tonumber(md.WBBC_Uses) or defaultUses
            return tonumber(md.WBBC_Uses) or 0
        end
        
        local BABY_WIPES_DEFAULT_USES = 120
        
        local function looksLikeBabyWipesPack(item)
            if not item then return false end
            local ft = getFullTypeSafe(item)
            local text = string.lower(ft .. " " .. getDisplayNameSafe(item))
            if ft == "WolfBond.BabyWipesPack" or ft == "WolfBondBabyCare.BabyWipesPack" then return true end
            if text:find("babywipes", 1, true) or text:find("baby wipes", 1, true) then return true end
            -- Optional TABAS / Take A Bath And Shower bridge. Do not hard-depend on TABAS.
            if text:find("tabas", 1, true) and text:find("wipe", 1, true) then return true end
            if text:find("takeabath", 1, true) and text:find("wipe", 1, true) then return true end
            if text:find("take a bath", 1, true) and text:find("wipe", 1, true) then return true end
            if text:find("bathandshower", 1, true) and text:find("wipe", 1, true) then return true end
            return false
        end
        
        local function setWipesPackName(item, uses)
            if not item or not item.setName then return end
            pcall(function() item:setName("Baby Wipes (" .. tostring(uses) .. "/" .. tostring(BABY_WIPES_DEFAULT_USES) .. ")") end)
        end
        
        
        local function findDiaperSource(player)
            local items = getInventoryItems(player)
            if not items then return nil end
            local substitute = nil
            for i = 0, items:size() - 1 do
                local item = items:get(i)
                local ft = getFullTypeSafe(item)
                local name = getDisplayNameSafe(item):lower()
                if ft == "WolfBond.Diaper" then return { item = item, kind = "disposable", quality = 1.0 } end
                if ft == "WolfBondBabyCare.Diaper" then return { item = item, kind = "disposable", quality = 1.0 } end
                if ft == "WolfBond.DiaperPack" and initPackUses(item, 24) > 0 then return { item = item, kind = "pack", quality = 1.0 } end
                if ft == "WolfBondBabyCare.DiaperPack96" and initPackUses(item, 96) > 0 then return { item = item, kind = "pack", quality = 1.0 } end
                if ft == "WolfBondBabyCare.ClothDiaper" then substitute = substitute or { item = item, kind = "cloth", quality = 0.80 } end
                if not substitute then
                    local lft = ft:lower()
                    if lft:find("rippedsheet") or lft:find("sheet") or lft:find("dish") or lft:find("rag") or lft:find("towel") or name:find("rag") or name:find("sheet") or name:find("towel") then
                        substitute = { item = item, kind = "substitute", quality = 0.55 }
                    end
                end
            end
            return substitute
        end
        
        local function consumeDiaperSource(player, source, wasDirty)
            if not player or not player.getInventory or not source or not source.item then return end
            local inv = player:getInventory()
            local item = source.item
            if source.kind == "pack" then
                local uses = initPackUses(item, 96)
                uses = math.max(0, uses - 1)
                item:getModData().WBBC_Uses = uses
                if item.setName then pcall(function() item:setName("Diaper Pack (" .. tostring(uses) .. "/96)") end) end
                if uses <= 0 then removeItemSafe(inv, item) end
                if wasDirty then addReplacement(inv, "WolfBondBabyCare.UsedDiaper") end
            elseif source.kind == "disposable" then
                removeItemSafe(inv, item)
                if wasDirty then addReplacement(inv, "WolfBondBabyCare.UsedDiaper") end
            else
                removeItemSafe(inv, item)
                if wasDirty then addReplacement(inv, "WolfBondBabyCare.UsedClothDiaper") end
            end
        end
        
        local function changeBabyNow(player, baby, source)
            if not player or not baby or not source then return end
            local state = WolfBondBabyCare.GetBabyState(baby)
            local wasDirty = state and (state.diaperSoiled or (tonumber(state.diaperWetness) or 0) > 40)
            consumeDiaperSource(player, source, wasDirty)
            WolfBondBabyCare.MarkChanged(baby, player, source.kind, source.quality)
            stopCrySound(player, baby)
            applyParentStress(player, -WolfBondBabyCare.Config.parentStressRelief)
            WolfBondBabyCare.EmitCareEvent("changed", player, baby, { reason = source.kind })
            if source.kind == "substitute" then
                showParentLine(player, "This will work until we find real diapers.")
            else
                showParentLine(player, "All changed. Dry again.")
            end
            showBabyLine(player, baby, WolfBondBabyCare.GetBabyCueText and WolfBondBabyCare.GetBabyCueText(baby, "changed", true) or "*coos*")
        end
        
        local function findWipesSource(player)
            local items = getInventoryItems(player)
            if not items then return nil end
            for i = 0, items:size() - 1 do
                local item = items:get(i)
                local ft = getFullTypeSafe(item)
                local name = getDisplayNameSafe(item):lower()
                if looksLikeBabyWipesPack(item) and initPackUses(item, BABY_WIPES_DEFAULT_USES) > 0 then
                    return { item = item, kind = "baby_wipes_pack", quality = 0.68, defaultUses = BABY_WIPES_DEFAULT_USES }
                end
                local lft = ft:lower()
                if lft:find("wipe") or name:find("wipe") then
                    return { item = item, kind = "single_wipe", quality = 0.60 }
                end
            end
            return nil
        end
        
        local function consumeWipesSource(player, source)
            if not player or not player.getInventory or not source or not source.item then return end
            local inv = player:getInventory()
            local item = source.item
            if source.kind == "baby_wipes_pack" or source.kind == "wolfbond_wipes" then
                local uses = initPackUses(item, source.defaultUses or BABY_WIPES_DEFAULT_USES)
                uses = math.max(0, uses - 1)
                item:getModData().WBBC_Uses = uses
                setWipesPackName(item, uses)
                if uses <= 0 then removeItemSafe(inv, item) end
            else
                removeItemSafe(inv, item)
            end
        end
        
        local function cleanBabyWithWipes(player, baby, source)
            if not player or not baby or not source then return end
            consumeWipesSource(player, source)
            WolfBondBabyCare.MarkCleaned(baby, player, source.kind, source.quality or 0.6)
            stopCrySound(player, baby)
            applyParentStress(player, -WolfBondBabyCare.Config.parentStressRelief)
            WolfBondBabyCare.EmitCareEvent("cleaned_wipes", player, baby, { reason = source.kind })
            showParentLine(player, "Cleaned them up with wipes.")
            showBabyLine(player, baby, WolfBondBabyCare.GetBabyCueText and WolfBondBabyCare.GetBabyCueText(baby, "cleaned", true) or "*coos softly*")
        end
        
        local FIXTURE_PATTERNS = { "sink", "shower", "bath", "bathtub", "tub" }
        
        local function objectLooksLikeBathFixture(obj)
            if not obj then return false end
            local texts = {}
            if obj.getName then
                local ok, v = pcall(function() return obj:getName() end)
                if ok and v then table.insert(texts, tostring(v):lower()) end
            end
            if obj.getObjectName then
                local ok, v = pcall(function() return obj:getObjectName() end)
                if ok and v then table.insert(texts, tostring(v):lower()) end
            end
            if obj.getSprite then
                local ok, sprite = pcall(function() return obj:getSprite() end)
                if ok and sprite and sprite.getName then
                    local ok2, v = pcall(function() return sprite:getName() end)
                    if ok2 and v then table.insert(texts, tostring(v):lower()) end
                end
            end
            local joined = table.concat(texts, " ")
            if joined:find("toilet") then return false end
            for _, p in ipairs(FIXTURE_PATTERNS) do
                if joined:find(p) then return true end
            end
            return false
        end
        
        local function nearWarmWaterFixture(player)
            if not player or not player.getCurrentSquare then return false, nil end
            local sq = player:getCurrentSquare()
            if not sq or not getCell then return false, nil end
            local cell = getCell()
            local z = sq:getZ()
            for dx = -2, 2 do
                for dy = -2, 2 do
                    local s = cell:getGridSquare(sq:getX() + dx, sq:getY() + dy, z)
                    if s then
                        local objects = s:getObjects()
                        if objects then
                            for i = 0, objects:size() - 1 do
                                local obj = objects:get(i)
                                if objectLooksLikeBathFixture(obj) then
                                    return true, obj
                                end
                            end
                        end
                    end
                end
            end
            return false, nil
        end
        
        local function batheBabyNow(player, baby)
            if not player or not baby then return end
            local okFixture = nearWarmWaterFixture(player)
            if not okFixture then
                showParentLine(player, "We need a sink, tub, or shower for a warm bath.")
                return
            end
            WolfBondBabyCare.MarkCleaned(baby, player, "warm_water_fixture", 1.0)
            local state = WolfBondBabyCare.GetBabyState(baby)
            if state then
                state.diaperSoiled = false
                state.hygiene = 100
                state.comfort = clamp((tonumber(state.comfort) or 80) + 20, 0, 100)
            end
            stopCrySound(player, baby)
            applyParentStress(player, -(WolfBondBabyCare.Config.parentStressRelief or 0.006) * 2)
            WolfBondBabyCare.EmitCareEvent("bathed", player, baby, { reason = "warm_water_fixture" })
            showParentLine(player, "There, warm and clean.")
            showBabyLine(player, baby, WolfBondBabyCare.GetBabyCueText and WolfBondBabyCare.GetBabyCueText(baby, "bathed", true) or "*giggles*")
        end
        
        local function comfortBabyNow(player, baby)
            if not player or not baby then return end
            local state = WolfBondBabyCare.GetBabyState(baby)
            if not state then return end
            state.comfort = clamp((tonumber(state.comfort) or 50) + 20, 0, 100)
            state.careQuality = clamp((tonumber(state.careQuality) or 60) + 2, 0, 100)
            if state.cryingReason == "comfort" then
                state.crying = false
                state.cryingReason = "none"
                stopCrySound(player, baby)
            end
            applyParentStress(player, -WolfBondBabyCare.Config.parentStressRelief)
            WolfBondBabyCare.EmitCareEvent("comforted", player, baby, { reason = "manual" })
            showParentLine(player, "Shh, we've got you.")
            showBabyLine(player, baby, WolfBondBabyCare.GetBabyCueText and WolfBondBabyCare.GetBabyCueText(baby, "comforted", true) or "*settles against you*")
        end
        
        local function checkBabyNow(player, baby)
            if not player or not baby then return end
            WolfBondBabyCare.InitBabyState(baby, { source = "manual_check" })
            updateBabyNeedsForItem(player, baby)
            local lines = WolfBondBabyCare.GetStatusLines and WolfBondBabyCare.GetStatusLines(baby) or { parent = WolfBondBabyCare.GetStatusText(baby) }
            print("[WolfBondBabyCare] baby status " .. tostring(lines and lines.parent or "ok"))
            WolfBondBabyCare.EmitCareEvent("checked", player, baby, { reason = "manual_check" })
            showBabyCareLines(player, baby, lines, true)
        end

        local function updateBabyCry()
            -- HF67B: cry from whichever bonded parent is actually carrying the
            -- baby item. This keeps spouse-inventory newborns audible and visible.
            local owner, baby, count = nil, nil, 0
            local family = getFamilyActorsForBabyCare()
            for _, actor in ipairs(family) do
                local candidate, n = scanInventoryForBaby(actor)
                if candidate and (tonumber(n) or 0) > 0 then
                    owner, baby, count = actor, candidate, n
                    break
                end
            end

            if not owner or not baby or count <= 0 then
                for _, actor in ipairs(family) do stopCrySound(actor, nil) end
                return
            end
            local emitter = owner.getEmitter and owner:getEmitter() or nil
            if not emitter then return end

            local state = WolfBondBabyCare.GetBabyState(baby)
            if state and state.crying then
                playCrySound(owner, baby)
                if baby.isRinging and baby:isRinging() and baby.stopRinging then
                    pcall(function() baby:stopRinging() end)
                end
            else
                stopCrySound(owner, baby)
            end
        end


        local NAMING_PROMPT_ACTIVE = false
        
        local function textBoxPrompt(playerIndex, title, defaultText, callback)
            defaultText = tostring(defaultText or "")
            local ok = pcall(require, "ISUI/ISTextBox")
            if not ok or not ISTextBox then
                if callback then callback(defaultText) end
                return
            end
        
            local target = {}
            function target:onTextBoxClick(button)
                local value = defaultText
                if self.dialog and self.dialog.entry and self.dialog.entry.getText then
                    local okText, text = pcall(function() return self.dialog.entry:getText() end)
                    if okText and text then value = tostring(text) end
                end
                if button and button.internal == "CANCEL" then value = defaultText end
                value = tostring(value or ""):gsub("^%s+", ""):gsub("%s+$", "")
                if value == "" then value = defaultText end
                if callback then callback(value) end
            end
        
            local dialog = ISTextBox:new(0, 0, 520, 170, tostring(title or "Baby"), defaultText, target, target.onTextBoxClick, playerIndex or 0)
            target.dialog = dialog
            dialog:initialise()
            if dialog.entry and dialog.entry.focus then pcall(function() dialog.entry:focus() end) end
            dialog:addToUIManager()
        end
        
        local function announceNewborn(player, baby)
            local name = WolfBondBabyCare.GetBabyDisplayName and WolfBondBabyCare.GetBabyDisplayName(baby) or "Baby"
            showParentLine(player, tostring(name) .. "... yeah. That's your name.")
            showBabyLine(player, baby, WolfBondBabyCare.GetBabyCueText and WolfBondBabyCare.GetBabyCueText(baby, "birth", true) or "*coos softly*")
            showSpouseLine(player, "Welcome to the family, " .. tostring(name) .. ".")
        end

        local function birthFamilyExchange(parent, partner, baby, state)
            if not parent or not baby then return end
            state = state or (WolfBondBabyCare.GetBabyState and WolfBondBabyCare.GetBabyState(baby) or nil)
            local gender = state and tostring(state.gender or "") or ""
            local carrierLines = {
                "They're here... God. I need a second.",
                "I can hear them. They're really here.",
                "Okay... okay. They're here. Stay close."
            }
            local partnerLines = {
                "I'm right here. I've got you both.",
                "You did it. I'm here. Just breathe for a minute.",
                "Right here. You rest. I've got them."
            }
            local idx = (ZombRand and (ZombRand(#carrierLines) + 1)) or 1
            showParentLine(parent, carrierLines[idx] or carrierLines[1])
            if partner then
                local pidx = (ZombRand and (ZombRand(#partnerLines) + 1)) or 1
                local partnerLine = partnerLines[pidx] or partnerLines[1]
                if gender == "girl" then
                    partnerLine = partnerLine .. " A little girl... hey, sweetheart."
                elseif gender == "boy" then
                    partnerLine = partnerLine .. " A little boy... hey, little man."
                end
                sayThroughWolfBond(partner, partnerLine, nil)
            end
            showBabyLine(parent, baby, WolfBondBabyCare.GetBabyCueText and WolfBondBabyCare.GetBabyCueText(baby, "birth", true) or "*cries softly*")
            print("[WolfBondBabyCare] HF67B birth family exchange carrier=" .. tostring(getPlayerDisplayName(parent))
                .. " partner=" .. tostring(partner and getPlayerDisplayName(partner) or "nil")
                .. " gender=" .. tostring(gender))
        end

        local function beginBabyNamingPrompt(player, baby)
            if NAMING_PROMPT_ACTIVE or not player or not baby then return end
            NAMING_PROMPT_ACTIVE = true
            local state = WolfBondBabyCare.GetBabyState(baby)
            if not state then NAMING_PROMPT_ACTIVE = false return end
            local genderWord = (state.gender == "boy") and "boy" or "girl"
            local defaultName = tostring(state.babyName or "Baby")
            if defaultName == "" or defaultName == "Baby" then defaultName = (genderWord == "boy") and "Noah" or "Emma" end

            textBoxPrompt(0, "Name the baby (" .. genderWord .. ")", defaultName, function(name)
                textBoxPrompt(0, "First pet name for " .. tostring(name), tostring(state.petName1 or "little one"), function(pet1)
                    textBoxPrompt(0, "Second pet name for " .. tostring(name), tostring(state.petName2 or ((genderWord == "boy") and "buddy" or "sweetpea")), function(pet2)
                        WolfBondBabyCare.SetBabyIdentity(baby, name, pet1, pet2, genderWord)
                        NAMING_PROMPT_ACTIVE = false
                        announceNewborn(player, baby)
                    end)
                end)
            end)
        end

        local function birthPresentationBlocksNaming()
            for _, owner in ipairs(getFamilyActorsForBabyCare()) do
                if owner and owner.getModData then
                    local okMd, omd = pcall(function() return owner:getModData() end)
                    if okMd and omd and (
                        omd.WolfBondHF67DBirthPresentationActive == true
                        or omd.WolfBondHF67DBirthFinalizerPending == true
                    ) then
                        return true
                    end
                end
            end
            return false
        end

        local function scanForNamingPrompt()
            if NAMING_PROMPT_ACTIVE then return end
            if birthPresentationBlocksNaming() then return end
            local activePlayer = getPlayer and getPlayer() or nil
            if not activePlayer then return end
            -- Birth puts the baby in the female carrier's inventory. Scan both bonded
            -- adults so the active male player does not miss naming/presentation.
            for _, owner in ipairs(getFamilyActorsForBabyCare()) do
                local items = getInventoryItems(owner)
                if items then
                    for i = 0, items:size() - 1 do
                        local item = items:get(i)
                        if WolfBondBabyCare.IsBabyOrCarrier(item) and WolfBondBabyCare.NeedsNaming and WolfBondBabyCare.NeedsNaming(item) then
                            beginBabyNamingPrompt(activePlayer, item)
                            return
                        end
                    end
                end
            end
        end

        local function onNewbornCreated(parent, partner, baby, state)
            birthFamilyExchange(parent, partner, baby, state)
        end

        local function removeBabyAlarmContextOptions(context)
            if not context or not context.removeOptionByName then return end
            local names = {
                "Set Alarm",
                "Stop Alarm",
                "Set alarm",
                "Stop alarm",
                "ContextMenu_SetAlarm",
                "ContextMenu_StopAlarm",
            }
            if getText then
                local ok1, setName = pcall(function() return getText("ContextMenu_SetAlarm") end)
                if ok1 and setName then table.insert(names, tostring(setName)) end
                local ok2, stopName = pcall(function() return getText("ContextMenu_StopAlarm") end)
                if ok2 and stopName then table.insert(names, tostring(stopName)) end
            end
            for _, name in ipairs(names) do
                if name and name ~= "" then
                    pcall(function() context:removeOptionByName(name) end)
                end
            end
        end
        
        local function onFillInventoryObjectContextMenu(playerIndex, context, items)
            local actual = getActualItems(items)
            local player = getSpecificPlayer and getSpecificPlayer(playerIndex or 0) or getPlayer()
            local selectedBaby = nil
            local selectedFeed = nil
        
            for _, item in ipairs(actual) do
                if WolfBondBabyCare.IsBabyOrCarrier(item) then
                    selectedBaby = selectedBaby or item
                elseif isFeedItem(item) then
                    selectedFeed = selectedFeed or item
                end
            end
        
            if selectedBaby then
                removeBabyAlarmContextOptions(context)
                WolfBondBabyCare.DisableAlarmClockBehavior(selectedBaby)
            end
        
            if not context or not player then return end
        
            local baby = selectedBaby or findAnyBabyInInventory(player)
            local feed = selectedFeed or firstFeedInInventory(player)
            local diaperSource = findDiaperSource(player)
            local wipesSource = findWipesSource(player)
            local hasFixture = nearWarmWaterFixture(player)
        
            if selectedBaby then
                context:addOption("Hold Baby in Right Hand", player, function(p) holdBaby(p, selectedBaby, "primary") end)
                context:addOption("Hold Baby in Left Hand", player, function(p) holdBaby(p, selectedBaby, "secondary") end)
            end
        
            if baby then
                context:addOption("Check Baby", player, function(p) checkBabyNow(p, baby) end)
                context:addOption("Name Baby / Pet Names", player, function(p)
                    if WolfBondBabyCare.MarkNeedsNaming then WolfBondBabyCare.MarkNeedsNaming(baby, true) end
                    beginBabyNamingPrompt(p, baby)
                end)
                context:addOption("Comfort Baby", player, function(p) comfortBabyNow(p, baby) end)
        
                if diaperSource then
                    local label = "Change Diaper"
                    if diaperSource.kind == "pack" then
                        local uses = initPackUses(diaperSource.item, 96)
                        label = "Change Diaper from Pack (" .. tostring(uses) .. "/96)"
                    elseif diaperSource.kind == "cloth" then
                        label = "Change Cloth Diaper"
                    elseif diaperSource.kind == "substitute" then
                        label = "Change with Cloth/Rag Substitute"
                    end
                    context:addOption(label, player, function(p) changeBabyNow(p, baby, diaperSource) end)
                else
                    context:addOption("No Diapers Available", player, function(p)
                        showParentLine(p, "We're out of diapers.")
                        showSpouseLine(p, "We'll need cloth or rags if we can't find any.")
                        WolfBondBabyCare.EmitCareEvent("no_diapers", p, baby, {})
                    end)
                end
        
                if wipesSource then
                    context:addOption("Clean Baby with Wipes", player, function(p) cleanBabyWithWipes(p, baby, wipesSource) end)
                end
        
                if hasFixture then
                    context:addOption("Bathe Baby with Warm Water", player, function(p) batheBabyNow(p, baby) end)
                end
            end
        
            if baby and feed then
                context:addOption("Feed Baby with " .. getDisplayNameSafe(feed), player, function(p)
                    feedBabyNow(p, baby, feed)
                end)
            end
        end
        
        Events.OnFillInventoryObjectContextMenu.Add(onFillInventoryObjectContextMenu)
        Events.EveryTenMinutes.Add(function()
            for _, owner in ipairs(getFamilyActorsForBabyCare()) do clearBabyAlarmClockState(owner) end
        end)
        Events.EveryTenMinutes.Add(updateAllBabyNeeds)
        Events.EveryOneMinute.Add(updateBabyCry)
        Events.EveryOneMinute.Add(scanForNamingPrompt)
        if Events.WolfBondBabyCare_NewbornCreated then
            Events.WolfBondBabyCare_NewbornCreated.Add(onNewbornCreated)
        end
        
        print("[WolfBondBabyCare] client baby-care loop loaded v1.8b-hf67b-family-inventory-visible-dialogue")
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 001: WBB_ClientBabyCare.lua =====

-- ===== BEGIN ABSORBED SOURCE 002: WBB_HeldBabyAssets.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- WolfBondBabyCare v0.4 held-baby asset migration marker
        -- Public-safe donor asset scope only: baby model, baby hand-held model, masks, and hold animations.
        -- No adult/private items or fertility logic are included here.
        
        require "WolfBondBabyCare/WBB_API"
        
        WolfBondBabyCare = WolfBondBabyCare or {}
        WolfBondBabyCare.HeldBabyAssets = WolfBondBabyCare.HeldBabyAssets or {}
        
        WolfBondBabyCare.HeldBabyAssets.VERSION = "v0.4-held-baby-asset-migration"
        WolfBondBabyCare.HeldBabyAssets.Models = {
            "Baby_01",
            "Baby_01_leftarm",
        }
        WolfBondBabyCare.HeldBabyAssets.AnimMasks = {
            left = "babyleft",
            right = "babyright",
        }
        WolfBondBabyCare.HeldBabyAssets.Animations = {
            left = "Bob_BabyLeft",
            right = "Bob_BabyRight",
        }
        
        print("[WolfBondBabyCare] held-baby assets loaded v0.4 baby model + left/right hold masks")
        return WolfBondBabyCare.HeldBabyAssets
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 002: WBB_HeldBabyAssets.lua =====

-- ===== BEGIN ABSORBED SOURCE 003: ZZZ_WBB_CleanBabyObjectGuard_v1_6d.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- WolfBond BabyCare v1.7
        -- Clean normal baby-object guard.
        -- Baby items are scripted as base:normal care objects, not alarm clocks.
        -- This client guard only hides alarm menu entries if another mod or stale context path tries to add them.
        
        require "WolfBondBabyCare/WBB_API"
        
        WolfBondBabyCare = WolfBondBabyCare or {}
        
        local function isBaby(item)
            return WolfBondBabyCare.IsBabyOrCarrier and WolfBondBabyCare.IsBabyOrCarrier(item)
        end
        
        local function actualItems(items)
            if ISInventoryPane and ISInventoryPane.getActualItems then
                return ISInventoryPane.getActualItems(items)
            end
            return items or {}
        end
        
        local function removeAlarmOptions(context)
            if not context or not context.removeOptionByName then return end
            local names = {
                "Set Alarm",
                "Stop Alarm",
                "Set alarm",
                "Stop alarm",
                "ContextMenu_SetAlarm",
                "ContextMenu_StopAlarm",
            }
            if getText then
                local okSet, setName = pcall(function() return getText("ContextMenu_SetAlarm") end)
                if okSet and setName then table.insert(names, tostring(setName)) end
                local okStop, stopName = pcall(function() return getText("ContextMenu_StopAlarm") end)
                if okStop and stopName then table.insert(names, tostring(stopName)) end
            end
            for _, name in ipairs(names) do
                pcall(function() context:removeOptionByName(name) end)
            end
        end
        
        local function onFillInventoryObjectContextMenu(playerIndex, context, items)
            local hasBaby = false
            for _, item in ipairs(actualItems(items)) do
                if isBaby(item) then
                    hasBaby = true
                    if WolfBondBabyCare.DisableAlarmClockBehavior then
                        -- No-op for normal objects; defensive only.
                        WolfBondBabyCare.DisableAlarmClockBehavior(item)
                    end
                end
            end
            if hasBaby then removeAlarmOptions(context) end
        end
        
        if Events and Events.OnFillInventoryObjectContextMenu then
            Events.OnFillInventoryObjectContextMenu.Add(onFillInventoryObjectContextMenu)
        end
        
        print("[WolfBondBabyCare] clean baby-object/audio/no-provider-item guard loaded v1.7; baby items are normal care objects, not alarm clocks")
        return true
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 003: ZZZ_WBB_CleanBabyObjectGuard_v1_6d.lua =====

