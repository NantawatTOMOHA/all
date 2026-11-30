require "ProjectALife/Core/ALifeText"
require "ProjectALife/Interface/Creator/ALifeCreatorUx"

ProjectALife = ProjectALife or {}

local Creator = ProjectALife.CreatorScreen
local Ux = Creator.ux

Ux.layouts, Ux.layoutCount = {}, 0

Ux.memberSpec = {
    basic = { { "member", 0.36 }, { "role", 0.24 }, { "weapon", 0.40 } },
    all = { { "member", 0.25 }, { "role", 0.14 }, { "behavior", 0.15 }, { "weapon", 0.17 }, { "ammo", 0.12 },
        { "var", 0.08 }, { "weight", 0.08 } },
}
Ux.defaultRole = { civilian = true }
Ux.memberHeads = { member = "MEMBER", role = "ROLE", behavior = "BEHAVIOR", weapon = "WEAPON", ammo = "AMMO",
    var = "SETS", weight = "WT" }

function Ux.theme()
    local theme = ProjectALife.UI2Theme
    if theme ~= nil and type(theme.skin) == "function" then return theme.skin("creator") end
    if Ux.staticTheme == nil then
        local map = {}
        for name, value in pairs(Ux.fallback) do map[name] = { r = value[1], g = value[2], b = value[3] } end
        map.optLight, map.optOnSelect, map.optOnRisky = { r = 1, g = 1, b = 1 }, map.ink, map.ink
        Ux.staticTheme = map
    end
    return Ux.staticTheme
end

function Creator.lift()
    return math.max(0, Creator.rowHeight(25) - Creator.px(26))
end

function Creator.rosterTop()
    local px, fh, row, lift = Creator.px, Creator.fontHeight(UIFont.Small), Creator.rowHeight(25), Creator.lift()
    local top = {}
    top.gs = px(30) + lift
    top.gsH = math.max(px(24), fh + px(5))
    top.search = math.max(px(62), top.gs + top.gsH + px(8))
    top.filters = math.max(px(90), top.search + row + px(2))
    top.cols = math.max(px(121), top.filters + row + px(5))
    top.colsH = math.max(px(20), fh + px(1))
    top.cards = math.max(px(145), top.cols + top.colsH + px(4))
    return top
end

function Creator.folderStep()
    return Creator.rowHeight(25) + Creator.px(4)
end

function Creator.cardStep()
    return math.max(Creator.px(50), Creator.fontHeight(UIFont.Small) * 2 + Creator.px(10)) + Creator.px(4)
end

function Creator.cardPortrait()
    return Creator.cardStep() - Creator.px(18)
end

function Creator.memberRowHeight()
    return math.max(Creator.px(46), Creator.fontHeight(UIFont.Small) * 2 + Creator.px(8))
end

function Creator.memberPortrait()
    return Creator.memberRowHeight() - Creator.px(10)
end

