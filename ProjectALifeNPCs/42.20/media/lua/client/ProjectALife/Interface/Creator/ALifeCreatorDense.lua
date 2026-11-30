require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Interface/Creator/ALifeCreatorUxTabs"

ProjectALife = ProjectALife or {}

local Creator = ProjectALife.CreatorScreen
local Ux = Creator.ux
local Dense = { base = {}, icons = {}, iconCount = 0, layouts = {}, layoutCount = 0 }
ProjectALife.CreatorDense = Dense
Creator.dense = Dense

Dense.row = "creatorui_dense"
Dense.defaultRatio = 0.34
Dense.tints = { "optSelect", "optImportant", "green", "amber", "optCream" }
Dense.specNarrow = { { "member", 0.36 }, { "role", 0.20 }, { "weapon", 0.44 } }
Dense.specMid = { { "member", 0.28 }, { "role", 0.16 }, { "behavior", 0.18 }, { "weapon", 0.38 } }
Dense.specWide = { { "member", 0.22 }, { "role", 0.12 }, { "behavior", 0.14 }, { "weapon", 0.24 },
    { "ammo", 0.12 }, { "sets", 0.08 }, { "weight", 0.08 } }
Dense.heads = { member = "MEMBER", role = "ROLE", behavior = "BEHAVIOR", weapon = "WEAPON", ammo = "AMMO",
    sets = "SETS", weight = "WT" }

function Dense.on()
    local experiments = ProjectALife.Experiments
    return type(experiments) == "table" and experiments.enabled(Dense.row) == true
end

function Dense.clamp(value, low, high)
    return math.max(low, math.min(high, value))
end

function Dense.tier(width, height, scale)
    scale = scale or 1
    local w, h = width / scale, height / scale
    if w < 1500 or h < 780 then return "compact" end
    if w < 2200 then return "normal" end
    if w < 3000 then return "wide" end
    return "ultra"
end

function Dense.widths(pageW, gap, draggedRoster)
    local px = Creator.px
    local profile = Dense.clamp(math.floor(pageW * 0.40), px(640), px(1500))
    local rest = pageW - gap * 2 - profile
    local settings = Dense.clamp(math.floor(rest * 0.36), px(260), px(700))
    local roster = rest - settings
    if draggedRoster ~= nil then
        roster = Dense.clamp(draggedRoster, px(300), pageW - gap * 2 - settings - px(520))
        profile = pageW - gap * 2 - settings - roster
    end
    return settings, roster, profile
end

function Dense.previewWidth(profileW, current)
    local px = Creator.px
    return math.max(current, Dense.clamp(math.floor(profileW * 0.38), px(210), px(560)))
end

function Dense.memberRowHeight()
    return math.max(Creator.px(56), Creator.fontHeight(UIFont.Small) * 2 + Creator.px(16))
end

function Dense.cardStep()
    return math.max(Creator.px(68), Creator.fontHeight(UIFont.Small) * 3 + Creator.px(14)) + Creator.px(4)
end

function Dense.folderStep()
    return Creator.rowHeight(25) + Creator.px(8)
end

function Dense.folderIdOf(factionId)
    local folders = ProjectALife.CreatorFolders
    if factionId ~= nil and folders ~= nil and type(folders.folderForFaction) == "function" then
        local folder = folders.folderForFaction(factionId)
        if folder ~= nil then return folder.id end
    end
    return nil
end

