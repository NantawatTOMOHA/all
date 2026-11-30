require "ProjectALife/Interface/Creator/ALifeCreatorUx"

ProjectALife = ProjectALife or {}

local Creator = ProjectALife.CreatorScreen
local Ux = Creator.ux

Ux.stamps = {}

function Ux.stamp(kind)
    Ux.stamps[kind] = { at = Ux.now() }
end

function Ux.age(stamp)
    if stamp == nil then return "" end
    local seconds = math.max(0, math.floor((Ux.now() - stamp.at) / 1000))
    if seconds < 60 then return tostring(seconds) .. " s ago" end
    return tostring(math.floor(seconds / 60)) .. " min ago"
end

Ux.priorPaint = Creator.paintSaveStatus

function Creator.paintSaveStatus(label, text, tone)
    local previous = nil
    if label ~= nil then previous = label.alifeTone end
    Ux.priorPaint(label, text, tone)
    if label ~= nil and tone ~= previous then Ux.stamp(tone) end
end

function Ux.textTooLarge()
    local scale = Creator.uiScale or 1
    return Creator.fontHeight(UIFont.Small) / 19 > scale * 1.2
end

function Ux.stripState(window)
    local label = window.factionSaveStateLabel
    if label == nil or label.alifeTone ~= "error" then label = window.saveStateLabel end
    local tone, text = "saved", ""
    if label ~= nil then
        tone = label.alifeTone or "saved"
        text = tostring(label.name or "")
    end
    return tone, text
end

function Ux.toneColor(tone)
    local palette = Creator.palette
    if tone == "dirty" then return palette.WARN end
    if tone == "saving" then return palette.ROSE end
    if tone == "error" then return palette.DANGER end
    return palette.GOOD
end

function Ux.syncTone(text)
    local upper = string.upper(tostring(text or ""))
    if string.find(upper, "FAIL", 1, true) then return "error" end
    if string.find(upper, "COMPLETE", 1, true) or string.find(upper, "SAVED", 1, true)
            or string.find(upper, "RESET", 1, true) or string.find(upper, "REMOVED", 1, true)
            or string.find(upper, "RESTORED", 1, true) then
        return "saved"
    end
    return "idle"
end

function Ux.drawStrip(strip)
    local window, palette, px = strip.owner, Creator.palette, Creator.px
    local tone, text = Ux.stripState(window)
    local dot = Ux.toneColor(tone)
    local fontH = Creator.fontHeight(UIFont.Small)
    local y = math.floor((strip.height - fontH) / 2)
    strip:drawRect(0, 0, strip.width, strip.height, 0.9, palette.CARD_BG.r, palette.CARD_BG.g, palette.CARD_BG.b)
    strip:drawRectBorder(0, 0, strip.width, strip.height, 1, palette.CONTROL_BORDER.r, palette.CONTROL_BORDER.g,
        palette.CONTROL_BORDER.b)
    local size = px(10)
    strip:drawRect(px(10), math.floor((strip.height - size) / 2), size, size, 1, dot.r, dot.g, dot.b)
    local headline
    if tone == "dirty" then headline = "UNSAVED CHANGES  -  AUTOSAVE PENDING"
    elseif tone == "saving" then headline = "SAVING..."
    elseif tone == "error" then headline = "ERROR  " .. text
    else headline = "SAVED  " .. Ux.age(Ux.stamps.saved) end
    local leftW = math.floor(strip.width * 0.58) - px(30)
    strip:drawText(Creator.fitText(headline, UIFont.Small, leftW), px(28), y, dot.r, dot.g, dot.b, 1, UIFont.Small)
    local status = window.statusLabel and tostring(window.statusLabel.name or "") or ""
    local reserve = 0
    if Ux.textTooLarge() then
        local hint = "TEXT TOO LARGE FOR THIS SCREEN"
        local hintW = Creator.textWidth(hint, UIFont.Small)
        reserve = hintW + px(24)
        strip:drawTextRight(hint, strip.width - px(10), y, palette.WARN.r, palette.WARN.g, palette.WARN.b, 1,
            UIFont.Small)
    end
    if status ~= "" then
        local kind = Ux.syncTone(status)
        local color = palette.MUTED
        if kind == "error" then color = palette.DANGER elseif kind == "saved" then color = palette.GOOD end
        local stamp = Ux.stamps.sync
        if stamp ~= nil and kind ~= "idle" then status = status .. "  " .. Ux.age(stamp) end
        local rightX = px(28) + leftW + px(14)
        strip:drawRect(rightX - px(8), px(6), 1, strip.height - px(12), 0.8, palette.CONTROL_BORDER.r,
            palette.CONTROL_BORDER.g, palette.CONTROL_BORDER.b)
        local room = strip.width - rightX - px(10) - reserve
        if room > px(60) then
            strip:drawText(Creator.fitText(status, UIFont.Small, room), rightX, y, color.r, color.g, color.b, 1, UIFont.Small)
        end
    end
