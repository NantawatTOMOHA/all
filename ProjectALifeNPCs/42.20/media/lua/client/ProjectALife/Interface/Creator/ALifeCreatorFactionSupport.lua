require "ProjectALife/Interface/Creator/ALifeCreatorCore"
require "ProjectALife/Core/ALifeText"

local Creator = ProjectALife.CreatorScreen

function Creator.fillFactionSupport(window, support)
    if not window.factionSupportPolicy then return end
    Creator.selectData(window.factionSupportPolicy, support.policy or "disabled")
    Creator.selectData(window.factionSupportType, support.type or "ground")
    Creator.selectData(window.factionSupportHeli, support.heli or "none")
    Creator.selectData(window.factionSupportVehicle, support.vehicle or "")
    window.factionSupportSize:setText(tostring(support.size or 4))
    window.factionSupportCalls:setText(tostring(support.maxCalls or 1))
    local answerers = support.answerers
    if type(answerers) ~= "table" then
        answerers = {}
        for id in tostring(support.answerers or "same"):gmatch("[^|,]+") do
            answerers[#answerers + 1] = id:match("^%s*(.-)%s*$")
        end
    end
    for index, combo in ipairs(window.factionSupportAnswerers) do
        combo.options = {}
        combo:addOptionWithData("Same faction", "same")
        for _, record in ipairs(window.catalog and window.catalog.factionOrder or {}) do
            if not window.currentFaction or record.id ~= window.currentFaction.id then
                combo:addOptionWithData(record.general and record.general.name or record.id, record.id)
            end
        end
        Creator.selectData(combo, answerers[index] or "same")
    end
    window.syncFactionSupport()
end

function Creator.harvestFactionSupport(window, faction)
    if not window.factionSupportPolicy then return end
    faction.support = faction.support or {}
    local support = faction.support
    support.policy = Creator.selectedData(window.factionSupportPolicy) or "disabled"
    support.type = Creator.selectedData(window.factionSupportType) or "ground"
    support.heli = Creator.selectedData(window.factionSupportHeli) or "none"
    support.vehicle = Creator.selectedData(window.factionSupportVehicle) or ""
    support.size = math.max(1, math.min(8, math.floor(tonumber(window.factionSupportSize:getText()) or 4)))
    support.maxCalls = math.max(0, math.min(10, math.floor(tonumber(window.factionSupportCalls:getText()) or 1)))
    local answerers = {}
    for index, combo in ipairs(window.factionSupportAnswerers) do answerers[index] = Creator.selectedData(combo) or "same" end
    support.answerers = table.concat(answerers, "|")
end

function Creator.arrivalVehicleOptions()
    local options = {}
    local manager = getScriptManager and getScriptManager()
    local scripts = manager and manager:getAllVehicleScripts()
    if scripts == nil then return options end
    for index = 1, scripts:size() do
        local script = scripts:get(index - 1)
        local name = string.lower(script:getName())
        local seats = script:getPassengerCount()
        if seats > 0 and not string.find(name, "burnt", 1, true) and not string.find(name, "smashed", 1, true) then
            options[#options + 1] = { getText("IGUI_VehicleName" .. script:getName()), script:getFullName(), seats }
        end
    end
    table.sort(options, function(a, b) return a[1] < b[1] end)
    return options
end

function Creator.arrivalSeats(fullName)
    local script = ProjectALife.CustomFactions.vehicleScript(fullName)
    if script == nil then return nil end
    return script:getPassengerCount()
end

function Creator.fillFactionArrival(window, arrival)
    if not window.factionArrivalVehicle then return end
    local vehicle = tostring(arrival.vehicle or "")
    local combo = window.factionArrivalVehicle
    combo.options = {}
    combo:addOptionWithData(ProjectALife.Text.ui("Default car ({car})", { car = ProjectALife.CustomFactions.defaultArrivalVehicle }), "")
    local found = vehicle == ""
    for _, option in ipairs(Creator.arrivalVehicleOptions()) do
        combo:addOptionWithData(ProjectALife.Text.ui("{name} - {seats} seats", { name = option[1], seats = tostring(option[3]) }), option[2])
        if option[2] == vehicle then found = true end
    end
    if not found then combo:addOptionWithData(ProjectALife.Text.ui("{car} (not installed)", { car = vehicle }), vehicle) end
    Creator.selectData(combo, vehicle)
    Creator.selectData(window.factionArrivalColor, tostring(arrival.color or ""))
    window.syncFactionArrival()
end

function Creator.harvestFactionArrival(window, faction)
    if not window.factionArrivalVehicle then return end
    faction.arrival = faction.arrival or {}
    faction.arrival.vehicle = Creator.selectedData(window.factionArrivalVehicle) or ""
    faction.arrival.color = Creator.selectedData(window.factionArrivalColor) or ""
end

function Creator.buildFactionArrivalSettings(window, page, y, width)
    local px = Creator.px
    local line = getTextManager():getFontHeight(UIFont.Small)
    local top = px(36) + line
    local card = Creator.addSectionCard(page, 0, y, width, px(226) + line, "ARRIVAL VEHICLE", "The car this faction's crews drive when they arrive by car.")
    Creator.addLabel(card, px(14), top, "Vehicle", Creator.palette.MUTED)
    window.factionArrivalVehicle = Creator.addCombo(card, px(14), top + px(24), width - px(28), {{ "Default car", "" }})
    Creator.addTooltip(window.factionArrivalVehicle, "Default keeps the standard arrival car. A crew larger than two of the chosen vehicle uses the default car instead.")
    Creator.addLabel(card, px(14), top + px(70), "Paint colour", Creator.palette.MUTED)
    local colors = {}
    for _, color in ipairs(ProjectALife.CustomFactions.arrivalColors) do colors[#colors + 1] = { color.name, color.id } end
    window.factionArrivalColor = Creator.addCombo(card, px(14), top + px(94), width - px(28), colors)
    Creator.addTooltip(window.factionArrivalColor, "Some vehicles, such as police cars, keep their own livery.")
    window.factionArrivalSummary = Creator.addLabel(card, px(14), top + px(144), "", Creator.palette.MUTED)
    window.syncFactionArrival = function()
        local vehicle = Creator.selectedData(window.factionArrivalVehicle) or ""
        local color = Creator.selectedData(window.factionArrivalColor) or ""
        local paint = ProjectALife.CustomFactions.arrivalColor(color)
        local seats = Creator.arrivalSeats(vehicle)
        local paintName = paint and paint.name or "random paint"
        local hint
        if vehicle == "" then
            hint = "Saved: default car, " .. paintName .. "."
        elseif seats == nil then
            hint = "Not installed: arrivals use the default car."
        else
            hint = "Saved: " .. vehicle .. ", " .. paintName .. ". Crews over " .. tostring(seats * 2)
                .. " (two cars) use the default car."
        end
        window.factionArrivalSummary:setName(Creator.fitText(hint, UIFont.Small, width - px(28)))
    end
    window.factionArrivalVehicle.onChange = window.syncFactionArrival
    window.factionArrivalColor.onChange = window.syncFactionArrival
    window.syncFactionArrival()
end

function Creator.buildFactionSupportSettings(window, page)
    local px = Creator.px
    local width = page.width - px(24)
    local card = Creator.addSectionCard(page, 0, px(8), width, px(408), "SUPPORT DEFAULTS", "Who calls, how they arrive, and whether a night helicopter also searches the contact.")
    local function field(y, title, options, key)
        Creator.addLabel(card, px(14), px(y), title, Creator.palette.MUTED)
        window[key] = Creator.addCombo(card, px(14), px(y + 24), width - px(28), options)
        return window[key]
    end
    field(36, "Who can call backup?", {
        { "Radio operator", "radio" }, { "Disabled", "disabled" }, { "Everyone", "any" },
    }, "factionSupportPolicy")
    Creator.addTooltip(window.factionSupportPolicy, "Radio operator: only the squad's radio operator can call. Everyone: any member may call. Disabled: no faction calls. The shared squad cooldown and call limit prevent repeated calls; NPC overrides still apply.")
    field(106, "How does support arrive?", {
        { "Car pull-up (sound + squad)", "ground" }, { "Helicopter", "heli" },
        { "Ground / helicopter", "both" },
    }, "factionSupportType")
    field(176, "Helicopter role", {
        { "None", "none" }, { "Support - rappel troops", "support" },
        { "Spotlight - night / outdoors", "spotlight" },
        { "Helicopter + spotlight + troops", "support_spotlight" },
    }, "factionSupportHeli")
    field(246, "Pull-up sound (no vehicle is spawned)", {
        { "Automatic", "" }, { "Pickup truck", "pickup" }, { "Camo pickup", "truck" },
        { "Step van", "workvan" }, { "Station wagon", "wagon" }, { "Off-roader", "offroad" },
        { "Police car", "police" },
    }, "factionSupportVehicle")
    local half = math.floor((width - px(42)) / 2)
    Creator.addLabel(card, px(14), px(321), "NPCs per call (1-8)", Creator.palette.MUTED)
    window.factionSupportSize = Creator.addEntry(card, px(14), px(345), half, "4", true)
    Creator.addLabel(card, px(28) + half, px(321), "Calls per squad (0-10)", Creator.palette.MUTED)
    window.factionSupportCalls = Creator.addEntry(card, px(28) + half, px(345), half, "1", true)
    Creator.addTooltip(window.factionSupportCalls, "Maximum lifetime calls for the calling squad; zero disables requests. The world's call cap, cooldown and active-NPC budget may reduce this number. Reinforcements cannot call more reinforcements.")
    local callers = Creator.addSectionCard(page, 0, px(430), width, px(312), "BACKUP FACTIONS", "")
    window.factionSupportAnswerers = {}
    for index = 1, 3 do
        local y = px(37) + (index - 1) * px(70)
        Creator.addLabel(callers, px(14), y, "Call " .. tostring(index), Creator.palette.MUTED)
        window.factionSupportAnswerers[index] = Creator.addCombo(callers, px(14), y + px(24), width - px(28), {{ "Same faction", "same" }})
        Creator.addTooltip(window.factionSupportAnswerers[index], "Uses this faction for this call, not a random pool. Another faction must be friendly or allied in at least one direction; otherwise backup uses the caller's own faction. Calls after the third use the same faction.")
    end
    Creator.addLabel(callers, px(14), px(258), Creator.fitText("Add backup choices: set factions Friendly / Allied in Relations.", UIFont.Small, width - px(28)), Creator.palette.MUTED)
    Creator.buildFactionArrivalSettings(window, page, px(756), width)
    local arrivalLine = getTextManager():getFontHeight(UIFont.Small)
    window.factionSupportSummary = Creator.addLabel(page, 0, px(996) + arrivalLine, "", Creator.palette.MUTED)
    window.syncFactionSupport = function()
        local enabled = Creator.selectedData(window.factionSupportPolicy) ~= "disabled"
        for _, control in ipairs({window.factionSupportType, window.factionSupportHeli,
                window.factionSupportVehicle}) do
            control:setEnabled(true)
        end
        window.factionSupportSize:setEditable(true)
        window.factionSupportCalls:setEditable(true)
        for _, combo in ipairs(window.factionSupportAnswerers) do combo:setEnabled(true) end
        local delivery, heli = Creator.selectedData(window.factionSupportType), Creator.selectedData(window.factionSupportHeli)
        local hint = not enabled and "Disabled by default; NPC overrides may allow calls."
            or delivery == "ground" and "Car sound + distant squad; radio position updates for five seconds."
            or heli == "none" and "No helicopter role: backup falls back to ground."
            or heli == "spotlight" and (delivery == "both" and "Ground squad + night/outdoor searchlight." or "Night/outdoor searchlight reports to the calling squad; no troops.")
            or heli == "support_spotlight" and "Helicopter insertion plus a spotlight on the same identified outdoor target at night."
            or delivery == "both" and "Ground or helicopter squad, chosen per call."
            or "Helicopter squad insertion; world limits still apply."
        window.factionSupportSummary:setName(Creator.fitText(hint, UIFont.Small, width))
    end
    for _, combo in ipairs({window.factionSupportPolicy, window.factionSupportType, window.factionSupportHeli}) do
        combo.onChange = window.syncFactionSupport
    end
    Creator.scrollPage(page, px(1030) + arrivalLine)
    window.syncFactionSupport()
end

return Creator