function Dense.tint(c, folderId)
    local folders = ProjectALife.CreatorFolders
    if folderId == nil or folderId == "" or (folders ~= nil and folderId == folders.unfiledId) then return c.faint end
    local text, sum = tostring(folderId), 0
    for index = 1, #text do sum = sum + string.byte(text, index) * index end
    return c[Dense.tints[sum % #Dense.tints + 1]] or c.dim
end

function Dense.warnTone(c)
    return c.optImportant or c.amber
end

function Dense.riskTone(c)
    return c.optRisky or c.red
end

function Dense.iconFor(fullType)
    local hit = Dense.icons[fullType]
    if hit ~= nil then
        if hit == false then return nil end
        return hit
    end
    local texture = false
    if type(instanceItem) == "function" then
        pcall(function()
            local item = instanceItem(fullType)
            if item ~= nil then texture = item:getTexture() or item:getTex() or false end
        end)
    end
    if Dense.iconCount > 300 then Dense.icons, Dense.iconCount = {}, 0 end
    Dense.icons[fullType] = texture
    Dense.iconCount = Dense.iconCount + 1
    if texture == false then return nil end
    return texture
end

function Dense.buildInfo(record)
    record = type(record) == "table" and record or {}
    local general = type(record.general) == "table" and record.general or {}
    local weapons = type(record.weapons) == "table" and record.weapons or {}
    local info = { name = Creator.safeText(general.name), rank = Creator.safeText(general.rank) }
    local role = Creator.safeText(general.role)
    if role ~= "" and not Ux.defaultRole[string.lower(role)] then info.role = role end
    info.behavior = ProjectALife.UI2Theme.behaviorWord(Creator.safeText(general.behaviorProfile or "seek_destroy"))
    local weapon = Creator.firstPoolChoice(weapons.primary)
    info.kind = "Firearm"
    if weapon == nil or weapon == "none" then weapon, info.kind = Creator.firstPoolChoice(weapons.melee), "Melee" end
    if weapon == nil or weapon == "none" then weapon, info.kind = nil, "None" end
    info.weaponName = "Unarmed"
    if weapon ~= nil then
        info.weaponName = Creator.shortItemName(weapon)
        info.icon = Dense.iconFor(weapon)
    end
    info.ammo, info.note = Ux.ammoText(record)
    local label = Creator.memberStatus(record)
    if label ~= "ACTIVE" then info.status = label end
    info.outfits = Ux.outfitCount(record)
    info.weight = tonumber(general.spawnWeight) or 1
    return info
end

function Dense.factionStats(record, profiles)
    local stats = { members = 0, ranged = 0, melee = 0, issues = 0, enabled = true }
    for _, profile in ipairs(profiles or {}) do
        if type(profile) == "table" then
            stats.members = stats.members + 1
            if Creator.profileMatchesRosterFilter(profile, "ranged") then stats.ranged = stats.ranged + 1 end
            if Creator.profileMatchesRosterFilter(profile, "melee") then stats.melee = stats.melee + 1 end
            if Creator.memberStatus(profile) ~= "ACTIVE" then stats.issues = stats.issues + 1 end
        end
    end
    local spawn = type(record) == "table" and type(record.spawn) == "table" and record.spawn or {}
    stats.enabled = spawn.enabled ~= false
    local policy = ProjectALife.PartyPolicy
    if type(policy) == "table" and type(policy.weight) == "function" then stats.odds = policy.weight(spawn.odds) end
    stats.first, stats.last = tonumber(spawn.firstDay), tonumber(spawn.lastDay)
    return stats
end

function Dense.dayText(first, last)
    local start = first or 0
    if last ~= nil then return "d" .. tostring(start) .. "-" .. tostring(last) end
    return "d" .. tostring(start) .. "+"
end

function Dense.statLine(stats)
    return tostring(stats.members) .. " NPC  " .. tostring(stats.ranged) .. " ranged  " .. tostring(stats.melee) .. " melee"
end

function Dense.scheduleLine(stats)
    local text = ""
    if not stats.enabled then text = "OFF  " end
    if stats.odds ~= nil then text = text .. "wt " .. tostring(stats.odds) .. "  " end
    return text .. Dense.dayText(stats.first, stats.last)
end

function Dense.emptyFor(window, area)
    local query = ""
    if area == "factions" then
        if window.factionSearch ~= nil then query = tostring(window.factionSearch:getText() or "") end
        if query ~= "" then return "none_found", ProjectALife.Text.ui("No faction matches"), ProjectALife.Text.ui("Clear the search or press NEW"), "clear" end
        return "none_yet", ProjectALife.Text.ui("No factions yet"), ProjectALife.Text.ui("Press NEW to make the first one"), "new"
    end
    if window.currentFaction == nil then
        return "no_faction", ProjectALife.Text.ui("No faction selected"), ProjectALife.Text.ui("Pick one on the left or press NEW"), "new"
    end
    if window.profileSearch ~= nil then query = tostring(window.profileSearch:getText() or "") end
    local filter = window.rosterFilter or "all"
    if query ~= "" or filter ~= "all" then
        if filter == "issues" and query == "" then
            return "no_issues", ProjectALife.Text.ui("No loadout issues"), ProjectALife.Text.ui("Every member has a weapon and ammo"), "showall"
        end
        return "no_match", ProjectALife.Text.ui("No members match"), ProjectALife.Text.ui("Clear the filter to see everyone"), "showall"
    end
    return "no_members", ProjectALife.Text.ui("No members in this faction yet"), ProjectALife.Text.ui("Add the first one"), "member"
end

function Dense.actionTitle(action)
    if action == "new" then return "+ NEW FACTION" end
    if action == "member" then return "+ NEW MEMBER" end
    if action == "clear" then return "CLEAR SEARCH" end
    return "SHOW ALL"
end

function Dense.runAction(window, action)
    if action == "new" and window.newFactionButton ~= nil then
        local button = window.newFactionButton
        return button.onclick(button.target, button)
    end
    if action == "member" and window.newMemberButton ~= nil then
        local button = window.newMemberButton
        return button.onclick(button.target, button)
    end
    if action == "clear" and window.factionSearch ~= nil then
        window.factionSearch:setText("")
        return Creator.rebuildFactionCards(window)
    end
    if action == "showall" then
        if window.profileSearch ~= nil then window.profileSearch:setText("") end
        local button = window.rosterFilterButtons and window.rosterFilterButtons.all
        if button ~= nil then return button.onclick(button.target, button) end
        window.rosterFilter = "all"
        return Creator.rebuildProfileCards(window)
    end
end

function Dense.chip(el, x, y, text, tone, fill, maxW)
    local px, fh = Creator.px, Creator.fontHeight(UIFont.Small)
    local w = Creator.textWidth(text, UIFont.Small) + px(12)
    if maxW ~= nil and w > maxW then
        if maxW < px(30) then return 0 end
        text = Creator.fitText(text, UIFont.Small, maxW - px(12))
        w = maxW
    end
    local h = fh + px(4)
    if fill then el:drawRect(x, y, w, h, 0.18, tone.r, tone.g, tone.b) end
    el:drawRectBorder(x, y, w, h, 0.7, tone.r, tone.g, tone.b)
    el:drawText(text, x + px(6), y + px(2), tone.r, tone.g, tone.b, 1, UIFont.Small)
    return w
end

function Dense.back(el, selected, hover, odd, tone)
    local c, px = Ux.theme(), Creator.px
    local accent = c.optSelect or Creator.palette.ROSE
    local w, h = el.width, el.height
    if selected then
        el:drawRect(0, 0, w, h, 0.16, accent.r, accent.g, accent.b)
        el:drawRect(0, 0, px(3), h, 1, accent.r, accent.g, accent.b)
    else
        if odd then el:drawRect(0, 0, w, h, 0.22, c.raised.r, c.raised.g, c.raised.b) end
        if hover then el:drawRect(0, 0, w, h, 0.08, c.text.r, c.text.g, c.text.b) end
        if tone ~= nil then el:drawRect(0, px(4), px(3), h - px(8), 0.8, tone.r, tone.g, tone.b) end
    end
    el:drawRect(px(6), h - 1, w - px(12), 1, 0.5, c.line.r, c.line.g, c.line.b)
end

function Dense.memberLayout(width, all, rowH)
    local px = Creator.px
    local key = tostring(width) .. (all and "a" or "b") .. tostring(rowH) .. tostring(Creator.uiScale)
    local hit = Dense.layouts[key]
    if hit ~= nil then return hit end
    local x0 = rowH - px(10) + px(16)
    local statusW = px(96)
    local rest = math.max(px(120), width - x0 - statusW - px(8))
    local spec = Dense.specNarrow
    if all or width >= px(860) then spec = Dense.specWide elseif width >= px(560) then spec = Dense.specMid end
    local cols, x = {}, x0
    for _, entry in ipairs(spec) do
        local w = math.floor(rest * entry[2])
        cols[#cols + 1] = { id = entry[1], x = x, w = w }
        x = x + w
    end
    local layout = { cols = cols, statusX = width - statusW, statusW = statusW, icon = rowH - px(18) }
    if Dense.layoutCount > 40 then Dense.layouts, Dense.layoutCount = {}, 0 end
    Dense.layouts[key] = layout
    Dense.layoutCount = Dense.layoutCount + 1
    return layout
end

function Dense.drawMemberRow(self)
    local c, px = Ux.theme(), Creator.px
    local owner, record = self.owner, self.record
    local selected = owner.currentProfile ~= nil and owner.currentProfile.id == record.id
    local hover = self.openButton ~= nil and self.openButton:isMouseOver()
    local rowH = self.height
    local odd = math.floor(self.y / (rowH + px(4)) + 0.5) % 2 == 1
    local faction = owner.currentFaction
    if self.denseTint == nil then self.denseTint = Dense.tint(c, Dense.folderIdOf(faction and faction.id or nil)) end
    Dense.back(self, selected, hover, odd, self.denseTint)
    local info = self.denseInfo
    local now = Ux.now()
    if info == nil or now - info.at > 1500 then
        info = Dense.buildInfo(record)
        info.at = now
        self.denseInfo = info
    end
    local fh = Creator.fontHeight(UIFont.Small)
    local top = math.floor((rowH - fh * 2) / 2)
    local layout = Dense.memberLayout(self.width, owner.uxAllColumns, rowH)
    for _, col in ipairs(layout.cols) do
        local room = col.w - px(8)
        local id = col.id
        if id == "member" then
            self:drawText(Creator.fitText(info.name, UIFont.Small, room), col.x, top, c.text.r, c.text.g, c.text.b, 1, UIFont.Small)
            if info.rank ~= "" then
                self:drawText(Creator.fitText(info.rank, UIFont.Small, room), col.x, top + fh, c.faint.r, c.faint.g, c.faint.b, 1, UIFont.Small)
            end
        elseif id == "role" then
            if info.role ~= nil then
                Dense.chip(self, col.x, math.floor((rowH - fh - px(4)) / 2), info.role, c.dim, false, room)
            end
        elseif id == "behavior" then
            self:drawText(Creator.fitText(info.behavior, UIFont.Small, room), col.x, top, c.dim.r, c.dim.g, c.dim.b, 1, UIFont.Small)
            self:drawText(info.kind == "None" and "" or info.kind, col.x, top + fh, c.faint.r, c.faint.g, c.faint.b, 1, UIFont.Small)
        elseif id == "weapon" then
            local textX = col.x
            if info.icon ~= nil then
                local size = layout.icon
                self:drawRect(col.x, math.floor((rowH - size) / 2), size, size, 0.5, c.raised.r, c.raised.g, c.raised.b)
                self:drawTextureScaledAspect2(info.icon, col.x + px(2), math.floor((rowH - size) / 2) + px(2), size - px(4), size - px(4), 1, 1, 1, 1)
                textX = col.x + size + px(6)
                room = room - size - px(6)
            end
            self:drawText(Creator.fitText(info.weaponName, UIFont.Small, room), textX, top, c.text.r, c.text.g, c.text.b, 1, UIFont.Small)
            local line = info.kind == "Melee" and "melee" or (string.lower(info.ammo) .. "  " .. info.note)
            if info.kind == "None" then line = "no weapon" end
            self:drawText(Creator.fitText(line, UIFont.Small, room), textX, top + fh, c.faint.r, c.faint.g, c.faint.b, 1, UIFont.Small)
        elseif id == "ammo" then
            self:drawText(Creator.fitText(info.ammo, UIFont.Small, room), col.x, top, c.dim.r, c.dim.g, c.dim.b, 1, UIFont.Small)
            self:drawText(Creator.fitText(info.note, UIFont.Small, room), col.x, top + fh, c.faint.r, c.faint.g, c.faint.b, 1, UIFont.Small)
        elseif id == "sets" then
            self:drawText(tostring(info.outfits), col.x, top, c.dim.r, c.dim.g, c.dim.b, 1, UIFont.Small)
        elseif id == "weight" then
            self:drawText(tostring(info.weight), col.x, top, c.dim.r, c.dim.g, c.dim.b, 1, UIFont.Small)
        end
    end
    local mid = math.floor(rowH / 2)
    if info.status ~= nil then
        local tone = info.status == "NO AMMO" and Dense.riskTone(c) or Dense.warnTone(c)
        Dense.chip(self, layout.statusX, mid - math.floor((fh + px(4)) / 2), info.status, tone, true, layout.statusW - px(6))
    else
        Ux.statusDot(self, layout.statusX + px(4), mid, false)
    end
end

function Dense.drawMemberHead(self)
    local c, px = Ux.theme(), Creator.px
    local window = self.owner
    local rowH = Dense.memberRowHeight()
    local layout = Dense.memberLayout(self.width, window ~= nil and window.uxAllColumns, rowH)
    for _, col in ipairs(layout.cols) do
        local x = col.x
        if col.id == "weapon" then x = x + layout.icon + px(6) end
        self:drawText(Creator.fitText(Dense.heads[col.id], UIFont.Small, col.w - px(6)), x, px(2), c.faint.r, c.faint.g, c.faint.b, 1, UIFont.Small)
    end
    if window ~= nil and (window.rosterIssueCount or 0) > 0 then
        self:drawText(ProjectALife.Text.ui("STATUS"), layout.statusX, px(2), c.faint.r, c.faint.g, c.faint.b, 1, UIFont.Small)
    end
    self:drawRect(0, self.height - 1, self.width, 1, 0.6, c.line.r, c.line.g, c.line.b)
end

function Dense.drawFactionCard(self)
    local c, palette, px = Ux.theme(), Creator.palette, Creator.px
    local owner, record = self.owner, self.record
    local selected = owner.currentFaction ~= nil and owner.currentFaction.id == record.id
    local dragging = owner.factionDrag ~= nil and owner.factionDrag.active and owner.factionDrag.factionId == record.id
    if self.denseTint == nil then self.denseTint = Dense.tint(c, self.folderId) end
    Dense.back(self, selected, self.openButton ~= nil and self.openButton:isMouseOver(), false, self.denseTint)
    if owner.factionDrag ~= nil and owner.factionDrag.active and Creator.factionOrderDropTarget(owner) == record.id then
        self:drawRect(0, 0, self.width, px(2), 1, palette.ROSE.r, palette.ROSE.g, palette.ROSE.b)
    end
    if dragging then self:drawRect(0, 0, self.width, self.height, 0.4, 0, 0, 0) end
    local fh = Creator.fontHeight(UIFont.Small)
    local top = math.floor((self.height - fh * 3) / 2)
    local portraitW = self.portraitWidth or px(36)
    if not self.portrait then
        self:drawRect(px(9), px(7), portraitW, self.height - px(14), 0.75, c.raised.r, c.raised.g, c.raised.b)
        self:drawRect(px(9) + math.floor(portraitW * 0.3), px(13), math.floor(portraitW * 0.4), math.floor(portraitW * 0.35), 0.75,
            c.hair.r, c.hair.g, c.hair.b)
    end
    local textX = px(9) + portraitW + px(10)
    local general = type(record.general) == "table" and record.general or {}
    local status, count = Creator.factionSeasonStatus(record)
    local statusW = Creator.textWidth(status, UIFont.Small)
    local tone = count == 4 and c.faint or Dense.warnTone(c)
    self:drawTextRight(status, self.width - px(8), top, tone.r, tone.g, tone.b, 1, UIFont.Small)
    self:drawText(Creator.fitText(Creator.safeText(general.name), UIFont.Small, self.width - textX - statusW - px(20)),
        textX, top, c.text.r, c.text.g, c.text.b, 1, UIFont.Small)
    local presets = #(self.profiles or {})
    local meta = Creator.safeText(general.category) .. "  -  " .. tostring(presets) .. (presets == 1 and " preset" or " presets")
    if type(record.spawn) == "table" and record.spawn.visitorOnly == true then meta = meta .. "  -  visitor" end
    local now = Ux.now()
    local cache = self.denseStats
    if cache == nil or now - cache.at > 1000 then
        local stats = Dense.factionStats(record, self.profiles)
        cache = { at = now, left = Dense.statLine(stats), issues = stats.issues, right = Dense.scheduleLine(stats) }
        if stats.issues > 0 then cache.issueText = tostring(stats.issues) .. (stats.issues == 1 and " issue" or " issues") end
        self.denseStats = cache
    end
    local metaRoom = self.width - textX - px(12)
    if cache.issueText ~= nil then
        local warn = Dense.warnTone(c)
        self:drawTextRight(cache.issueText, self.width - px(8), top + fh, warn.r, warn.g, warn.b, 1, UIFont.Small)
        metaRoom = metaRoom - Creator.textWidth(cache.issueText, UIFont.Small) - px(10)
    end
    self:drawText(Creator.fitText(meta, UIFont.Small, metaRoom), textX, top + fh, c.faint.r, c.faint.g, c.faint.b, 1, UIFont.Small)
    local y3 = top + fh * 2
    local rightW = Creator.textWidth(cache.right, UIFont.Small)
    self:drawTextRight(cache.right, self.width - px(8), y3, c.faint.r, c.faint.g, c.faint.b, 1, UIFont.Small)
    local room = self.width - textX - rightW - px(20)
    self:drawText(Creator.fitText(cache.left, UIFont.Small, room), textX, y3, c.dim.r, c.dim.g, c.dim.b, 1, UIFont.Small)
    if dragging then
        self:drawTextRight(ProjectALife.Text.ui("MOVING"), self.width - px(8), top + fh, palette.ROSE.r, palette.ROSE.g, palette.ROSE.b, 1, UIFont.Small)
    end
end

function Dense.drawFolderHeader(self)
    local c, px = Ux.theme(), Creator.px
    Dense.base.drawFolderHeader(self)
    if self.denseTint == nil then self.denseTint = Dense.tint(c, self.folderId) end
    local tone = self.denseTint
    self:drawRect(0, 0, self.width, self.height, 0.05, tone.r, tone.g, tone.b)
    self:drawRect(px(1), px(4), px(3), self.height - px(8), 0.9, tone.r, tone.g, tone.b)
end

function Dense.paneBack(pane, accentTone)
    local c, px = Ux.theme(), Creator.px
    pane:drawRect(0, 0, pane.width, pane.height, 0.30, c.panel.r, c.panel.g, c.panel.b)
    pane:drawRectBorder(0, 0, pane.width, pane.height, 0.55, c.line.r, c.line.g, c.line.b)
    pane:drawRect(0, 0, px(40), px(2), 1, accentTone.r, accentTone.g, accentTone.b)
end

function Dense.cached(holder, field, key, build)
    local hit = holder[field]
    if hit ~= nil and hit.key == key then return hit.value end
    local value = build()
    holder[field] = { key = key, value = value }
    return value
end

function Dense.headRoom(window, pane, labelName, rightBound)
    local x = Creator.px(12) + Creator.textWidth(labelName, UIFont.Small) + Creator.px(16)
    return x, math.max(0, rightBound - x)
end

function Dense.drawFactionPane(pane, window)
    local c, px = Ux.theme(), Creator.px
    Dense.paneBack(pane, c.optSelect or c.accent)
    local catalog = window.catalog
    local count = catalog and catalog.factionOrder and #catalog.factionOrder or 0
    local folders = ProjectALife.CreatorFolders
    local folderCount = folders ~= nil and folders.folders ~= nil and #folders.folders or 0
    local text = Dense.cached(pane, "denseHead", tostring(count) .. "|" .. tostring(folderCount), function()
        return tostring(count) .. (count == 1 and " faction  " or " factions  ") .. tostring(folderCount) .. (folderCount == 1 and " folder" or " folders")
    end)
    local x, room = Dense.headRoom(window, pane, "FACTION LIST", pane.width - px(12))
    if room > px(60) and not ProjectALife.UI2Theme.plainText() then
        pane:drawTextRight(Creator.fitText(text, UIFont.Small, room), pane.width - px(12), px(9), c.faint.r, c.faint.g, c.faint.b, 1, UIFont.Small)
    end
end

function Dense.rosterStats(window)
    local faction = window.currentFaction
    if faction == nil then return nil end
    local now = Ux.now()
    local hold = window.denseRoster
    if hold ~= nil and hold.id == faction.id and now - hold.at < 1000 then return hold end
    local cache = window.rosterCache
    local list = cache and cache.byFaction and cache.byFaction[faction.id] or {}
    local stats = Dense.factionStats(faction, list)
    hold = { id = faction.id, at = now, stats = stats }
    local parts = ProjectALife.UI2Theme.plainText() and {} or { tostring(stats.ranged) .. " ranged", tostring(stats.melee) .. " melee" }
    if stats.issues > 0 then parts[#parts + 1] = tostring(stats.issues) .. (stats.issues == 1 and " issue" or " issues") end
    hold.text = table.concat(parts, "  ")
    window.denseRoster = hold
    return hold
end

function Dense.drawRosterPane(pane, window)
    local c, px = Ux.theme(), Creator.px
    Dense.paneBack(pane, c.optSelect or c.accent)
    local hold = Dense.rosterStats(window)
    if hold ~= nil and window.rosterHeader ~= nil then
        local bound = pane.width - px(12)
        if window.uxColumnsButton ~= nil then bound = window.uxColumnsButton.x - px(8) end
        local x, room = Dense.headRoom(window, pane, window.rosterHeader.name or "", bound)
        if room > px(70) then
            local tone = hold.stats.issues > 0 and Dense.warnTone(c) or c.faint
            pane:drawText(Creator.fitText(hold.text, UIFont.Small, room), x, px(9), tone.r, tone.g, tone.b, 1, UIFont.Small)
        end
    end
    if window.profilePageLabel ~= nil and window.rosterNarrowButton ~= nil then
        local total = window.profileFilteredCount or 0
        local text = Dense.cached(pane, "denseFoot", tostring(total) .. "|" .. tostring(window.profilePageCount), function()
            return tostring(total) .. " shown"
        end)
        local left = window.profilePageLabel.x + Creator.textWidth(window.profilePageLabel.name or "", UIFont.Small) + px(14)
        local right = window.rosterNarrowButton.x - px(10)
        if right - left > Creator.textWidth(text, UIFont.Small) then
            pane:drawText(text, left, window.profilePageLabel.y, c.faint.r, c.faint.g, c.faint.b, 1, UIFont.Small)
        end
    end
end

function Dense.drawProfilePane(pane, window)
    local c, px = Ux.theme(), Creator.px
    Dense.paneBack(pane, c.optSelect or c.accent)
    local fh = Creator.fontHeight(UIFont.Small)
    local record, faction = window.currentProfile, window.currentFaction
    if record == nil then
        if window.profileEmptyHint ~= nil then
            local want = faction == nil and ProjectALife.Text.ui("No faction selected: pick one or press NEW")
                or ProjectALife.Text.ui("Choose a preset from the roster, or create a new member for this faction.")
            if window.profileEmptyHint.name ~= want then window.profileEmptyHint:setName(want) end
        end
        return
    end
    local y = px(48) + Creator.lift() * 2
    local idW = window.profileId ~= nil and window.profileId:getIsVisible() and Creator.textWidth(window.profileId.name or "", UIFont.Small) or 0
    local x = px(12) + idW + px(16)
    local bound = (window.previousMemberButton ~= nil and window.previousMemberButton.x or pane.width) - px(10)
    local info = Dense.cached(pane, "denseInfo", tostring(record.id) .. "|" .. tostring(math.floor(Ux.now() / 1500)), function()
        return Dense.buildInfo(record)
    end)
    local h = fh + px(4)
    if faction ~= nil and x < bound then
        local tone = Dense.tint(c, Dense.folderIdOf(faction.id))
        x = x + Dense.chip(pane, x, y, Creator.safeText(faction.general and faction.general.name), tone, true, bound - x) + px(6)
    end
    if info.role ~= nil and x < bound then
        x = x + Dense.chip(pane, x, y, info.role, c.dim, false, bound - x) + px(6)
    end
    if x < bound - px(60) then
        if info.icon ~= nil then
            pane:drawTextureScaledAspect2(info.icon, x, y - px(2), h + px(4), h + px(4), 1, 1, 1, 1)
            x = x + h + px(10)
        end
        local line = info.weaponName
        if info.kind == "Firearm" then line = line .. "  " .. string.lower(info.ammo) end
        local fit = Creator.fitText(line, UIFont.Small, bound - x)
        pane:drawText(fit, x, y + px(2), c.dim.r, c.dim.g, c.dim.b, 1, UIFont.Small)
        x = x + Creator.textWidth(fit, UIFont.Small) + px(12)
    end
    if x < bound - px(50) and not ProjectALife.UI2Theme.plainText() then
        local text = tostring(info.outfits) .. (info.outfits == 1 and " outfit set" or " outfit sets")
        pane:drawText(Creator.fitText(text, UIFont.Small, bound - x), x, y + px(2), c.faint.r, c.faint.g, c.faint.b, 1, UIFont.Small)
    end
end

function Dense.wrap(pane, window, draw)
    if pane == nil then return end
    local prior = pane.prerender
    pane.prerender = function(self)
        prior(self)
        draw(self, window)
    end
end

function Dense.installEmpty(window, area, key, stateKey)
    local holder = window[area]
    if holder == nil then return end
    local button
    button = Creator.addButton(holder, math.floor(holder.width / 2) - Creator.px(80), Creator.px(72), Creator.px(160), "+ NEW FACTION",
        function() Dense.runAction(window, button.denseAction) end, true)
    button:setVisible(false)
    window[stateKey] = button
    holder.prerender = function(self)
        ISPanel.prerender(self)
        local count = #(window[key] or {})
        if area == "profileCardsArea" then count = window.profileFilteredCount or 0 end
        if count > 0 then
            if button:getIsVisible() then button:setVisible(false) end
            return
        end
        local c, px = Ux.theme(), Creator.px
        local kind, title, hint, action = Dense.emptyFor(window, area == "profileCardsArea" and "members" or "factions")
        if window.catalog == nil and area ~= "profileCardsArea" then return end
        local y = math.max(px(24), math.min(px(64), math.floor(self.height / 4)))
        self:drawTextCentre(title, self.width / 2, y, c.text.r, c.text.g, c.text.b, 1, UIFont.Small)
        self:drawTextCentre(hint, self.width / 2, y + Creator.fontHeight(UIFont.Small) + px(4), c.faint.r, c.faint.g, c.faint.b, 1, UIFont.Small)
        if button.denseKind ~= kind then
            button.denseKind, button.denseAction = kind, action
            local label = Dense.actionTitle(action)
            button.fullTitle = label
            button:setTitle(label)
        end
        button:setX(math.floor(self.width / 2) - math.floor(button.width / 2))
        button:setY(y + Creator.fontHeight(UIFont.Small) * 2 + px(16))
        if not button:getIsVisible() then button:setVisible(true) end
    end
end

function Ux.installDense(window)
    if not Dense.on() then return end
    window.dense = true
    Dense.wrap(window.factionPane, window, Dense.drawFactionPane)
    Dense.wrap(window.rosterPane, window, Dense.drawRosterPane)
    Dense.wrap(window.profilePane, window, Dense.drawProfilePane)
    Dense.installEmpty(window, "factionCardsArea", "factionCards", "denseFactionAction")
    Dense.installEmpty(window, "profileCardsArea", "profileCards", "denseRosterAction")
end

function Dense.install()
    local base = Dense.base
    local swaps = {
        drawMemberRow = Dense.drawMemberRow, drawMemberHead = Dense.drawMemberHead,
        drawFactionCard = Dense.drawFactionCard, drawFolderHeader = Dense.drawFolderHeader,
        memberRowHeight = Dense.memberRowHeight, cardStep = Dense.cardStep, folderStep = Dense.folderStep,
    }
    for name, replacement in pairs(swaps) do
        local original = Creator[name]
        base[name] = original
        Creator[name] = function(...)
            if Dense.on() then return replacement(...) end
            return original(...)
        end
    end
    local stages = Ux.stages
    table.insert(stages, #stages, "installDense")
end

Dense.install()

return Dense
