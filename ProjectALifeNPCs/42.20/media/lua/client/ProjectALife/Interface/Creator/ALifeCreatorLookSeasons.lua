require "ProjectALife/Interface/Creator/ALifeCreatorCore"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Records/ALifeSeasonalWardrobe"

local Creator = ProjectALife.CreatorScreen

local LookSeasons = { stripHeight = 118, FREE = "Free set, any season: not part of the faction wardrobe" }
Creator.lookSeasons = LookSeasons

LookSeasons.EXPLAIN = "Generate fills missing sets and season tags. NPCs that already have their own untagged outfits are skipped: their outfits and tags stay exactly as authored, and the game still dresses them for the season on its own."
LookSeasons.POINTER = "Moved to the NPC editor: Look tab, OUTFIT SETS. Sets A to D are the faction's spring, summer, autumn and winter outfits."

function LookSeasons.enabled()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("creatorlook_seasons") == true
end

function LookSeasons.height()
    return Creator.px(LookSeasons.stripHeight)
end

function LookSeasons.rowFor(faction, letter)
    if type(faction) ~= "table" then return nil end
    for _, row in ipairs(ProjectALife.SeasonalWardrobe.rows(faction)) do
        if row.id == letter then return row end
    end
    return nil
end

function LookSeasons.describe(faction, letter)
    local row = LookSeasons.rowFor(faction, letter)
    if row == nil then return LookSeasons.FREE, false end
    return row.id .. " " .. row.label .. ": " .. tostring(row.name), true
end

function LookSeasons.refresh(strip)
    local window = strip.window
    local letter = window.activeOutfit or "A"
    local faction = window.currentFaction
    local key = tostring(letter) .. "|" .. tostring(faction and faction.id) .. "|"
        .. tostring(faction and faction.outfitNames and faction.outfitNames[letter])
    if strip.shownKey == key then return end
    strip.shownKey = key
    local text, editable = LookSeasons.describe(faction, letter)
    strip.description:setName(Creator.fitText(text, UIFont.Small, strip.width - Creator.px(24)))
    local ok = editable and faction ~= nil
    strip.editButton.enable = ok
    strip.editButton:setVisible(true)
end

function LookSeasons.build(window, parent, formW, y)
    if not LookSeasons.enabled() or window.seasonFixed == true then return 0 end
    local px = Creator.px
    local strip = ISPanel:new(0, y, formW, LookSeasons.height())
    strip:initialise()
    strip.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
    strip.borderColor = { r = 0, g = 0, b = 0, a = 0 }
    strip.window = window
    parent:addChild(strip)
    window.lookSeasonStrip = strip
    local header = Creator.addLabel(strip, px(12), 0, "FACTION WARDROBE BY SEASON", Creator.palette.ROSE)
    Creator.addTooltip(header, LookSeasons.EXPLAIN)
    strip.description = Creator.addLabel(strip, px(12), px(20), LookSeasons.FREE, Creator.palette.MUTED)
    local gap = px(6)
    local columns = formW >= px(520) and 3 or 2
    local width = math.floor((formW - px(24) - gap * (columns - 1)) / columns)
    local function place(index, title, handler, primary, tip)
        local column = (index - 1) % columns
        local row = math.floor((index - 1) / columns)
        local button = Creator.addButton(strip, px(12) + column * (width + gap), px(44) + row * px(32), width, title,
            handler, primary)
        Creator.addTooltip(button, tip)
        return button
    end
    strip.editButton = place(1, "EDIT FACTION SET", function()
        local letter = window.activeOutfit or "A"
        if LookSeasons.rowFor(window.currentFaction, letter) ~= nil then Creator.editFactionSeason(window, letter) end
    end, true, "Open the faction wardrobe editor for the selected set. A to D are the faction's spring, summer, autumn and winter outfits.")
    place(2, "GENERATE THIS FACTION", function() Creator.previewSeasonalAction(window, false, false) end, true,
        LookSeasons.EXPLAIN)
    place(3, "GENERATE ALL FACTIONS", function() Creator.previewSeasonalAction(window, true, false) end, false,
        LookSeasons.EXPLAIN)
    place(4, "UPDATE FROM SHIPPED", function() Creator.previewSeasonalAction(window, false, true) end, false,
        "Refresh this faction's seasonal sets from the shipped wardrobe. A preview opens first, nothing changes until you accept.")
    place(5, "SHOW SHIPPED ONLY", function(_, button)
        window.seasonalShippedOnly = not window.seasonalShippedOnly
        button:setTitle(window.seasonalShippedOnly and "SHOW ALL FACTIONS" or "SHOW SHIPPED ONLY")
        window.factionPage = 1
        Creator.rebuildFactionCards(window)
    end, false, "Limit the faction list to factions that ship with the mod.")
    strip.prerender = function(self)
        ISPanel.prerender(self)
        LookSeasons.refresh(self)
    end
    return LookSeasons.height()
end

function Creator.ruledHeadingLayout(width, textW, fontH, y)
    local px = Creator.px
    local margin, gap = px(14), px(10)
    local left = math.floor((width - textW) / 2) - gap
    local right = math.floor((width + textW) / 2) + gap
    local mid = y + math.floor(fontH / 2)
    return { textX = math.floor(width / 2), textY = y, lineY = mid,
        leftX = margin, leftW = math.max(0, left - margin),
        rightX = right, rightW = math.max(0, width - margin - right) }
end

function Creator.drawRuledHeading(panel, text, y, color, lineColor)
    local manager = getTextManager()
    local layout = Creator.ruledHeadingLayout(panel.width, manager:MeasureStringX(UIFont.Small, text),
        manager:getFontHeight(UIFont.Small), y)
    panel:drawTextCentre(text, layout.textX, layout.textY, color.r, color.g, color.b, 1, UIFont.Small)
    if layout.leftW > 0 then panel:drawRect(layout.leftX, layout.lineY, layout.leftW, 1, 0.55, lineColor.r, lineColor.g, lineColor.b) end
    if layout.rightW > 0 then panel:drawRect(layout.rightX, layout.lineY, layout.rightW, 1, 0.55, lineColor.r, lineColor.g, lineColor.b) end
    return layout
end

function LookSeasons.buildPointer(window, page)
    local px = Creator.px
    Creator.addLabel(page, px(10), px(4), "WARDROBE BY SEASON", Creator.palette.ROSE, UIFont.Medium)
    Creator.addLabel(page, px(10), px(40), "Moved to NPC Look.", Creator.palette.TEXT)
    Creator.addLabel(page, px(10), px(64), LookSeasons.POINTER, Creator.palette.MUTED, UIFont.Small, page.width - px(24))
end

return LookSeasons