end

function Ux.installStrip(window)
    local px = Creator.px
    local anchor = nil
    for _, child in pairs(window.children or {}) do
        if (child.baseTitle or child.fullTitle) == "SYNC TO SERVER" then anchor = child end
    end
    if anchor == nil then
        for _, child in pairs(window.children or {}) do
            if (child.baseTitle or child.fullTitle) == "CLOSE" then anchor = child end
        end
    end
    local limit = window.width - px(14)
    if anchor ~= nil then
        local save = Creator.addButton(window, anchor.x - px(8) - px(112), anchor.y, px(112), "SAVE NOW",
            function() Creator.flushEdits(window) end, true)
        save.uxStyled = true
        Ux.stylePrimary(save)
        Creator.addTooltip(save, "Save faction and NPC edits now. Shortcut: Ctrl + S. Edits also autosave.")
        window.uxSaveButton = save
        limit = save.x - px(12)
    end
    for _, label in ipairs({ window.saveStateLabel, window.factionSaveStateLabel, window.statusLabel }) do
        if label ~= nil then label:setVisible(false) end
    end
    for _, button in ipairs({ window.saveNowButton, window.factionSaveNowButton }) do
        if button ~= nil then button:setVisible(false) end
    end
    local strip = ISPanel:new(px(14), window.height - px(38) - Creator.lift(), math.max(px(120), limit - px(14)),
        Creator.rowHeight(25) + px(4))
    strip:initialise()
    strip.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
    strip.borderColor = { r = 0, g = 0, b = 0, a = 0 }
    strip.owner = window
    strip.prerender = Ux.drawStrip
    window:addChild(strip)
    window.uxStrip = strip
    local label = window.statusLabel
    if label ~= nil then
        local priorName = label.setName
        label.setName = function(self, text)
            priorName(self, text)
            if Ux.syncTone(text) ~= "idle" then Ux.stamp("sync") end
        end
    end
    local priorPrerender = window.prerender
    window.prerender = function(self)
        priorPrerender(self)
        local tone = Ux.stripState(self)
        if tone == "dirty" or tone == "error" then
            local dot = Ux.toneColor(tone)
            local titleW = Creator.textWidth(ProjectALife.Version.creatorTitle(), ProjectALife.Version.creatorFont())
            self:drawRect(math.floor(self.width / 2 + titleW / 2) + px(12), px(24), px(10), px(10), 1,
                dot.r, dot.g, dot.b)
        end
    end
end

function Ux.removeToast(window)
    local toast = window.uxToast
    if toast == nil then return end
    toast:setVisible(false)
    window:removeChild(toast)
    window.uxToast = nil
end

