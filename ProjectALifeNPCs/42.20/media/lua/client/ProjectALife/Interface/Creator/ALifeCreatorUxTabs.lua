require "ProjectALife/Interface/Creator/ALifeCreatorUxLook"

ProjectALife = ProjectALife or {}

local Creator = ProjectALife.CreatorScreen
local Ux = Creator.ux

Ux.groups = {
    { id = "identity", label = "IDENTITY", pages = { "identity" } },
    { id = "look", label = "LOOK", pages = { "appearance", "faces" } },
    { id = "gear", label = "GEAR", pages = { "loadout" } },
    { id = "behavior", label = "BEHAVIOR", pages = { "combat", "behavior", "modules" } },
}
Ux.pageLabels = { identity = "IDENTITY", appearance = "APPEARANCE", faces = "FACES", loadout = "LOADOUT",
    combat = "COMBAT", behavior = "BEHAVIOR", modules = "ABILITIES" }
Ux.groupTips = {
    identity = "Name, gender and notes. Tag, class and spawn weight are in the folded block.",
    look = "Skin, hair, beard, outfit sets and clothing slots (APPEARANCE), face choices (FACES).",
    gear = "Weapons, attachments and magazines.",
    behavior = "COMBAT: health, skills, damage and loot. BEHAVIOR: doctrine and voice. ABILITIES: per-NPC overrides.",
}

if Creator.uxFolds == nil then Creator.uxFolds = { role = false, notes = false, combat = false } end

function Ux.groupOf(page)
    for _, group in ipairs(Ux.groups) do
        for _, id in ipairs(group.pages) do
            if id == page then return group end
        end
    end
    return Ux.groups[1]
end

function Ux.tabHeight()
    return Creator.rowHeight(25)
end