function Ux.memberLayout(width, all)
    local px = Creator.px
    local key = tostring(width) .. (all and "a" or "b") .. tostring(Creator.uiScale)
    local hit = Ux.layouts[key]
    if hit ~= nil then return hit end
    local x0 = Creator.memberPortrait() + px(16)
    local statusW = px(86)
    local rest = math.max(px(120), width - x0 - statusW - px(8))
    local cols, x = {}, x0
    for _, spec in ipairs(all and Ux.memberSpec.all or Ux.memberSpec.basic) do
        local w = math.floor(rest * spec[2])
        cols[#cols + 1] = { id = spec[1], x = x, w = w }
        x = x + w
    end
    local layout = { cols = cols, statusX = width - statusW, statusW = statusW }
    if Ux.layoutCount > 40 then Ux.layouts, Ux.layoutCount = {}, 0 end
    Ux.layouts[key] = layout
    Ux.layoutCount = Ux.layoutCount + 1
    return layout
end

function Ux.outfitCount(record)
    record = type(record) == "table" and record or {}
    local sets = record.outfits or record.outfitSets
    if type(sets) == "table" then
        local count = 0
        for id in pairs(sets) do
            if not record.outfitEnabled or record.outfitEnabled[id] ~= false then count = count + 1 end
        end
        if count > 0 then return count end
    end
    local widest = 1
    for _, value in pairs(record.clothing or {}) do
        local choices = 0
        for _ in string.gmatch(tostring(value) .. "|", "(.-)|") do choices = choices + 1 end
        if choices - 1 > widest then widest = choices - 1 end
    end
    return math.max(1, widest)
end

function Ux.ammoText(record)
    record = type(record) == "table" and record or {}
    local general = type(record.general) == "table" and record.general or {}
    if general.infiniteAmmo == true then return "INFINITE", "no limit" end
    local weapons = type(record.weapons) == "table" and record.weapons or {}
    local primary = Creator.firstPoolChoice(weapons.primary)
    if primary == nil or primary == "none" then return "-", "melee" end
    local magazines = Creator.magazineCountFor(record, "primary")
    if magazines <= 0 then return "0 MAGS", "dry" end
    local capacity = Creator.itemCapacity(primary)
    return tostring(magazines) .. (magazines == 1 and " MAG" or " MAGS"),
        capacity > 0 and (tostring(capacity) .. " each") or "by weapon"
end

function Ux.rowBack(el, selected, hover)
    local c, palette, px = Ux.theme(), Creator.palette, Creator.px
    local w, h = el.width, el.height
    if selected then
        el:drawRect(0, 0, w, h, 0.16, palette.ROSE.r, palette.ROSE.g, palette.ROSE.b)
        el:drawRect(0, 0, px(3), h, 1, palette.ROSE.r, palette.ROSE.g, palette.ROSE.b)
    elseif hover then
        el:drawRect(0, 0, w, h, 0.07, c.text.r, c.text.g, c.text.b)
    end
    el:drawRect(px(6), h - 1, w - px(12), 1, 0.5, c.line.r, c.line.g, c.line.b)
end

function Ux.drawChip(el, x, y, w, h, text, tone)
    local c = Ux.theme()
    local edge = tone or c.hair
    el:drawRectBorder(x, y, w, h, 0.7, edge.r, edge.g, edge.b)
    el:drawText(Creator.fitText(text, UIFont.Small, w - Creator.px(10)), x + Creator.px(5),
        y + math.floor((h - Creator.fontHeight(UIFont.Small)) / 2), c.dim.r, c.dim.g, c.dim.b, 1, UIFont.Small)
end

function Ux.statusDot(el, x, y, issue)
    local c, palette, px = Ux.theme(), Creator.palette, Creator.px
    local size = issue and px(8) or px(5)
    local color = issue and palette.WARN or c.line
    el:drawRect(x, y - math.floor(size / 2), size, size, issue and 1 or 0.9, color.r, color.g, color.b)
end

function Creator.drawMemberRow(self)
    local c, px = Ux.theme(), Creator.px
    local owner, record = self.owner, self.record
    local selected = owner.currentProfile ~= nil and owner.currentProfile.id == record.id
    Ux.rowBack(self, selected, self.openButton ~= nil and self.openButton:isMouseOver())
    local fh = Creator.fontHeight(UIFont.Small)
    local top = math.floor((self.height - fh * 2) / 2)
    local layout = Ux.memberLayout(self.width, owner.uxAllColumns)
    local general = type(record.general) == "table" and record.general or {}
    local weapons = type(record.weapons) == "table" and record.weapons or {}
    local weapon = Creator.firstPoolChoice(weapons.primary)
    local kind = "Firearm"
    if weapon == nil or weapon == "none" then weapon, kind = Creator.firstPoolChoice(weapons.melee), "Melee" end
    local weaponName = weapon ~= nil and weapon ~= "none" and Creator.shortItemName(weapon) or "Unarmed"
    for _, col in ipairs(layout.cols) do
        local room = col.w - px(8)
        local id = col.id
        if id == "member" then
            self:drawText(Creator.fitText(Creator.safeText(general.name), UIFont.Small, room), col.x, top,
                c.text.r, c.text.g, c.text.b, 1, UIFont.Small)
            local rank = Creator.safeText(general.rank)
            if rank ~= "" then
                self:drawText(Creator.fitText(rank, UIFont.Small, room), col.x, top + fh,
                    c.faint.r, c.faint.g, c.faint.b, 1, UIFont.Small)
            end
        elseif id == "role" then
            local role = Creator.safeText(general.role)
            if role ~= "" and not Ux.defaultRole[string.lower(role)] then
                local chipW = math.min(room, Creator.textWidth(role, UIFont.Small) + px(12))
                Ux.drawChip(self, col.x, math.floor((self.height - fh - px(4)) / 2), chipW, fh + px(4), role)
            end
        elseif id == "behavior" then
            self:drawText(Creator.fitText(ProjectALife.UI2Theme.behaviorWord(Creator.safeText(general.behaviorProfile or "seek_destroy")), UIFont.Small, room),
                col.x, top, c.dim.r, c.dim.g, c.dim.b, 1, UIFont.Small)
        elseif id == "weapon" then
            self:drawText(Creator.fitText(weaponName, UIFont.Small, room), col.x, top, c.text.r, c.text.g, c.text.b, 1,
                UIFont.Small)
            local ammo, note = Ux.ammoText(record)
            local line = kind == "Melee" and "Melee" or (string.lower(ammo) .. "  " .. note)
            self:drawText(Creator.fitText(line, UIFont.Small, room), col.x, top + fh, c.faint.r, c.faint.g, c.faint.b, 1,
                UIFont.Small)
        elseif id == "ammo" then
            local ammo, note = Ux.ammoText(record)
            self:drawText(Creator.fitText(ammo, UIFont.Small, room), col.x, top, c.dim.r, c.dim.g, c.dim.b, 1, UIFont.Small)
            self:drawText(Creator.fitText(note, UIFont.Small, room), col.x, top + fh, c.faint.r, c.faint.g, c.faint.b, 1,
                UIFont.Small)
        elseif id == "var" then
            self:drawText(tostring(Ux.outfitCount(record)), col.x, top, c.dim.r, c.dim.g, c.dim.b, 1, UIFont.Small)
        elseif id == "weight" then
            self:drawText(tostring(tonumber(general.spawnWeight) or 1), col.x, top, c.dim.r, c.dim.g, c.dim.b, 1,
                UIFont.Small)
        end
    end
    local label = Creator.memberStatus(record)
    local issue = label ~= "ACTIVE"
    local mid = math.floor(self.height / 2)
    Ux.statusDot(self, layout.statusX + px(4), mid, issue)
    if issue then
        local warn = Creator.palette.WARN
        self:drawText(Creator.fitText(label, UIFont.Small, layout.statusW - px(18)), layout.statusX + px(16),
            mid - math.floor(fh / 2), warn.r, warn.g, warn.b, 1, UIFont.Small)
    end
end

function Creator.drawMemberHead(self)
    local c, px = Ux.theme(), Creator.px
    local window = self.owner
    local layout = Ux.memberLayout(self.width, window ~= nil and window.uxAllColumns)
    for _, col in ipairs(layout.cols) do
        self:drawText(Creator.fitText(Ux.memberHeads[col.id], UIFont.Small, col.w - px(6)), col.x, px(2),
            c.faint.r, c.faint.g, c.faint.b, 1, UIFont.Small)
    end
    if window ~= nil and (window.rosterIssueCount or 0) > 0 then
        self:drawText(ProjectALife.Text.ui("STATUS"), layout.statusX, px(2), c.faint.r, c.faint.g, c.faint.b, 1, UIFont.Small)
    end
    self:drawRect(0, self.height - 1, self.width, 1, 0.6, c.line.r, c.line.g, c.line.b)
end

function Creator.drawFactionCard(self)
    local c, palette, px = Ux.theme(), Creator.palette, Creator.px
    local owner, record = self.owner, self.record
    local selected = owner.currentFaction ~= nil and owner.currentFaction.id == record.id
    local dragging = owner.factionDrag ~= nil and owner.factionDrag.active and owner.factionDrag.factionId == record.id
    Ux.rowBack(self, selected, self.openButton ~= nil and self.openButton:isMouseOver())
    if owner.factionDrag ~= nil and owner.factionDrag.active and Creator.factionOrderDropTarget(owner) == record.id then
        self:drawRect(0, 0, self.width, px(2), 1, palette.ROSE.r, palette.ROSE.g, palette.ROSE.b)
    end
    if dragging then self:drawRect(0, 0, self.width, self.height, 0.4, 0, 0, 0) end
    local fh = Creator.fontHeight(UIFont.Small)
    local top = math.floor((self.height - fh * 2) / 2)
    if not self.portrait then
        local size = self.portraitWidth or px(36)
        self:drawRect(px(9), px(7), size, self.height - px(14), 0.75, c.raised.r, c.raised.g, c.raised.b)
        self:drawRect(px(9) + math.floor(size * 0.3), px(13), math.floor(size * 0.4), math.floor(size * 0.35), 0.75,
            c.hair.r, c.hair.g, c.hair.b)
    end
    local textX = px(9) + (self.portraitWidth or px(36)) + px(10)
    local general = type(record.general) == "table" and record.general or {}
    local status, count = Creator.factionSeasonStatus(record)
    local statusW = Creator.textWidth(status, UIFont.Small)
    local tone = count == 4 and c.faint or palette.WARN
    self:drawTextRight(status, self.width - px(8), top, tone.r, tone.g, tone.b, 1, UIFont.Small)
    self:drawText(Creator.fitText(Creator.safeText(general.name), UIFont.Small, self.width - textX - statusW - px(20)),
        textX, top, c.text.r, c.text.g, c.text.b, 1, UIFont.Small)
    local presets = #(self.profiles or {})
    local meta = Creator.safeText(general.category) .. "  -  " .. tostring(presets)
        .. (presets == 1 and " preset" or " presets")
    if type(record.spawn) == "table" and record.spawn.visitorOnly == true then meta = meta .. "  -  visitor" end
    self:drawText(Creator.fitText(meta, UIFont.Small, self.width - textX - px(12)), textX, top + fh,
        c.faint.r, c.faint.g, c.faint.b, 1, UIFont.Small)
    if dragging then
        self:drawTextRight(ProjectALife.Text.ui("MOVING"), self.width - px(8), top + fh, palette.ROSE.r, palette.ROSE.g, palette.ROSE.b, 1,
            UIFont.Small)
    end
end

function Creator.drawFolderHeader(self)
    local c, palette, px = Ux.theme(), Creator.palette, Creator.px
    local owner, entry = self.owner, self.entry
    local factionDrag, folderDrag = owner.factionDrag, owner.folderDrag
    local drop = factionDrag ~= nil and factionDrag.active and Creator.factionDropTarget(owner) == self.folderId
        or folderDrag ~= nil and folderDrag.active and folderDrag.fx == nil and Creator.folderOrderDropTarget(owner) == self.folderId
    local collapsed = entry.folder and entry.folder.collapsed or entry.collapsed == true
    local currentId = owner.currentFaction and owner.currentFaction.id
    local folders = ProjectALife.CreatorFolders
    local currentFolder = currentId and folders.folderForFaction(currentId) or nil
    local hidesCurrent = collapsed and currentId ~= nil
        and ((entry.folder and currentFolder == entry.folder) or (self.folderId == folders.unfiledId and currentFolder == nil))
    local hover = self:isMouseOver()
    if drop then
        self:drawRect(0, 0, self.width, self.height, 0.22, palette.ROSE.r, palette.ROSE.g, palette.ROSE.b)
    elseif hover then
        self:drawRect(0, 0, self.width, self.height, 0.06, c.text.r, c.text.g, c.text.b)
    end
    self:drawRect(0, self.height - 1, self.width, 1, 0.6, c.line.r, c.line.g, c.line.b)
    if self.moveUpButton ~= nil and self.uxHover ~= hover then
        self.uxHover = hover
        self.moveUpButton:setVisible(hover)
        self.moveDownButton:setVisible(hover)
    end
    local fh = Creator.fontHeight(UIFont.Small)
    local y = math.floor((self.height - fh) / 2)
    self:drawText(collapsed and ">" or "v", px(10), y, c.faint.r, c.faint.g, c.faint.b, 1, UIFont.Small)
    local suffix = tostring(entry.count or 0)
    local suffixRight = self.width - (self.renameButton and px(108) or px(12))
    local suffixWidth = Creator.textWidth(suffix, UIFont.Small) + px(10)
    local tone = hidesCurrent and palette.ROSE or c.faint
    self:drawTextRight(suffix, suffixRight, y, tone.r, tone.g, tone.b, 1, UIFont.Small)
    self:drawText(Creator.fitText(string.upper(Creator.safeText(entry.name)), UIFont.Small,
        math.max(px(24), suffixRight - suffixWidth - px(32))), px(28), y, c.dim.r, c.dim.g, c.dim.b, 1, UIFont.Small)
    if hidesCurrent then self:drawRect(px(1), px(4), px(3), self.height - px(8), 1, palette.ROSE.r, palette.ROSE.g, palette.ROSE.b) end
end

function Creator.drawGroupSetup(self)
    local c, px = Ux.theme(), Creator.px
    local faction = self.owner.currentFaction
    local fh = Creator.fontHeight(UIFont.Small)
    local y = math.floor((self.height - fh) / 2)
    if faction == nil then
        self:drawText(ProjectALife.Text.ui("Select a faction"), px(4), y, c.faint.r, c.faint.g, c.faint.b, 1, UIFont.Small)
        return
    end
    if ProjectALife.UI2Theme.plainText() then return end
    local spawn = faction.spawn or {}
    local modules, count = {}, 0
    for id, value in pairs(faction.memberModules or {}) do
        if value == "on" and count < 4 then
            count = count + 1
            modules[count] = id
        end
    end
    local party = ProjectALife.PartyPolicy.config(faction)
    local lone = party.loneMin .. "-" .. party.loneMax
    local parties = party.mode == "lone" and ("Lone " .. lone)
        or (party.mode == "group" and ("Groups " .. party.groupMin .. "-" .. party.groupMax))
        or ("Lone " .. lone .. " / Groups " .. party.groupMin .. "-" .. party.groupMax)
    local cells = {
        { "MODULES", count > 0 and table.concat(modules, ", ") or "none" },
        { "PROGRAM", Creator.safeText(spawn.programPool or spawn.program or "patrol") },
        { "PARTIES", parties },
    }
    local third = math.floor(self.width / 3)
    for index, cell in ipairs(cells) do
        local x = px(4) + (index - 1) * third
        self:drawText(cell[1], x, y, c.faint.r, c.faint.g, c.faint.b, 1, UIFont.Small)
        local at = x + Creator.textWidth(cell[1], UIFont.Small) + px(8)
        self:drawText(Creator.fitText(cell[2], UIFont.Small, third - (at - x) - px(12)), at, y,
            c.dim.r, c.dim.g, c.dim.b, 1, UIFont.Small)
    end
end

function Creator.drawSectionHead(card)
    local c, palette, px = Ux.theme(), Creator.palette, Creator.px
    local chrome = ProjectALife.UI2Chrome
    local fh = Creator.fontHeight(UIFont.Small)
    local folded = card.uxFold ~= nil
    local label = (folded and (card.uxFold.open and "v  " or ">  ") or "") .. card.sectionTitle
    local x, y = px(12), px(7)
    local ruleY = y + fh + px(4)
    local accent = c.optSelect or palette.ROSE
    card:drawRect(x, y + 1, px(3), fh, 1, accent.r, accent.g, accent.b)
    local textColor = c.text or palette.TEXT
    if chrome ~= nil then
        chrome.boldText(card, ProjectALife.UI2Theme.caseText(label), x + px(9), y, textColor, 1, UIFont.Small)
        chrome.divider(card, x, ruleY, card.width - px(24), 1)
    else
        card:drawText(label, x + px(9), y, textColor.r, textColor.g, textColor.b, 1, UIFont.Small)
        card:drawRect(x, ruleY, card.width - px(24), 1, 0.6, c.line.r, c.line.g, c.line.b)
    end
    if card.sectionSummary and card.sectionSummary ~= "" and card:isMouseOver() and (not folded or card.uxFold.open) then
        card:drawText(Creator.fitText(card.sectionSummary, UIFont.Small, card.width - px(24)), x, ruleY + px(3),
            c.faint.r, c.faint.g, c.faint.b, 1, UIFont.Small)
    end
end

function Ux.buttonKind(self)
    if self.uxArmedUntil ~= nil then return "armed" end
    if self.uxPrimary then return "primary" end
    if self.uxDanger then return "danger" end
    if self.uxAccent then return "accent" end
    local border, rose = self.borderColor, Creator.palette.ROSE
    if border ~= nil and border.r == rose.r and border.g == rose.g and border.b == rose.b then return "on" end
    return "ghost"
end

function Ux.drawButton(self)
    local chrome, c = ProjectALife.UI2Chrome, Ux.theme()
    local off = self.enable == false
    local hot = not off and self.mouseOver == true
    local w, h, font = self.width, self.height, self.font or UIFont.Small
    local kind = Ux.buttonKind(self)
    self.uxKind = kind
    local a = off and 0.45 or 1
    if kind == "primary" then
        chrome.button(self, 0, 0, w, h, "", "primary", hot, 1, font, off)
    elseif kind == "armed" then
        chrome.button(self, 0, 0, w, h, "", "danger", hot, 1, font, off)
    else
        local fill, edge = c.raised, c.line
        local fillA, edgeA = hot and 0.95 or 0.5, hot and 1 or 0.7
        if kind == "on" then
            fill, fillA, edge, edgeA = c.optSelect, 0.14, c.optSelect, 0
        elseif kind == "accent" then
            edge, edgeA = c.optSelect, hot and 1 or 0.75
        elseif kind == "danger" then
            edge, edgeA = c.red, hot and 1 or 0.6
        elseif hot then
            edge = c.hair
        end
        self:drawRect(0, 0, w, h, fillA * a, fill.r, fill.g, fill.b)
        if edgeA > 0 then self:drawRectBorder(0, 0, w, h, edgeA * a, edge.r, edge.g, edge.b) end
        if kind == "on" then self:drawRect(0, h - 2, w, 2, a, edge.r, edge.g, edge.b) end
    end
    if type(self.updateTooltip) == "function" then self:updateTooltip() end
end

function Ux.renderButton(self)
    if self.uxArmedUntil ~= nil and Ux.now() > self.uxArmedUntil then Ux.disarm(self) end
    local label = self.title or ""
    if label == "" then return end
    local chrome, c = ProjectALife.UI2Chrome, Ux.theme()
    local kind, font = self.uxKind or "ghost", self.font or UIFont.Small
    local off = self.enable == false
    local tone = c.text
    if kind == "primary" then tone = c.optOnSelect
    elseif kind == "armed" then tone = c.optOnRisky
    elseif kind == "on" or kind == "accent" then tone = c.optSelect
    elseif kind == "danger" then tone = c.red
    elseif self.mouseOver == true and not off then tone = c.optLight end
    local upper = string.upper(label)
    chrome.boldText(self, upper, math.floor((self.width - chrome.boldWidth(font, upper, 0)) / 2),
        math.floor((self.height - Creator.fontHeight(font)) / 2), tone, off and 0.45 or 1, font)
end

function Ux.installShapes(window)
    if ProjectALife.UI2Chrome == nil then return end
    Ux.each(window, function(node)
        if type(node.fullTitle) == "string" and node.fullTitle ~= "" and node.image == nil and node.uxShaped ~= true
                and type(node.updateTooltip) == "function" then
            node.uxShaped = true
            node.prerender = Ux.drawButton
            node.render = Ux.renderButton
        end
    end)
    for _, spec in ipairs({ { window.uxSaveButton, "uxPrimary" }, { window.emptyNewMemberButton, "uxAccent" },
            { window.newFactionBottomButton, "uxAccent" }, { window.newMemberButton, "uxAccent" } }) do
        if spec[1] ~= nil then spec[1][spec[2]] = true end
    end
    for _, button in ipairs(window.uxDanger or {}) do button.uxDanger = true end
end

return Ux
