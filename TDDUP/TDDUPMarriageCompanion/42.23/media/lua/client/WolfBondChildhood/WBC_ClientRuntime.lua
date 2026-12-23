-- TDDUP HF24 WolfBond Childhood integrated client runtime
-- HF24 mechanical consolidation: original auto-load chunks are wrapped independently
-- so top-level locals/returns remain isolated while execution order is preserved.
-- Do not split this file back into Z/ZZZ hotfix filenames.

-- HF67G3M0 production consolidation.
-- Retired absorbed P29-P34 experimental scaffolding and disabled shell/probe
-- implementations. The production age-3 IsoPlayer lane is preserved:
--
--   P35D  : retire old shell/legacy movement ownership
--   P35D1 : newborn/profile -> child IsoPlayer lane bridge
--   P35D2 : force-adopt wrapped baby into the age-3 lane
--   P35J  : real child actor creation/locks/adoption owner
--   P35L  : child-only birthday baseline
--
-- The current HF67G1/HF67B age-3 creator, M2.7 morph, M5.2 movement and G3K.1
-- retention all resolve this retained P35 lane.

-- ===== BEGIN ABSORBED SOURCE 001: WBC_BabyToChildContext.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- WolfBondChildhood Baby -> Child Context Stub
        -- WolfForge p8: hidden-by-default manual hook for profile-only conversion.
        --
        -- No world-context option is displayed unless explicitly enabled:
        --   WolfBond.Config.familyNewbornChildContext = true
        
        pcall(require, "WolfBondChildhood/WBC_BabyToChildHandoff")
        
        WolfBondChildhood = WolfBondChildhood or {}
        WolfBondChildhood.BabyToChildContext = WolfBondChildhood.BabyToChildContext or {}
        
        local C = WolfBondChildhood.BabyToChildContext
        C.VERSION = "v1_10d18p8-context-hidden-by-default"
        
        WolfBond = WolfBond or {}
        WolfBond.Config = WolfBond.Config or {}
        WolfBond.Config.familyNewbornChildContext = WolfBond.Config.familyNewbornChildContext == true
        
        local function log(msg)
            if WolfBond.Config.familyNewbornChildDebug == true then
                print("[WolfBondBabyToChildContext] " .. tostring(msg))
            end
        end
        
        local function getPlayerSafe(playerIndex)
            if getSpecificPlayer then
                local ok, player = pcall(function() return getSpecificPlayer(playerIndex or 0) end)
                if ok and player then return player end
            end
            if getPlayer then
                local ok, player = pcall(getPlayer)
                if ok and player then return player end
            end
            return nil
        end
        
        local function onFillWorldObjectContextMenu(playerIndex, context, worldObjects, test)
            if test then return end
            if not (WolfBond and WolfBond.Config and WolfBond.Config.familyNewbornChildContext == true) then return end
            if not context or not context.addOption then return end
            if not WolfBondChildhood or not WolfBondChildhood.BabyToChildHandoff then return end
        
            local player = getPlayerSafe(playerIndex or 0)
            local H = WolfBondChildhood.BabyToChildHandoff
            local ready = H.FindAgeReadyNewborns and H.FindAgeReadyNewborns(player) or {}
            if #ready <= 0 then return end
        
            context:addOption("Convert Age-Ready Newborn to Child", player, function()
                if WolfBond and WolfBond.FamilyNewbornChildActuator and WolfBond.FamilyNewbornChildActuator.Convert then
                    WolfBond.FamilyNewbornChildActuator.Convert(player, 3)
                end
            end)
        end
        
        function C.Install()
            if Events and Events.OnFillWorldObjectContextMenu and not C._installed then
                C._installed = true
                -- HF41 retired hidden age-ready child debug world context hook
                log("hidden context installed")
            end
        end
        
        C.Install()
        
        return C
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 001: WBC_BabyToChildContext.lua =====
-- ===== BEGIN ABSORBED SOURCE 006: WBC_Context.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- WolfBondChildhood client/context/debug v0.2 standalone cleanup
        -- No-console test build: right-click tools, logical child grouping, duplicate repair, child status card.
        
        require "WolfBondChildhood/WBC_Core"
        
        WolfBondChildhood = WolfBondChildhood or {}
        WolfBondChildhood.Client = WolfBondChildhood.Client or {}
        WolfBondChildhood.Client.VERSION = "v0.2d-standalone-toy-comfort-status-card-p4-hidden-until-childhood-test"
        
        
        -- v1.10d18p4: childhood test/debug context is preserved but hidden until the
        -- active testing focus moves from spouse/intimacy animation validation to childhood.
        WolfBondChildhood.Client.ContextEnabled = WolfBondChildhood.Client.ContextEnabled == true
        WolfBondChildhood.Client.WorldDebugContextEnabled = WolfBondChildhood.Client.WorldDebugContextEnabled == true
        WolfBondChildhood.Client.InventoryDebugContextEnabled = WolfBondChildhood.Client.InventoryDebugContextEnabled == true
        WolfBondChildhood.Client.ShowInConsolidatedArchiveOnly = WolfBondChildhood.Client.ShowInConsolidatedArchiveOnly ~= false
        
        
        local function getDebugPlayer()
            local player = nil
            if getPlayer then
                local ok, result = pcall(getPlayer)
                if ok and result then player = result end
            end
            if not player and getSpecificPlayer then
                local ok, result = pcall(function() return getSpecificPlayer(0) end)
                if ok and result then player = result end
            end
            return player
        end
        
        local function say(player, text)
            text = tostring(text or "")
            print("[WolfBondChildhood] " .. text)
            if player and WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say then
                local ok, result = pcall(function() return WolfBond.PairedDialogue.say(player, text, nil) end)
                if ok and result ~= false then return end
            end
            if player and player.Say then
                pcall(function() player:Say(text) end)
            end
        end
        
        local function getActualItems(items)
            if ISInventoryPane and ISInventoryPane.getActualItems then
                local ok, result = pcall(function() return ISInventoryPane.getActualItems(items) end)
                if ok and result then return result end
            end
            return items or {}
        end
        
        local function getItemFullTypeSafe(item)
            if not item or not item.getFullType then return "unknown" end
            local ok, value = pcall(function() return item:getFullType() end)
            if ok and value then return tostring(value) end
            return "unknown"
        end
        
        local function getItemNameSafe(item)
            if not item then return "unknown" end
            if item.getName then
                local ok, value = pcall(function() return item:getName() end)
                if ok and value then return tostring(value) end
            end
            return getItemFullTypeSafe(item)
        end
        
        local function isBabyLike(item)
            if not item then return false end
            if WolfBondChildhood and WolfBondChildhood.IsScannableChildItem then
                local ok, result = pcall(function() return WolfBondChildhood.IsScannableChildItem(item) end)
                if ok then return result == true end
            end
        
            -- Fallback: only our explicit profile/memory items are considered child records.
            local ft = getItemFullTypeSafe(item)
            if ft == WolfBondChildhood.PROFILE_ITEM then return true end
            if ft == WolfBondChildhood.MEMORY_ITEM then return true end
            return false
        end
        
        local function selectedChildItem(items, player)
            local actual = getActualItems(items)
            for _, item in ipairs(actual) do
                if isBabyLike(item) then return item end
            end
            return nil
        end
        
        local function getModDataSafe(item)
            if not item or not item.getModData then return nil end
            local ok, md = pcall(function() return item:getModData() end)
            if ok then return md end
            return nil
        end
        
        local function getRecordDobHour(record)
            if not record then return -1 end
            return tonumber(record.dobWorldAgeHours or (record.dob and record.dob.worldAgeHours)) or -1
        end
        
        local function collectRawEntries(player)
            local entries = {}
            if not player or not player.getInventory then return entries end
        
            local okInv, inv = pcall(function() return player:getInventory() end)
            if not okInv or not inv or not inv.getItems then return entries end
        
            local okList, list = pcall(function() return inv:getItems() end)
            if not okList or not list or not list.size then return entries end
        
            local count = 0
            local okSize, sizeResult = pcall(function() return list:size() end)
            if okSize and tonumber(sizeResult) then count = tonumber(sizeResult) end
        
            for i = 0, count - 1 do
                local okItem, item = pcall(function() return list:get(i) end)
                if okItem and item and isBabyLike(item) then
                    local md = getModDataSafe(item)
                    local rec = WolfBondChildhood.GetRecord(item)
                    if md and md.WolfBondChildhoodDuplicateProfileRetired == true then
                        -- v0.2: archived duplicate profile markers are preserved in inventory but ignored by active child scans.
                    else
                        if rec then
                            WolfBondChildhood.UpdateRecordAging(rec)
                            WolfBondChildhood.NormalizeRecordSafety(rec)
                        end
                        entries[#entries + 1] = {
                            item = item,
                        index = i,
                        fullType = getItemFullTypeSafe(item),
                        itemName = getItemNameSafe(item),
                        role = WolfBondChildhood.GetItemRole(item),
                        record = rec,
                        babyCare = md and md.WolfBondBabyCare or nil,
                            retired = md and md.WolfBondChildhoodRetiredBabyCarrier == true or false,
                        }
                    end
                end
            end
        
            table.sort(entries, function(a, b)
                local ah = getRecordDobHour(a.record)
                local bh = getRecordDobHour(b.record)
                if ah == bh then return tostring(a.fullType) < tostring(b.fullType) end
                return ah > bh
            end)
        
            return entries
        end
        
        local function childKeyForEntry(entry)
            if entry and entry.record and entry.record.childId then return tostring(entry.record.childId) end
            if entry and entry.babyCare and entry.babyCare.childId then return tostring(entry.babyCare.childId) end
            return "unregistered:" .. tostring(entry and entry.index or 0)
        end
        
        local function buildChildGroups(player)
            local raw = collectRawEntries(player)
            local byId = {}
            local groups = {}
        
            for _, entry in ipairs(raw) do
                local key = childKeyForEntry(entry)
                local group = byId[key]
                if not group then
                    group = {
                        childId = key,
                        items = {},
                        record = entry.record,
                        babyEntry = nil,
                        retiredBabyEntry = nil,
                        profileEntry = nil,
                        memoryEntry = nil,
                        primaryEntry = nil,
                        rawCount = 0,
                        newestDobHour = getRecordDobHour(entry.record),
                    }
                    byId[key] = group
                    groups[#groups + 1] = group
                end
        
                group.items[#group.items + 1] = entry
                group.rawCount = group.rawCount + 1
                if entry.record and (not group.record or getRecordDobHour(entry.record) >= getRecordDobHour(group.record)) then
                    group.record = entry.record
                end
                if getRecordDobHour(entry.record) > group.newestDobHour then group.newestDobHour = getRecordDobHour(entry.record) end
        
                if entry.role == "child_profile_marker" then group.profileEntry = entry end
                if entry.role == "childhood_memory" then group.memoryEntry = entry end
                if entry.role == "physical_baby_carrier" then group.babyEntry = entry end
                if entry.role == "retired_baby_carrier" then group.retiredBabyEntry = entry end
            end
        
            for _, group in ipairs(groups) do
                group.primaryEntry = group.profileEntry or group.babyEntry or group.retiredBabyEntry or group.items[1]
                group.hasBabyCarrier = group.babyEntry ~= nil or group.retiredBabyEntry ~= nil
                group.hasActiveBabyCarrier = group.babyEntry ~= nil
                group.hasRetiredBabyCarrier = group.retiredBabyEntry ~= nil
                group.hasProfileMarker = group.profileEntry ~= nil
            end
        
            table.sort(groups, function(a, b)
                return tonumber(a.newestDobHour or -1) > tonumber(b.newestDobHour or -1)
            end)
        
            return groups, raw
        end
        
        local function getNewestGroup(player)
            local groups, raw = buildChildGroups(player)
            if #groups > 0 then return groups[1], groups, raw end
            return nil, groups, raw
        end
        
        local function findGroupForItem(player, item)
            if not item then return getNewestGroup(player) end
            local rec = WolfBondChildhood.GetRecord(item)
            local childId = rec and rec.childId or nil
            local groups = buildChildGroups(player)
            if childId then
                for _, group in ipairs(groups) do
                    if tostring(group.childId) == tostring(childId) then return group, groups end
                end
            end
            for _, group in ipairs(groups) do
                for _, entry in ipairs(group.items) do
                    if entry.item == item then return group, groups end
                end
            end
            return nil, groups
        end
        
        local function applyRecordToGroup(player, record)
            if not player or not record or not record.childId then return 0 end
            local count = 0
            local items = WolfBondChildhood.FindChildItemsById(player, record.childId)
            for _, item in ipairs(items) do
                WolfBondChildhood.StampObject(item, record)
                count = count + 1
            end
            return count
        end
        
        local function printEntryLine(entry, idx)
            local roleText = tostring(entry.role or "unknown")
            local babyCareText = "BabyCare=false"
            if entry.babyCare then
                babyCareText = "BabyCare=true childId=" .. tostring(entry.babyCare.childId)
                    .. " needsNaming=" .. tostring(entry.babyCare.needsNaming)
                    .. " name=" .. tostring(entry.babyCare.name)
                    .. " retired=" .. tostring(entry.babyCare.retiredByChildhood)
            end
        
            if entry.record then
                print("[WolfBondChildhood]   item[" .. tostring(idx) .. "] role=" .. roleText
                    .. " name=" .. tostring(entry.itemName)
                    .. " type=" .. tostring(entry.fullType)
                    .. " retired=" .. tostring(entry.retired)
                    .. " " .. WolfBondChildhood.FormatRecordDiagnostic(entry.record)
                    .. " " .. babyCareText)
            else
                print("[WolfBondChildhood]   item[" .. tostring(idx) .. "] role=" .. roleText
                    .. " name=" .. tostring(entry.itemName)
                    .. " type=" .. tostring(entry.fullType)
                    .. " record=false "
                    .. babyCareText)
            end
        end
        
        local function printChildGroup(group, idx)
            if not group then return end
            local rec = group.record
            if rec then
                WolfBondChildhood.UpdateRecordAging(rec)
                WolfBondChildhood.NormalizeRecordSafety(rec)
                print("[WolfBondChildhood] logicalChild[" .. tostring(idx) .. "]"
                    .. " childId=" .. tostring(rec.childId)
                    .. " logicalItems=" .. tostring(group.rawCount)
                    .. " activeBabyCarrier=" .. tostring(group.hasActiveBabyCarrier)
                    .. " retiredBabyCarrier=" .. tostring(group.hasRetiredBabyCarrier)
                    .. " profileMarker=" .. tostring(group.hasProfileMarker)
                    .. " " .. WolfBondChildhood.FormatRecordDiagnostic(rec))
            else
                print("[WolfBondChildhood] logicalChild[" .. tostring(idx) .. "] childId=" .. tostring(group.childId) .. " record=false logicalItems=" .. tostring(group.rawCount))
            end
            for j, entry in ipairs(group.items) do
                printEntryLine(entry, j)
            end
        end
        
        local function shortGroupSummary(group)
            if not group then return "No baby/child item found." end
            if not group.record then return "Child group has no Childhood record yet." end
            WolfBondChildhood.UpdateRecordAging(group.record)
            WolfBondChildhood.NormalizeRecordSafety(group.record)
            local duplicateNote = ""
            if (tonumber(group.rawCount) or 0) > 1 then
                duplicateNote = " | grouped items=" .. tostring(group.rawCount)
            end
            return WolfBondChildhood.SummarizeRecord(group.record)
                .. duplicateNote
                .. " | baby=" .. tostring(group.hasActiveBabyCarrier)
                .. " retiredBaby=" .. tostring(group.hasRetiredBabyCarrier)
                .. " profile=" .. tostring(group.hasProfileMarker)
        end
        
        local function statusCardText(group)
            if not group then return "No child record found. Use Create Test Birth Profile." end
            local rec = group.record
            if not rec then return "Selected child item has no record. Use Register With Childhood." end
            WolfBondChildhood.UpdateRecordAging(rec)
            WolfBondChildhood.NormalizeRecordSafety(rec)
            WolfBondChildhood.EnsureDevelopmentState(rec)
            return WolfBondChildhood.GetChildCardText(rec)
        end
        
        function WolfBondChildhood.DebugCollectProfiles()
            local player = getDebugPlayer()
            if not player then
                print("[WolfBondChildhood] DebugCollectProfiles failed: no player")
                return {}
            end
            local groups = buildChildGroups(player)
            return groups
        end
        
        function WolfBondChildhood.DebugCollectRawProfileItems()
            local player = getDebugPlayer()
            if not player then return {} end
            return collectRawEntries(player)
        end
        
        function WolfBondChildhood.DebugPrintPipelineStatus()
            local status = WolfBondChildhood.PrintPipelineStatus()
            return status
        end
        
        function WolfBondChildhood.DebugPrintProfiles()
            WolfBondChildhood.DebugPrintPipelineStatus()
            local player = getDebugPlayer()
            local groups, raw = buildChildGroups(player)
            print("[WolfBondChildhood] logical child count=" .. tostring(#groups) .. " raw child/profile items=" .. tostring(#raw))
            if #groups == 0 then
                print("[WolfBondChildhood] no WolfBond baby/child/profile items found in player inventory")
                return groups
            end
            for i, group in ipairs(groups) do
                printChildGroup(group, i)
            end
            return groups
        end
        
        function WolfBondChildhood.DebugCreateBirthProfile(name, gender)
            local player = getDebugPlayer()
            if not player then
                print("[WolfBondChildhood] DebugCreateBirthProfile failed: no player")
                return nil, nil
            end
        
            local opts = {
                source = "debug_context_birth_v0_2",
                name = name or "Debug Baby",
                gender = gender,
                promptName = false,
                needsNaming = false,
            }
        
            local baby, record = WolfBondChildhood.OnPregnancyBirth(player, nil, opts)
        
            -- Fallback: create a profile marker if BabyCare item creation was unavailable.
            if not baby and player.getInventory then
                local inv = player:getInventory()
                if inv and inv.AddItem then
                    local okItem, item = pcall(function() return inv:AddItem(WolfBondChildhood.PROFILE_ITEM) end)
                    if okItem and item then
                        baby = item
                        record = WolfBondChildhood.MakeRecord(player, nil, opts)
                        WolfBondChildhood.StampObject(baby, record)
                        WolfBondChildhood.MarkItemRole(baby, "child_profile_marker")
                        if item.setName then pcall(function() item:setName((record.name or "Debug Baby") .. " - profile fallback") end) end
                        print("[WolfBondChildhood] DebugCreateBirthProfile used profile fallback because no baby item was created")
                    end
                end
            end
        
            if baby and record then
                print("[WolfBondChildhood] DebugCreateBirthProfile OK " .. WolfBondChildhood.FormatRecordDiagnostic(record))
            else
                print("[WolfBondChildhood] DebugCreateBirthProfile failed: no item/record created")
            end
        
            WolfBondChildhood.DebugPrintProfiles()
            return baby, record
        end
        
        function WolfBondChildhood.DebugAgeNewestTo3()
            local player = getDebugPlayer()
            if not player then
                print("[WolfBondChildhood] DebugAgeNewestTo3 failed: no player")
                return nil, nil
            end
        
            local group = getNewestGroup(player)
            if not group then
                print("[WolfBondChildhood] DebugAgeNewestTo3 found no baby/child/profile items. Create a debug birth profile first.")
                return nil, nil
            end
        
            local entry = group.babyEntry or group.profileEntry or group.primaryEntry
            if not entry then return nil, nil end
        
            local record = entry.record
            if not record then
                record = WolfBondChildhood.MakeRecord(player, nil, { source = "debug_age_newest_register_v0_2" })
                WolfBondChildhood.StampObject(entry.item, record)
            end
        
            record.debugAgeYears = 3
            WolfBondChildhood.UpdateRecordAging(record)
            WolfBondChildhood.NormalizeRecordSafety(record)
            applyRecordToGroup(player, record)
        
            local profile, convertedRecord = nil, record
            if group.profileEntry then
                profile = group.profileEntry.item
                WolfBondChildhood.StampObject(profile, record)
                print("[WolfBondChildhood] DebugAgeNewestTo3 reused existing profile marker")
            else
                profile, convertedRecord = WolfBondChildhood.ConvertBabyToChildProfile(player, entry.item, 3)
                if profile and convertedRecord then record = convertedRecord end
            end
        
            -- v0.2c: make manual age-3 conversion match the single-fire path.
            -- If a physical BabyCare carrier is still active after profile creation/reuse, retire it now.
            if group and group.babyEntry and group.babyEntry.item then
                local babyRec = WolfBondChildhood.GetRecord(group.babyEntry.item) or record
                if babyRec then
                    WolfBondChildhood.UpdateRecordAging(babyRec)
                    WolfBondChildhood.NormalizeRecordSafety(babyRec)
                    if (tonumber(babyRec.ageYears) or 0) >= 3 then
                        local okRetire, retireReason = WolfBondChildhood.RetireBabyCarrier(player, group.babyEntry.item, babyRec)
                        print("[WolfBondChildhood] DebugAgeNewestTo3 auto-retire carrier ok=" .. tostring(okRetire) .. " reason=" .. tostring(retireReason))
                    end
                end
            end
            WolfBondChildhood.RetireAgeReadyBabyCarriers(player)
        
            print("[WolfBondChildhood] DebugAgeNewestTo3 OK " .. WolfBondChildhood.FormatRecordDiagnostic(record))
            WolfBondChildhood.DebugPrintProfiles()
            return profile, record
        end
        
        function WolfBondChildhood.DebugValidateAllProfiles()
            local groups = WolfBondChildhood.DebugCollectProfiles()
            local okAll = true
            local checked = 0
            local ignored = 0
        
            for i, group in ipairs(groups) do
                if group.record then
                    checked = checked + 1
                    local ok, problems = WolfBondChildhood.ValidateRecord(group.record)
                    if not ok then okAll = false end
                    print("[WolfBondChildhood] validate logicalChild[" .. tostring(i) .. "] ok=" .. tostring(ok)
                        .. " problems=" .. tostring(problems and table.concat(problems, ",") or "none")
                        .. " items=" .. tostring(group.rawCount))
                else
                    ignored = ignored + 1
                    print("[WolfBondChildhood] validate ignored non-child inventory group[" .. tostring(i) .. "]"
                        .. " childId=" .. tostring(group.childId)
                        .. " items=" .. tostring(group.rawCount))
                end
            end
        
            if checked == 0 then okAll = false end
            print("[WolfBondChildhood] validate all ok=" .. tostring(okAll)
                .. " logicalChildren=" .. tostring(checked)
                .. " ignoredNonChildItems=" .. tostring(ignored))
            return okAll, checked
        end
        
        function WolfBondChildhood.DebugRepairDuplicateRecords()
            local player = getDebugPlayer()
            if not player then return false, 0, 0 end
            local ok, childCount, repaired, retiredDuplicateProfiles = WolfBondChildhood.RepairDuplicateInventoryRecords(player)
            WolfBondChildhood.DebugPrintProfiles()
            return ok, childCount, repaired, retiredDuplicateProfiles
        end
        
        
        local function actionBabiesProviderScrub(player)
            local ok, status = WolfBondChildhood.DebugBabiesProviderScrub()
            if ok then
                say(player, "Dependency purge bridge check PASS. removed=" .. tostring(status.removed) .. " blocked=" .. tostring(status.blockedRemaining))
            else
                say(player, "Dependency purge bridge check FAIL. Check console.")
            end
            return ok, status
        end
        
        local function actionQuickStatus(player)
            player = player or getDebugPlayer()
            local status = WolfBondChildhood.DebugPrintPipelineStatus()
            local groups, raw = buildChildGroups(player)
            say(player, "Childhood " .. tostring(status.version)
                .. " | BabyCare=" .. tostring(status.babyCareGlobal)
                .. " | logical children=" .. tostring(#groups)
                .. " | raw items=" .. tostring(#raw)
                .. " | toyComfort=" .. tostring(status.toyComfortEnabled))
        end
        
        local function actionPrintProfiles(player)
            player = player or getDebugPlayer()
            local groups = WolfBondChildhood.DebugPrintProfiles()
            local newest = groups and groups[1] or nil
            if newest then
                say(player, "Newest: " .. shortGroupSummary(newest))
            else
                say(player, "No child records found. Use: Create Test Birth Profile.")
            end
        end
        
        local function actionStatusCard(player, item)
            player = player or getDebugPlayer()
            local group = findGroupForItem(player, item)
            if group then
                printChildGroup(group, 1)
            end
            say(player, statusCardText(group))
        end
        
        local function actionCreateTestBirth(player)
            player = player or getDebugPlayer()
            local baby, record = WolfBondChildhood.DebugCreateBirthProfile("Debug Baby", nil)
            if baby and record then
                say(player, "Created test baby: age " .. tostring(record.ageYears) .. " / " .. tostring(record.stage) .. " / safe=" .. tostring(record.noAdultContent))
            else
                say(player, "Create test baby failed. Check console log after exit.")
            end
        end
        
        local function actionRegisterSelected(player, item)
            player = player or getDebugPlayer()
            if not item then
                local group = getNewestGroup(player)
                item = group and group.primaryEntry and group.primaryEntry.item or nil
            end
            if not item then
                say(player, "No baby/child item found. Use Create Test Birth Profile first.")
                return
            end
            local rec = WolfBondChildhood.GetRecord(item)
            if not rec then
                rec = WolfBondChildhood.MakeRecord(player, nil, { source = "manual_context_register_v0_2" })
                WolfBondChildhood.StampObject(item, rec)
            end
            WolfBondChildhood.UpdateRecordAging(rec)
            WolfBondChildhood.NormalizeRecordSafety(rec)
            applyRecordToGroup(player, rec)
            say(player, "Registered: " .. WolfBondChildhood.SummarizeRecord(rec))
        end
        
        local function hf67bBirthdayBridge()
            return WolfBond and WolfBond.HF67BPostpartumChild or nil
        end

        local function actionSetSelectedAge(player, item, age)
            player = player or getDebugPlayer()
            if not item then
                local group = getNewestGroup(player)
                item = group and group.primaryEntry and group.primaryEntry.item or nil
            end
            if not item then
                say(player, "No baby/child item found.")
                return
            end

            -- HF67B: a physical newborn crossing age three becomes a real child
            -- through the guarded P35L/P35J birthday creator.  Do not silently
            -- replace the newborn with a profile-only marker.
            local isBaby = WolfBondChildhood.IsPhysicalBabyCarrier
                and WolfBondChildhood.IsPhysicalBabyCarrier(item) == true
            if isBaby and tonumber(age or 0) >= 3 then
                local B = hf67bBirthdayBridge()
                if B and B.StartBirthdayForItem then
                    local ok,why = B.StartBirthdayForItem(item, "childhood_context_age_"..tostring(age), nil, "Messy")
                    say(player, ok and "Birthday time. They are ready to take their first steps into the world."
                        or ("Child birthday could not start: "..tostring(why)))
                    return
                end
                say(player, "Child birthday bridge is unavailable; age was not changed.")
                return
            end

            local rec = WolfBondChildhood.GetRecord(item)
            if not rec then
                rec = WolfBondChildhood.MakeRecord(player, nil, { source = "debug_context_set_age_v0_2" })
                WolfBondChildhood.StampObject(item, rec)
            end

            rec.debugAgeYears = age
            WolfBondChildhood.UpdateRecordAging(rec)
            WolfBondChildhood.NormalizeRecordSafety(rec)
            local stamped = applyRecordToGroup(player, rec)
            say(player, "Age set: " .. tostring(rec.ageYears) .. " / " .. tostring(rec.stage) .. " / safe=" .. tostring(rec.noAdultContent) .. " / syncedItems=" .. tostring(stamped))
            print("[WolfBondChildhood] context age set childId=" .. tostring(rec.childId) .. " " .. WolfBondChildhood.FormatRecordDiagnostic(rec))
        end

        local function actionAgeNewestTo3(player)
            player = player or getDebugPlayer()
            local B = hf67bBirthdayBridge()
            if B and B.StartFirstFamilyBirthday then
                local ok,why = B.StartFirstFamilyBirthday("childhood_context_age_newest_to_3", nil, "Messy")
                say(player, ok and "Birthday time. They are ready to take their first steps into the world."
                    or ("No family newborn was ready for a birthday: "..tostring(why)))
                return
            end
            say(player, "Child birthday bridge is unavailable; no profile-only conversion was performed.")
        end

        local function actionCreateProfileFromSelected(player, item)
            player = player or getDebugPlayer()
            if not item then
                local group = getNewestGroup(player)
                item = group and group.primaryEntry and group.primaryEntry.item or nil
            end
            if not item then
                say(player, "No baby item found. Use Create Test Birth Profile first.")
                return
            end
        
            local profile, rec = WolfBondChildhood.ConvertBabyToChildProfile(player, item, 3)
            if profile and rec then
                applyRecordToGroup(player, rec)
                say(player, "Age-3 child profile marker ready/reused: " .. tostring(rec.name or "Child"))
            else
                say(player, "Child profile marker failed.")
            end
        end
        
        local function actionValidate(player)
            player = player or getDebugPlayer()
            local okAll, count = WolfBondChildhood.DebugValidateAllProfiles()
            say(player, "Validate child records: ok=" .. tostring(okAll) .. " logicalChildren=" .. tostring(count))
        end
        
        local function actionRepairDuplicates(player)
            player = player or getDebugPlayer()
            if not player then return end
            local ok, childCount, repaired, retiredDuplicateProfiles = WolfBondChildhood.DebugRepairDuplicateRecords()
            say(player, "Duplicate repair: ok=" .. tostring(ok) .. " logicalChildren=" .. tostring(childCount) .. " repaired=" .. tostring(repaired) .. " retiredProfiles=" .. tostring(retiredDuplicateProfiles or 0))
        end
        
        local function actionRetireBabyCarrier(player, item)
            player = player or getDebugPlayer()
            if not player then return end
        
            local target = nil
            local group = findGroupForItem(player, item)
            if item and WolfBondChildhood.IsPhysicalBabyCarrier(item) then
                target = item
            elseif group and group.babyEntry then
                target = group.babyEntry.item
            end
        
            if not target then
                say(player, "No active physical baby carrier found for newest/selected child.")
                return
            end
        
            local rec = WolfBondChildhood.GetRecord(target)
            if not rec then
                say(player, "Baby carrier has no Childhood record. Register it first.")
                return
            end
            WolfBondChildhood.UpdateRecordAging(rec)
            if (tonumber(rec.ageYears) or 0) < 3 then
                say(player, "Not retired: child is under age 3. Set age 3 first.")
                return
            end
        
            local ok, reason = WolfBondChildhood.RetireBabyCarrier(player, target, rec)
            WolfBondChildhood.RepairDuplicateInventoryRecords(player)
            say(player, "Retire baby carrier: " .. tostring(ok) .. " / " .. tostring(reason))
        end
        
        
        local function actionRetireAllAgeReadyCarriers(player)
            player = player or getDebugPlayer()
            if not player then return end
            local ok, checked, retired, skippedUnderage, skippedNoRecord, failed = WolfBondChildhood.RetireAgeReadyBabyCarriers(player)
            say(player, "Retire all age-3 carriers: ok=" .. tostring(ok)
                .. " checked=" .. tostring(checked)
                .. " retired=" .. tostring(retired)
                .. " underage=" .. tostring(skippedUnderage)
                .. " noRecord=" .. tostring(skippedNoRecord)
                .. " failed=" .. tostring(failed))
        end
        
        
        local function hasInventoryItemFullType(player, fullType)
            if not player or not player.getInventory then return false end
            local okInv, inv = pcall(function() return player:getInventory() end)
            if not okInv or not inv or not inv.getItems then return false end
            local okList, list = pcall(function() return inv:getItems() end)
            if not okList or not list or not list.size then return false end
            local okSize, size = pcall(function() return list:size() end)
            if not okSize or not tonumber(size) then return false end
            for i = 0, tonumber(size) - 1 do
                local okItem, item = pcall(function() return list:get(i) end)
                if okItem and item and getItemFullTypeSafe(item) == fullType then return true end
            end
            return false
        end
        
        local function giveToyIfMissing(player, fullType)
            if not player or not player.getInventory or not fullType then return false, "missing_player_or_type" end
            if hasInventoryItemFullType(player, fullType) then return false, "already_present" end
            local inv = player:getInventory()
            if not inv then return false, "missing_inventory" end
            local ok, item = pcall(function() return inv:AddItem(fullType) end)
            if ok and item then return true, "added" end
            return false, tostring(item or "add_failed")
        end
        
        local function actionGiveToySet(player)
            player = player or getDebugPlayer()
            if not player then return end
            local added = 0
            local present = 0
            for fullType, _ in pairs(WolfBondChildhood.ToyCatalog or {}) do
                local ok, reason = giveToyIfMissing(player, fullType)
                if ok then added = added + 1 else present = present + 1 end
            end
            say(player, "Toy set ready: added=" .. tostring(added) .. " alreadyPresent=" .. tostring(present))
            print("[WolfBondChildhood] v0.2 toy set ready added=" .. tostring(added) .. " alreadyPresent=" .. tostring(present))
        end
        
        local function actionScanToyComfort(player, item)
            player = player or getDebugPlayer()
            if not player then return end
            local group = findGroupForItem(player, item)
            if not group or not group.record then
                say(player, "No child record found for toy comfort.")
                return
            end
            local ok, reasonOrBest = WolfBondChildhood.ScanAndApplyToyComfort(player, group.record)
            applyRecordToGroup(player, group.record)
            if ok then
                local best = reasonOrBest
                local label = best and best.profile and best.profile.label or "toy"
                say(player, "Toy comfort applied: " .. tostring(label) .. " | " .. WolfBondChildhood.GetChildCardText(group.record))
                print("[WolfBondChildhood] toy comfort applied childId=" .. tostring(group.record.childId) .. " toy=" .. tostring(label) .. " " .. WolfBondChildhood.FormatRecordDiagnostic(group.record))
            else
                say(player, "Toy comfort not applied: " .. tostring(reasonOrBest))
                print("[WolfBondChildhood] toy comfort not applied reason=" .. tostring(reasonOrBest))
            end
        end
        
        local function actionGiveBestToyAndApply(player, item)
            player = player or getDebugPlayer()
            if not player then return end
            local group = findGroupForItem(player, item)
            if not group or not group.record then
                say(player, "No child record found for best toy.")
                return
            end
            WolfBondChildhood.UpdateRecordAging(group.record)
            local age = tonumber(group.record.ageYears) or 3
            local preferred = "WolfBond.PlushToy"
            if age >= 5 and age <= 7 then preferred = "WolfBond.DrawingSupplies" end
            if age >= 8 and age <= 10 then preferred = "WolfBond.ToyMedicalKit" end
            if age >= 11 then preferred = "WolfBond.DrawingSupplies" end
            local added, reason = giveToyIfMissing(player, preferred)
            local ok, result = WolfBondChildhood.ScanAndApplyToyComfort(player, group.record)
            applyRecordToGroup(player, group.record)
            say(player, "Best toy ready added=" .. tostring(added) .. " reason=" .. tostring(reason) .. " comfortApplied=" .. tostring(ok))
            print("[WolfBondChildhood] best toy action childId=" .. tostring(group.record.childId) .. " preferred=" .. tostring(preferred) .. " added=" .. tostring(added) .. " apply=" .. tostring(ok) .. " result=" .. tostring(result))
        end
        
        
        local function actionApplyPlayerPreset(player, item)
            player = player or getDebugPlayer()
            if not player then return end
            local age = 18
            local rec = item and WolfBondChildhood.GetRecord(item) or nil
            if not rec then
                local group = getNewestGroup(player)
                rec = group and group.record or nil
            end
            if rec then age = rec.ageYears or 18 end
            local ok, reason = WolfBondChildhood.ApplyGrowthPresetToActor(player, age)
            say(player, "Growth preset test on player: " .. tostring(ok) .. " / " .. tostring(reason))
        end
        
        
        local function runFullSingleFireSequence(player)
            player = player or getDebugPlayer()
            if not player then
                print("[WolfBondChildhood] single-fire full test failed: no player")
                return false, "no_player"
            end
        
            local report = {
                ok = true,
                steps = {},
                finalLogical = 0,
                finalRaw = 0,
            }
        
            local function recordStep(label, ok, detail)
                report.steps[#report.steps + 1] = { label = label, ok = ok, detail = detail }
                print("[WolfBondChildhood] SINGLE-FIRE " .. tostring(label) .. " -> ok=" .. tostring(ok) .. " detail=" .. tostring(detail))
                if not ok then report.ok = false end
            end
        
            local function step(label, fn)
                print("[WolfBondChildhood] SINGLE-FIRE begin: " .. tostring(label))
                local ok, a, b, c = pcall(fn)
                if ok then
                    recordStep(label, true, tostring(a or "ok"))
                    return true, a, b, c
                else
                    recordStep(label, false, tostring(a))
                    return false, a, b, c
                end
            end
        
            say(player, "WolfBond Childhood: running single-fire safe test.")
            print("[WolfBondChildhood] ===== SINGLE-FIRE SAFE TEST START v0.2d =====")
        
            step("1 pipeline status", function()
                local status = WolfBondChildhood.DebugPrintPipelineStatus()
                if not status then error("missing_pipeline_status") end
                return "version=" .. tostring(status.version)
                    .. " BabyCare=" .. tostring(status.babyCareGlobal)
                    .. " Babies=" .. tostring(status.babiesRequirementSatisfied)
                    .. " actorSpawn=" .. tostring(status.actorSpawningEnabled)
            end)
        
            step("1b dependency purge / disabled Babies bridge check", function()
                if not WolfBondChildhood.DebugBabiesProviderScrub then error("dependency_purge_debug_missing") end
                local ok, status = WolfBondChildhood.DebugBabiesProviderScrub()
                if not ok then
                    error("dependency_purge_check_failed active=" .. tostring(status and status.active)
                        .. " blockedRemaining=" .. tostring(status and status.blockedRemaining)
                        .. " bridge=" .. tostring(status and status.metadataBridgeState))
                end
                return "active=" .. tostring(status.active)
                    .. " removed=" .. tostring(status.removed)
                    .. " blockedRemaining=" .. tostring(status.blockedRemaining)
                    .. " bridge=" .. tostring(status.metadataBridgeState)
            end)
        
            step("2 create or reuse test birth profile", function()
                local groups = WolfBondChildhood.DebugCollectProfiles()
                if groups and #groups > 0 then
                    local newest = groups[1]
                    return "reused existing childId=" .. tostring(newest and newest.childId or "unknown")
                end
        
                local baby, record = WolfBondChildhood.DebugCreateBirthProfile("Debug Baby", nil)
                if not baby or not record then error("create_test_birth_failed") end
                return "created childId=" .. tostring(record.childId)
            end)
        
            step("3 age newest baby to 3 and make/reuse profile marker", function()
                local profile, record = WolfBondChildhood.DebugAgeNewestTo3()
                if not record then error("age_newest_to_3_failed") end
                if not profile then error("profile_marker_missing_after_age3") end
                return "childId=" .. tostring(record.childId)
                    .. " age=" .. tostring(record.ageYears)
                    .. " stage=" .. tostring(record.stage)
                    .. " profile=" .. tostring(profile ~= nil)
            end)
        
            step("4 repair duplicate records", function()
                local ok, childCount, repaired, retiredDuplicateProfiles = WolfBondChildhood.DebugRepairDuplicateRecords()
                if not ok then error("repair_duplicate_records_failed") end
                if tonumber(childCount or 0) < 1 then error("repair_found_no_logical_children") end
                return "logicalChildren=" .. tostring(childCount) .. " repaired=" .. tostring(repaired) .. " retiredProfiles=" .. tostring(retiredDuplicateProfiles or 0)
            end)
        
            step("5 retire all age-3 baby carriers", function()
                local ok, checked, retired, skippedUnderage, skippedNoRecord, failed = WolfBondChildhood.RetireAgeReadyBabyCarriers(player)
                if not ok then error("retire_age_ready_carriers_failed failed=" .. tostring(failed)) end
                return "checked=" .. tostring(checked)
                    .. " retired=" .. tostring(retired)
                    .. " underage=" .. tostring(skippedUnderage)
                    .. " noRecord=" .. tostring(skippedNoRecord)
            end)
        
            step("6 validate all child safety flags", function()
                local okAll, count = WolfBondChildhood.DebugValidateAllProfiles()
                if not okAll then error("validate_all_failed logicalChildren=" .. tostring(count)) end
                return "validated logicalChildren=" .. tostring(count)
            end)
        
            step("7 toy comfort status-card test", function()
                local group = getNewestGroup(player)
                if not group or not group.record then error("no_logical_child_for_toy_comfort") end
                local added, reason = giveToyIfMissing(player, "WolfBond.PlushToy")
                local ok, best = WolfBondChildhood.ScanAndApplyToyComfort(player, group.record)
                applyRecordToGroup(player, group.record)
                if not ok then error("toy_comfort_failed:" .. tostring(best)) end
                local card = WolfBondChildhood.GetChildCardText(group.record)
                print("[WolfBondChildhood] SINGLE-FIRE child card after toy: " .. tostring(card))
                return "toyAdded=" .. tostring(added) .. " toyAddReason=" .. tostring(reason) .. " cardOK=true"
            end)
        
            step("8 final logical child summary", function()
                local groups, raw = buildChildGroups(player)
                report.finalLogical = groups and #groups or 0
                report.finalRaw = raw and #raw or 0
        
                print("[WolfBondChildhood] SINGLE-FIRE final logical child count=" .. tostring(report.finalLogical)
                    .. " raw child/profile items=" .. tostring(report.finalRaw))
        
                if not groups or #groups < 1 then error("no_final_logical_children") end
        
                local activeAgeReadyCarriers = 0
                for i, group in ipairs(groups) do
                    printChildGroup(group, i)
                    if group.babyEntry and group.babyEntry.record then
                        WolfBondChildhood.UpdateRecordAging(group.babyEntry.record)
                        if (tonumber(group.babyEntry.record.ageYears) or 0) >= 3 then
                            activeAgeReadyCarriers = activeAgeReadyCarriers + 1
                        end
                    end
                end
        
                local newest = groups[1]
                if newest then
                    local ok, problems = WolfBondChildhood.ValidateRecord(newest.record)
                    if not ok then
                        error("newest_record_invalid:" .. tostring(problems and table.concat(problems, ",") or "unknown"))
                    end
                end
        
                if activeAgeReadyCarriers > 0 then
                    error("active_age3_baby_carriers=" .. tostring(activeAgeReadyCarriers))
                end
        
                return "logical=" .. tostring(report.finalLogical) .. " raw=" .. tostring(report.finalRaw) .. " activeAge3Carriers=0"
            end)
        
            print("[WolfBondChildhood] ===== SINGLE-FIRE SAFE TEST SUMMARY =====")
            for i, s in ipairs(report.steps) do
                print("[WolfBondChildhood] step[" .. tostring(i) .. "] " .. tostring(s.label)
                    .. " ok=" .. tostring(s.ok)
                    .. " detail=" .. tostring(s.detail))
            end
        
            if report.ok then
                say(player, "Childhood single-fire test PASS. logical=" .. tostring(report.finalLogical) .. " raw=" .. tostring(report.finalRaw))
                print("[WolfBondChildhood] SINGLE-FIRE RESULT: PASS logical=" .. tostring(report.finalLogical) .. " raw=" .. tostring(report.finalRaw))
            else
                say(player, "Childhood single-fire test FAIL. Check console for SINGLE-FIRE lines.")
                print("[WolfBondChildhood] SINGLE-FIRE RESULT: FAIL logical=" .. tostring(report.finalLogical) .. " raw=" .. tostring(report.finalRaw))
            end
        
            print("[WolfBondChildhood] ===== SINGLE-FIRE SAFE TEST END =====")
            return report.ok, report
        end
        
        function WolfBondChildhood.DebugRunFullSafeSequence()
            return runFullSingleFireSequence(getDebugPlayer())
        end
        
        local function actionRunFullSingleFire(player)
            runFullSingleFireSequence(player)
        end
        
        
        local function addAgeSubmenu(parentMenu, player, item)
            local ageRoot = parentMenu:addOption("Selected/Newest: Debug Set Age", nil, nil)
            local ageSub = ISContextMenu:getNew(parentMenu)
            parentMenu:addSubMenu(ageRoot, ageSub)
            ageSub:addOption("Age 0 Baby", player, function(p) actionSetSelectedAge(p, item, 0) end)
            ageSub:addOption("Age 3 Toddler -> Enter Childhood", player, function(p) actionSetSelectedAge(p, item, 3) end)
            ageSub:addOption("Age 4 Letters", player, function(p) actionSetSelectedAge(p, item, 4) end)
            ageSub:addOption("Age 8 Child", player, function(p) actionSetSelectedAge(p, item, 8) end)
            ageSub:addOption("Age 10 Helper", player, function(p) actionSetSelectedAge(p, item, 10) end)
            ageSub:addOption("Age 13 Teen", player, function(p) actionSetSelectedAge(p, item, 13) end)
            ageSub:addOption("Age 16 Older Teen", player, function(p) actionSetSelectedAge(p, item, 16) end)
            ageSub:addOption("Age 18 Adult Family Member", player, function(p) actionSetSelectedAge(p, item, 18) end)
        end
        
        local function addChildhoodSubmenu(context, player, item, forceDebug)
            if not context or not player then return end
        
            local label = "Family / Childhood"
            if forceDebug and not item then label = "Family / Childhood Debug" end
        
            local rootOpt = context:addOption(label, nil, nil)
            local sub = ISContextMenu:getNew(context)
            context:addSubMenu(rootOpt, sub)
        
            sub:addOption("Status: Quick Pipeline Check", player, function(p) actionQuickStatus(p) end)
            sub:addOption("RUN FULL SAFE TEST ONCE", player, function(p) actionRunFullSingleFire(p) end)
            sub:addOption("Dependency Purge: Disabled Babies Bridge Check", player, function(p) actionBabiesProviderScrub(p) end)
            sub:addOption("Child Status Card / Show Newest", player, function(p) actionStatusCard(p, item) end)
            sub:addOption("Toy Comfort: Give Test Toy Set", player, function(p) actionGiveToySet(p) end)
            sub:addOption("Toy Comfort: Give Best Toy + Apply", player, function(p) actionGiveBestToyAndApply(p, item) end)
            sub:addOption("Toy Comfort: Scan Inventory Toys", player, function(p) actionScanToyComfort(p, item) end)
            sub:addOption("Status: Print Logical Children", player, function(p) actionPrintProfiles(p) end)
            sub:addOption("Create Test Birth Profile", player, function(p) actionCreateTestBirth(p) end)
            sub:addOption("Age Newest Baby To 3", player, function(p) actionAgeNewestTo3(p) end)
            sub:addOption("Repair Duplicate Child Records", player, function(p) actionRepairDuplicates(p) end)
            sub:addOption("Retire Baby Item After Age 3", player, function(p) actionRetireBabyCarrier(p, item) end)
            sub:addOption("Retire ALL Age-3 Baby Carriers", player, function(p) actionRetireAllAgeReadyCarriers(p) end)
            sub:addOption("Validate All Child Safety Flags", player, function(p) actionValidate(p) end)
        
            if item then
                sub:addOption("Selected: Print Status Card", player, function(p) actionStatusCard(p, item) end)
                sub:addOption("Selected: Register With Childhood", player, function(p) actionRegisterSelected(p, item) end)
                sub:addOption("Selected: Create/Reuse Age-3 Profile Marker", player, function(p) actionCreateProfileFromSelected(p, item) end)
            else
                sub:addOption("Newest: Register If Needed", player, function(p) actionRegisterSelected(p, nil) end)
            end
        
            addAgeSubmenu(sub, player, item)
            sub:addOption("Experimental: Apply Growth Preset To Player", player, function(p) actionApplyPlayerPreset(p, item) end)
        end
        
        local function onFillInventoryObjectContextMenu(playerIndex, context, items)
            if not (WolfBondChildhood and WolfBondChildhood.Client and WolfBondChildhood.Client.InventoryDebugContextEnabled == true) then return end
            local player = getSpecificPlayer and getSpecificPlayer(playerIndex or 0) or getPlayer()
            if not player then return end
            local item = selectedChildItem(items, player)
            if item then
                addChildhoodSubmenu(context, player, item, false)
            end
        end
        
        local function onFillWorldObjectContextMenu(playerIndex, context, worldobjects, test)
            if test then return end
            local player = getSpecificPlayer and getSpecificPlayer(playerIndex or 0) or getPlayer()
            if not player then return end
        
            -- v0.2: Always show the world debug menu so testing does not require Lua console.
            -- Private-test intentional. Gate or remove later once the family pipeline is stable.
            local group = getNewestGroup(player)
            local item = group and group.primaryEntry and group.primaryEntry.item or nil
            addChildhoodSubmenu(context, player, item, true)
        end
        -- HF41: legacy childhood debug context hooks retired.
        print("[WolfBondChildhood] client context surface loaded v0.2d/p4; standalone diagnostics hidden until childhood test focus")
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 006: WBC_Context.lua =====
-- ===== BEGIN ABSORBED SOURCE 007: zz_WBC_DevelopmentProfileBoot.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- WolfBondChildhood Development Profile Boot
        -- v1.0a profile-only salvage build from d18p5h baseline.
        
        local VERSION = "v1.0a-profile-only-dev-boot"
        
        local function log(msg)
            print("[WolfBondChildhoodDevBoot] " .. tostring(msg))
        end
        
        local function req(path)
            local ok, err = pcall(require, path)
            if not ok then
                log("require failed " .. tostring(path) .. " err=" .. tostring(err))
            end
            return ok
        end
        
        req("WolfBondChildhood/WBC_StatusCard")
        
        WolfBondChildhood = WolfBondChildhood or {}
        WolfBondChildhood.ProfileOnlyTickEnabled = WolfBondChildhood.ProfileOnlyTickEnabled ~= false
        
        local function getPlayerSafe()
            if getPlayer then
                local ok, player = pcall(getPlayer)
                if ok and player then return player end
            end
            if getSpecificPlayer then
                local ok, player = pcall(function() return getSpecificPlayer(0) end)
                if ok and player then return player end
            end
            return nil
        end
        
        local function inventoryItems(player)
            local out = {}
            if not player or not player.getInventory then return out end
            local okInv, inv = pcall(function() return player:getInventory() end)
            if not okInv or not inv or not inv.getItems then return out end
            local okItems, items = pcall(function() return inv:getItems() end)
            if not okItems or not items or not items.size then return out end
            local okSize, size = pcall(function() return items:size() end)
            if not okSize or not tonumber(size) then return out end
            for i = 0, tonumber(size) - 1 do
                local okItem, item = pcall(function() return items:get(i) end)
                if okItem and item then out[#out + 1] = item end
            end
            return out
        end
        
        local function tickProfileOnlyChildren()
            local WBC = WolfBondChildhood
            if not WBC or WBC.ProfileOnlyTickEnabled ~= true then return end
            if not WBC.GetRecord or not WBC.EnsureDevelopmentProfile then return end
        
            local player = getPlayerSafe()
            if not player then return end
        
            local updated = 0
            for _, item in ipairs(inventoryItems(player)) do
                local rec = nil
                local ok, result = pcall(function() return WBC.GetRecord(item) end)
                if ok then rec = result end
                if rec then
                    pcall(function() WBC.EnsureDevelopmentProfile(rec, { reason = "every_ten_minutes_profile_tick" }) end)
                    updated = updated + 1
                end
            end
        
            if updated > 0 and WBC.ProfileOnlyTickDebug == true then
                log("profile-only child records ticked=" .. tostring(updated))
            end
        end
        
        if Events and Events.EveryTenMinutes and not WolfBondChildhood._v1_0a_ProfileOnlyTickInstalled then
            WolfBondChildhood._v1_0a_ProfileOnlyTickInstalled = true
            Events.EveryTenMinutes.Add(tickProfileOnlyChildren)
            log("installed " .. VERSION .. " actorSpawn=false pathing=false animation=false combat=false")
        end
        
        return true
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 007: zz_WBC_DevelopmentProfileBoot.lua =====
-- ===== BEGIN ABSORBED SOURCE 035: ZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZ_WBC_P35D_ChildIsoPlayerLaneShellRetirement.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- WolfBond / Till Death Do Us Part
        -- p35d Child IsoPlayer Lane Shell Retirement
        -- WolfForge v1_10d18p35d
        --
        -- Architectural cut:
        --   * no ChildPresentationShell.activeShells fallback for follow
        --   * no WBCCT / shell traversal / soft-follow / catch-up owned by this layer
        --   * resolve a non-shell child IsoPlayer lane actor only
        --   * if none exists, fail safe and report child_lane_actor_missing
        --
        -- Still locked:
        --   * no autonomy
        --   * no needs-driven movement
        --   * no timed actions queued by this layer
        --   * no combat
        --   * no animation ownership
        --   * no WolfCompanion registration
        --   * no morphing/body scale changes
        
        -- HF67G3M0: absorbed dependency already loaded earlier in this runtime.
        -- HF67G3M0: absorbed dependency already loaded earlier in this runtime.
        
        WolfBondChildhood = WolfBondChildhood or {}
        WolfBondChildhood.P35DChildIsoPlayerLaneShellRetirement = WolfBondChildhood.P35DChildIsoPlayerLaneShellRetirement or {}
        
        local P = WolfBondChildhood.P35DChildIsoPlayerLaneShellRetirement
        
        P.VERSION = "v1_10d18p35d-child-isoplayer-lane-shell-retirement"
        P.lastKnownGoodBaseline = "p35a care/direct-provide surface + p35c3a evidence that shell animates but stays tile-locked"
        P.active = P.active or false
        P.activeChildQuery = P.activeChildQuery or nil
        P.activeChildActor = P.activeChildActor or nil
        P.activeLeader = P.activeLeader or nil
        P.activeLeaderName = P.activeLeaderName or nil
        P.lastAction = P.lastAction or nil
        P.lastReport = P.lastReport or nil
        P.sameSquarePulses = P.sameSquarePulses or 0
        P.lastChildSquareKey = P.lastChildSquareKey or nil
        P.lastDistance = P.lastDistance or nil
        P.stuckPulses = P.stuckPulses or 0
        P.tickCounter = P.tickCounter or 0
        P.lastPathTick = P.lastPathTick or -9999
        
        P.followMode = "child_isoplayer_lane_walk_follow"
        P.followMinDistance = 1.65
        P.followMaxDistance = 12.0
        P.tooFarDistance = 18.0
        P.pathRefreshTicks = 20
        P.updateEveryTicks = 20
        P.stuckPulseLimit = 5
        P.stuckDistanceEpsilon = 0.08
        
        P.noShellFallback = true
        P.noPresentationShellFollow = true
        P.noWBCCT = true
        P.noLocalTeleportRecovery = true
        P.noContinuousTeleport = true
        P.noMorphing = true
        
        local function boolText(v)
            if v == true then return "true" end
            if v == false then return "false" end
            return tostring(v)
        end
        
        local function log(msg)
            print("[WolfBondChildP35D] " .. tostring(msg))
        end
        
        local function safe(label, fn, fallback)
            local ok, a, b, c, d = pcall(fn)
            if ok then
                if a == nil then return fallback, b, c, d end
                return a, b, c, d
            end
            log("safe failed label=" .. tostring(label) .. " err=" .. tostring(a))
            return fallback
        end
        
        local function n(v, fallback)
            local x = tonumber(v)
            if x == nil then return fallback or 0 end
            return x
        end
        
        local function nowTicks()
            if getTimestampMs then
                local ms = safe("getTimestampMs", function() return getTimestampMs() end, nil)
                if ms then return math.floor(tonumber(ms) or 0) end
            end
            return n(P.tickCounter, 0)
        end
        
        local function trim(s)
            s = tostring(s or "")
            s = s:gsub("^%s+", ""):gsub("%s+$", "")
            return s
        end
        
        local function lower(s)
            return string.lower(tostring(s or ""))
        end
        
        local function hasMember(obj, key)
            if obj == nil then return false end
            local t = type(obj)
            if t == "nil" or t == "boolean" or t == "number" or t == "string" or t == "function" then return false end
            local ok, v = pcall(function() return obj[key] end)
            return ok and v ~= nil
        end
        
        local function isActorLike(obj)
            if obj == nil then return false end
            local t = type(obj)
            if t == "table" or t == "nil" or t == "boolean" or t == "number" or t == "string" or t == "function" then return false end
            if hasMember(obj, "getX") and hasMember(obj, "getY") then return true end
            if hasMember(obj, "pathToCharacter") or hasMember(obj, "pathToLocation") then return true end
            if hasMember(obj, "getModData") and hasMember(obj, "getSquare") then return true end
            return false
        end
        
        local function modData(actor)
            if not actor or not hasMember(actor, "getModData") then return nil end
            return safe("actor:getModData", function() return actor:getModData() end, nil)
        end
        
        local function actorName(actor, fallback)
            if not actor then return fallback or "nil" end
            if hasMember(actor, "getFullName") then
                local v = safe("actor:getFullName", function() return actor:getFullName() end, nil)
                if v and trim(v) ~= "" then return trim(v) end
            end
            if hasMember(actor, "getUsername") then
                local v = safe("actor:getUsername", function() return actor:getUsername() end, nil)
                if v and trim(v) ~= "" then return trim(v) end
            end
            if hasMember(actor, "getDescriptor") then
                local desc = safe("actor:getDescriptor", function() return actor:getDescriptor() end, nil)
                if desc then
                    local first = hasMember(desc, "getForename") and safe("desc:getForename", function() return desc:getForename() end, nil) or nil
                    local last = hasMember(desc, "getSurname") and safe("desc:getSurname", function() return desc:getSurname() end, nil) or nil
                    local full = trim(tostring(first or "") .. " " .. tostring(last or ""))
                    if full ~= "" then return full end
                end
            end
            local md = modData(actor)
            if type(md) == "table" then
                local v = md.WolfBondChildPresentationName or md.WolfBondChildName or md.childName or md.name
                if v and trim(v) ~= "" then return trim(v) end
            end
            return fallback or tostring(actor)
        end
        
        local function actorOnlineId(actor)
            if not actor then return nil end
            if hasMember(actor, "getOnlineID") then
                local v = safe("actor:getOnlineID", function() return actor:getOnlineID() end, nil)
                if v ~= nil then return tostring(v) end
            end
            if hasMember(actor, "getOnlineId") then
                local v = safe("actor:getOnlineId", function() return actor:getOnlineId() end, nil)
                if v ~= nil then return tostring(v) end
            end
            local md = modData(actor)
            if type(md) == "table" then
                local v = md.childActorOnlineId or md.renderLaneId or md.WolfBondOnlineId or md.onlineId
                if v ~= nil then return tostring(v) end
            end
            return nil
        end
        
        local function getX(actor) return actor and hasMember(actor, "getX") and safe("actor:getX", function() return actor:getX() end, 0) or 0 end
        local function getY(actor) return actor and hasMember(actor, "getY") and safe("actor:getY", function() return actor:getY() end, 0) or 0 end
        local function getZ(actor) return actor and hasMember(actor, "getZ") and safe("actor:getZ", function() return actor:getZ() end, 0) or 0 end
        
        local function distance2(a, b)
            if not a or not b then return 999999 end
            local dx = n(getX(a), 0) - n(getX(b), 0)
            local dy = n(getY(a), 0) - n(getY(b), 0)
            return math.sqrt(dx * dx + dy * dy)
        end
        
        local function playerAt(playerNum)
            playerNum = tonumber(playerNum) or 0
            if getSpecificPlayer then
                local p = safe("getSpecificPlayer", function() return getSpecificPlayer(playerNum) end, nil)
                if p then return p end
            end
            if getPlayer then
                return safe("getPlayer", function() return getPlayer() end, nil)
            end
            return nil
        end
        
        local function isActiveLocalPlayer(actor)
            if not actor then return false end
            for i = 0, 3 do
                local p = playerAt(i)
                if p and p == actor then return true end
            end
            if getPlayer then
                local p = safe("getPlayer", function() return getPlayer() end, nil)
                if p and p == actor then return true end
            end
            return false
        end
        
        local function isShellActor(actor)
            if not actor then return false end
            local md = modData(actor)
            if type(md) == "table" then
                if md.WolfBondChildPresentationShell == true then return true end
                if md.WolfBondChildActorPolicy == "p10_presentation_shell_no_ai_no_registration" then return true end
                if tostring(md.WolfBondChildPresentationShellVersion or "") ~= "" then return true end
                if md.WolfBondNoPathing == true and md.WolfBondNoCombat == true and md.WolfBondNoAnimationOwnership == true and md.WolfCompanionIgnore == true then
                    return true
                end
            end
            return false
        end
        
        local function actorLooksChildLane(actor, query, report)
            if not actor or not isActorLike(actor) then return false end
            if isShellActor(actor) then return false end
        
            local md = modData(actor)
            local q = lower(trim(query or ""))
            local nm = lower(actorName(actor, ""))
            local oid = actorOnlineId(actor)
        
            if report then
                local rid = report.actorOnlineId or report.renderLaneId
                if rid ~= nil and oid ~= nil and tostring(rid) == tostring(oid) then return true end
            end
        
            if type(md) == "table" then
                if md.WolfBondChildActor == true then return true end
                if md.WolfBondFamilyRole == "child" and md.WolfBondChildPresentationShell ~= true then return true end
                if md.familyRole == "child" and md.WolfBondChildPresentationShell ~= true then return true end
                if md.WolfBondChildLane == true or md.WolfBondChildIsoPlayerLane == true then return true end
                if q ~= "" and q ~= "auto" and q ~= "nil" then
                    local keys = { md.WolfBondChildId, md.WolfBondChildID, md.childId, md.childGuid, md.childGUID, md.WolfBondChildName, md.childName }
                    for _, v in ipairs(keys) do
                        if v ~= nil and lower(v):find(q, 1, true) then return true end
                    end
                end
            end
        
            if q ~= "" and q ~= "auto" and q ~= "nil" and nm:find(q, 1, true) then return true end
            if report and report.childName and nm:find(lower(report.childName), 1, true) then return true end
        
            return false
        end
        
        local function javaListToArray(list)
            local out = {}
            if not list then return out end
            local size = 0
            if hasMember(list, "size") then size = n(safe("list:size", function() return list:size() end, 0), 0) end
            for i = 0, size - 1 do
                local v = hasMember(list, "get") and safe("list:get", function() return list:get(i) end, nil) or nil
                if v then out[#out + 1] = v end
            end
            return out
        end
        
        local function addCandidate(list, obj, source)
            if not isActorLike(obj) then return end
            for _, e in ipairs(list) do
                if e.actor == obj then return end
            end
            list[#list + 1] = { actor = obj, source = source or "unknown" }
        end
        
        local function collectSpecificPlayers(list)
            for i = 0, 7 do
                local p = getSpecificPlayer and safe("getSpecificPlayer[" .. tostring(i) .. "]", function() return getSpecificPlayer(i) end, nil) or nil
                if p then addCandidate(list, p, "getSpecificPlayer." .. tostring(i)) end
            end
            if getPlayer then addCandidate(list, safe("getPlayer", function() return getPlayer() end, nil), "getPlayer") end
            if getOnlinePlayers then
                for _, p in ipairs(javaListToArray(safe("getOnlinePlayers", function() return getOnlinePlayers() end, nil))) do
                    addCandidate(list, p, "getOnlinePlayers")
                end
            end
            if IsoPlayer and IsoPlayer.players then
                for _, p in ipairs(javaListToArray(IsoPlayer.players)) do
                    addCandidate(list, p, "IsoPlayer.players")
                end
            end
        end
        
        local function tableKeyBlocked(k)
            local s = lower(k)
            if s:find("shell", 1, true) then return true end
            if s:find("presentation", 1, true) then return true end
            if s:find("catchup", 1, true) then return true end
            if s:find("traversal", 1, true) then return true end
            if s:find("softfollow", 1, true) then return true end
            if s:find("proximity", 1, true) then return true end
            return false
        end
        
        local function collectTableActors(root, source, list, depth, visited)
            if type(root) ~= "table" then return end
            depth = depth or 0
            if depth > 3 then return end
            visited = visited or {}
            if visited[root] then return end
            visited[root] = true
        
            local count = 0
            for k, v in pairs(root) do
                count = count + 1
                if count > 250 then break end
                local ks = tostring(k or "")
                if not tableKeyBlocked(ks) then
                    if isActorLike(v) then
                        addCandidate(list, v, tostring(source) .. "." .. ks)
                    elseif type(v) == "table" then
                        -- Common actor field names are allowed even if nested record also contains metadata.
                        local actor = v.actor or v.childActor or v.isoPlayer or v.player or v.instance
                        if isActorLike(actor) then addCandidate(list, actor, tostring(source) .. "." .. ks .. ".actor") end
                        collectTableActors(v, tostring(source) .. "." .. ks, list, depth + 1, visited)
                    end
                end
            end
        end
        
        local function p29eReport(query)
            local E = WolfBondChildhood and WolfBondChildhood.P29EChildActorLaneVerification or nil
            if E and type(E.Report) == "function" then
                return safe("P29E.Report", function() return E.Report(query or "auto") end, nil)
            end
            if E and type(E.Status) == "function" then
                return safe("P29E.Status", function() return E.Status(query or "auto") end, nil)
            end
            return nil
        end
        
        local function actorFromOnlineId(id)
            if id == nil then return nil, "missing_id" end
            if getPlayerByOnlineID then
                local nId = tonumber(tostring(id))
                if nId ~= nil then
                    local a = safe("getPlayerByOnlineID(number)", function() return getPlayerByOnlineID(nId) end, nil)
                    if a then return a, "getPlayerByOnlineID.number" end
                end
                local a = safe("getPlayerByOnlineID(string)", function() return getPlayerByOnlineID(tostring(id)) end, nil)
                if a then return a, "getPlayerByOnlineID.string" end
            end
            return nil, "getPlayerByOnlineID_unavailable_or_missing"
        end
        
        local function resolveIsoPlayerChildLane(query)
            query = trim(query or P.activeChildQuery or "auto")
            if query == "" or query == "nil" then query = "auto" end
        
            local report = p29eReport(query)
            local candidates = {}
        
            if report and (report.actorOnlineId or report.renderLaneId) then
                local a, src = actorFromOnlineId(report.actorOnlineId or report.renderLaneId)
                if a then addCandidate(candidates, a, "p29e." .. tostring(src)) end
            end
        
            collectSpecificPlayers(candidates)
        
            local roots = {
                { WolfBondChildhood and WolfBondChildhood.ChildActorLane, "WolfBondChildhood.ChildActorLane" },
                { WolfBondChildhood and WolfBondChildhood.activeChildren, "WolfBondChildhood.activeChildren" },
                { WolfBondChildhood and WolfBondChildhood.childActors, "WolfBondChildhood.childActors" },
                { WolfBondChildhood and WolfBondChildhood.P30BChildActorFamilyBaseline, "WolfBondChildhood.P30BChildActorFamilyBaseline" },
                { WolfBondChildhood and WolfBondChildhood.P29EChildActorLaneVerification, "WolfBondChildhood.P29EChildActorLaneVerification" },
                { WolfBond and WolfBond.FamilyLifecycleRegistry, "WolfBond.FamilyLifecycleRegistry" },
                { WolfBond and WolfBond.FamilyStateHub, "WolfBond.FamilyStateHub" },
                { WolfBond and WolfBond.ChildActorLane, "WolfBond.ChildActorLane" },
            }
            for _, pair in ipairs(roots) do
                collectTableActors(pair[1], pair[2], candidates, 0, {})
            end
        
            local best, bestScore, bestSource = nil, -999999, "none"
            local considered = 0
            for _, e in ipairs(candidates) do
                local actor = e.actor
                if actor and isActorLike(actor) and not isShellActor(actor) then
                    considered = considered + 1
                    local score = 0
                    local md = modData(actor)
                    local oid = actorOnlineId(actor)
                    if report and report.actorOnlineId and oid and tostring(report.actorOnlineId) == tostring(oid) then score = score + 100 end
                    if report and report.renderLaneId and oid and tostring(report.renderLaneId) == tostring(oid) then score = score + 90 end
                    if actorLooksChildLane(actor, query, report) then score = score + 60 end
                    if type(md) == "table" and md.WolfBondChildActor == true then score = score + 50 end
                    if type(md) == "table" and (md.WolfBondFamilyRole == "child" or md.familyRole == "child") then score = score + 30 end
                    if isActiveLocalPlayer(actor) then score = score - 75 end
                    if score > bestScore then
                        best, bestScore, bestSource = actor, score, tostring(e.source)
                    end
                end
            end
        
            if best and bestScore > 0 then
                return best, "child_isoplayer_lane." .. bestSource, report, considered, bestScore
            end
        
            return nil, "child_lane_actor_missing_no_shell_fallback", report, considered, bestScore
        end
        
        local function unwrapShellEntry(entry)
            if not entry then return nil end
            if isActorLike(entry) then return entry end
            if type(entry) == "table" then
                return entry.actor or entry.shell or entry.isoPlayer or entry.player
            end
            return nil
        end
        
        local function removeActorObject(actor)
            if not actor then return false end
            if hasMember(actor, "setBlockMovement") then safe("shell:setBlockMovement(false)", function() actor:setBlockMovement(false) end, nil) end
            if hasMember(actor, "removeFromWorld") then safe("shell:removeFromWorld", function() actor:removeFromWorld() end, nil) end
            if hasMember(actor, "removeFromSquare") then safe("shell:removeFromSquare", function() actor:removeFromSquare() end, nil) end
            return true
        end
        
        local function blockFunctionResult(name, why)
            return function(...)
                return {
                    source = tostring(name),
                    ok = false,
                    why = tostring(why),
                    blockedByP35D = true,
                    presentationShellRetired = true,
                    noShellFallback = true,
                    noWBCCT = true,
                    noLocalTeleportRecovery = true
                }
            end
        end
        
        local function retireShellTables(removeKnown)
            local removed = 0
            local disabled = 0
        
            local S = WolfBondChildhood and WolfBondChildhood.ChildPresentationShell or nil
            if type(S) == "table" then
                disabled = disabled + 1
                S.retiredByP35D = true
                S.enabled = false
                S.autoRelink = false
                S.manualSpawn = false
                S.presentationOnly = false
                if removeKnown == true and type(S.activeShells) == "table" then
                    for k, entry in pairs(S.activeShells) do
                        local actor = unwrapShellEntry(entry)
                        if actor and isShellActor(actor) then
                            if removeActorObject(actor) then removed = removed + 1 end
                        end
                        S.activeShells[k] = nil
                    end
                end
                S.activeShells = {}
                S.Spawn = blockFunctionResult("ChildPresentationShell.Spawn", "retired_by_p35d_child_isoplayer_lane_only")
                S.Ping = blockFunctionResult("ChildPresentationShell.Ping", "retired_by_p35d_child_isoplayer_lane_only")
                S.RelinkAll = blockFunctionResult("ChildPresentationShell.RelinkAll", "retired_by_p35d_child_isoplayer_lane_only")
                S.QueueRelink = blockFunctionResult("ChildPresentationShell.QueueRelink", "retired_by_p35d_child_isoplayer_lane_only")
                S.Candidates = S.Candidates or blockFunctionResult("ChildPresentationShell.Candidates", "retired_by_p35d")
                S.Status = S.Status or blockFunctionResult("ChildPresentationShell.Status", "retired_by_p35d")
            end
        
            local movementTables = {
                { WolfBondChildhood and WolfBondChildhood.ChildTraversalCatchupProbe, "ChildTraversalCatchupProbe" },
                { WolfBondChildhood and WolfBondChildhood.ChildSoftFollowProbe, "ChildSoftFollowProbe" },
                { WolfBondChildhood and WolfBondChildhood.ChildP17ShortStep, "ChildP17ShortStep" },
                { WolfBondChildhood and WolfBondChildhood.ChildP18Proximity, "ChildP18Proximity" },
                { WolfBondChildhood and WolfBondChildhood.ChildP19ProximityPolish, "ChildP19ProximityPolish" },
                { WolfBondChildhood and WolfBondChildhood.P35BLimitedLeaderFollowPathing, "P35B" },
                { WolfBondChildhood and WolfBondChildhood.P35C3APureWalkingFollowP35BWBCCTPurge, "P35C3A" },
            }
            for _, pair in ipairs(movementTables) do
                local t, name = pair[1], pair[2]
                if type(t) == "table" then
                    disabled = disabled + 1
                    t.active = false
                    t.retiredByP35D = true
                    t.Start = blockFunctionResult(name .. ".Start", "retired_by_p35d_no_shell_movement")
                    t.Pulse = blockFunctionResult(name .. ".Pulse", "retired_by_p35d_no_shell_movement")
                    t.Catchup = blockFunctionResult(name .. ".Catchup", "retired_by_p35d_no_shell_movement")
                    t.Reanchor = blockFunctionResult(name .. ".Reanchor", "retired_by_p35d_no_shell_movement")
                    t.StartLimitedLeaderFollow = blockFunctionResult(name .. ".StartLimitedLeaderFollow", "retired_by_p35d_no_shell_movement")
                    t.PulseLimitedLeaderFollow = blockFunctionResult(name .. ".PulseLimitedLeaderFollow", "retired_by_p35d_no_shell_movement")
                    t.VehicleCatchupToLeader = blockFunctionResult(name .. ".VehicleCatchupToLeader", "retired_by_p35d_no_shell_movement")
                end
            end
        
            P.shellTablesDisabled = disabled
            P.shellActorsRemoved = removed
            return removed, disabled
        end
        
        local function squareKey(actor)
            if not actor then return "nil" end
            return tostring(math.floor(n(getX(actor), 0))) .. "," .. tostring(math.floor(n(getY(actor), 0))) .. "," .. tostring(math.floor(n(getZ(actor), 0)))
        end
        
        local function cancelPath(actor)
            if not actor then return false end
            if hasMember(actor, "setPathing") then safe("actor:setPathing(false)", function() actor:setPathing(false) end, nil) end
            if hasMember(actor, "pathToLocation") then
                -- no-op; do not issue a self path here
            end
            if hasMember(actor, "setFollowingTarget") then safe("actor:setFollowingTarget(nil)", function() actor:setFollowingTarget(nil) end, nil) end
            return true
        end
        
        local function wakeForFollow(actor, leader)
            if not actor then return end
            if hasMember(actor, "setIgnoreMovement") then safe("actor:setIgnoreMovement(false)", function() actor:setIgnoreMovement(false) end, nil) end
            if hasMember(actor, "setBlockMovement") then safe("actor:setBlockMovement(false)", function() actor:setBlockMovement(false) end, nil) end
            if hasMember(actor, "setNoClip") then safe("actor:setNoClip(false)", function() actor:setNoClip(false) end, nil) end
            if leader and hasMember(actor, "setFollowingTarget") then safe("actor:setFollowingTarget(leader)", function() actor:setFollowingTarget(leader) end, nil) end
        end
        
        local function commandWalkToLeader(actor, leader)
            if not actor or not leader then return false, "missing_actor_or_leader" end
            wakeForFollow(actor, leader)
            if hasMember(actor, "pathToCharacter") then
                local ok = safe("actor:pathToCharacter", function() actor:pathToCharacter(leader) return true end, false)
                if ok then return true, "actor_pathToCharacter_child_lane" end
            end
            -- pathToLocation fallback still targets leader square, never shell catch-up.
            if hasMember(actor, "pathToLocation") then
                local x, y, z = math.floor(n(getX(leader), 0)), math.floor(n(getY(leader), 0)), math.floor(n(getZ(leader), 0))
                local ok = safe("actor:pathToLocation", function() actor:pathToLocation(x, y, z) return true end, false)
                if ok then return true, "actor_pathToLocation_leader_square_child_lane" end
            end
            return false, "no_path_api_on_child_lane_actor"
        end
        
        local function buildResult(source, ok, why, extra)
            local r = extra or {}
            r.source = tostring(source)
            r.ok = ok == true
            r.why = tostring(why)
            r.version = P.VERSION
            r.noShellFallback = true
            r.presentationShellRetired = true
            r.childIsoPlayerLaneOnly = true
            r.noWBCCT = true
            r.noLocalTeleportRecovery = true
            r.noContinuousTeleport = true
            r.noCarePathing = true
            r.noTimedActions = true
            r.noNpcAI = true
            r.noCombat = true
            r.noAnimationOwnership = true
            r.noMorphing = true
            P.lastAction = r
            return r
        end
        
        function P.RetireShells(removeKnown)
            local removed, disabled = retireShellTables(removeKnown ~= false)
            local r = buildResult("retireShells", true, "shell_tables_retired", {
                shellActorsRemoved = tostring(removed),
                shellTablesDisabled = tostring(disabled),
                removedKnownShells = removeKnown ~= false
            })
            log("retired shell stack removed=" .. tostring(removed) .. " disabled=" .. tostring(disabled))
            return r
        end
        
        function P.ResolveChildLane(query)
            query = query or P.activeChildQuery or "auto"
            retireShellTables(false)
            local actor, source, report, considered, score = resolveIsoPlayerChildLane(query)
            local r = buildResult("resolveChildLane", actor ~= nil, actor and "child_lane_actor_resolved" or "child_lane_actor_missing_no_shell_fallback", {
                childQuery = tostring(query),
                actorSource = tostring(source),
                actorName = actor and actorName(actor, "child") or "nil",
                actorOnlineId = actor and tostring(actorOnlineId(actor) or "nil") or "nil",
                actorPosition = actor and (tostring(getX(actor)) .. "," .. tostring(getY(actor)) .. "," .. tostring(getZ(actor))) or "nil",
                consideredActors = tostring(considered or 0),
                bestScore = tostring(score or "nil"),
                p29eActorFound = report and report.actorFound == true or false,
                p29eActorOnlineId = report and tostring(report.actorOnlineId or "nil") or "nil",
                p29eRenderLaneId = report and tostring(report.renderLaneId or "nil") or "nil",
                p29eUniqueLane = report and report.uniqueLane == true or false,
                shellFallbackUsed = false
            })
            if actor then
                P.activeChildActor = actor
                P.activeChildQuery = query
            end
            log("resolve child lane ok=" .. boolText(r.ok) .. " source=" .. tostring(r.actorSource) .. " name=" .. tostring(r.actorName))
            return r
        end
        
        local function stageFromA()
            local A = WolfBondChildhood and WolfBondChildhood.P35APlayableFamilyChildCareLoop or nil
            if A and A.lastAction then
                if A.lastAction.stage then return tostring(A.lastAction.stage) end
                if A.lastAction.childStage then return tostring(A.lastAction.childStage) end
            end
            return "toddler"
        end
        
        local function underSix(stage)
            local s = lower(stage)
            if s == "infant" or s == "baby" or s == "newborn" or s == "neonate" then return true end
            if s == "toddler" or s == "preschool" or s == "preschooler" then return true end
            if s == "child" or s == "kid" then return true end
            return false
        end
        
        function P.StartWalkingFollow(playerIndex, selectedItem)
            P.active = false
            return buildResult("startWalkingFollow", false, "hf37_child_pathing_retired_family_profile_only", {
                active = false,
                pathing = false,
                owner = "none_profile_growth_only"
            })
        end

        function P.PulseWalkingFollow(reason)
            P.active = false
            return buildResult("pulseWalkingFollow", false, "hf37_child_pathing_retired_family_profile_only", {
                active = false,
                pathing = false
            })
        end

        function P.StopWalkingFollow()
            local child = P.activeChildActor
            if child then cancelPath(child) end
            P.active = false
            return buildResult("stopWalkingFollow", true, "stopped", {})
        end
        
        function P.OnTick()
            if P.active ~= true then return nil end
            P.tickCounter = n(P.tickCounter, 0) + 1
            if (P.tickCounter % P.updateEveryTicks) ~= 0 then return nil end
            return P.PulseWalkingFollow("tick")
        end
        
        function P.InstallHooks()
            P.RetireShells(false)
            P.active = false
            P.eventsInstalled = false
            -- HF37: child actor/pathing experiments are retired. Child development
            -- remains profile/care/growth only until a dedicated child actor owner exists.
            return true
        end

        local function reportLines(r)
            local lines = {}
            local keys = {
                "version","source","ok","why","lastKnownGoodBaseline",
                "active","eventsInstalled","p35aPresent","p29ePresent",
                "shellTablesDisabled","shellActorsRemoved","presentationShellRetired","noShellFallback","childIsoPlayerLaneOnly",
                "actorResolved","actorSource","actorName","actorOnlineId","actorPosition",
                "activeChildQuery","activeLeaderName","followMode","lastDistance","sameSquarePulses","stuckPulses",
                "p35bPresent","wbcctPurged","continuousTeleport","noLocalTeleportRecovery",
                "autonomyAllowed","needsDrivenMovementAllowed","carePathingAllowed","timedActionsQueuedByP35D",
                "combatAllowed","animationOwnershipAllowed","morphingChanged","verdict"
            }
            lines[#lines + 1] = "[WolfBondChildP35D] ===== p35d child isoplayer lane shell retirement ====="
            for _, k in ipairs(keys) do
                if r[k] ~= nil then lines[#lines + 1] = "[WolfBondChildP35D] " .. tostring(k) .. "=" .. tostring(r[k]) end
            end
            lines[#lines + 1] = "[WolfBondChildP35D] ====================================================="
            return lines
        end
        
        function P.BuildReport(source)
            local actor = P.activeChildActor
            local actorResolved = actor ~= nil and not isShellActor(actor)
            local r = {
                version = P.VERSION,
                source = tostring(source or "status"),
                ok = true,
                why = "status",
                lastKnownGoodBaseline = P.lastKnownGoodBaseline,
                active = P.active == true,
                eventsInstalled = P.eventsInstalled == true,
                p35aPresent = WolfBondChildhood and WolfBondChildhood.P35APlayableFamilyChildCareLoop ~= nil or false,
                p29ePresent = WolfBondChildhood and WolfBondChildhood.P29EChildActorLaneVerification ~= nil or false,
                shellTablesDisabled = tostring(P.shellTablesDisabled or 0),
                shellActorsRemoved = tostring(P.shellActorsRemoved or 0),
                presentationShellRetired = true,
                noShellFallback = true,
                childIsoPlayerLaneOnly = false,
                actorResolved = actorResolved,
                actorSource = tostring((P.lastAction and P.lastAction.actorSource) or "unknown"),
                actorName = actor and actorName(actor, "child") or "nil",
                actorOnlineId = actor and tostring(actorOnlineId(actor) or "nil") or "nil",
                actorPosition = actor and (tostring(getX(actor)) .. "," .. tostring(getY(actor)) .. "," .. tostring(getZ(actor))) or "nil",
                activeChildQuery = tostring(P.activeChildQuery or "auto"),
                activeLeaderName = tostring(P.activeLeaderName or "nil"),
                followMode = "retired_profile_growth_only",
                lastDistance = tostring(P.lastDistance or "nil"),
                sameSquarePulses = tostring(P.sameSquarePulses or 0),
                stuckPulses = tostring(P.stuckPulses or 0),
                p35bPresent = false,
                wbcctPurged = true,
                continuousTeleport = false,
                noLocalTeleportRecovery = true,
                autonomyAllowed = false,
                needsDrivenMovementAllowed = false,
                carePathingAllowed = false,
                timedActionsQueuedByP35D = false,
                combatAllowed = false,
                animationOwnershipAllowed = false,
                morphingChanged = false,
                verdict = actorResolved and "child_isoplayer_lane_shell_retirement_ready__real_child_actor_resolved_no_shell_follow" or "child_isoplayer_lane_required__shell_retired_no_fallback_actor_missing"
            }
            P.lastReport = r
            return r
        end
        
        function P.PrintReport(source)
            local r = P.BuildReport(source or "status")
            for _, line in ipairs(reportLines(r)) do print(line) end
            return r
        end
        
        function P.Preflight()
            P.InstallHooks()
            P.RetireShells(false)
            return P.PrintReport("preflight")
        end
        
        function P.OneTouch()
            P.InstallHooks()
            P.RetireShells(true)
            P.ResolveChildLane(P.activeChildQuery or "auto")
            return P.PrintReport("oneTouch")
        end
        
        function P.Status()
            return P.PrintReport("status")
        end
        
        function P.SaveReport()
            local r = P.BuildReport("saveReport")
            local lines = reportLines(r)
            if getModStorage then
                local w = safe("HF95 report writer", function() return (require "WolfBond/TDDUP_RC4Storage").openReportWriter("WolfBond_p35d_child_isoplayer_lane_report.txt") end, nil)
                if w then
                    for _, line in ipairs(lines) do safe("writer.write", function() w:write(tostring(line) .. "\n") end, nil) end
                    safe("writer.close", function() w:close() end, nil)
                    log("saved report file=WolfBond_p35d_child_isoplayer_lane_report.txt")
                end
            end
            for _, line in ipairs(lines) do print(line) end
            return r
        end
        
        -- Install now, but do not remove shell objects until the user runs OneTouch/RetireShells.
        P.InstallHooks()
        log("loaded " .. P.VERSION .. " shellFollow=false shellFallback=false childIsoPlayerLaneOnly=true noWBCCT=true noLocalTeleport=true")
        
        function WBCP35D_Preflight() return P.Preflight() end
        function WBCP35D_OneTouch() return P.OneTouch() end
        function WBCP35D_Status() return P.Status() end
        function WBCP35D_SaveReport() return P.SaveReport() end
        function WBCP35D_ResolveChildLane(query) return P.ResolveChildLane(query or "auto") end
        function WBCP35D_RetireShells() return P.RetireShells(true) end
        function WBCP35D_StartWalkingFollow(playerNum, selectedItem) return P.StartWalkingFollow(playerNum, selectedItem) end
        function WBCP35D_PulseWalkingFollow(reason) return P.PulseWalkingFollow(reason or "manual") end
        function WBCP35D_StopWalkingFollow() return P.StopWalkingFollow() end
        
        -- Current aliases now point at the shellless lane.
        function WBCP_CurrentPreflight() return P.Preflight() end
        function WBCP_CurrentOneTouch() return P.OneTouch() end
        function WBCP_CurrentStatus() return P.Status() end
        function WBCP_CurrentSaveReport() return P.SaveReport() end
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 035: ZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZ_WBC_P35D_ChildIsoPlayerLaneShellRetirement.lua =====
-- ===== BEGIN ABSORBED SOURCE 036: ZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZ_WBC_P35D1_NewbornProfileChildIsoPlayerLaneBridge.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- WolfBond / Till Death Do Us Part
        -- p35d1 Newborn Profile -> Child IsoPlayer Lane Bridge
        -- WolfForge v1_10d18p35d1
        --
        -- Purpose:
        --   * keep wrapped baby/newborn item as the correct lifecycle source
        --   * keep p8 newborn->child profile conversion
        --   * add the missing next step: converted child profile -> non-shell IsoPlayer child lane actor
        --   * patch p35d resolver to look only at valid player indexes and the new ChildActorLane table
        --
        -- Still locked:
        --   * no autonomous care
        --   * no needs-driven movement
        --   * no combat
        --   * no animation variable ownership
        --   * no WolfCompanion registration
        --   * no spouse registration
        --   * no morphing/body scale changes in this build
        
        -- HF67G3M0: absorbed dependency already loaded earlier in this runtime.
        -- WBC_ChildActorProbe is not part of the production bundle. The bridge already
        -- falls back when WolfBondChildhood.ChildActorProbe is absent, so do not require it.
        
        WolfBondChildhood = WolfBondChildhood or {}
        WolfBondChildhood.P35D1NewbornChildLaneBridge = WolfBondChildhood.P35D1NewbornChildLaneBridge or {}
        
        local P = WolfBondChildhood.P35D1NewbornChildLaneBridge
        
        P.VERSION = "v1_10d18p35d1-newborn-profile-to-child-isoplayer-lane-bridge"
        P.FILE_NAME = "WolfBond_p35d1_child_lane_bridge_report.txt"
        
        P.lastReport = P.lastReport or nil
        P.lastAction = P.lastAction or nil
        P.createdActor = P.createdActor or nil
        P.createdChildId = P.createdChildId or nil
        P.convertWrappedBabySourceAllowed = true
        P.wrappedBabyIsValidLifecycleSource = true
        P.noShellFallback = true
        P.presentationShellRetiredForPathing = true
        P.childIsoPlayerLaneRequired = true
        P.scanSpecificPlayersMaxIndex = 3
        P.noAutonomy = true
        P.noCarePathing = true
        P.noCombat = true
        P.noAnimationOwnership = true
        P.noWolfCompanionRegistration = true
        P.noSpouseRegistration = true
        P.noMorphing = true
        
        local function log(msg)
            print("[WolfBondChildP35D1] " .. tostring(msg))
        end
        
        local function safe(label, fn, fallback)
            local ok, a, b, c, d = pcall(fn)
            if ok then
                if a == nil then return fallback, b, c, d end
                return a, b, c, d
            end
            log("safe failed label=" .. tostring(label) .. " err=" .. tostring(a))
            return fallback
        end
        
        local function boolText(v)
            if v == true then return "true" end
            if v == false then return "false" end
            return tostring(v)
        end
        
        local function trim(v)
            v = tostring(v or "")
            v = v:gsub("^%s+", ""):gsub("%s+$", "")
            return v
        end
        
        local function lower(v)
            return string.lower(tostring(v or ""))
        end
        
        local function n(v, fallback)
            local x = tonumber(v)
            if x == nil then return fallback or 0 end
            return x
        end
        
        local function hasMember(obj, key)
            if obj == nil then return false end
            local t = type(obj)
            if t == "nil" or t == "boolean" or t == "number" or t == "string" or t == "function" then return false end
            local ok, v = pcall(function() return obj[key] end)
            return ok and v ~= nil
        end
        
        local function isActorLike(obj)
            if obj == nil then return false end
            local t = type(obj)
            if t == "table" or t == "nil" or t == "boolean" or t == "number" or t == "string" or t == "function" then return false end
            if hasMember(obj, "getX") and hasMember(obj, "getY") then return true end
            if hasMember(obj, "getModData") and hasMember(obj, "getSquare") then return true end
            if hasMember(obj, "pathToCharacter") or hasMember(obj, "pathToLocation") then return true end
            return false
        end
        
        local function modData(obj)
            if not obj or not hasMember(obj, "getModData") then return nil end
            return safe("obj:getModData", function() return obj:getModData() end, nil)
        end
        
        local function actorName(actor, fallback)
            if not actor then return fallback or "nil" end
            if hasMember(actor, "getFullName") then
                local v = safe("actor:getFullName", function() return actor:getFullName() end, nil)
                if v and trim(v) ~= "" then return trim(v) end
            end
            if hasMember(actor, "getUsername") then
                local v = safe("actor:getUsername", function() return actor:getUsername() end, nil)
                if v and trim(v) ~= "" then return trim(v) end
            end
            if hasMember(actor, "getDescriptor") then
                local desc = safe("actor:getDescriptor", function() return actor:getDescriptor() end, nil)
                if desc then
                    local first = hasMember(desc, "getForename") and safe("desc:getForename", function() return desc:getForename() end, nil) or nil
                    local last = hasMember(desc, "getSurname") and safe("desc:getSurname", function() return desc:getSurname() end, nil) or nil
                    local full = trim(tostring(first or "") .. " " .. tostring(last or ""))
                    if full ~= "" then return full end
                end
            end
            local md = modData(actor)
            if type(md) == "table" then
                local v = md.WolfBondChildName or md.WolfBondChildPresentationName or md.childName or md.name
                if v and trim(v) ~= "" then return trim(v) end
            end
            return fallback or tostring(actor)
        end
        
        local function actorOnlineId(actor)
            if not actor then return nil end
            if hasMember(actor, "getOnlineID") then
                local v = safe("actor:getOnlineID", function() return actor:getOnlineID() end, nil)
                if v ~= nil then return tostring(v) end
            end
            if hasMember(actor, "getOnlineId") then
                local v = safe("actor:getOnlineId", function() return actor:getOnlineId() end, nil)
                if v ~= nil then return tostring(v) end
            end
            return nil
        end
        
        local function getX(actor) return actor and hasMember(actor, "getX") and safe("actor:getX", function() return actor:getX() end, 0) or 0 end
        local function getY(actor) return actor and hasMember(actor, "getY") and safe("actor:getY", function() return actor:getY() end, 0) or 0 end
        local function getZ(actor) return actor and hasMember(actor, "getZ") and safe("actor:getZ", function() return actor:getZ() end, 0) or 0 end
        
        local function getPlayerSafe()
            if getSpecificPlayer then
                local p = safe("getSpecificPlayer(0)", function() return getSpecificPlayer(0) end, nil)
                if p then return p end
            end
            if getPlayer then return safe("getPlayer", function() return getPlayer() end, nil) end
            return nil
        end
        
        local function nowHours()
            if getGameTime then
                local gt = safe("getGameTime", function() return getGameTime() end, nil)
                if gt and hasMember(gt, "getWorldAgeHours") then
                    local v = safe("gt:getWorldAgeHours", function() return gt:getWorldAgeHours() end, nil)
                    if tonumber(v) then return tonumber(v) end
                end
            end
            return 0
        end
        
        local function displayNameForRecord(record)
            record = record or {}
            local names = {
                record.name,
                record.childName,
                record.displayName,
                record.firstName and (tostring(record.firstName) .. " " .. tostring(record.lastName or "Child")) or nil,
                record.forename and (tostring(record.forename) .. " " .. tostring(record.surname or "Child")) or nil,
            }
            for _, v in ipairs(names) do
                local s = trim(v or "")
                if s ~= "" and lower(s) ~= "baby" and lower(s) ~= "newborn" and lower(s) ~= "child" then
                    return s
                end
            end
            if record.childId then return "Child " .. tostring(record.childId):gsub("^wolfbond_child_", "") end
            return "WolfBond Child"
        end
        
        local function splitName(name)
            name = trim(name or "WolfBond Child")
            name = name:gsub("%s+", " ")
            local first, rest = name:match("^([^%s]+)%s+(.+)$")
            if first then return first, rest end
            return name, "Child"
        end
        
        local function makeDescriptor(record)
            if not SurvivorDesc or not SurvivorDesc.new then return nil, "SurvivorDesc.new_unavailable" end
            local desc = safe("SurvivorDesc.new", function() return SurvivorDesc.new() end, nil)
            if not desc then return nil, "SurvivorDesc.new_returned_nil" end
        
            local display = displayNameForRecord(record)
            local first, last = splitName(display)
            if hasMember(desc, "setForename") then safe("desc:setForename", function() desc:setForename(first) end, nil) end
            if hasMember(desc, "setSurname") then safe("desc:setSurname", function() desc:setSurname(last) end, nil) end
            local gender = lower(record and (record.gender or record.sex or record.childGender) or "")
            if hasMember(desc, "setFemale") then
                safe("desc:setFemale", function()
                    desc:setFemale(gender == "female" or gender == "girl" or gender == "f")
                end, nil)
            end
            return desc, "ok"
        end
        
        local function positionNear(actor)
            actor = actor or getPlayerSafe()
            if not actor then return nil, nil, nil, "missing_reference_actor" end
            local ax = getX(actor)
            local ay = getY(actor)
            local az = getZ(actor)
            if ax == nil or ay == nil then return nil, nil, nil, "missing_reference_coords" end
            return math.floor(ax + 1), math.floor(ay), math.floor(az or 0), "near_reference_actor"
        end
        
        local function getCell()
            local world = getWorld and safe("getWorld", function() return getWorld() end, nil) or nil
            local cell = world and hasMember(world, "getCell") and safe("world:getCell", function() return world:getCell() end, nil) or nil
            return cell
        end
        
        local function childKeyFromRecord(record)
            if not record then return nil end
            return tostring(record.childId or record.childID or record.childGuid or record.childGUID or "")
        end
        
        local function ensureLaneTables()
            WolfBondChildhood.ChildActorLane = WolfBondChildhood.ChildActorLane or {}
            local L = WolfBondChildhood.ChildActorLane
            L.VERSION = L.VERSION or P.VERSION
            L.activeChildren = L.activeChildren or {}
            L.records = L.records or {}
            L.createdByP35D1 = true
            WolfBondChildhood.activeChildren = WolfBondChildhood.activeChildren or {}
            WolfBondChildhood.childActors = WolfBondChildhood.childActors or {}
            WolfBond = WolfBond or {}
            WolfBond.ChildActorLane = WolfBond.ChildActorLane or L
            return L
        end
        
        local function isShellActor(actor)
            if not actor then return false end
            local md = modData(actor)
            if type(md) ~= "table" then return false end
            if md.WolfBondChildPresentationShell == true then return true end
            if tostring(md.WolfBondChildPresentationShellVersion or "") ~= "" then return true end
            if md.WolfBondChildActorPolicy == "p10_presentation_shell_no_ai_no_registration" then return true end
            return false
        end
        
        local function looksChildLaneActor(actor, childId, nameQuery)
            if not isActorLike(actor) or isShellActor(actor) then return false end
            local md = modData(actor)
            if type(md) ~= "table" then return false end
            if md.WolfBondChildIsoPlayerLane == true or md.WolfBondChildLane == true or md.WolfBondChildActor == true then
                if childId and tostring(childId) ~= "" then
                    local id = md.WolfBondChildID or md.WolfBondChildId or md.childId or md.childGuid
                    if id ~= nil and tostring(id) == tostring(childId) then return true end
                end
                if nameQuery and trim(nameQuery) ~= "" and trim(nameQuery) ~= "auto" then
                    local q = lower(nameQuery)
                    if lower(actorName(actor, "")):find(q, 1, true) then return true end
                    local nm = lower(md.WolfBondChildName or md.childName or "")
                    if nm:find(q, 1, true) then return true end
                end
                if not childId and (not nameQuery or nameQuery == "auto") then return true end
            end
            return false
        end
        
        local function registeredActorForRecord(record)
            local L = ensureLaneTables()
            local key = childKeyFromRecord(record)
            local entry = key and L.activeChildren[key] or nil
            local actor = nil
            if isActorLike(entry) then actor = entry end
            if type(entry) == "table" and isActorLike(entry.actor) then actor = entry.actor end
            if actor and not isShellActor(actor) then return actor, "ChildActorLane.activeChildren" end
        
            if key and isActorLike(WolfBondChildhood.activeChildren[key]) and not isShellActor(WolfBondChildhood.activeChildren[key]) then
                return WolfBondChildhood.activeChildren[key], "WolfBondChildhood.activeChildren"
            end
            if key and isActorLike(WolfBondChildhood.childActors[key]) and not isShellActor(WolfBondChildhood.childActors[key]) then
                return WolfBondChildhood.childActors[key], "WolfBondChildhood.childActors"
            end
            return nil, "not_registered"
        end
        
        local function collectProfiles()
            local out = {}
            local Probe = WolfBondChildhood and WolfBondChildhood.ChildActorProbe or nil
            if Probe and type(Probe.CollectChildProfiles) == "function" then
                local profiles = safe("ChildActorProbe.CollectChildProfiles", function() return Probe.CollectChildProfiles() end, nil)
                if type(profiles) == "table" then
                    for _, entry in ipairs(profiles) do out[#out + 1] = entry end
                end
            end
            return out
        end
        
        local function resolveEntry(query)
            query = trim(query or "auto")
            if query == "" or query == "*" then query = "auto" end
        
            local Probe = WolfBondChildhood and WolfBondChildhood.ChildActorProbe or nil
            if Probe and type(Probe.ResolveChild) == "function" then
                local entry = safe("ChildActorProbe.ResolveChild", function() return Probe.ResolveChild(query) end, nil)
                if type(entry) == "table" and type(entry.record) == "table" then return entry, "ChildActorProbe.ResolveChild" end
            end
        
            local profiles = collectProfiles()
            if query == "auto" or lower(query) == "player" or lower(query) == "current" then
                for _, entry in ipairs(profiles) do
                    if type(entry) == "table" and type(entry.record) == "table" then
                        return entry, "first_child_profile"
                    end
                end
            else
                local q = lower(query)
                for _, entry in ipairs(profiles) do
                    local rec = entry.record or {}
                    local hay = lower(tostring(rec.childId or "") .. " " .. tostring(rec.name or "") .. " " .. tostring(rec.childGuid or ""))
                    if hay:find(q, 1, true) then return entry, "matched_child_profile" end
                end
            end
        
            return nil, "child_profile_not_found"
        end
        
        local function javaSetSquareAndWorld(actor, x, y, z)
            local cell = getCell()
            if not actor or not cell then return false, "missing_actor_or_cell" end
            local sq = nil
            if hasMember(cell, "getGridSquare") then
                sq = safe("cell:getGridSquare", function() return cell:getGridSquare(x, y, z) end, nil)
            end
            if sq and hasMember(actor, "setSquare") then
                safe("actor:setSquare", function() actor:setSquare(sq) end, nil)
            end
            if hasMember(actor, "addToWorld") then
                safe("actor:addToWorld", function() actor:addToWorld() end, nil)
            end
            return sq ~= nil, sq and "square_set" or "square_missing"
        end
        
        local function tagLaneActor(actor, record, entry, ageYears)
            local md = modData(actor)
            if type(md) ~= "table" then return false, "missing_actor_moddata" end
            local key = childKeyFromRecord(record)
            local display = displayNameForRecord(record)
            local first, last = splitName(display)
        
            md.WolfBondChildPresentationShell = false
            md.WolfBondChildPresentationShellVersion = nil
            md.WolfBondChildActor = true
            md.WolfBondChildLane = true
            md.WolfBondChildIsoPlayerLane = true
            md.WolfBondChildLaneVersion = P.VERSION
            md.WolfBondChildActorPolicy = "p35d1_child_isoplayer_lane_no_shell"
            md.WolfBondChildID = key
            md.WolfBondChildId = key
            md.childId = key
            md.WolfBondChildName = display
            md.WolfBondChildForename = first
            md.WolfBondChildSurname = last
            md.WolfBondFamilyRole = "child"
            md.familyRole = "child"
            md.WolfBondDescendant = true
            md.WolfBondNoAdultContent = true
            md.WolfBondChildSafetyCensor = true
            md.WolfBondAgeYears = ageYears or record.ageYears or record.debugAgeYears or 3
            md.WolfBondChildStage = record.stage or "toddler"
            md.WolfBondChildPathingAllowed = true
            md.WolfBondNoPathing = false
            md.WolfBondNoCombat = true
            md.WolfBondNoAnimationOwnership = true
            md.WolfBondNoCompanionRegistration = true
            md.WolfBondNoSpouseRegistration = true
            md.WolfCompanionIgnore = true
            md.wolfCompanionId = nil
            md.wolfCompanionOriginalPlayer = false
        
            if hasMember(actor, "setUsername") then safe("actor:setUsername", function() actor:setUsername(display) end, nil) end
            if hasMember(actor, "setDisplayName") then safe("actor:setDisplayName", function() actor:setDisplayName(display) end, nil) end
            if hasMember(actor, "resetDisplayName") then safe("actor:resetDisplayName", function() actor:resetDisplayName() end, nil) end
            if hasMember(actor, "setDisplayName") then safe("actor:setDisplayName again", function() actor:setDisplayName(display) end, nil) end
        
            return true, "tagged_child_lane"
        end
        
        local function configureLaneMovement(actor)
            if not actor then return false end
            if hasMember(actor, "setBlockMovement") then safe("actor:setBlockMovement(false)", function() actor:setBlockMovement(false) end, nil) end
            if hasMember(actor, "setIgnoreMovement") then safe("actor:setIgnoreMovement(false)", function() actor:setIgnoreMovement(false) end, nil) end
            if hasMember(actor, "setPathing") then safe("actor:setPathing(false)", function() actor:setPathing(false) end, nil) end
            if hasMember(actor, "setNoClip") then safe("actor:setNoClip(false)", function() actor:setNoClip(false) end, nil) end
            if hasMember(actor, "setInvisible") then safe("actor:setInvisible(false)", function() actor:setInvisible(false) end, nil) end
            if hasMember(actor, "setSceneCulled") then safe("actor:setSceneCulled(false)", function() actor:setSceneCulled(false) end, nil) end
            if hasMember(actor, "setDir") and IsoDirections then safe("actor:setDir", function() actor:setDir(IsoDirections.SE) end, nil) end
            return true
        end
        
        local function registerLaneActor(actor, record, entry, source)
            local L = ensureLaneTables()
            local key = childKeyFromRecord(record)
            if key == nil or key == "" then return false, "missing_child_key" end
        
            local actorId = actorOnlineId(actor)
            L.activeChildren[key] = {
                actor = actor,
                record = record,
                item = entry and entry.item or nil,
                parent = entry and entry.parent or nil,
                parentName = entry and entry.parentName or nil,
                source = source or "p35d1",
                actorOnlineId = actorId,
                createdWorldAgeHours = nowHours(),
                noShellFallback = true,
                childIsoPlayerLane = true,
            }
            L.records[key] = record
            WolfBondChildhood.activeChildren[key] = actor
            WolfBondChildhood.childActors[key] = actor
        
            record.childActorCreated = true
            record.childLaneActorCreated = true
            record.childIsoPlayerLaneActorCreated = true
            record.childPresentationShellRetiredForPathing = true
            record.childActorSource = "p35d1_child_isoplayer_lane"
            record.actorOnlineId = actorId
            record.renderLaneId = actorId
            record.p35d1ChildLane = {
                version = P.VERSION,
                actorOnlineId = actorId,
                actorName = actorName(actor, displayNameForRecord(record)),
                createdWorldAgeHours = nowHours(),
                source = source or "p35d1",
                noShellFallback = true,
                childIsoPlayerLane = true,
                pathingAllowed = true,
            }
        
            P.createdActor = actor
            P.createdChildId = key
            return true, "registered_child_lane_actor"
        end
        
        function P.CreateLaneActorFromEntry(entry, ageYears, source)
            if type(entry) ~= "table" or type(entry.record) ~= "table" then
                return nil, "missing_child_profile_entry"
            end
            local record = entry.record
            local key = childKeyFromRecord(record)
            if key == nil or key == "" then return nil, "missing_child_id" end
        
            local existing, existingSource = registeredActorForRecord(record)
            if existing then
                configureLaneMovement(existing)
                tagLaneActor(existing, record, entry, ageYears)
                registerLaneActor(existing, record, entry, existingSource)
                return existing, "existing_child_lane_actor_reused"
            end
        
            if not IsoPlayer or not IsoPlayer.new then return nil, "IsoPlayer.new_unavailable" end
            local cell = getCell()
            if not cell then return nil, "world_cell_missing" end
        
            local desc, descReason = makeDescriptor(record)
            if not desc then return nil, descReason end
        
            local x, y, z, posReason = positionNear(entry.parent or getPlayerSafe())
            if not x then return nil, posReason end
        
            local actor = safe("IsoPlayer.new child lane actor", function()
                return IsoPlayer.new(cell, desc, x, y, z)
            end, nil)
            if not actor then return nil, "IsoPlayer.new_returned_nil" end
        
            if hasMember(actor, "setX") then safe("actor:setX", function() actor:setX(x) end, nil) end
            if hasMember(actor, "setY") then safe("actor:setY", function() actor:setY(y) end, nil) end
            if hasMember(actor, "setZ") then safe("actor:setZ", function() actor:setZ(z) end, nil) end
            javaSetSquareAndWorld(actor, x, y, z)
        
            local tagOk, tagReason = tagLaneActor(actor, record, entry, ageYears)
            configureLaneMovement(actor)
            local regOk, regReason = registerLaneActor(actor, record, entry, source or "p35d1_create_lane_actor")
            if not tagOk then return nil, tagReason end
            if not regOk then return nil, regReason end
        
            return actor, "created_child_isoplayer_lane_actor"
        end
        
        function P.EnsureChildLane(query, ageYears)
            query = trim(query or "auto")
            if query == "" then query = "auto" end
        
            local entry, source = resolveEntry(query)
            if not entry then
                local r = {
                    version = P.VERSION,
                    source = "ensureChildLane",
                    ok = false,
                    why = source or "child_profile_not_found",
                    query = query,
                    childProfileFound = false,
                    actorResolved = false,
                    wrappedBabyIsValidLifecycleSource = true,
                    note = "Run WolfBond_NewbornChild_Convert(query, 3) or WBCP35D1_ConvertWrappedBabyToAge3(query) first."
                }
                P.lastAction = r
                return r
            end
        
            local actor, why = P.CreateLaneActorFromEntry(entry, ageYears, source)
            local record = entry.record or {}
            local r = {
                version = P.VERSION,
                source = "ensureChildLane",
                ok = actor ~= nil,
                why = why,
                query = query,
                childProfileFound = true,
                childId = tostring(record.childId or "nil"),
                childName = tostring(record.name or record.childName or displayNameForRecord(record)),
                stage = tostring(record.stage or "nil"),
                ageYears = tostring(ageYears or record.ageYears or record.debugAgeYears or "nil"),
                actorResolved = actor ~= nil,
                actorSource = actor and "p35d1_child_isoplayer_lane" or "missing",
                actorName = actor and actorName(actor, displayNameForRecord(record)) or "nil",
                actorOnlineId = actor and tostring(actorOnlineId(actor) or "nil") or "nil",
                actorPosition = actor and (tostring(getX(actor)) .. "," .. tostring(getY(actor)) .. "," .. tostring(getZ(actor))) or "nil",
                childIsoPlayerLane = actor ~= nil,
                presentationShellRetiredForPathing = true,
                noShellFallback = true,
                pathingAllowed = actor ~= nil,
                noCombat = true,
                noAnimationOwnership = true,
                noWolfCompanionRegistration = true,
                noSpouseRegistration = true,
                noMorphing = true
            }
            P.lastAction = r
            log("ensure child lane ok=" .. boolText(r.ok)
                .. " why=" .. tostring(r.why)
                .. " childId=" .. tostring(r.childId)
                .. " actor=" .. tostring(r.actorName))
            return r
        end
        
        local function resolveRegisteredLane(query)
            query = trim(query or "auto")
            local entry = nil
            if query ~= "auto" and query ~= "" then
                entry = select(1, resolveEntry(query))
            end
        
            local childId = entry and entry.record and childKeyFromRecord(entry.record) or nil
            local L = ensureLaneTables()
            local chosenActor, chosenRecord, chosenSource = nil, nil, "none"
        
            if childId and L.activeChildren[childId] then
                local e = L.activeChildren[childId]
                if isActorLike(e) then chosenActor, chosenRecord, chosenSource = e, entry.record, "ChildActorLane.activeChildren.direct" end
                if type(e) == "table" and isActorLike(e.actor) then chosenActor, chosenRecord, chosenSource = e.actor, e.record or entry.record, "ChildActorLane.activeChildren.entry" end
            end
        
            if not chosenActor then
                for k, e in pairs(L.activeChildren or {}) do
                    local a = isActorLike(e) and e or (type(e) == "table" and e.actor or nil)
                    if a and not isShellActor(a) then
                        chosenActor = a
                        chosenRecord = type(e) == "table" and e.record or nil
                        chosenSource = "ChildActorLane.activeChildren.scan." .. tostring(k)
                        break
                    end
                end
            end
        
            if not chosenActor then
                for i = 0, P.scanSpecificPlayersMaxIndex do
                    local a = getSpecificPlayer and safe("getSpecificPlayer[" .. tostring(i) .. "]", function() return getSpecificPlayer(i) end, nil) or nil
                    if looksChildLaneActor(a, childId, query) then
                        chosenActor, chosenRecord, chosenSource = a, entry and entry.record or nil, "getSpecificPlayer." .. tostring(i)
                        break
                    end
                end
            end
        
            if chosenActor and not isShellActor(chosenActor) then
                return chosenActor, chosenSource, chosenRecord
            end
            return nil, "child_lane_actor_missing_no_shell_fallback", entry and entry.record or nil
        end
        
        function P.ResolveChildLane(query)
            local actor, source, record = resolveRegisteredLane(query or "auto")
            local D = WolfBondChildhood and WolfBondChildhood.P35DChildIsoPlayerLaneShellRetirement or nil
            if actor and D then
                D.activeChildActor = actor
                D.activeChildQuery = tostring(record and (record.childId or record.name) or query or "auto")
                D.lastAction = D.lastAction or {}
                D.lastAction.actorSource = source
            end
            local r = {
                version = P.VERSION,
                source = "resolveChildLane",
                ok = actor ~= nil,
                why = actor and "child_lane_actor_resolved" or "child_lane_actor_missing_no_shell_fallback",
                actorResolved = actor ~= nil,
                actorSource = tostring(source),
                actorName = actor and actorName(actor, "child") or "nil",
                actorOnlineId = actor and tostring(actorOnlineId(actor) or "nil") or "nil",
                actorPosition = actor and (tostring(getX(actor)) .. "," .. tostring(getY(actor)) .. "," .. tostring(getZ(actor))) or "nil",
                childId = record and tostring(record.childId or "nil") or "nil",
                childName = record and tostring(record.name or record.childName or "nil") or "nil",
                childIsoPlayerLaneOnly = true,
                noShellFallback = true,
                presentationShellRetiredForPathing = true,
                specificPlayerScanMaxIndex = tostring(P.scanSpecificPlayersMaxIndex)
            }
            P.lastAction = r
            return r
        end
        
        function P.PatchP35D()
            local D = WolfBondChildhood and WolfBondChildhood.P35DChildIsoPlayerLaneShellRetirement or nil
            if type(D) ~= "table" then return false, "p35d_missing" end
            if P._patchedP35D == true then return true, "already_patched" end
        
            P._oldP35DResolveChildLane = D.ResolveChildLane
            D.ResolveChildLane = function(query)
                return P.ResolveChildLane(query or "auto")
            end
        
            P._patchedP35D = true
            log("patched p35d resolver: ChildActorLane only, specificPlayer indexes 0-3")
            return true, "patched"
        end
        
        function P.RetireShells()
            local D = WolfBondChildhood and WolfBondChildhood.P35DChildIsoPlayerLaneShellRetirement or nil
            if D and type(D.RetireShells) == "function" then
                return safe("P35D.RetireShells", function() return D.RetireShells(true) end, nil)
            end
            return nil
        end
        
        function P.ConvertWrappedBabyToAge3(query)
            query = trim(query or "player")
            if query == "" then query = "player" end
        
            P.PatchP35D()
            P.RetireShells()
        
            if WolfBond_NewbornChild_MarkReady then
                safe("WolfBond_NewbornChild_MarkReady", function() return WolfBond_NewbornChild_MarkReady(query, 3) end, nil)
            end
        
            local ok, result, profile, record = false, "convert_function_missing", nil, nil
            local convert = P._originalNewbornConvert or WolfBond_NewbornChild_Convert
            if type(convert) == "function" then
                ok, result, profile, record = safe("WolfBond_NewbornChild_Convert.original", function() return convert(query, 3) end, false)
            end
        
            local ensure = nil
            if ok == true and type(record) == "table" then
                local entry = { record = record, parent = getPlayerSafe(), parentName = actorName(getPlayerSafe(), "player"), role = "converted_record" }
                local actor, why = P.CreateLaneActorFromEntry(entry, 3, "wrapped_baby_convert_bridge")
                ensure = {
                    ok = actor ~= nil,
                    why = why,
                    actorResolved = actor ~= nil,
                    actorName = actor and actorName(actor, "child") or "nil",
                    actorOnlineId = actor and tostring(actorOnlineId(actor) or "nil") or "nil"
                }
            else
                ensure = P.EnsureChildLane(query, 3)
            end
        
            local r = {
                version = P.VERSION,
                source = "convertWrappedBabyToAge3",
                ok = (ok == true) and ensure and ensure.ok == true,
                newbornConvertOk = ok == true,
                newbornConvertResult = tostring(result),
                query = query,
                ageYears = "3",
                childId = record and tostring(record.childId or "nil") or tostring(ensure and ensure.childId or "nil"),
                childName = record and tostring(record.name or "nil") or tostring(ensure and ensure.childName or "nil"),
                laneActorCreated = ensure and ensure.ok == true or false,
                laneWhy = ensure and tostring(ensure.why) or "nil",
                actorName = ensure and tostring(ensure.actorName or "nil") or "nil",
                actorOnlineId = ensure and tostring(ensure.actorOnlineId or "nil") or "nil",
                wrappedBabyIsValidLifecycleSource = true,
                noShellFallback = true,
                presentationShellRetiredForPathing = true,
                childIsoPlayerLaneRequired = true,
                verdict = ((ok == true) and ensure and ensure.ok == true)
                    and "wrapped_baby_converted_to_age3_and_child_isoplayer_lane_registered"
                    or "wrapped_baby_conversion_or_child_lane_registration_incomplete"
            }
            P.lastAction = r
            log("convert wrapped baby age3 convertOk=" .. boolText(r.newbornConvertOk)
                .. " laneActorCreated=" .. boolText(r.laneActorCreated)
                .. " verdict=" .. tostring(r.verdict))
            return r
        end
        
        function P.Install()
            ensureLaneTables()
            P.PatchP35D()
        
            if P._wrappedNewbornConvert ~= true and type(WolfBond_NewbornChild_Convert) == "function" then
                P._originalNewbornConvert = WolfBond_NewbornChild_Convert
                WolfBond_NewbornChild_Convert = function(query, ageYears)
                    local ok, result, profile, record = P._originalNewbornConvert(query, ageYears)
                    if ok == true and type(record) == "table" then
                        local entry = { record = record, parent = getPlayerSafe(), parentName = actorName(getPlayerSafe(), "player"), role = "newborn_convert_wrapper" }
                        P.CreateLaneActorFromEntry(entry, ageYears or record.ageYears or 3, "newborn_convert_wrapper")
                        P.PatchP35D()
                    end
                    return ok, result, profile, record
                end
                WBNC_Convert = WolfBond_NewbornChild_Convert
                P._wrappedNewbornConvert = true
                log("wrapped WolfBond_NewbornChild_Convert -> child IsoPlayer lane bridge")
            end
        
            return true
        end
        
        local function reportLines(r)
            local lines = {}
            local function add(k, v) lines[#lines + 1] = "[WolfBondChildP35D1] " .. tostring(k) .. "=" .. tostring(v) end
            lines[#lines + 1] = "[WolfBondChildP35D1] ===== p35d1 newborn profile to child lane bridge ====="
            add("version", P.VERSION)
            add("source", r.source or "status")
            add("ok", boolText(r.ok))
            add("why", r.why or "status")
            add("wrappedBabyIsValidLifecycleSource", "true")
            add("convertWrappedBabySourceAllowed", "true")
            add("childIsoPlayerLaneRequired", "true")
            add("presentationShellRetiredForPathing", "true")
            add("noShellFallback", "true")
            add("p35dPatched", boolText(P._patchedP35D == true))
            add("newbornConvertWrapped", boolText(P._wrappedNewbornConvert == true))
            add("specificPlayerScanMaxIndex", tostring(P.scanSpecificPlayersMaxIndex))
            add("childId", r.childId or tostring(P.createdChildId or "nil"))
            add("actorResolved", boolText(r.actorResolved == true or P.createdActor ~= nil))
            add("actorSource", r.actorSource or "p35d1_child_isoplayer_lane")
            add("actorName", r.actorName or (P.createdActor and actorName(P.createdActor, "child") or "nil"))
            add("actorOnlineId", r.actorOnlineId or (P.createdActor and tostring(actorOnlineId(P.createdActor) or "nil") or "nil"))
            add("actorPosition", r.actorPosition or (P.createdActor and (tostring(getX(P.createdActor)) .. "," .. tostring(getY(P.createdActor)) .. "," .. tostring(getZ(P.createdActor))) or "nil"))
            add("noAutonomy", "true")
            add("noCarePathing", "true")
            add("noCombat", "true")
            add("noAnimationOwnership", "true")
            add("noWolfCompanionRegistration", "true")
            add("noSpouseRegistration", "true")
            add("noMorphing", "true")
            add("verdict", r.verdict or ((P.createdActor ~= nil) and "child_isoplayer_lane_bridge_ready__wrapped_baby_conversion_linked" or "child_profile_needed_or_lane_actor_missing"))
            lines[#lines + 1] = "[WolfBondChildP35D1] ========================================================="
            return lines
        end
        
        function P.BuildReport(source)
            local rr = P.ResolveChildLane("auto")
            local r = {
                version = P.VERSION,
                source = source or "status",
                ok = rr.ok == true,
                why = rr.why,
                childId = rr.childId,
                childName = rr.childName,
                actorResolved = rr.actorResolved == true,
                actorSource = rr.actorSource,
                actorName = rr.actorName,
                actorOnlineId = rr.actorOnlineId,
                actorPosition = rr.actorPosition,
                verdict = rr.ok and "child_isoplayer_lane_bridge_ready__wrapped_baby_conversion_linked" or "child_profile_needed_or_lane_actor_missing"
            }
            P.lastReport = r
            return r
        end
        
        function P.PrintReport(source)
            local r = P.BuildReport(source or "status")
            for _, line in ipairs(reportLines(r)) do print(line) end
            return r
        end
        
        function P.OneTouch(query)
            P.Install()
            P.RetireShells()
            local ensure = P.EnsureChildLane(query or "auto", 3)
            local r = P.BuildReport("oneTouch")
            r.ensureWhy = ensure and ensure.why or "nil"
            for _, line in ipairs(reportLines(r)) do print(line) end
            return r
        end
        
        function P.SaveReport()
            local r = P.BuildReport("saveReport")
            local lines = reportLines(r)
            if getModStorage then
                local w = safe("HF95 report writer", function() return (require "WolfBond/TDDUP_RC4Storage").openReportWriter(P.FILE_NAME) end, nil)
                if w then
                    for _, line in ipairs(lines) do safe("writer.write", function() w:write(tostring(line) .. "\n") end, nil) end
                    safe("writer.close", function() w:close() end, nil)
                    log("saved report file=" .. P.FILE_NAME)
                end
            end
            for _, line in ipairs(lines) do print(line) end
            return r
        end
        
        P.Install()
        log("loaded " .. P.VERSION .. " wrappedBabySource=true conversionBridge=true childIsoPlayerLane=true shellFallback=false scanSpecificPlayers=0-3")
        
        function WBCP35D1_OneTouch(query) return P.OneTouch(query or "auto") end
        function WBCP35D1_Status() return P.PrintReport("status") end
        function WBCP35D1_SaveReport() return P.SaveReport() end
        function WBCP35D1_EnsureChildLane(query, ageYears) return P.EnsureChildLane(query or "auto", ageYears or 3) end
        function WBCP35D1_ResolveChildLane(query) return P.ResolveChildLane(query or "auto") end
        function WBCP35D1_ConvertWrappedBabyToAge3(query) return P.ConvertWrappedBabyToAge3(query or "player") end
        function WBCP35D1_StartWalkingFollow(playerNum, selectedItem)
            P.Install()
            P.EnsureChildLane("auto", 3)
            local D = WolfBondChildhood and WolfBondChildhood.P35DChildIsoPlayerLaneShellRetirement or nil
            if D and type(D.StartWalkingFollow) == "function" then
                return D.StartWalkingFollow(playerNum or 0, selectedItem)
            end
            return { ok = false, why = "p35d_start_walking_follow_missing" }
        end
        function WBCP35D1_PulseWalkingFollow(reason)
            local D = WolfBondChildhood and WolfBondChildhood.P35DChildIsoPlayerLaneShellRetirement or nil
            if D and type(D.PulseWalkingFollow) == "function" then return D.PulseWalkingFollow(reason or "manual") end
            return { ok = false, why = "p35d_pulse_walking_follow_missing" }
        end
        
        -- Upgrade p35d console names to the bridged resolver/actor lane.
        function WBCP35D_ResolveChildLane(query) return P.ResolveChildLane(query or "auto") end
        function WBCP35D_OneTouch() return P.OneTouch("auto") end
        function WBCP35D_Status() return P.PrintReport("status") end
        function WBCP35D_SaveReport() return P.SaveReport() end
        function WBCP35D_StartWalkingFollow(playerNum, selectedItem) return WBCP35D1_StartWalkingFollow(playerNum or 0, selectedItem) end
        function WBCP35D_PulseWalkingFollow(reason) return WBCP35D1_PulseWalkingFollow(reason or "manual") end
        
        -- Current aliases.
        function WBCP_CurrentOneTouch() return P.OneTouch("auto") end
        function WBCP_CurrentStatus() return P.PrintReport("status") end
        function WBCP_CurrentSaveReport() return P.SaveReport() end
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 036: ZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZ_WBC_P35D1_NewbornProfileChildIsoPlayerLaneBridge.lua =====
-- ===== BEGIN ABSORBED SOURCE 037: ZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZ_WBC_P35D2_ForceAdoptWrappedBabyAge3LaneBridge.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- WolfBond / Till Death Do Us Part
        -- p35d2 Force-Adopt Wrapped Baby -> Age 3 Child Lane Bridge
        -- WolfForge v1_10d18p35d2
        --
        -- Purpose:
        --   * handle manually spawned WolfBond.BabyWrapped items that lack lifecycle-ready flags
        --   * assign/adopt one wrapped baby to the current family/player
        --   * write a toddler/age-3 child profile record onto that item
        --   * register the record in child profile tables
        --   * call p35d1 to create/register a non-shell IsoPlayer child-lane actor
        --
        -- Still locked:
        --   * no autonomous care
        --   * no needs-driven movement
        --   * no combat
        --   * no animation variable ownership
        --   * no WolfCompanion registration
        --   * no spouse registration
        --   * no morphing/body scale changes
        
        -- HF67G3M0: absorbed dependency already loaded earlier in this runtime.
        
        WolfBondChildhood = WolfBondChildhood or {}
        WolfBondChildhood.P35D2ForceAdoptWrappedBaby = WolfBondChildhood.P35D2ForceAdoptWrappedBaby or {}
        
        local P = WolfBondChildhood.P35D2ForceAdoptWrappedBaby
        
        P.VERSION = "v1_10d18p35d2-force-adopt-wrapped-baby-age3-child-lane"
        P.FILE_NAME = "WolfBond_p35d2_force_adopt_wrapped_baby_report.txt"
        
        P.lastReport = P.lastReport or nil
        P.lastAction = P.lastAction or nil
        P.lastItem = P.lastItem or nil
        P.lastRecord = P.lastRecord or nil
        P.lastActor = P.lastActor or nil
        P.lastChildId = P.lastChildId or nil
        
        P.forceAdoptAllowed = true
        P.forceAgeTargetYears = 3
        P.wrappedBabyItemTypes = {
            ["WolfBond.BabyWrapped"] = true,
            ["Base.BabyWrapped"] = true,
        }
        P.noShellFallback = true
        P.presentationShellRetiredForPathing = true
        P.childIsoPlayerLaneRequired = true
        P.noAutonomy = true
        P.noCarePathing = true
        P.noCombat = true
        P.noAnimationOwnership = true
        P.noWolfCompanionRegistration = true
        P.noSpouseRegistration = true
        P.noMorphing = true
        
        local function log(msg)
            print("[WolfBondChildP35D2] " .. tostring(msg))
        end
        
        local function safe(label, fn, fallback)
            local ok, a, b, c, d = pcall(fn)
            if ok then
                if a == nil then return fallback, b, c, d end
                return a, b, c, d
            end
            log("safe failed label=" .. tostring(label) .. " err=" .. tostring(a))
            return fallback
        end
        
        local function boolText(v)
            if v == true then return "true" end
            if v == false then return "false" end
            return tostring(v)
        end
        
        local function trim(v)
            v = tostring(v or "")
            v = v:gsub("^%s+", ""):gsub("%s+$", "")
            return v
        end
        
        local function lower(v)
            return string.lower(tostring(v or ""))
        end
        
        local function n(v, fallback)
            local x = tonumber(v)
            if x == nil then return fallback or 0 end
            return x
        end
        
        local function hasMember(obj, key)
            if obj == nil then return false end
            local t = type(obj)
            if t == "nil" or t == "boolean" or t == "number" or t == "string" or t == "function" then return false end
            local ok, v = pcall(function() return obj[key] end)
            return ok and v ~= nil
        end
        
        local function isActorLike(obj)
            if obj == nil then return false end
            local t = type(obj)
            if t == "table" or t == "nil" or t == "boolean" or t == "number" or t == "string" or t == "function" then return false end
            if hasMember(obj, "getX") and hasMember(obj, "getY") then return true end
            if hasMember(obj, "getModData") and hasMember(obj, "getSquare") then return true end
            if hasMember(obj, "pathToCharacter") or hasMember(obj, "pathToLocation") then return true end
            return false
        end
        
        local function modData(obj)
            if not obj or not hasMember(obj, "getModData") then return nil end
            return safe("obj:getModData", function() return obj:getModData() end, nil)
        end
        
        local function getPlayerSafe(playerNum)
            playerNum = tonumber(playerNum) or 0
            if getSpecificPlayer then
                local p = safe("getSpecificPlayer(" .. tostring(playerNum) .. ")", function() return getSpecificPlayer(playerNum) end, nil)
                if p then return p end
            end
            if getPlayer then return safe("getPlayer", function() return getPlayer() end, nil) end
            return nil
        end
        
        local function actorName(actor, fallback)
            if not actor then return fallback or "nil" end
            if hasMember(actor, "getFullName") then
                local v = safe("actor:getFullName", function() return actor:getFullName() end, nil)
                if v and trim(v) ~= "" then return trim(v) end
            end
            if hasMember(actor, "getUsername") then
                local v = safe("actor:getUsername", function() return actor:getUsername() end, nil)
                if v and trim(v) ~= "" then return trim(v) end
            end
            if hasMember(actor, "getDescriptor") then
                local desc = safe("actor:getDescriptor", function() return actor:getDescriptor() end, nil)
                if desc then
                    local first = hasMember(desc, "getForename") and safe("desc:getForename", function() return desc:getForename() end, nil) or nil
                    local last = hasMember(desc, "getSurname") and safe("desc:getSurname", function() return desc:getSurname() end, nil) or nil
                    local full = trim(tostring(first or "") .. " " .. tostring(last or ""))
                    if full ~= "" then return full end
                end
            end
            return fallback or tostring(actor)
        end
        
        local function itemFullType(item)
            if not item then return "" end
            if hasMember(item, "getFullType") then
                local v = safe("item:getFullType", function() return item:getFullType() end, nil)
                if v then return tostring(v) end
            end
            local modId = nil
            local typ = nil
            if hasMember(item, "getModule") then modId = safe("item:getModule", function() return item:getModule() end, nil) end
            if hasMember(item, "getType") then typ = safe("item:getType", function() return item:getType() end, nil) end
            if modId and typ then return tostring(modId) .. "." .. tostring(typ) end
            if typ then return tostring(typ) end
            return tostring(item)
        end
        
        local function itemDisplayName(item)
            if not item then return "" end
            if hasMember(item, "getDisplayName") then
                local v = safe("item:getDisplayName", function() return item:getDisplayName() end, nil)
                if v then return tostring(v) end
            end
            if hasMember(item, "getName") then
                local v = safe("item:getName", function() return item:getName() end, nil)
                if v then return tostring(v) end
            end
            return itemFullType(item)
        end
        
        local function inventoryItems(player)
            local out = {}
            if not player or not hasMember(player, "getInventory") then return out end
            local inv = safe("player:getInventory", function() return player:getInventory() end, nil)
            if not inv then return out end
        
            local list = nil
            if hasMember(inv, "getItems") then
                list = safe("inv:getItems", function() return inv:getItems() end, nil)
            end
            if list then
                local size = hasMember(list, "size") and safe("items:size", function() return list:size() end, 0) or 0
                for i = 0, math.max(0, n(size, 0) - 1) do
                    local item = safe("items:get", function() return list:get(i) end, nil)
                    if item then out[#out + 1] = item end
                end
            end
        
            -- Some inventory wrappers expose getItemCount/getItemFromType but not a list.
            -- Do not broad-search world squares here; this command intentionally only adopts
            -- a baby the player is carrying.
            return out
        end
        
        local function looksLikeWrappedBaby(item)
            if not item then return false end
            local ft = itemFullType(item)
            local lowFt = lower(ft)
            local lowName = lower(itemDisplayName(item))
            if P.wrappedBabyItemTypes[ft] == true then return true end
            if lowFt:find("babywrapped", 1, true) then return true end
            if lowFt:find("wrappedbaby", 1, true) then return true end
            if lowName:find("wrapped", 1, true) and lowName:find("baby", 1, true) then return true end
        
            local md = modData(item)
            if type(md) == "table" then
                if md.WolfBondBabyWrapped == true then return true end
                if md.WolfBondBaby == true or md.WolfBondNewborn == true then
                    if lowFt:find("baby", 1, true) or lowName:find("baby", 1, true) then return true end
                end
                if type(md.WolfBondBaby) == "table" or type(md.WolfBondNewborn) == "table" then return true end
            end
            return false
        end
        
        function P.FindWrappedBaby(playerNum)
            local player = getPlayerSafe(playerNum or 0)
            local found = {}
            if player then
                for _, item in ipairs(inventoryItems(player)) do
                    if looksLikeWrappedBaby(item) then
                        found[#found + 1] = item
                    end
                end
            end
        
            local r = {
                version = P.VERSION,
                source = "findWrappedBaby",
                ok = #found > 0,
                foundCount = tostring(#found),
                firstType = found[1] and itemFullType(found[1]) or "nil",
                firstName = found[1] and itemDisplayName(found[1]) or "nil",
                playerName = actorName(player, "player"),
                why = (#found > 0) and "wrapped_baby_found_in_player_inventory" or "no_wrapped_baby_in_player_inventory"
            }
            P.lastAction = r
            log("find wrapped baby count=" .. tostring(#found) .. " first=" .. tostring(r.firstType))
            return r, found
        end
        
        local function worldAgeHours()
            if getGameTime then
                local gt = safe("getGameTime", function() return getGameTime() end, nil)
                if gt and hasMember(gt, "getWorldAgeHours") then
                    local v = safe("gt:getWorldAgeHours", function() return gt:getWorldAgeHours() end, nil)
                    if tonumber(v) then return tonumber(v) end
                end
            end
            return 0
        end
        
        local function makeChildId(item, player)
            local md = modData(item) or {}
            local candidates = {
                md.WolfBondChildID, md.WolfBondChildId, md.childId,
                md.WolfBondBabyID, md.WolfBondBabyId, md.babyId,
                md.WolfBondNewbornID, md.WolfBondNewbornId, md.newbornId,
            }
            for _, v in ipairs(candidates) do
                local s = trim(v or "")
                if s ~= "" then
                    if not s:find("^wolfbond_child_") then return "wolfbond_child_" .. s end
                    return s
                end
            end
        
            local px = 0
            local py = 0
            if player and hasMember(player, "getX") then px = math.floor(n(safe("player:getX", function() return player:getX() end, 0), 0)) end
            if player and hasMember(player, "getY") then py = math.floor(n(safe("player:getY", function() return player:getY() end, 0), 0)) end
            local stamp = tostring(math.floor(worldAgeHours() * 1000)) .. "_" .. tostring(px) .. "_" .. tostring(py)
            return "wolfbond_child_force_" .. stamp
        end
        
        local function babyNameFromItem(item, fallback)
            local md = modData(item) or {}
            local candidates = {
                md.WolfBondChildName, md.childName,
                md.WolfBondBabyName, md.babyName,
                md.WolfBondNewbornName, md.newbornName,
                md.name,
            }
            for _, v in ipairs(candidates) do
                local s = trim(v or "")
                if s ~= "" and lower(s) ~= "babywrapped" and lower(s) ~= "wrapped baby" then return s end
            end
            return fallback or "Baby"
        end
        
        local function ensureProfileTables()
            WolfBondChildhood = WolfBondChildhood or {}
            WolfBondChildhood.P35D2ForcedProfiles = WolfBondChildhood.P35D2ForcedProfiles or {}
            WolfBondChildhood.ChildProfiles = WolfBondChildhood.ChildProfiles or {}
            WolfBondChildhood.ChildRecords = WolfBondChildhood.ChildRecords or {}
            WolfBondChildhood.Children = WolfBondChildhood.Children or {}
            WolfBondChildhood.ChildActorLane = WolfBondChildhood.ChildActorLane or {}
            WolfBondChildhood.ChildActorLane.records = WolfBondChildhood.ChildActorLane.records or {}
            WolfBondChildhood.ChildActorLane.activeChildren = WolfBondChildhood.ChildActorLane.activeChildren or {}
        
            WolfBond = WolfBond or {}
            WolfBond.ChildProfiles = WolfBond.ChildProfiles or {}
            WolfBond.ChildRecords = WolfBond.ChildRecords or {}
            WolfBond.Children = WolfBond.Children or {}
        end
        
        local function writeRecordEverywhere(record, item, player, source)
            ensureProfileTables()
            local childId = tostring(record.childId or record.childID or record.childGuid or "")
            if childId == "" then return false, "missing_child_id" end
        
            local entry = {
                record = record,
                item = item,
                parent = player,
                parentName = actorName(player, "player"),
                source = source or "p35d2_force_adopt",
                forceAdoptedWrappedBaby = true,
            }
        
            WolfBondChildhood.P35D2ForcedProfiles[childId] = entry
            WolfBondChildhood.ChildProfiles[childId] = record
            WolfBondChildhood.ChildRecords[childId] = record
            WolfBondChildhood.Children[childId] = record
            WolfBondChildhood.ChildActorLane.records[childId] = record
        
            WolfBond.ChildProfiles[childId] = record
            WolfBond.ChildRecords[childId] = record
            WolfBond.Children[childId] = record
        
            local md = modData(item)
            if type(md) == "table" then
                md.WolfBondChildhood = record
                md.WolfBondChildRecord = record
                md.WolfBondChildProfile = record
                md.WolfBondChildID = childId
                md.WolfBondChildId = childId
                md.childId = childId
                md.WolfBondBabyWrapped = true
                md.WolfBondBabyAssigned = true
                md.WolfBondBabyAssignedToPlayer = true
                md.WolfBondBabyReadyForChildConversion = true
                md.WolfBondNewbornReady = true
                md.WolfBondNewbornToChildReady = true
                md.WolfBondForceAgeYears = record.ageYears or 3
                md.WolfBondFamilyRole = "child"
                md.familyRole = "child"
            end
        
            return true, "profile_written_everywhere", entry
        end
        
        local function buildRecordFromWrappedBaby(item, player, ageYears, forcedName)
            ageYears = n(ageYears, 3)
            local childId = makeChildId(item, player)
            local display = trim(forcedName or "")
            if display == "" then display = babyNameFromItem(item, "Baby") end
        
            local md = modData(item) or {}
            local rec = md.WolfBondChildhood
            if type(rec) ~= "table" then rec = {} end
        
            rec.childId = childId
            rec.childID = childId
            rec.childGuid = rec.childGuid or childId
            rec.id = rec.id or childId
            rec.name = display
            rec.childName = display
            rec.displayName = display
            rec.familyRole = "child"
            rec.role = "child"
            rec.descendant = true
            rec.childSafetyCensor = true
            rec.WolfBondNoAdultContent = true
            rec.ageYears = ageYears
            rec.debugAgeYears = ageYears
            rec.age = ageYears
            rec.stage = (ageYears < 1) and "infant" or ((ageYears < 3) and "toddler" or "toddler")
            rec.childStage = rec.stage
            rec.converted = true
            rec.convertedToProfile = true
            rec.forceConverted = true
            rec.forceConvertedBy = P.VERSION
            rec.forceAdoptedWrappedBaby = true
            rec.lifecycleSource = "WolfBond.BabyWrapped"
            rec.sourceItemFullType = itemFullType(item)
            rec.sourceItemName = itemDisplayName(item)
            rec.parentName = actorName(player, "player")
            rec.ownerName = actorName(player, "player")
            rec.parentOnlineId = player and hasMember(player, "getOnlineID") and tostring(safe("player:getOnlineID", function() return player:getOnlineID() end, "nil")) or "nil"
            rec.lastUpdatedWorldAgeHours = worldAgeHours()
            rec.dobWorldAgeHours = rec.dobWorldAgeHours or worldAgeHours()
            rec.childActorCreated = rec.childActorCreated or false
            rec.childLaneActorCreated = rec.childLaneActorCreated or false
            rec.childIsoPlayerLaneActorCreated = rec.childIsoPlayerLaneActorCreated or false
            rec.childPresentationShellRetiredForPathing = true
            rec.visualBlock = "p35d2_force_adopt_shellless_child_lane"
            rec.pathingPolicy = "shellless_child_lane_manual_follow_only"
            rec.noAutonomy = true
            rec.noCombat = true
            rec.noAnimationOwnership = true
            rec.noWolfCompanionRegistration = true
            rec.noSpouseRegistration = true
            rec.noMorphing = true
        
            return rec
        end
        
        function P.AdoptWrappedBaby(playerNum, forcedName)
            local player = getPlayerSafe(playerNum or 0)
            local find, found = P.FindWrappedBaby(playerNum or 0)
            local item = found and found[1] or nil
            if not item then
                local r = {
                    version = P.VERSION,
                    source = "adoptWrappedBaby",
                    ok = false,
                    why = "no_wrapped_baby_in_player_inventory",
                    foundCount = find and find.foundCount or "0",
                    note = "Place WolfBond.BabyWrapped in the current player's main inventory, then run WBCP35D2_ForceAgeWrappedBabyTo3()."
                }
                P.lastAction = r
                return r
            end
        
            local rec = buildRecordFromWrappedBaby(item, player, 3, forcedName)
            local ok, why, entry = writeRecordEverywhere(rec, item, player, "p35d2_force_adopt_wrapped_baby")
            local r = {
                version = P.VERSION,
                source = "adoptWrappedBaby",
                ok = ok == true,
                why = why,
                itemType = itemFullType(item),
                itemName = itemDisplayName(item),
                childId = rec.childId,
                childName = rec.name,
                ageYears = tostring(rec.ageYears),
                stage = tostring(rec.stage),
                profileWritten = ok == true,
                readyFlagWritten = ok == true,
                wrappedBabyIsValidLifecycleSource = true,
                forceAdoptedWrappedBaby = true,
                playerName = actorName(player, "player")
            }
            P.lastItem = item
            P.lastRecord = rec
            P.lastChildId = rec.childId
            P.lastAction = r
            log("adopt wrapped baby ok=" .. boolText(r.ok)
                .. " childId=" .. tostring(r.childId)
                .. " name=" .. tostring(r.childName)
                .. " type=" .. tostring(r.itemType))
            return r, entry
        end
        
        function P.ForceCreateAge3Child(forcedName, playerNum)
            local player = getPlayerSafe(playerNum or 0)
            local fakeItem = {
                _wolfbondFakeWrappedBaby = true,
                getModData = function(self)
                    self._md = self._md or {}
                    return self._md
                end,
                getFullType = function() return "WolfBond.BabyWrapped.synthetic" end,
                getDisplayName = function() return "Synthetic Wrapped Baby" end,
            }
            local rec = buildRecordFromWrappedBaby(fakeItem, player, 3, forcedName or "Baby")
            local ok, why, entry = writeRecordEverywhere(rec, fakeItem, player, "p35d2_force_create_age3_child_no_item")
            local r = {
                version = P.VERSION,
                source = "forceCreateAge3Child",
                ok = ok == true,
                why = why,
                childId = rec.childId,
                childName = rec.name,
                ageYears = tostring(rec.ageYears),
                stage = tostring(rec.stage),
                synthetic = true,
                note = "Use only if the real wrapped baby item cannot be found."
            }
            P.lastRecord = rec
            P.lastChildId = rec.childId
            P.lastAction = r
            log("force create age3 child ok=" .. boolText(r.ok) .. " childId=" .. tostring(r.childId))
            return r, entry
        end
        
        function P.ForceAgeWrappedBabyTo3(forcedName, playerNum)
            local adopt, entry = P.AdoptWrappedBaby(playerNum or 0, forcedName)
            if adopt.ok ~= true then
                P.lastAction = adopt
                return adopt
            end
        
            local D1 = WolfBondChildhood and WolfBondChildhood.P35D1NewbornChildLaneBridge or nil
            if D1 and type(D1.Install) == "function" then safe("P35D1.Install", function() return D1.Install() end, nil) end
            if D1 and type(D1.PatchP35D) == "function" then safe("P35D1.PatchP35D", function() return D1.PatchP35D() end, nil) end
            if D1 and type(D1.RetireShells) == "function" then safe("P35D1.RetireShells", function() return D1.RetireShells() end, nil) end
        
            local actor, actorWhy = nil, "p35d1_create_lane_actor_missing"
            if D1 and type(D1.CreateLaneActorFromEntry) == "function" then
                actor, actorWhy = safe("P35D1.CreateLaneActorFromEntry", function()
                    return D1.CreateLaneActorFromEntry(entry, 3, "p35d2_force_adopt_wrapped_baby")
                end, nil)
            end
        
            if actor and D1 and type(D1.ResolveChildLane) == "function" then
                safe("P35D1.ResolveChildLane", function() return D1.ResolveChildLane(adopt.childId or "auto") end, nil)
            end
        
            local r = {
                version = P.VERSION,
                source = "forceAgeWrappedBabyTo3",
                ok = actor ~= nil,
                why = actor and "wrapped_baby_forced_age3_and_child_lane_actor_registered" or tostring(actorWhy),
                childId = tostring(adopt.childId or "nil"),
                childName = tostring(adopt.childName or "nil"),
                ageYears = "3",
                stage = tostring(adopt.stage or "toddler"),
                profileWritten = adopt.profileWritten == true,
                readyFlagWritten = adopt.readyFlagWritten == true,
                laneActorCreated = actor ~= nil,
                actorName = actor and actorName(actor, "child") or "nil",
                actorSource = actor and "p35d2_force_adopt_child_isoplayer_lane" or "nil",
                noShellFallback = true,
                presentationShellRetiredForPathing = true,
                childIsoPlayerLaneRequired = true,
                verdict = actor and "force_adopted_wrapped_baby_age3_child_lane_ready"
                    or "force_adopted_profile_written_but_child_lane_actor_missing"
            }
            P.lastActor = actor
            P.lastAction = r
            log("force age wrapped baby to 3 ok=" .. boolText(r.ok)
                .. " actor=" .. tostring(r.actorName)
                .. " verdict=" .. tostring(r.verdict))
            return r
        end
        
        function P.ResolveChildLane(query)
            local D1 = WolfBondChildhood and WolfBondChildhood.P35D1NewbornChildLaneBridge or nil
            if D1 and type(D1.ResolveChildLane) == "function" then
                return D1.ResolveChildLane(query or P.lastChildId or "auto")
            end
            return {
                version = P.VERSION,
                source = "resolveChildLane",
                ok = false,
                why = "p35d1_resolve_missing",
                actorResolved = false
            }
        end
        
        function P.StartWalkingFollow(playerNum, selectedItem)
            local D1 = WolfBondChildhood and WolfBondChildhood.P35D1NewbornChildLaneBridge or nil
            if D1 and type(D1.StartWalkingFollow) == "function" then
                return D1.StartWalkingFollow(playerNum or 0, selectedItem)
            end
            if WBCP35D1_StartWalkingFollow then return WBCP35D1_StartWalkingFollow(playerNum or 0, selectedItem) end
            return { ok = false, why = "p35d1_start_follow_missing" }
        end
        
        local function reportLines(r)
            r = r or P.lastAction or {}
            local lines = {}
            local function add(k, v) lines[#lines + 1] = "[WolfBondChildP35D2] " .. tostring(k) .. "=" .. tostring(v) end
            lines[#lines + 1] = "[WolfBondChildP35D2] ===== p35d2 force adopt wrapped baby age3 bridge ====="
            add("version", P.VERSION)
            add("source", r.source or "status")
            add("ok", boolText(r.ok == true))
            add("why", r.why or "status")
            add("forceAdoptAllowed", "true")
            add("wrappedBabyItemType", r.itemType or "WolfBond.BabyWrapped")
            add("childId", r.childId or tostring(P.lastChildId or "nil"))
            add("childName", r.childName or (P.lastRecord and tostring(P.lastRecord.name) or "nil"))
            add("ageYears", r.ageYears or (P.lastRecord and tostring(P.lastRecord.ageYears) or "nil"))
            add("stage", r.stage or (P.lastRecord and tostring(P.lastRecord.stage) or "nil"))
            add("profileWritten", boolText(r.profileWritten == true or P.lastRecord ~= nil))
            add("readyFlagWritten", boolText(r.readyFlagWritten == true or P.lastRecord ~= nil))
            add("laneActorCreated", boolText(r.laneActorCreated == true or P.lastActor ~= nil))
            add("actorName", r.actorName or (P.lastActor and actorName(P.lastActor, "child") or "nil"))
            add("actorSource", r.actorSource or (P.lastActor and "p35d2_force_adopt_child_isoplayer_lane" or "nil"))
            add("noShellFallback", "true")
            add("presentationShellRetiredForPathing", "true")
            add("childIsoPlayerLaneRequired", "true")
            add("noAutonomy", "true")
            add("noCarePathing", "true")
            add("noCombat", "true")
            add("noAnimationOwnership", "true")
            add("noWolfCompanionRegistration", "true")
            add("noSpouseRegistration", "true")
            add("noMorphing", "true")
            add("verdict", r.verdict or ((P.lastActor ~= nil) and "force_adopted_wrapped_baby_age3_child_lane_ready" or "force_adopt_wrapped_baby_needed"))
            lines[#lines + 1] = "[WolfBondChildP35D2] ======================================================="
            return lines
        end
        
        function P.Status()
            local resolve = P.ResolveChildLane(P.lastChildId or "auto")
            local r = {
                version = P.VERSION,
                source = "status",
                ok = (resolve and resolve.ok == true) or P.lastActor ~= nil,
                why = resolve and resolve.why or "status",
                childId = resolve and resolve.childId or tostring(P.lastChildId or "nil"),
                actorName = resolve and resolve.actorName or (P.lastActor and actorName(P.lastActor, "child") or "nil"),
                actorSource = resolve and resolve.actorSource or "nil",
                laneActorCreated = (resolve and resolve.actorResolved == true) or P.lastActor ~= nil,
                verdict = ((resolve and resolve.actorResolved == true) or P.lastActor ~= nil)
                    and "force_adopted_wrapped_baby_age3_child_lane_ready"
                    or "force_adopt_wrapped_baby_needed"
            }
            P.lastReport = r
            for _, line in ipairs(reportLines(r)) do print(line) end
            return r
        end
        
        function P.SaveReport()
            local r = P.lastReport or P.Status()
            local lines = reportLines(r)
            if getModStorage then
                local w = safe("HF95 report writer", function() return (require "WolfBond/TDDUP_RC4Storage").openReportWriter(P.FILE_NAME) end, nil)
                if w then
                    for _, line in ipairs(lines) do safe("writer.write", function() w:write(tostring(line) .. "\n") end, nil) end
                    safe("writer.close", function() w:close() end, nil)
                    log("saved report file=" .. P.FILE_NAME)
                end
            end
            for _, line in ipairs(lines) do print(line) end
            return r
        end
        
        function P.OneTouch(forcedName)
            local r = P.ForceAgeWrappedBabyTo3(forcedName or "Baby", 0)
            for _, line in ipairs(reportLines(r)) do print(line) end
            return r
        end
        
        log("loaded " .. P.VERSION .. " forceAdoptWrappedBaby=true shellFallback=false noMorphing=true")
        
        function WBCP35D2_FindWrappedBaby() return P.FindWrappedBaby(0) end
        function WBCP35D2_AdoptWrappedBaby(name) return P.AdoptWrappedBaby(0, name) end
        function WBCP35D2_ForceAgeWrappedBabyTo3(name) return P.ForceAgeWrappedBabyTo3(name or "Baby", 0) end
        function WBCP35D2_ForceCreateAge3Child(name) return P.ForceCreateAge3Child(name or "Baby", 0) end
        function WBCP35D2_ResolveChildLane(query) return P.ResolveChildLane(query or P.lastChildId or "auto") end
        function WBCP35D2_StartWalkingFollow(playerNum, selectedItem) return P.StartWalkingFollow(playerNum or 0, selectedItem) end
        function WBCP35D2_Status() return P.Status() end
        function WBCP35D2_SaveReport() return P.SaveReport() end
        function WBCP35D2_OneTouch(name) return P.OneTouch(name or "Baby") end
        
        -- Upgrade current aliases to p35d2.
        function WBCP_CurrentOneTouch() return P.OneTouch("Baby") end
        function WBCP_CurrentStatus() return P.Status() end
        function WBCP_CurrentSaveReport() return P.SaveReport() end
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 037: ZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZ_WBC_P35D2_ForceAdoptWrappedBabyAge3LaneBridge.lua =====
-- ===== BEGIN ABSORBED SOURCE 042: ZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZ_WBC_P35J_PartyStyleChildCreatorAdoptionProbe.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- WolfBond / Till Death Do Us Part
        -- p35j Party-style Child Creator Adoption Probe
        -- WolfForge v1_10d18p35j
        --
        -- Built after p35h/p35i evidence:
        --   * SurvivorFactory/IsoPlayer normal probe still landed on onlineId=1 and conflicted.
        --   * Pre-world manual onlineID assignment targeted a free ID but still landed on onlineId=1.
        --   * PartySystem's proven multi-follower route uses the real character-creation UI:
        --       CharacterCreationMain/Profession -> MainScreen.instance.desc -> IsoPlayer.new(...)
        --
        -- p35j copies that creation discipline, but DOES NOT register the created actor as
        -- WolfCompanion, spouse, combat party member, or adult follower. It immediately applies
        -- child locks and audits the resulting visual/player lane.
        --
        -- Hard safety:
        --   no morphing, no direct ModelManager, no AnimalVisual, no onlineID mutation,
        --   no combat, no animation ownership, no spouse/WolfCompanion registration.
        
        -- p35i was a retired pre-world probe. p35j can run without it and records nil
        -- availability in its report, so skip the missing-file require.
        
        pcall(require, "OptionScreens/CharacterCreationMain")
        pcall(require, "OptionScreens/CharacterCreationProfession")
        
        WolfBondChildhood = WolfBondChildhood or {}
        WolfBondChildhood.P35JPartyStyleChildCreatorAdoptionProbe = WolfBondChildhood.P35JPartyStyleChildCreatorAdoptionProbe or {}
        local P = WolfBondChildhood.P35JPartyStyleChildCreatorAdoptionProbe
        
        local D2 = WolfBondChildhood.P35D2ForceAdoptWrappedBaby
        local F1 = WolfBondChildhood.P35F1EmergencyRollback
        local I  = WolfBondChildhood.P35IPreWorldUniqueIDProbe
        
        P.VERSION = "v1_10d18p35j-hf67f-child-creator-locked-appearance"
        P.FILE_NAME = "WolfBond_p35j_party_style_child_creator_report.txt"
        P.lastActor = P.lastActor or nil
        P.lastChildId = P.lastChildId or nil
        P.lastReport = P.lastReport or nil
        P.pendingName = P.pendingName or "Baby"
        P.pendingHair = P.pendingHair or "Messy"
        P.pendingGender = P.pendingGender or "baby"
        P.creationOpen = false
        
        local function log(s) print("[WolfBondChildP35J] " .. tostring(s)) end
        
        local function safe(label, fn, fallback)
            local ok,a,b,c,d = pcall(fn)
            if ok then
                if a == nil then return fallback,b,c,d end
                return a,b,c,d
            end
            log("safe failed label=" .. tostring(label) .. " err=" .. tostring(a))
            return fallback
        end
        
        local function trim(v)
            v = tostring(v or "")
            return v:match("^%s*(.-)%s*$") or v
        end
        
        local function lower(v) return string.lower(tostring(v or "")) end
        
        local function has(o,k)
            if o == nil then return false end
            local t = type(o)
            if t == "nil" or t == "boolean" or t == "number" or t == "string" or t == "function" then return false end
            local ok,v = pcall(function() return o[k] end)
            return ok and v ~= nil
        end
        
        local function isActor(o)
            if o == nil then return false end
            local t = type(o)
            if t == "table" or t == "nil" or t == "boolean" or t == "number" or t == "string" or t == "function" then return false end
            return has(o,"getModData") and (has(o,"getX") or has(o,"getY") or has(o,"getSquare") or has(o,"getCurrentSquare") or has(o,"pathToCharacter"))
        end
        
        local function md(o)
            if isActor(o) and has(o,"getModData") then
                return safe("getModData", function() return o:getModData() end, {})
            end
            return {}
        end
        
        local function oid(o)
            if isActor(o) and has(o,"getOnlineID") then
                local v = safe("getOnlineID", function() return o:getOnlineID() end, nil)
                if v ~= nil then return tostring(v) end
            end
            if o then
                local ok,v = pcall(function() return o.onlineId end)
                if ok and v ~= nil then return tostring(v) end
            end
            return "nil"
        end
        
        local function pname(o, fb)
            fb = fb or "actor"
            if not isActor(o) then return fb end
            local v = nil
            if has(o,"getDisplayName") then v = safe("getDisplayName", function() return o:getDisplayName() end, nil) end
            if v and tostring(v) ~= "" then return tostring(v) end
            if has(o,"getUsername") then v = safe("getUsername", function() return o:getUsername() end, nil) end
            if v and tostring(v) ~= "" then return tostring(v) end
            local m = md(o)
            v = m.WolfBondChildName or m.WolfBondP35JName or m.WolfBondChildID
            if v and tostring(v) ~= "" then return tostring(v) end
            return fb
        end
        
        local function ppos(o)
            if not isActor(o) then return "nil" end
            local x = has(o,"getX") and safe("getX", function() return o:getX() end, nil) or nil
            local y = has(o,"getY") and safe("getY", function() return o:getY() end, nil) or nil
            local z = has(o,"getZ") and safe("getZ", function() return o:getZ() end, 0) or 0
            if not x or not y then return "nil" end
            return tostring(x)..","..tostring(y)..","..tostring(z)
        end
        
        local function getP(i)
            i = tonumber(i or 0) or 0
            if getSpecificPlayer then
                local p = safe("getSpecificPlayer("..tostring(i)..")", function() return getSpecificPlayer(i) end, nil)
                if p then return p end
            end
            if i == 0 and getPlayer then return safe("getPlayer", function() return getPlayer() end, nil) end
            return nil
        end
        
        local function cell()
            local w = getWorld and safe("getWorld", function() return getWorld() end, nil) or nil
            if w and has(w,"getCell") then
                local c = safe("world:getCell", function() return w:getCell() end, nil)
                if c then return c end
            end
            if getCell then return safe("getCell", function() return getCell() end, nil) end
            return nil
        end
        
        local function saveDir()
            if Core and Core.getMyDocumentFolder and getWorld and getFileSeparator then
                local ok,dir = pcall(function()
                    return Core.getMyDocumentFolder() .. getFileSeparator() .. "Saves" .. getFileSeparator() ..
                        tostring(getWorld():getGameMode()) .. getFileSeparator() .. getWorld():getWorld() .. getFileSeparator()
                end)
                if ok and dir then return dir end
            end
            return nil
        end
        
        local function normHair(h)
            h = trim(h or "Messy")
            local l = lower(h)
            if l == "ponytail" or l == "pony tail" or l == "pony_tail" then return "PonyTail" end
            if l == "longcurly" or l == "long curly" or l == "long_curly" then return "Longcurly" end
            local f = string.upper(string.sub(h,1,1)) .. string.sub(h,2)
            local ok = { Short=true, Messy=true, Bob=true, Long=true, Longcurly=true, PonyTail=true, Ponytail=true, Bald=true }
            if ok[f] then return f end
            if ok[h] then return h end
            return "Messy"
        end
        local CHILD_HAIR = {
            Short=true, Messy=true, Bob=true, Long=true,
            Longcurly=true, PonyTail=true, Ponytail=true, Bald=true,
        }

        local function pendingFemale()
            local g = lower(P.pendingGender or "baby")
            if g == "girl" or g == "female" or g == "f" then return true end
            if g == "boy" or g == "male" or g == "m" then return false end
            return nil
        end

        local function applyPendingSexToDesc(desc)
            if not desc then return false end
            local female = pendingFemale()
            if female == nil then return false end
            if has(desc, "setFemale") then
                safe("childDesc:setFemale", function() desc:setFemale(female) end, nil)
            end
            return true
        end

        local function hideCreatorControl(control)
            if not control then return end
            if has(control, "setEnabled") then safe("creatorControl:setEnabled(false)", function() control:setEnabled(false) end, nil) end
            if has(control, "setVisible") then safe("creatorControl:setVisible(false)", function() control:setVisible(false) end, nil) end
        end

        local function comboOptionData(opt)
            if type(opt) ~= "table" then return nil end
            return opt.data or opt.value or opt.id
        end

        local function comboOptionText(opt)
            if type(opt) ~= "table" then return tostring(opt or "") end
            return tostring(opt.text or opt.name or opt.label or opt.data or "")
        end

        local function filterChildHairCombo(ui)
            local combo = ui and ui.hairTypeCombo or nil
            if not combo or type(combo.options) ~= "table" or not has(combo, "clear") or not has(combo, "addOptionWithData") then
                return false
            end
            local keep = {}
            for _, opt in ipairs(combo.options) do
                local data = comboOptionData(opt)
                local raw = lower(tostring(data or "")):gsub("[%s_%-]", "")
                local allowed = raw == "short" or raw == "messy" or raw == "bob"
                    or raw == "long" or raw == "longcurly" or raw == "ponytail"
                    or raw == "bald"
                if data and allowed then
                    keep[#keep + 1] = { text=comboOptionText(opt), data=data }
                end
            end
            if #keep == 0 then return false end
            safe("childHairCombo:clear", function() combo:clear() end, nil)
            for _, opt in ipairs(keep) do
                safe("childHairCombo:add", function() combo:addOptionWithData(opt.text, opt.data) end, nil)
            end
            local wanted = normHair(P.pendingHair or "Messy")
            if has(combo, "selectData") then
                safe("childHairCombo:selectData", function() combo:selectData(wanted) end, nil)
            else
                for i, opt in ipairs(keep) do
                    if normHair(opt.data) == wanted then combo.selected = i; break end
                end
            end
            return true
        end

        local function applyChildCreatorPolicy(ui)
            if not ui then return false end
            local desc = MainScreen and MainScreen.instance and MainScreen.instance.desc or nil
            applyPendingSexToDesc(desc)

            local female = pendingFemale()
            if ui.genderCombo and female ~= nil then
                ui.genderCombo.selected = female and 1 or 2
                if type(ui.onGenderSelected) == "function" then
                    pcall(function() ui:onGenderSelected(ui.genderCombo) end)
                end
            end
            hideCreatorControl(ui.genderCombo)
            hideCreatorControl(ui.genderLabel)

            hideCreatorControl(ui.beardTypeCombo)
            hideCreatorControl(ui.beardStubbleTickBox)
            hideCreatorControl(ui.hairStubbleTickBox)
            hideCreatorControl(ui.chestHairTickBox)
            hideCreatorControl(ui.beardLabel)
            hideCreatorControl(ui.beardLbl)
            hideCreatorControl(ui.chestHairLabel)
            hideCreatorControl(ui.chestHairLbl)
            hideCreatorControl(ui.randomButton)
            hideCreatorControl(ui.random)

            filterChildHairCombo(ui)

            applyPendingSexToDesc(desc)
            local hv = desc and has(desc,"getHumanVisual") and safe("childPolicy:getHumanVisual", function() return desc:getHumanVisual() end, nil) or nil
            if hv then
                if has(hv,"setHairModel") then safe("childPolicy:setHairModel", function() hv:setHairModel(normHair(P.pendingHair or "Messy")) end, nil) end
                if has(hv,"setBeardModel") then
                    safe("childPolicy:beardEmpty", function() hv:setBeardModel("") end, nil)
                end
                if has(hv,"setBodyHairIndex") then safe("childPolicy:bodyHairZero", function() hv:setBodyHairIndex(0) end, nil) end
            end
            return true
        end


        
        local function splitName(n)
            n = trim(n or "Baby")
            if n == "" then n = "Baby" end
            local a,b = n:match("^(%S+)%s*(.-)$")
            if not a or a == "" then return "Baby","WolfBond" end
            b = trim(b or "")
            if b == "" then b = "WolfBond" end
            return a,b
        end
        
        local function applyGroom(actor, hair)
            hair = normHair(hair)
            local calls = {}
            local hv = isActor(actor) and has(actor,"getHumanVisual") and safe("actor:getHumanVisual", function() return actor:getHumanVisual() end, nil) or nil
            if hv then
                if has(hv,"setHairModel") then calls[#calls+1] = "actorHV:setHairModel"; safe("actorHV:setHairModel", function() hv:setHairModel(hair) end, nil) end
                if has(hv,"setBeardModel") then
                    calls[#calls+1] = "actorHV:setBeardModel(empty)"
                    safe("actorHV:setBeardModelEmpty", function() hv:setBeardModel("") end, nil)
                end
                if has(hv,"setBodyHairIndex") then
                    calls[#calls+1] = "actorHV:setBodyHairIndex(0)"
                    safe("actorHV:setBodyHairIndex", function() hv:setBodyHairIndex(0) end, nil)
                end
            end
            local d = isActor(actor) and has(actor,"getDescriptor") and safe("actor:getDescriptor", function() return actor:getDescriptor() end, nil) or nil
            local dhv = d and has(d,"getHumanVisual") and safe("desc:getHumanVisual", function() return d:getHumanVisual() end, nil) or nil
            if dhv then
                if has(dhv,"setHairModel") then calls[#calls+1] = "descHV:setHairModel"; safe("descHV:setHairModel", function() dhv:setHairModel(hair) end, nil) end
                if has(dhv,"setBeardModel") then
                    calls[#calls+1] = "descHV:setBeardModel(empty)"
                    safe("descHV:setBeardModelEmpty", function() dhv:setBeardModel("") end, nil)
                end
                if has(dhv,"setBodyHairIndex") then
                    calls[#calls+1] = "descHV:setBodyHairIndex(0)"
                    safe("descHV:setBodyHairIndex", function() dhv:setBodyHairIndex(0) end, nil)
                end
            end
            if isActor(actor) and has(actor,"resetModelNextFrame") then safe("resetModelNextFrame", function() actor:resetModelNextFrame() end, nil) end
            if isActor(actor) and has(actor,"resetModel") then safe("resetModel", function() actor:resetModel() end, nil) end
            return #calls > 0, table.concat(calls,",")
        end
        
        local function add(rows, actor, src)
            if not isActor(actor) then return end
            local key = tostring(actor)
            if rows._seen[key] then return end
            rows._seen[key] = true
            local m = md(actor)
            rows[#rows+1] = {
                actor = actor,
                source = tostring(src),
                name = pname(actor, "actor"),
                onlineId = oid(actor),
                pos = ppos(actor),
                child = (m.WolfBondChildIsoPlayerLane == true or m.WolfBondChildLane == true or m.WolfBondChildActor == true),
                probe = (actor == P.lastActor or m.WolfBondP35JPartyStyleChild == true),
                active = false,
                playerSlot = "nil",
                humanVisual = has(actor,"getHumanVisual"),
                descriptor = has(actor,"getDescriptor"),
                animalAccessor = has(actor,"getAnimalVisual"),
                npc = has(actor,"isNPC") and tostring(safe("isNPC", function() return actor:isNPC() end, "nil")) or "unknown",
                blockMovement = has(actor,"isBlockMovement") and tostring(safe("isBlockMovement", function() return actor:isBlockMovement() end, "nil")) or "unknown",
                username = has(actor,"getUsername") and tostring(safe("getUsername", function() return actor:getUsername() end, "")) or "",
                remote = (function() local ok,v=pcall(function() return actor.remote end); if ok and v~=nil then return tostring(v) end; return "nil" end)(),
                playerIndex = (function() local ok,v=pcall(function() return actor.playerIndex end); if ok and v~=nil then return tostring(v) end; return "nil" end)(),
                serverPlayerIndex = (function() local ok,v=pcall(function() return actor.serverPlayerIndex end); if ok and v~=nil then return tostring(v) end; return "nil" end)()
            }
        end
        
        local function collect()
            local rows = { _seen = {} }
            for i=0,3 do
                local a = getSpecificPlayer and safe("getSpecificPlayer"..i, function() return getSpecificPlayer(i) end, nil) or nil
                if a then add(rows, a, "getSpecificPlayer."..tostring(i)) end
            end
            local p = getP(0)
            if p then add(rows, p, "getPlayer") end
            if P.lastActor then add(rows, P.lastActor, "P35J.lastActor") end
            if D2 and isActor(D2.lastActor) then add(rows, D2.lastActor, "P35D2.lastActor") end
            if I and isActor(I.probeActor) then add(rows, I.probeActor, "P35I.probeActor") end
        
            local L = WolfBondChildhood and WolfBondChildhood.ChildActorLane or nil
            if type(L) == "table" and type(L.activeChildren) == "table" then
                for k,e in pairs(L.activeChildren) do
                    if isActor(e) then add(rows,e,"ChildActorLane."..tostring(k)) end
                    if type(e) == "table" and isActor(e.actor) then add(rows,e.actor,"ChildActorLane.entry."..tostring(k)) end
                end
            end
            if WolfBondChildhood and type(WolfBondChildhood.activeChildren) == "table" then
                for k,e in pairs(WolfBondChildhood.activeChildren) do add(rows,e,"WolfBondChildhood.activeChildren."..tostring(k)) end
            end
            if WolfBondChildhood and type(WolfBondChildhood.childActors) == "table" then
                for k,e in pairs(WolfBondChildhood.childActors) do add(rows,e,"WolfBondChildhood.childActors."..tostring(k)) end
            end
        
            local active = getP(0)
            for _,r in ipairs(rows) do
                if r.actor == active then r.active = true end
                for i=0,3 do
                    local sp = getSpecificPlayer and safe("slot"..i, function() return getSpecificPlayer(i) end, nil) or nil
                    if r.actor == sp then r.playerSlot = tostring(i) end
                end
            end
            rows._seen = nil
            return rows
        end
        
        local function stats(rows, actor)
            local counts = {}
            for _,r in ipairs(rows) do
                if r.onlineId and r.onlineId ~= "nil" then counts[r.onlineId] = (counts[r.onlineId] or 0) + 1 end
            end
            local id = actor and oid(actor) or "nil"
            local conflicts = (id ~= "nil" and counts[id] or 0) - 1
            if conflicts < 0 then conflicts = 0 end
            local active = getP(0)
            local aid = active and oid(active) or "nil"
            return id, conflicts, aid, counts
        end
        
        local function auditRowsText(rows)
            local t = {}
            for i,r in ipairs(rows) do
                t[#t+1] = tostring(i)..":src="..r.source..
                    "|name="..r.name..
                    "|onlineId="..r.onlineId..
                    "|slot="..r.playerSlot..
                    "|active="..tostring(r.active)..
                    "|child="..tostring(r.child)..
                    "|probe="..tostring(r.probe)..
                    "|humanVisual="..tostring(r.humanVisual)..
                    "|animalAccessor="..tostring(r.animalAccessor)..
                    "|npc="..tostring(r.npc)..
                    "|blockMovement="..tostring(r.blockMovement)..
                    "|username="..tostring(r.username)..
                    "|playerIndex="..tostring(r.playerIndex)..
                    "|serverPlayerIndex="..tostring(r.serverPlayerIndex)..
                    "|remote="..tostring(r.remote)..
                    "|pos="..r.pos
            end
            return table.concat(t, " || ")
        end
        
        local function makeChildId(actor, name)
            local base = "wolfbond_child_p35j_party_" .. tostring(math.floor(tonumber(string.match(tostring(actor), "0x(%x+)") or "0", 16) or ZombRand(100000)))
            local m = md(actor)
            if m.WolfBondChildID then return tostring(m.WolfBondChildID) end
            return base .. "_" .. tostring(math.floor(os.time and os.time() or ZombRand(999999)))
        end
        
        local function registerChildActor(actor, name, hair)
            if not isActor(actor) then return false, "actor_missing" end
            name = trim(name or "Baby"); if name == "" then name = "Baby" end
            hair = normHair(hair or "Messy")
            local childId = makeChildId(actor, name)
            local m = md(actor)
            m.WolfBondP35JPartyStyleChild = true
            m.WolfBondP35JCreationRoute = "party_style_character_creation_ui_main_screen_desc_isoplayer_new"
            m.WolfBondP35JName = name
            m.WolfBondP35JHair = hair
            m.WolfBondP35JGender = tostring(P.pendingGender or "baby")
            m.WolfBondChildGender = tostring(P.pendingGender or "baby")
        
            m.WolfBondChildActor = true
            m.WolfBondChildLane = true
            m.WolfBondChildIsoPlayerLane = true
            m.WolfBondChildActorPolicy = "p35j_party_style_creation_then_child_locks"
            m.WolfBondChildID = childId
            m.WolfBondChildId = childId
            m.childId = childId
            m.WolfBondChildName = name
            m.WolfBondFamilyRole = "child"
            m.familyRole = "child"
            m.WolfBondAgeYears = 3
            m.ageYears = 3
            m.WolfBondChildStage = "toddler"
            m.stage = "toddler"
        
            -- Hard locks: created as a human actor, then stripped from adult/NPC systems.
            m.WolfBondNoAdultContent = true
            m.WolfBondChildSafetyCensor = true
            m.WolfBondNoCombat = true
            m.WolfBondNoAnimationOwnership = true
            m.WolfBondNoTimedActions = true
            m.WolfBondNoAutonomy = true
            m.WolfBondNoNeedsDrivenMovement = true
            m.WolfBondNoCompanionRegistration = true
            m.WolfBondNoSpouseRegistration = true
            m.WolfCompanionIgnore = true
            m.MMZ_DontSpouseSwitch = true
            m.MMZ_DisableSpouseAutoApply = true
            m.WolfBondAllowMMZChildLaneApply = true
            m.WolfBondP28cAllowChildLaneApply = true
            m.WolfBondChildMorphEligible = true
            m.WolfBondP35JReadyForFutureMorphProbe = false -- flip only after evidence, not automatically
        
            if has(actor,"setNPC") then safe("setNPC(true)", function() actor:setNPC(true) end, nil) end
            if has(actor,"setBlockMovement") then safe("setBlockMovement(true)", function() actor:setBlockMovement(true) end, nil) end
            if has(actor,"NPCSetRunning") then safe("NPCSetRunning(false)", function() actor:NPCSetRunning(false) end, nil) end
            if has(actor,"setSceneCulled") then safe("setSceneCulled(false)", function() actor:setSceneCulled(false) end, nil) end
            if has(actor,"setDir") and IsoDirections then safe("setDir(SE)", function() actor:setDir(IsoDirections.SE) end, nil) end
            if has(actor,"setUsername") then safe("setUsername", function() actor:setUsername(name) end, nil) end
            if has(actor,"setDisplayName") then safe("setDisplayName", function() actor:setDisplayName(name) end, nil) end
        
            applyGroom(actor, hair)
        
            WolfBondChildhood.ChildActorLane = WolfBondChildhood.ChildActorLane or {}
            WolfBondChildhood.ChildActorLane.activeChildren = WolfBondChildhood.ChildActorLane.activeChildren or {}
            WolfBondChildhood.activeChildren = WolfBondChildhood.activeChildren or {}
            WolfBondChildhood.childActors = WolfBondChildhood.childActors or {}
        
            WolfBondChildhood.ChildActorLane.activeChildren[childId] = {
                actor = actor,
                source = "p35j_party_style_creation_then_child_locks",
                actorOnlineId = oid(actor),
                noShellFallback = true,
                childIsoPlayerLane = true,
                p35jPartyStyle = true,
            }
            WolfBondChildhood.activeChildren[childId] = actor
            WolfBondChildhood.childActors[childId] = actor
        
            if D2 then D2.lastActor = actor; D2.lastChildId = childId end
            P.lastActor = actor
            P.lastChildId = childId
        
            return true, childId
        end
        
        local function stripCreatorAdultItems(actor)
            -- This is intentionally minimal. Do not mutate family/player inventory systems.
            -- We remove nothing dangerous here; we only add the child outfit through existing
            -- outfit/grooming layers when available., nil) end
        end
        
        function P.AuditIDs(target)
            local rows = collect()
            local a = (tostring(target or "") == "child" and P.lastActor) or P.lastActor
            local id,conf,aid = stats(rows, a)
            local unique = (a ~= nil and id ~= "nil" and conf == 0)
            local r = {
                version = P.VERSION,
                source = "auditIDs",
                ok = true,
                target = tostring(target or "auto"),
                actorsScanned = #rows,
                activePlayerOnlineId = aid,
                childResolved = P.lastActor ~= nil,
                childName = P.lastActor and pname(P.lastActor, "child") or "nil",
                childOnlineId = id,
                childConflictCount = conf,
                childUniqueIdCandidate = unique,
                createdThroughPartyStyleUI = P.lastActor and (md(P.lastActor).WolfBondP35JPartyStyleChild == true) or false,
                noMorph = false,
                noDirectModelManager = true,
                noAnimalVisualCalls = true,
                noOnlineIdMutation = true,
                actorRows = auditRowsText(rows),
                verdict = unique and "party_style_child_creation_unique_id_candidate__hf67_render_morph_allowed" or "party_style_child_created_but_unique_id_not_verified__do_not_morph"
            }
            P.lastReport = r
            return r
        end
        
        function P.ApplyChildLocksToActor(actor, name, hair)
            local ok, childId = registerChildActor(actor, name or P.pendingName or "Baby", hair or P.pendingHair or "Messy")
            if ok then stripCreatorAdultItems(actor) end
            local audit = P.AuditIDs("child")
            local r = {
                version = P.VERSION,
                source = "applyChildLocksToActor",
                ok = ok,
                why = ok and "child_locks_applied_after_party_style_creation" or childId,
                actorName = actor and pname(actor, name or "Baby") or "nil",
                actorOnlineId = actor and oid(actor) or "nil",
                childId = ok and childId or "nil",
                childConflictCount = audit.childConflictCount,
                childUniqueIdCandidate = audit.childUniqueIdCandidate,
                noMorph = false,
                noDirectModelManager = true,
                noAnimalVisualCalls = true,
                noOnlineIdMutation = true,
                verdict = ok and (audit.childUniqueIdCandidate and "party_style_child_locked_unique_id_candidate__ready_for_hf67_render_morph" or "party_style_child_locked_but_unique_id_not_verified__pathing_grooming_only") or "party_style_child_lock_failed"
            }
            P.lastReport = r
            return r
        end
        
        -- ############################################################
        -- Actual PartySystem-style creator UI clone
        -- ############################################################
        
        WBCP35J_CharacterCreationMain = (CharacterCreationMain and CharacterCreationMain:derive("WBCP35J_CharacterCreationMain")) or nil
        if WBCP35J_CharacterCreationMain then
            function WBCP35J_CharacterCreationMain:onOptionMouseDown(button, x, y)
                if button and button.internal == "BACK" then
                    self:setVisible(false)
                    if WBCP35J_CharacterCreation and WBCP35J_CharacterCreation.instance and WBCP35J_CharacterCreation.instance.charCreationProfession then
                        WBCP35J_CharacterCreation.instance.charCreationProfession:setVisible(true, self.joyfocus)
                    elseif CharacterCreationProfession and CharacterCreationProfession.instance then
                        CharacterCreationProfession.instance:setVisible(true, self.joyfocus)
                    end
                    return
                end
                if button and button.internal == "NEXT" then
                    self:setVisible(false)
                    if WBCP35J_CharacterCreation and WBCP35J_CharacterCreation.instance then
                        WBCP35J_CharacterCreation.instance:accept()
                    end
                    return
                end
                if button and button.internal == "RANDOM" then
                    self:onRandomCharacter()
                    return
                end
                if button and button.internal == "PLAYDEMOVOICE" then
                    CharacterCreationMain.onOptionMouseDown(self, button, x, y)
                    return
                end
                CharacterCreationMain.onOptionMouseDown(self, button, x, y)
            end
            local _WBCP35J_randomCharacter = CharacterCreationMain.onRandomCharacter
            function WBCP35J_CharacterCreationMain:onRandomCharacter()
                if _WBCP35J_randomCharacter then
                    pcall(function() _WBCP35J_randomCharacter(self) end)
                end
                applyChildCreatorPolicy(self)
            end


            function WBCP35J_CharacterCreationMain:new(x, y, width, height)
                local o = CharacterCreationMain.new(self, x, y, width, height)
                o:setUIName("WBCP35J_CharacterCreationMain")
                return o
            end
        end
        
        WBCP35J_CharacterCreationProfession = (CharacterCreationProfession and CharacterCreationProfession:derive("WBCP35J_CharacterCreationProfession")) or nil
        if WBCP35J_CharacterCreationProfession then
            local _WBCP35J_profMouse = CharacterCreationProfession.onOptionMouseDown
            function WBCP35J_CharacterCreationProfession:onOptionMouseDown(button, x, y)
                if button and button.internal == "BACK" then
                    if WBCP35J_CharacterCreation and WBCP35J_CharacterCreation.instance then
                        WBCP35J_CharacterCreation.instance:cancel()
                    end
                    return
                end
                if button and button.internal == "NEXT" then
                    self:setVisible(false)
                    if WBCP35J_CharacterCreation and WBCP35J_CharacterCreation.instance and WBCP35J_CharacterCreation.instance.charCreationMain then
                        WBCP35J_CharacterCreation.instance.charCreationMain:setVisible(true, self.joyfocus)
                    end
                    return
                end
                if _WBCP35J_profMouse then _WBCP35J_profMouse(self, button, x, y) end
            end
            function WBCP35J_CharacterCreationProfession:new(x, y, width, height)
                local o = CharacterCreationProfession.new(self, x, y, width, height)
                o:setUIName("WBCP35J_CharacterCreationProfession")
                return o
            end
        end
        
        WBCP35J_CharacterCreation = (ISPanelJoypad and ISPanelJoypad:derive("WBCP35J_CharacterCreation")) or nil
        if WBCP35J_CharacterCreation then
            function WBCP35J_CharacterCreation:initPlayer()
                if not MainScreen then return end
                MainScreen.instance = MainScreen.instance or {}
                if not MainScreen.instance.desc then return end
                local first, last = splitName(P.pendingName or "Baby")
                -- Prefer the visible text boxes if user edited them; otherwise default to pending name.
                local f = first
                local s = last
                if self.charCreationMain and self.charCreationMain.forenameEntry and self.charCreationMain.forenameEntry.getText then
                    local v = safe("forenameEntry", function() return self.charCreationMain.forenameEntry:getText() end, nil)
                    if v and trim(v) ~= "" then f = trim(v) end
                end
                if self.charCreationMain and self.charCreationMain.surnameEntry and self.charCreationMain.surnameEntry.getText then
                    local v = safe("surnameEntry", function() return self.charCreationMain.surnameEntry:getText() end, nil)
                    if v and trim(v) ~= "" then s = trim(v) end
                end
                if has(MainScreen.instance.desc,"setForename") then safe("desc:setForename", function() MainScreen.instance.desc:setForename(f) end, nil) end
                if has(MainScreen.instance.desc,"setSurname") then safe("desc:setSurname", function() MainScreen.instance.desc:setSurname(s) end, nil) end
                if self.charCreationMain and self.charCreationMain.instance then
                    local c = self.charCreationMain.instance
                    if has(MainScreen.instance.desc,"setVoicePrefix") and has(c,"getVoicePrefix") then safe("voicePrefix", function() MainScreen.instance.desc:setVoicePrefix(c:getVoicePrefix()) end, nil) end
                    if has(MainScreen.instance.desc,"setVoiceType") and has(c,"getVoiceType") then safe("voiceType", function() MainScreen.instance.desc:setVoiceType(c:getVoiceType()) end, nil) end
                    if has(MainScreen.instance.desc,"setVoicePitch") and has(c,"getVoicePitch") then safe("voicePitch", function() MainScreen.instance.desc:setVoicePitch(c:getVoicePitch()) end, nil) end
                end
                applyPendingSexToDesc(MainScreen.instance.desc)

                local hv = has(MainScreen.instance.desc,"getHumanVisual") and safe("desc:getHumanVisual", function() return MainScreen.instance.desc:getHumanVisual() end, nil) or nil
                if hv then
                    if has(hv,"getHairModel") then
                        local selected = safe("creatorHV:getHairModel", function() return hv:getHairModel() end, nil)
                        if selected and tostring(selected) ~= "" then P.pendingHair = normHair(selected) end
                    end
                    if has(hv,"setHairModel") then safe("creatorHV:setHairModel", function() hv:setHairModel(normHair(P.pendingHair or "Messy")) end, nil) end
                    if has(hv,"setBeardModel") then safe("creatorHV:setBeardModelEmpty", function() hv:setBeardModel("") end, nil) end
                    if has(hv,"setBodyHairIndex") then safe("creatorHV:setBodyHairIndex", function() hv:setBodyHairIndex(0) end, nil) end
                end
            end
        
            function WBCP35J_CharacterCreation:accept1()
                local currentPlayer = getP(0)
                if not currentPlayer then return false end
                self.spawnX = math.floor(safe("player:getX", function() return currentPlayer:getX() end, 0) + 1)
                self.spawnY = math.floor(safe("player:getY", function() return currentPlayer:getY() end, 0))
                self.spawnZ = math.floor(safe("player:getZ", function() return currentPlayer:getZ() end, 0) or 0)
        
                if getWorld and MainScreen and MainScreen.instance and MainScreen.instance.desc then
                    safe("setLuaPlayerDesc", function() getWorld():setLuaPlayerDesc(MainScreen.instance.desc) end, nil)
                end
                -- Critical difference from PartySystem: child ignores adult profession/trait advantages.
                if getWorld and getWorld() and getWorld().getLuaTraits then
                    safe("clearLuaTraits", function() getWorld():getLuaTraits():clear() end, nil)
                end
                if MainScreen and MainScreen.instance then MainScreen.instance.avatar = nil end
                return true
            end
        
            function WBCP35J_CharacterCreation:accept()
                if not self:accept1() then
                    local r = { version=P.VERSION, source="creatorAccept", ok=false, why="accept1_failed", verdict="party_style_child_creator_accept_failed" }
                    P.lastReport = r
                    P.PrintReport(r)
                    return
                end
        
                self:initPlayer()
                self:removeFromUIManager()
                P.creationOpen = false
        
                if UIManager and UIManager.getSpeedControls and UIManager.getSpeedControls() and not IsoPlayer.allPlayersDead() then
                    safe("unpause", function()
                        setShowPausedMessage(true)
                        UIManager.getSpeedControls():SetCurrentGameSpeed(1)
                    end, nil)
                end
        
                WBCP35J_CharacterCreation.instance = nil
        
                local c = cell()
                if not c or not MainScreen or not MainScreen.instance or not MainScreen.instance.desc or not IsoPlayer or not IsoPlayer.new then
                    local r = { version=P.VERSION, source="creatorAccept", ok=false, why="creation_primitives_missing", verdict="party_style_child_creator_missing_primitives" }
                    P.lastReport = r
                    P.PrintReport(r)
                    return
                end
        
                local actor = safe("IsoPlayer.new_party_style", function() return IsoPlayer.new(c, MainScreen.instance.desc, self.spawnX, self.spawnY, self.spawnZ) end, nil)
                if not actor then
                    local r = { version=P.VERSION, source="creatorAccept", ok=false, why="IsoPlayer.new_returned_nil", verdict="party_style_child_actor_creation_failed" }
                    P.lastReport = r
                    P.PrintReport(r)
                    return
                end
        
                if has(actor,"setSceneCulled") then safe("setSceneCulled(false)", function() actor:setSceneCulled(false) end, nil) end
                if has(actor,"setNPC") then safe("setNPC(true)", function() actor:setNPC(true) end, nil) end
                if has(actor,"setBlockMovement") then safe("setBlockMovement(true)", function() actor:setBlockMovement(true) end, nil) end
                if has(actor,"setDir") and IsoDirections then safe("setDir(SE)", function() actor:setDir(IsoDirections.SE) end, nil) end
                -- No adult traits are applied. This is intentional.
        
                local name = P.pendingName or "Baby"
                local hair = P.pendingHair or "Messy"
                local ok, childId = registerChildActor(actor, name, hair)
                stripCreatorAdultItems(actor)
        
                -- Save like PartySystem, but under WolfBond child probe name. This helps test whether
                -- the save/load visual path remains human-desc based without registering adult party logic.
                require "WolfCompanion/TDDUP_RC4ActorPersistence"
                if has(actor,"save") then
                    TDDUP_RC4ActorPersistence.save(actor, "wolfbond_child_p35j_" .. tostring(childId))
                end
        
                local audit = P.AuditIDs("child")
                local r = {
                    version = P.VERSION,
                    source = "creatorAccept",
                    ok = ok,
                    why = ok and "party_style_child_actor_created_and_locked" or tostring(childId),
                    actorName = pname(actor, name),
                    actorOnlineId = oid(actor),
                    childId = ok and childId or "nil",
                    childConflictCount = audit.childConflictCount,
                    childUniqueIdCandidate = audit.childUniqueIdCandidate,
                    createdThroughPartyStyleUI = true,
                    childLocksApplied = ok,
                    noMorph = false,
                    noDirectModelManager = true,
                    noAnimalVisualCalls = true,
                    noOnlineIdMutation = true,
                    verdict = ok and (audit.childUniqueIdCandidate and "party_style_child_creation_unique_id_candidate__hf67_render_morph_allowed" or "party_style_child_created_locked_pathing_grooming_only__unique_id_not_verified") or "party_style_child_creator_lock_failed"
                }
                P.lastReport = r
                P.PrintReport(r)
                P.QueueAudit(20)
            end
        
            function WBCP35J_CharacterCreation:cancel()
                self:removeFromUIManager()
                WBCP35J_CharacterCreation.instance = nil
                P.creationOpen = false
                if UIManager and UIManager.getSpeedControls and UIManager.getSpeedControls() and not IsoPlayer.allPlayersDead() then
                    safe("cancelUnpause", function()
                        setShowPausedMessage(true)
                        UIManager.getSpeedControls():SetCurrentGameSpeed(1)
                    end, nil)
                end
                local r = { version=P.VERSION, source="creatorCancel", ok=true, verdict="party_style_child_creator_cancelled" }
                P.lastReport = r
                P.PrintReport(r)
            end
        
            function WBCP35J_CharacterCreation:createChildren()
                local w,h = self:getWidth(), self:getHeight()
                local x,y = 0,0
        
                self.charCreationMain = WBCP35J_CharacterCreationMain:new(x, y, w, h)
                self.charCreationMain:initialise()
                self.charCreationMain:setAnchorRight(true)
                self.charCreationMain:setAnchorLeft(true)
                self.charCreationMain:setAnchorBottom(true)
                self.charCreationMain:setAnchorTop(true)
                self.charCreationMain.backgroundColor = {r=0, g=0, b=0, a=0.8}
                self.charCreationMain.borderColor = {r=1, g=1, b=1, a=0.5}
        
                self.charCreationProfession = WBCP35J_CharacterCreationProfession:new(x, y, w, h)
                self.charCreationProfession:initialise()
                self.charCreationProfession:setAnchorRight(true)
                self.charCreationProfession:setAnchorLeft(true)
                self.charCreationProfession:setAnchorBottom(true)
                self.charCreationProfession:setAnchorTop(true)
                self.charCreationProfession.backgroundColor = {r=0, g=0, b=0, a=0.8}
                self.charCreationProfession.borderColor = {r=1, g=1, b=1, a=0.5}
        
                self:addChild(self.charCreationMain)
                self:addChild(self.charCreationProfession)
        
                MainScreen.instance = MainScreen.instance or {}
                MainScreen.instance.desc = SurvivorFactory and SurvivorFactory.CreateSurvivor and SurvivorFactory.CreateSurvivor() or (SurvivorDesc and SurvivorDesc.new and SurvivorDesc.new() or nil)
                MainScreen.instance.avatar = nil
                MainScreen.instance.charCreationProfession = self.charCreationProfession
        
                local first,last = splitName(P.pendingName or "Baby")
                if MainScreen.instance.desc then
                    applyPendingSexToDesc(MainScreen.instance.desc)
                    if has(MainScreen.instance.desc,"setForename") then safe("desc:setForename", function() MainScreen.instance.desc:setForename(first) end, nil) end
                    if has(MainScreen.instance.desc,"setSurname") then safe("desc:setSurname", function() MainScreen.instance.desc:setSurname(last) end, nil) end
                    local hv = has(MainScreen.instance.desc,"getHumanVisual") and safe("desc:getHumanVisual", function() return MainScreen.instance.desc:getHumanVisual() end, nil) or nil
                    if hv then
                        if has(hv,"setHairModel") then safe("initialHair", function() hv:setHairModel(normHair(P.pendingHair or "Messy")) end, nil) end
                        if has(hv,"setBeardModel") then safe("initialBeard", function() hv:setBeardModel("") end, nil) end
                    end
                end
        
                self.charCreationMain:create()
                self.charCreationProfession:create()
                applyChildCreatorPolicy(self.charCreationMain)
        
                -- Try to pre-fill visible name entries if they exist.
                if self.charCreationMain.forenameEntry and self.charCreationMain.forenameEntry.setText then
                    safe("prefillForename", function() self.charCreationMain.forenameEntry:setText(first) end, nil)
                end
                if self.charCreationMain.surnameEntry and self.charCreationMain.surnameEntry.setText then
                    safe("prefillSurname", function() self.charCreationMain.surnameEntry:setText(last) end, nil)
                end
        
                self.charCreationMain:setVisible(false)
                self.charCreationProfession:setVisible(false)
            end
        
            function WBCP35J_CharacterCreation:new(joypadIndex, joypadData, playerIndex)
                local o = ISPanelJoypad:new(0, 0, getCore():getScreenWidth(), getCore():getScreenHeight())
                setmetatable(o, self)
                self.__index = self
                o.borderColor.a = 0
                o.joypadIndex = joypadIndex
                o.joypadData = joypadData
                o.playerIndex = playerIndex
                o:setUIName("WBCP35J_CharacterCreation")
                WBCP35J_CharacterCreation.instance = o
                return o
            end
        end
        
        function P.OpenChildCreator(name, hair)
            name = trim(name or P.pendingName or "Baby")
            if name == "" then name = "Baby" end
            hair = normHair(hair or P.pendingHair or "Messy")
            P.pendingName = name
            P.pendingHair = hair
            P.pendingGender = P.pendingGender or "baby"
        
            if F1 and type(F1.EmergencyCleanup) == "function" then safe("F1 cleanup", function() return F1.EmergencyCleanup("p35j_open_creator") end, nil) end
            if WBCP35J_CharacterCreation and WBCP35J_CharacterCreation.instance then
                local r = { version=P.VERSION, source="openChildCreator", ok=false, why="creator_already_open", verdict="party_style_child_creator_already_open" }
                P.lastReport = r
                return r
            end
        
            if not (WBCP35J_CharacterCreation and WBCP35J_CharacterCreationMain and WBCP35J_CharacterCreationProfession) then
                local r = {
                    version=P.VERSION, source="openChildCreator", ok=false,
                    why="character_creation_classes_missing",
                    hasCharacterCreationMain=tostring(CharacterCreationMain ~= nil),
                    hasCharacterCreationProfession=tostring(CharacterCreationProfession ~= nil),
                    verdict="party_style_child_creator_classes_missing"
                }
                P.lastReport = r
                return r
            end
        
            if UIManager and UIManager.getSpeedControls and UIManager.getSpeedControls() and not IsoPlayer.allPlayersDead() then
                safe("pauseForCreator", function()
                    setShowPausedMessage(false)
                    UIManager.getSpeedControls():SetCurrentGameSpeed(0)
                end, nil)
            end
        
            local w = WBCP35J_CharacterCreation:new(nil, nil, 0)
            w:initialise()
            w:addToUIManager()
            if w.setVisible then w:setVisible(true) end
            if w.charCreationProfession then w.charCreationProfession:setVisible(true) end
            if w.bringToTop then safe("bringCreatorToTop", function() w:bringToTop() end, nil) end
            P.creationOpen = true
        
            local r = {
                version=P.VERSION,
                source="openChildCreator",
                ok=true,
                pendingName=name,
                pendingHair=hair,
                pendingGender=P.pendingGender,
                createdThroughPartyStyleUI=false,
                noMorph=false,
                noDirectModelManager=true,
                noAnimalVisualCalls=true,
                noOnlineIdMutation=true,
                verdict="party_style_child_creator_opened__accept_ui_to_create_child"
            }
            P.lastReport = r
            return r
        end
        
        function P.QueueAudit(ticks)
            ticks = tonumber(ticks or 20) or 20
            if ticks < 1 then ticks = 1 end
            if ticks > 300 then ticks = 300 end
            if Events and Events.OnTick and P._tickFn then safe("removeOldTick", function() Events.OnTick.Remove(P._tickFn) end, nil) end
            P.pendingAudit = { ticksLeft = ticks }
            P._tickFn = function()
                if not P.pendingAudit then
                    if Events and Events.OnTick and P._tickFn then Events.OnTick.Remove(P._tickFn) end
                    return
                end
                P.pendingAudit.ticksLeft = (P.pendingAudit.ticksLeft or 1) - 1
                if P.pendingAudit.ticksLeft <= 0 then
                    P.pendingAudit = nil
                    if Events and Events.OnTick and P._tickFn then Events.OnTick.Remove(P._tickFn) end
                    local r = P.AuditIDs("child")
                    P.PrintReport(r)
                end
            end
            if Events and Events.OnTick then Events.OnTick.Add(P._tickFn) end
            local r = { version=P.VERSION, source="queueAudit", ok=true, ticksQueued=ticks, verdict="p35j_audit_queued_after_render" }
            P.lastReport = r
            return r
        end
        
        function P.Status()
            local r = P.AuditIDs("child")
            r.source = "status"
            P.lastReport = r
            return r
        end
        
        function P.CleanupChild()
            local a = P.lastActor
            local removed = false
            if isActor(a) then
                if has(a,"setInvisible") then safe("setInvisible", function() a:setInvisible(true) end, nil) end
                if has(a,"setBlockMovement") then safe("setBlockMovement", function() a:setBlockMovement(true) end, nil) end
                if has(a,"removeFromWorld") then safe("removeFromWorld", function() a:removeFromWorld() end, nil); removed = true end
                if has(a,"removeFromSquare") then safe("removeFromSquare", function() a:removeFromSquare() end, nil); removed = true end
            end
            P.lastActor = nil
            local r = { version=P.VERSION, source="cleanupChild", ok=true, removed=removed, verdict=removed and "p35j_child_probe_removed" or "p35j_no_child_probe_to_remove" }
            P.lastReport = r
            return r
        end
        
        function P.StartWalkingFollow()
            if D2 then
                if type(D2.StartWalkingFollow) == "function" then return D2.StartWalkingFollow(0, nil) end
            end
            if WBCP35D2_StartWalkingFollow then return WBCP35D2_StartWalkingFollow() end
            return { version=P.VERSION, source="startWalkingFollow", ok=false, why="p35d2_start_follow_missing", verdict="p35j_follow_start_failed_missing_p35d2" }
        end
        
        function P.PrintReport(r)
            r = r or P.lastReport or P.Status()
            log("===== p35j party-style child creator adoption probe =====")
            local order = {
                "version","source","ok","why","verdict",
                "pendingName","pendingHair","pendingGender","createdThroughPartyStyleUI",
                "actorName","actorOnlineId","childId","childResolved","childName","childOnlineId","childConflictCount","childUniqueIdCandidate",
                "childLocksApplied","actorsScanned","activePlayerOnlineId","target","hasCharacterCreationMain","hasCharacterCreationProfession",
                "ticksQueued","removed",
                "noMorph","noDirectModelManager","noAnimalVisualCalls","noOnlineIdMutation",
                "actorRows"
            }
            for _,k in ipairs(order) do
                if r[k] ~= nil then log(k .. "=" .. tostring(r[k])) end
            end
            log("=========================================================")
            return r
        end
        
        function P.SaveReport()
            local r = P.lastReport or P.Status()
            local w = (require "WolfBond/TDDUP_RC4Storage").openReportWriter(P.FILE_NAME)
            if w then
                w:write("WolfBond p35j party-style child creator adoption report\n")
                local order = {
                    "version","source","ok","why","verdict",
                    "pendingName","pendingHair","pendingGender","createdThroughPartyStyleUI",
                    "actorName","actorOnlineId","childId","childResolved","childName","childOnlineId","childConflictCount","childUniqueIdCandidate",
                    "childLocksApplied","actorsScanned","activePlayerOnlineId","target","hasCharacterCreationMain","hasCharacterCreationProfession",
                    "ticksQueued","removed",
                    "noMorph","noDirectModelManager","noAnimalVisualCalls","noOnlineIdMutation",
                    "actorRows"
                }
                for _,k in ipairs(order) do
                    if r[k] ~= nil then w:write(k .. "=" .. tostring(r[k]) .. "\n") end
                end
                w:close()
                log("saveReport ok=true file=" .. P.FILE_NAME)
                return true
            end
            log("saveReport ok=false")
            return false
        end
        
        _G.WBCP35J_OpenChildCreator = function(name,hair) local r=P.OpenChildCreator(name or "Baby", hair or "Messy"); P.PrintReport(r); return r end
        _G.WBCP35J_AuditIDs = function(target) local r=P.AuditIDs(target or "child"); P.PrintReport(r); return r end
        _G.WBCP35J_Status = function() local r=P.Status(); P.PrintReport(r); return r end
        _G.WBCP35J_SaveReport = function() return P.SaveReport() end
        _G.WBCP35J_CleanupChild = function() local r=P.CleanupChild(); P.PrintReport(r); return r end
        _G.WBCP35J_StartWalkingFollow = function() local r=P.StartWalkingFollow(); if type(r)=="table" then P.lastReport=r; P.PrintReport(r) end; return r end
        _G.WBCP35J_QueueAudit = function(ticks) local r=P.QueueAudit(ticks or 20); P.PrintReport(r); return r end
        
        -- Current aliases deliberately move to p35j.
        _G.WBCP35_CurrentStatus = _G.WBCP35J_Status
        _G.WBCP35_CurrentSaveReport = _G.WBCP35J_SaveReport
        
        log("loaded " .. P.VERSION .. " partyStyleCreator=true noMorph=false noDirectModelManager=true noAnimalVisualCalls=true noOnlineIdMutation=true")
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 042: ZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZ_WBC_P35J_PartyStyleChildCreatorAdoptionProbe.lua =====
-- ===== BEGIN ABSORBED SOURCE 044: ZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZ_WBC_P35L_PartyChildOnlyBirthdayBaseline.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- WolfBond / Till Death Do Us Part
        -- p35l Party-Child-Only Birthday Baseline
        -- WolfForge v1_10d18p35l
        --
        -- Built after p35j/p35k evidence:
        --   * Party-style creator child produced childConflictCount=0 and childUniqueIdCandidate=true.
        --   * D2 force-aged child actors can collide with Bob/spouse/party child and must not be used for morph testing.
        --   * Guarded MMZ growth is only allowed on a p35j-created party-style child after a zero-conflict audit.
        --
        -- Clean-new-game route:
        --   wrapped baby in inventory -> birthday source check -> party-style creator UI -> child locks -> guarded growth
        --
        -- Hard safety:
        --   no onlineID mutation
        --   no direct ModelManager scale
        --   no AnimalVisual calls
        --   no autonomous care
        --   no combat
        --   no animation ownership
        --   no spouse/WolfCompanion registration
pcall(require, "WolfBondChildhood/WBC_ChildMorph")
WolfBondChildhood = WolfBondChildhood or {}
        WolfBondChildhood.P35LPartyChildOnlyBirthdayBaseline = WolfBondChildhood.P35LPartyChildOnlyBirthdayBaseline or {}
        local P = WolfBondChildhood.P35LPartyChildOnlyBirthdayBaseline
        
        local J  = WolfBondChildhood.P35JPartyStyleChildCreatorAdoptionProbe
        local D2 = WolfBondChildhood.P35D2ForceAdoptWrappedBaby
        
        P.VERSION = "v1_10d18p35l-hf67f-party-child-birthday-morph-verified"
        P.FILE_NAME = "WolfBond_p35l_party_child_only_birthday_baseline_report.txt"
        P.lastReport = P.lastReport or nil
        P.pendingName = P.pendingName or "Baby"
        P.pendingHair = P.pendingHair or "Messy"
        P.pendingGender = P.pendingGender or "baby"
        P.strictPartyOnly = true
        P.blockD2ForceAgeForMorphLane = true
        P.originalD2ForceAge = P.originalD2ForceAge or (D2 and D2.ForceAgeWrappedBabyTo3)
        P.originalGlobalD2ForceAge = P.originalGlobalD2ForceAge or _G.WBCP35D2_ForceAgeWrappedBabyTo3
        
        local function log(s) print("[WolfBondChildP35L] " .. tostring(s)) end
        
        local function safe(label, fn, fallback)
            local ok,a,b,c,d = pcall(fn)
            if ok then
                if a == nil then return fallback,b,c,d end
                return a,b,c,d
            end
            log("safe failed label=" .. tostring(label) .. " err=" .. tostring(a))
            return fallback
        end
        
        local function trim(v)
            v = tostring(v or "")
            return v:match("^%s*(.-)%s*$") or v
        end
        
        local function bool(v)
            if v == true then return "true" end
            if v == false then return "false" end
            return tostring(v)
        end
        
        local function has(o,k)
            if o == nil then return false end
            local t = type(o)
            if t == "nil" or t == "boolean" or t == "number" or t == "string" or t == "function" then return false end
            local ok,v = pcall(function() return o[k] end)
            return ok and v ~= nil
        end
        
        local function isActor(o)
            if o == nil then return false end
            local t = type(o)
            if t == "table" or t == "nil" or t == "boolean" or t == "number" or t == "string" or t == "function" then return false end
            return has(o,"getModData") and (has(o,"getX") or has(o,"getY") or has(o,"getSquare") or has(o,"pathToCharacter"))
        end
        
        local function md(o)
            if isActor(o) and has(o,"getModData") then
                return safe("getModData", function() return o:getModData() end, {})
            end
            return {}
        end
        
        local function oid(o)
            if isActor(o) and has(o,"getOnlineID") then
                local v = safe("getOnlineID", function() return o:getOnlineID() end, nil)
                if v ~= nil then return tostring(v) end
            end
            if o then
                local ok,v = pcall(function() return o.onlineId end)
                if ok and v ~= nil then return tostring(v) end
            end
            return "nil"
        end
        
        local function actorName(o, fb)
            fb = fb or "actor"
            if not isActor(o) then return fb end
            local v = nil
            if has(o,"getDisplayName") then v = safe("getDisplayName", function() return o:getDisplayName() end, nil) end
            if v and tostring(v) ~= "" then return tostring(v) end
            if has(o,"getUsername") then v = safe("getUsername", function() return o:getUsername() end, nil) end
            if v and tostring(v) ~= "" then return tostring(v) end
            local m = md(o)
            return tostring(m.WolfBondP35JName or m.WolfBondChildName or fb)
        end
        
        local function isPartyChild(actor)
            local m = md(actor)
            return isActor(actor) and m.WolfBondP35JPartyStyleChild == true
        end
        
        local function d2LooksActive()
            if not D2 or not isActor(D2.lastActor) then return false end
            if J and isActor(J.lastActor) and D2.lastActor == J.lastActor then return false end
            return true
        end
        
        local function markNoGrowth(actor, reason)
            if not isActor(actor) then return false end
            local m = md(actor)
            m.WolfBondP35LQuarantinedFromGrowth = true
            m.WolfBondP35LQuarantineReason = tostring(reason or "not_party_style_child")
            m.WolfBondChildMorphEligible = false
            m.WolfBondP28cAllowChildLaneApply = false
            m.WolfBondChildMorphLegacyLaneDisabled = true
            m.WolfBondExplicitChildGrowthApply = false
            m.WolfBondP35JReadyForFutureMorphProbe = false
            return true
        end
        
        function P.BlockD2ForceAge()
            P.blockD2ForceAgeForMorphLane = true
            if D2 then D2.forceAdoptAllowed = false end
            local r = {
                version=P.VERSION, source="blockD2ForceAge", ok=true,
                strictPartyOnly=P.strictPartyOnly,
                d2ForceAgeBlocked=true,
                verdict="p35l_d2_force_age_blocked_for_party_child_morph_baseline"
            }
            P.lastReport = r
            return r
        end
        
        function P.AllowD2Recovery()
            P.blockD2ForceAgeForMorphLane = false
            if D2 then D2.forceAdoptAllowed = true end
            local r = {
                version=P.VERSION, source="allowD2Recovery", ok=true,
                strictPartyOnly=P.strictPartyOnly,
                d2ForceAgeBlocked=false,
                verdict="p35l_d2_recovery_temporarily_allowed__do_not_use_for_morph_testing"
            }
            P.lastReport = r
            return r
        end
        
        function P.QuarantineDuplicateLanes(reason)
            reason = reason or "p35l_party_child_only"
            local removed = 0
            local flagged = 0
            if D2 and isActor(D2.lastActor) and not isPartyChild(D2.lastActor) then
                if markNoGrowth(D2.lastActor, reason .. "_d2_last_actor") then flagged = flagged + 1 end
                if has(D2.lastActor, "setBlockMovement") then safe("d2:setBlockMovement", function() D2.lastActor:setBlockMovement(true) end, nil) end
                D2.lastActor = nil
                D2.lastChildId = nil
                removed = removed + 1
            end
            local r = {
                version=P.VERSION, source="quarantineDuplicateLanes", ok=true,
                staleRefsCleared=removed,
                actorsFlaggedNoGrowth=flagged,
                strictPartyOnly=P.strictPartyOnly,
                verdict=removed > 0 and "p35l_stale_non_party_child_lanes_quarantined" or "p35l_no_stale_non_party_child_lane_refs_found"
            }
            P.lastReport = r
            return r
        end
        
        function P.FindWrappedBaby()
            if D2 and type(D2.FindWrappedBaby) == "function" then
                local r, found = D2.FindWrappedBaby(0)
                local out = {
                    version=P.VERSION, source="findWrappedBaby",
                    ok = r and r.ok == true,
                    foundCount = r and tostring(r.foundCount or "0") or "0",
                    firstType = r and tostring(r.firstType or "nil") or "nil",
                    firstName = r and tostring(r.firstName or "nil") or "nil",
                    why = r and tostring(r.why or "") or "p35d2_find_missing",
                    verdict = (r and r.ok == true) and "p35l_wrapped_baby_found_ready_for_party_creator_birthday" or "p35l_wrapped_baby_missing"
                }
                P.lastReport = out
                return out, found
            end
            local out = { version=P.VERSION, source="findWrappedBaby", ok=false, why="p35d2_find_wrapped_baby_missing", verdict="p35l_wrapped_baby_find_unavailable" }
            P.lastReport = out
            return out, {}
        end
        
        function P.StartBirthdayFromWrappedBaby(name, hair)
            name = trim(name or P.pendingName or "Baby"); if name == "" then name = "Baby" end
            hair = "Short"
            P.pendingName = name
            P.pendingHair = hair

            -- HF67G2: creator UI retired. Compatibility calls redirect only to
            -- the direct inherited age-3 child lane.
            local G = WolfBond and WolfBond.HF67GFamilyRecovery or nil
            if (not G or type(G.CreateAge3) ~= "function") and require then
                pcall(function() require("ZZZZZZZZ_TDDUP_HF67G1_AutoChildPostpartum") end)
                G = WolfBond and WolfBond.HF67GFamilyRecovery or nil
            end

            if G and type(G.CreateAge3) == "function" then
                local B = WolfBond and WolfBond.HF67BPostpartumChild or nil
                local baby = B and B._preferredBaby or nil
                if not baby then
                    local _, found = P.FindWrappedBaby()
                    baby = type(found) == "table" and found[1] or nil
                end
                if baby then
                    local r = G.CreateAge3(nil, baby, name, "p35l_compat_redirect")
                    P.lastReport = r
                    return r
                end
            end

            local retired = {
                version=P.VERSION, source="startBirthdayFromWrappedBaby", ok=false,
                pendingName=name, pendingHair=hair, wrappedBabyFound=false,
                why="direct_child_runtime_or_wrapped_baby_unavailable",
                verdict="hf67g2_direct_child_required__no_creator_ui_fallback"
            }
            P.lastReport = retired
            return retired
        end

        function P.AuditPartyChild()
            P.QuarantineDuplicateLanes("audit_party_child")
            if not (J and type(J.Status) == "function") then
                local r = { version=P.VERSION, source="auditPartyChild", ok=false, why="p35j_status_missing", verdict="p35l_party_child_audit_failed_missing_p35j" }
                P.lastReport = r
                return r
            end
            local jr = J.Status()
            local actor = J.lastActor
            local party = isPartyChild(actor)
            local unique = jr and (jr.childUniqueIdCandidate == true or tostring(jr.childUniqueIdCandidate) == "true")
            local conflicts = jr and tostring(jr.childConflictCount or "nil") or "nil"
            local r = {
                version=P.VERSION, source="auditPartyChild",
                ok = party and unique,
                actorResolved = actor ~= nil,
                actorName = actorName(actor, "child"),
                actorOnlineId = actor and oid(actor) or "nil",
                createdThroughPartyStyleUI = party,
                actorConflictCount = conflicts,
                actorUniqueCandidate = unique,
                childLocksApplied = jr and tostring(jr.childLocksApplied or "nil") or "nil",
                actorRows = jr and tostring(jr.actorRows or "") or "",
                strictPartyOnly=true,
                verdict = (party and unique) and "p35l_party_child_unique_zero_conflict_ready_for_growth" or "p35l_party_child_not_ready__do_not_growth"
            }
            P.lastReport = r
            return r
        end
        
        function P.ApplyGrowth(age, hair)
            age = tonumber(age or 3) or 3
            hair = trim(hair or P.pendingHair or "Messy"); if hair == "" then hair = "Messy" end

            local audit = P.AuditPartyChild()
            local actor = J and J.lastActor or nil
            local r = {
                version=P.VERSION, source="applyGrowth_hf35_direct",
                ageYears=age, hairStyle=hair,
                actorResolved=actor ~= nil,
                actorName=actorName(actor, "child"),
                actorOnlineId=actor and oid(actor) or "nil",
                createdThroughPartyStyleUI=isPartyChild(actor),
                actorConflictCount=audit.actorConflictCount,
                actorUniqueCandidate=audit.actorUniqueCandidate,
                strictPartyOnly=true,
                morphOwner="WolfBondChildhood.ChildMorph",
            }

            if not (actor and isPartyChild(actor)) then
                r.ok=false; r.why="p35j_party_child_required"; r.growthAttempted=false
                P.lastReport=r; return r
            end
            if audit.ok ~= true then
                r.ok=false; r.why="party_child_not_unique_zero_conflict"; r.growthAttempted=false
                P.lastReport=r; return r
            end

            local morph = WolfBondChildhood and WolfBondChildhood.ChildMorph or nil
            if not morph or type(morph.Apply) ~= "function" then
                r.ok=false; r.why="direct_child_morph_missing"; r.growthAttempted=false
                P.lastReport=r; return r
            end

            local okCall, applied, why = pcall(function()
                return morph.Apply(actor, age, "p35l_birthday_or_creator")
            end)
            r.growthAttempted=true
            r.growthCallOk=okCall
            r.growthApplied=okCall and applied == true
            r.growthPath="WolfBondChildhood.ChildMorph.Apply"
            r.growthWhy=tostring(why)
            r.ok=r.growthApplied
            r.why=r.ok and "hf67_render_child_growth_queued_for_verification" or tostring(why or "hf67_render_child_growth_failed")
            r.verdict=r.ok and "hf67f_child_growth_render_profile_queued" or "hf67f_child_growth_failed"
            P.lastReport=r
            return r
        end

        function P.PostCreatorAuditAndGrowth(age, hair)
            local a = P.AuditPartyChild()
            P.PrintReport(a)
            if a.ok == true then
                local g = P.ApplyGrowth(age or 3, hair or P.pendingHair or "Messy")
                P.PrintReport(g)
                P.SaveReport()
                return g
            end
            P.SaveReport()
            return a
        end
        
        function P.StartWalkingFollow()
            local actor = J and J.lastActor or nil
            if not isPartyChild(actor) then
                local r = { version=P.VERSION, source="startWalkingFollow", ok=false, why="p35j_party_child_required", verdict="p35l_follow_blocked__not_party_style_child" }
                P.lastReport = r
                return r
            end
            if J and type(J.StartWalkingFollow) == "function" then
                return J.StartWalkingFollow()
            end
            local r = { version=P.VERSION, source="startWalkingFollow", ok=false, why="follow_function_missing", verdict="p35l_follow_start_failed_missing_p35j" }
            P.lastReport = r
            return r
        end
        
        function P.PrintReport(r)
            r = r or P.lastReport or P.AuditPartyChild()
            local order = {
                "version","source","ok","why","verdict",
                "pendingName","pendingHair","pendingGender","wrappedBabyFound","creatorOpened","createdThroughPartyStyleUI",
                "actorResolved","actorName","actorOnlineId","actorConflictCount","actorUniqueCandidate","childLocksApplied",
                "ageYears","hairStyle","growthAttempted","growthCallOk","growthApplied","growthPath","kVerdict",
                "auditAfterConflictCount","auditAfterUniqueCandidate",
                "d2ForceAgeBlocked","strictPartyOnly","staleRefsCleared","actorsFlaggedNoGrowth",
                "noOnlineIdMutation","noDirectModelManager","noAnimalVisualCalls","jVerdict","actorRows"
            }
            log("===== p35l party-child-only birthday baseline =====")
            for _,k in ipairs(order) do if r[k] ~= nil then log(k.."="..tostring(r[k])) end end
            log("===================================================")
            return r
        end
        
        function P.SaveReport()
            local r = P.lastReport or P.AuditPartyChild()
            local order = {
                "version","source","ok","why","verdict",
                "pendingName","pendingHair","pendingGender","wrappedBabyFound","creatorOpened","createdThroughPartyStyleUI",
                "actorResolved","actorName","actorOnlineId","actorConflictCount","actorUniqueCandidate","childLocksApplied",
                "ageYears","hairStyle","growthAttempted","growthCallOk","growthApplied","growthPath","kVerdict",
                "auditAfterConflictCount","auditAfterUniqueCandidate",
                "d2ForceAgeBlocked","strictPartyOnly","staleRefsCleared","actorsFlaggedNoGrowth",
                "noOnlineIdMutation","noDirectModelManager","noAnimalVisualCalls","jVerdict","actorRows"
            }
            local lines = {"WolfBond p35l party-child-only birthday baseline report"}
            for _,k in ipairs(order) do if r[k] ~= nil then lines[#lines+1] = k.."="..tostring(r[k]) end end
            local ok = safe("saveReport", function()
                if getModStorage then
                    local w = (require "WolfBond/TDDUP_RC4Storage").openReportWriter(P.FILE_NAME)
                    if w then
                        w:write(table.concat(lines, "\n"))
                        w:write("\n")
                        w:close()
                        return true
                    end
                end
                return false
            end, false)
            log("saveReport ok="..bool(ok).." file="..P.FILE_NAME)
            return table.concat(lines, "\n")
        end
        
        -- Console surface.
        _G.WBCP35L_FindWrappedBaby = function() local r=P.FindWrappedBaby(); P.PrintReport(r); return r end
        _G.WBCP35L_StartBirthdayFromWrappedBaby = function(name,hair) local r=P.StartBirthdayFromWrappedBaby(name or "Baby", hair or "Messy"); P.PrintReport(r); return r end
        _G.WBCP35L_OpenChildCreator = function(name,hair) local r=P.StartBirthdayFromWrappedBaby(name or "Baby", hair or "Messy"); P.PrintReport(r); return r end
        _G.WBCP35L_AuditPartyChild = function() local r=P.AuditPartyChild(); P.PrintReport(r); return r end
        _G.WBCP35L_PostCreatorAuditAndGrowth = function(age,hair) return P.PostCreatorAuditAndGrowth(age or 3, hair or "Messy") end
        _G.WBCP35L_ApplyGrowth = function(age,hair) local r=P.ApplyGrowth(age or 3, hair or "Messy"); P.PrintReport(r); return r end
        _G.WBCP35L_StartWalkingFollow = function() local r=P.StartWalkingFollow(); if type(r)=="table" then P.lastReport=r; P.PrintReport(r) end; return r end
        _G.WBCP35L_QuarantineDuplicateLanes = function() local r=P.QuarantineDuplicateLanes("manual"); P.PrintReport(r); return r end
        _G.WBCP35L_BlockD2ForceAge = function() local r=P.BlockD2ForceAge(); P.PrintReport(r); return r end
        _G.WBCP35L_AllowD2Recovery = function() local r=P.AllowD2Recovery(); P.PrintReport(r); return r end
        _G.WBCP35L_Status = _G.WBCP35L_AuditPartyChild
        _G.WBCP35L_SaveReport = function() return P.SaveReport() end
        
        -- Override risky older public aliases so accidental calls stay in the p35l lane.
        if P.blockD2ForceAgeForMorphLane then
            _G.WBCP35D2_ForceAgeWrappedBabyTo3 = function(name)
                local r = {
                    version=P.VERSION, source="blockedLegacyD2ForceAge", ok=false,
                    requestedName=tostring(name or "Baby"),
                    why="p35l_party_child_only_baseline_blocks_d2_force_age",
                    verdict="hf67g1_creator_ui_retired__use_automatic_age_up"
                }
                P.lastReport = r
                P.PrintReport(r)
                return r
            end
        end
        _G.WBCP35_CurrentVisualOneTouch = _G.WBCP35K_OneTouch
        _G.WBCP35_CurrentVisualStatus = _G.WBCP35L_Status
        _G.WBCP35_CurrentVisualSaveReport = _G.WBCP35L_SaveReport
        
        P.BlockD2ForceAge()
        log("loaded "..P.VERSION.." partyChildOnly=true wrappedBabySource=true d2ForceAgeBlocked=true noOnlineIdMutation=true noDirectModelManager=true noAnimalVisualCalls=true")
        return P
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 044: ZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZ_WBC_P35L_PartyChildOnlyBirthdayBaseline.lua =====



pcall(require, "WolfBondChildhood/WBC_ChildMorph")