function Ux.toast(window, text, actionLabel, action, seconds)
    Ux.removeToast(window)
    local px, palette = Creator.px, Creator.palette
    local width = math.min(px(560), window.width - px(40))
    local toast = ISPanel:new(math.floor((window.width - width) / 2), window.height - px(96) - Creator.lift(), width, px(40))
    toast:initialise()
    toast.backgroundColor = Ux.copy(palette.CONTROL_BG)
    toast.borderColor = Ux.copy(palette.FRAME)
    toast.expires = Ux.now() + (seconds or 8) * 1000
    toast.message = text
    toast.owner = window
    local buttonW = action ~= nil and px(100) or 0
    toast.prerender = function(self)
        ISPanel.prerender(self)
        local fontH = Creator.fontHeight(UIFont.Small)
        self:drawText(Creator.fitText(self.message, UIFont.Small, self.width - buttonW - px(34)), px(14),
            math.floor((self.height - fontH) / 2), palette.TEXT.r, palette.TEXT.g, palette.TEXT.b, 1, UIFont.Small)
    end
    toast.render = function(self)
        if Ux.now() > self.expires then Ux.removeToast(self.owner) end
    end
    window:addChild(toast)
    if action ~= nil then
        Creator.addButton(toast, width - buttonW - px(8), px(6), buttonW, actionLabel, function()
            Ux.removeToast(window)
            action()
        end, true)
    end
    toast:bringToTop()
    window.uxToast = toast
    return toast
end