function Ux.drawTabRow(self, entries, active)
    local c, palette, px = Ux.theme(), Creator.palette, Creator.px
    local chrome = ProjectALife.UI2Chrome
    local font = UIFont.Small
    local hit = self.uxHit
    for index = #hit, 1, -1 do hit[index] = nil end
    local gap = px(6)
    local pad = px(14)
    local at = 0
    local mx, my = self:getMouseX(), self:getMouseY()
    for _, entry in ipairs(entries) do
        local label = string.upper(entry.label)
        local w = chrome.boldWidth(font, label, 0) + pad * 2
        local on = entry.id == active
        local over = mx >= at and mx < at + w and my >= 0 and my < self.height
        local tone = on and palette.ROSE or (over and c.optLight or c.dim)
        if on then self:drawRect(at, 0, w, self.height, 0.12, palette.ROSE.r, palette.ROSE.g, palette.ROSE.b) end
        chrome.boldText(self, label, at + pad, math.floor((self.height - Creator.fontHeight(font)) / 2), tone, 1, font)
        if on then self:drawRect(at, self.height - 2, w, 2, 1, palette.ROSE.r, palette.ROSE.g, palette.ROSE.b) end
        hit[#hit + 1] = { x = at, w = w, id = entry.id }
        at = at + w + gap
    end
    self:drawRect(0, self.height - 1, self.width, 1, 0.5, c.line.r, c.line.g, c.line.b)
end

function Ux.pickTab(self, mx)
    for _, hit in ipairs(self.uxHit) do
        if mx >= hit.x and mx < hit.x + hit.w then return hit.id end
    end
    return nil
end

function Ux.drawTabs(self)
    local window = self.owner
    Ux.syncTabs(window)
    if window.currentProfile == nil then
        for index = #self.uxHit, 1, -1 do self.uxHit[index] = nil end
        return
    end
    Ux.drawTabRow(self, Ux.groups, Ux.groupOf(window.profilePage or "identity").id)
end

function Ux.drawSubTabs(self)
    local window = self.owner
    local group = Ux.groupOf(window.profilePage or "identity")
    local entries = {}
    for _, id in ipairs(group.pages) do entries[#entries + 1] = { id = id, label = Ux.pageLabels[id] } end
    Ux.drawTabRow(self, entries, window.profilePage or "identity")
end

function Ux.shiftPages(window)
    local group = Ux.groupOf(window.profilePage or "identity")
    local sub = #group.pages > 1 and window.currentProfile ~= nil
    local shift = sub and (Ux.tabHeight() + Creator.px(4)) or 0
    local base = Creator.px(105) + Creator.lift() * 3
    for _, page in pairs(window.profilePages or {}) do
        if page.y ~= base + shift then page:setY(base + shift) end
    end
    if window.uxSubTabs ~= nil then window.uxSubTabs:setVisible(sub) end
end

function Ux.installTabs(window)
    local profile, px = window.profilePane, Creator.px
    if profile == nil or window.profilePageButtons == nil or ProjectALife.UI2Chrome == nil then return end
    for _, button in pairs(window.profilePageButtons) do button:setVisible(false) end
    local function strip(y, draw, pick)
        local panel = ISPanel:new(px(12), y, profile.width - px(24), Ux.tabHeight())
        panel:initialise()
        panel.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
        panel.borderColor = { r = 0, g = 0, b = 0, a = 0 }
        panel.owner, panel.uxHit, panel.prerender = window, {}, draw
        panel.onMouseDown = function(self, mx)
            local id = pick(self, mx)
            if id ~= nil and window.currentProfile ~= nil then
                Creator.setProfilePage(window, id)
                Ux.shiftPages(window)
                if ProjectALife.AudioWireClient ~= nil then ProjectALife.AudioWireClient.creator("switch") end
            end
            return true
        end
        profile:addChild(panel)
        return panel
    end
    window.uxTabs = strip(px(73) + Creator.lift() * 2, Ux.drawTabs, function(self, mx)
        local id = Ux.pickTab(self, mx)
        if id == nil then return nil end
        local current = Ux.groupOf(window.profilePage or "identity")
        if current.id == id then return nil end
        for _, group in ipairs(Ux.groups) do
            if group.id == id then return group.pages[1] end
        end
        return nil
    end)
    window.uxSubTabs = strip(px(73) + Creator.lift() * 2 + Ux.tabHeight() + px(4), Ux.drawSubTabs, Ux.pickTab)
    Creator.addTooltip(window.uxTabs, "IDENTITY, LOOK, GEAR and BEHAVIOR. LOOK and BEHAVIOR have a second row.")
    window.uxTabs:setVisible(true)
    window.uxSubTabs:setVisible(false)
    Ux.shiftPages(window)
    local prior = window.applyWorkbenchLayout
    if prior ~= nil then
        window.applyWorkbenchLayout = function(factionW, rosterW)
            local result = prior(factionW, rosterW)
            window.uxTabs:setWidth(window.profilePane.width - px(24))
            window.uxSubTabs:setWidth(window.profilePane.width - px(24))
            return result
        end
    end
end

function Ux.toggleFold(card)
    local fold = card.uxFold
    fold.open = not fold.open
    Creator.uxFolds[fold.key] = fold.open
    Ux.layoutFolds(card.uxPage)
end

function Ux.layoutFolds(page)
    local cards = page.uxCards
    local head = Creator.fontHeight(UIFont.Small) + Creator.px(16)
    local y = cards[1].y
    for index, card in ipairs(cards) do
        local fold = card.uxFold
        card:setY(y)
        local height = (fold == nil or fold.open) and card.uxFull or head
        card:setHeight(height)
        if fold ~= nil then
            for _, child in pairs(card.children or {}) do
                if child ~= fold.hit then child:setVisible(fold.open) end
            end
        end
        y = y + height + (cards[index + 1] ~= nil and cards[index + 1].uxGap or 0)
    end
    page:setScrollHeight(math.max(page.height, y + Creator.px(40)))
    page:setYScroll(0)
end

function Ux.installFolds(window)
    local page = window.profilePages and window.profilePages.identity
    if page == nil then return end
    local cards = {}
    for _, child in pairs(page.children or {}) do
        if child.sectionTitle ~= nil then cards[#cards + 1] = child end
    end
    table.sort(cards, function(a, b) return a.y < b.y end)
    if #cards < 3 then return end
    page.uxCards = cards
    for index, card in ipairs(cards) do
        card.uxFull, card.uxPage = card.height, page
        card.uxGap = index > 1 and math.max(Creator.px(8), card.y - (cards[index - 1].y + cards[index - 1].height)) or 0
    end
    local keys = { [2] = "role", [3] = "notes" }
    for index, key in pairs(keys) do
        local card = cards[index]
        local hit = ISButton:new(0, 0, card.width, Creator.fontHeight(UIFont.Small) + Creator.px(14), "", card, function()
            Ux.toggleFold(card)
        end)
        hit:initialise()
        hit:instantiate()
        hit.displayBackground = false
        hit.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
        hit.borderColor = { r = 0, g = 0, b = 0, a = 0 }
        card:addChild(hit)
        Creator.addTooltip(hit, "Click to fold or unfold this block.")
        card.uxFold = { open = Creator.uxFolds[key] == true, key = key, hit = hit }
    end
    Ux.layoutFolds(page)
end

function Ux.installColumns(window)
    local roster, px = window.rosterPane, Creator.px
    if roster == nil then return end
    if window.rosterFaction ~= nil then window.rosterFaction:setVisible(false) end
    window.uxAllColumns = Creator.uxAllColumns == true
    local more, less = "MORE COLUMNS", "FEWER COLUMNS"
    local width = math.max(Creator.textWidth(more, UIFont.Small), Creator.textWidth(less, UIFont.Small)) + px(22)
    local button
    button = Creator.addButton(roster, roster.width - px(12) - width, px(4), width,
        window.uxAllColumns and less or more, function()
            window.uxAllColumns = not window.uxAllColumns
            Creator.uxAllColumns = window.uxAllColumns
            local text = window.uxAllColumns and less or more
            button.fullTitle = text
            button:setTitle(text)
        end)
    button.uxStyled = true
    window.uxColumnsButton = button
    Creator.addTooltip(button, "Show behavior, ammo, outfit sets and spawn weight in the member table.")
    local prior = window.applyWorkbenchLayout
    if prior ~= nil then
        window.applyWorkbenchLayout = function(factionW, rosterW)
            local result = prior(factionW, rosterW)
            button:setX(window.rosterPane.width - px(12) - button.width)
            return result
        end
    end
end

function Ux.installPanes(window)
    for _, pane in ipairs({ window.factionPane, window.rosterPane, window.profilePane, window.avatarPreviewPane }) do
        if pane ~= nil then pane.borderColor = { r = 0, g = 0, b = 0, a = 0 } end
    end
end

function Ux.syncTabs(window)
    local ux = window.ux
    if ux == nil then return end
    local key = tostring(window.profilePage) .. tostring(window.currentProfile ~= nil)
    if ux.tabKey ~= key then
        ux.tabKey = key
        Ux.shiftPages(window)
    end
end

local stages = Ux.stages
table.insert(stages, #stages, "installTabs")
table.insert(stages, #stages, "installFolds")
table.insert(stages, #stages, "installColumns")
table.insert(stages, #stages, "installPanes")

return Ux