function Ux.memberTip(record)
    local general = type(record.general) == "table" and record.general or {}
    local weapons = type(record.weapons) == "table" and record.weapons or {}
    local weapon = Creator.firstPoolChoice(weapons.primary)
    if weapon == nil or weapon == "none" then weapon = Creator.firstPoolChoice(weapons.melee) end
    local weaponName = "unarmed"
    if weapon ~= nil and weapon ~= "none" then weaponName = Creator.poolVisual(weapon) end
    local parts = { tostring(general.name or "?") }
    if general.role ~= nil and general.role ~= "" then parts[#parts + 1] = tostring(general.role) end
    if general.rank ~= nil and general.rank ~= "" then parts[#parts + 1] = tostring(general.rank) end
    parts[#parts + 1] = "behavior " .. tostring(general.behaviorProfile or "seek_destroy")
    parts[#parts + 1] = tostring(weaponName)
    parts[#parts + 1] = string.lower((Creator.memberStatus(record)))
    return table.concat(parts, " - ") .. ".  Click to edit. Right-click to delete."
end

function Ux.decorateCard(card, isSelected, tip)
    if card.uxDecorated then return end
    card.uxDecorated = true
    if card.openButton ~= nil and tip ~= nil then Creator.addTooltip(card.openButton, tip) end
end

function Ux.countMembers(window)
    local faction = window.currentFaction
    if faction == nil or window.catalog == nil then return 0 end
    local total = 0
    for _, record in ipairs(window.catalog.npcOrder or {}) do
        if type(record.general) == "table" and record.general.faction == faction.id then total = total + 1 end
    end
    return total
end

function Ux.rosterEmpty(window)
    if window.currentFaction == nil then return "NO FACTION SELECTED", "Pick a faction in the list on the left." end
    local query = tostring(window.profileSearch and window.profileSearch:getText() or "")
    local total = Ux.countMembers(window)
    if total == 0 then return "THIS FACTION HAS NO MEMBERS YET", "Click + NEW MEMBER to add the first NPC preset." end
    if window.rosterFilter == "issues" then return "NO LOADOUT ISSUES", "Every member has a weapon and ammo." end
    if query ~= "" then
        return "NO MEMBER MATCHES \"" .. query .. "\"", "Clear the search box to see all " .. tostring(total) .. " members."
    end
    return "NO MEMBERS MATCH THIS FILTER", "Choose ALL to see every member."
end

function Ux.factionEmpty(window)
    local query = tostring(window.factionSearch and window.factionSearch:getText() or "")
    if query ~= "" then return "NO FACTION MATCHES \"" .. query .. "\"", "Clear the search box to see every faction." end
    return "NO FACTIONS YET", "Click + NEW FACTION to create the first one."
end

function Ux.drawEmpty(area, title, hint)
    local palette, px = Creator.palette, Creator.px
    local y = math.max(px(24), math.min(px(72), math.floor(area.height / 3)))
    local room = area.width - px(24)
    area:drawTextCentre(Creator.fitText(title, UIFont.Small, room), area.width / 2, y,
        palette.TEXT.r, palette.TEXT.g, palette.TEXT.b, 1, UIFont.Small)
    area:drawTextCentre(Creator.fitText(hint, UIFont.Small, room), area.width / 2, y + Creator.fontHeight(UIFont.Small) + px(6),
        palette.MUTED.r, palette.MUTED.g, palette.MUTED.b, 1, UIFont.Small)
end

function Ux.syncLists(window)
    local ux = window.ux
    if ux == nil then return end
    local profileKey = tostring(#(window.profileCards or {})) .. ":" .. tostring(window.profilePortraitGeneration)
    if ux.profileKey ~= profileKey then
        ux.profileKey = profileKey
        for _, card in ipairs(window.profileCards or {}) do
            if card.record ~= nil then
                Ux.decorateCard(card, function(self)
                    return self.owner.currentProfile ~= nil and self.owner.currentProfile.id == self.record.id
                end, Ux.memberTip(card.record))
            end
        end
        local button = window.rosterFilterButtons and window.rosterFilterButtons.issues
        if button ~= nil then
            local color = (window.rosterIssueCount or 0) > 0 and Creator.palette.WARN or Creator.palette.MUTED
            button.textColor = Ux.copy(color)
        end
    end
    local factionKey = tostring(#(window.factionCards or {})) .. ":" .. tostring(window.factionPortraitGeneration)
    if ux.factionKey ~= factionKey then
        ux.factionKey = factionKey
        for _, card in ipairs(window.factionCards or {}) do
            if card.record ~= nil then
                local general = type(card.record.general) == "table" and card.record.general or {}
                Ux.decorateCard(card, function(self)
                    return self.owner.currentFaction ~= nil and self.owner.currentFaction.id == self.record.id
                end, tostring(general.name or "?") .. " - " .. tostring(general.category or "")
                    .. ".  Click to select. Drag onto a folder to file it.")
            elseif card.openButton ~= nil and card.entry ~= nil and not card.uxTipped then
                card.uxTipped = true
                Creator.addTooltip(card.openButton, tostring(card.entry.name or "") .. ".  Click to fold or unfold.")
            end
        end
    end
end

function Ux.installLists(window)
    local profileArea, factionArea = window.profileCardsArea, window.factionCardsArea
    if profileArea ~= nil then
        profileArea.prerender = function(self)
            ISPanel.prerender(self)
            if (window.profileFilteredCount or 0) == 0 then
                local title, hint = Ux.rosterEmpty(window)
                Ux.drawEmpty(self, title, hint)
            end
        end
    end
    if factionArea ~= nil then
        factionArea.prerender = function(self)
            ISPanel.prerender(self)
            if #(window.factionCards or {}) == 0 and window.catalog ~= nil then
                local title, hint = Ux.factionEmpty(window)
                Ux.drawEmpty(self, title, hint)
            end
        end
    end
    local priorUpdate = window.update
    window.update = function(self)
        priorUpdate(self)
        Ux.syncLists(self)
    end
    Ux.syncLists(window)
end

function Ux.installSlots(window)
    for _, tile in ipairs(window.appearanceTiles or {}) do
        local prior = tile.prerender
        tile.prerender = function(self)
            prior(self)
            local first = self.poolFirst
            if first == nil or first == "none" or first == "" then
                local ink = Creator.palette.PANEL_BG
                self:drawRect(0, 0, self.width, self.height, 0.45, ink.r, ink.g, ink.b)
            end
        end
    end
end

return Ux
