require "ProjectALife/Interface/Creator/ALifeCreatorCore"
require "ProjectALife/UI2/ALifeUI2Chrome"
require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

local Creator = ProjectALife.CreatorScreen

local Ux = { measure = {}, measureCount = 0, keyed = {} }
Creator.ux = Ux

Ux.fallback = {
    ink = { 0.043, 0.045, 0.052 }, panel = { 0.078, 0.082, 0.090 }, raised = { 0.105, 0.110, 0.122 },
    line = { 0.250, 0.262, 0.285 }, text = { 0.940, 0.945, 0.950 }, dim = { 0.680, 0.700, 0.725 },
    faint = { 0.530, 0.540, 0.560 }, accent = { 0.20, 0.88, 0.95 }, heading = { 1.00, 0.72, 0.20 },
    frame = { 0.360, 0.380, 0.420 }, red = { 1.00, 0.27, 0.35 }, green = { 0.30, 0.90, 0.55 },
    accentDark = { 0.050, 0.150, 0.170 }, hair = { 0.48, 0.50, 0.53 }, optRisky = { 1.00, 0.353, 0.322 }, optSelect = { 0.184, 0.608, 1.00 }, optCream = { 1.00, 0.875, 0.576 },
    amber = { 1.00, 0.72, 0.20 },
}

Ux.stages = { "styleButtons", "installStrip", "installSafety", "installTips", "installSlots", "installLists", "installLayout", "installShapes" }

if Creator.rosterRatio == nil then Creator.rosterRatio = 0.34 end

function Ux.compactLayout(pageW, pageH)
    local scale = Creator.uiScale or 1
    return pageW / scale < 1500 or pageH / scale < 780
end

function Ux.now()
    if type(getTimestampMs) == "function" then return tonumber(getTimestampMs()) or 0 end
    return 0
end

function Ux.copy(color)
    if type(color) ~= "table" then return color end
    return { r = color.r, g = color.g, b = color.b, a = color.a or 1 }
end

function Ux.token(name, admin)
    local theme = ProjectALife.UI2Theme
    local palette = nil
    if type(theme) == "table" then
        if admin then palette = theme.admin else palette = theme.skin("creator") end
    end
    local live = nil
    if type(palette) == "table" then live = palette[name] end
    if type(live) == "table" and live.r ~= nil then return live.r, live.g, live.b end
    local fallback = Ux.fallback[name] or Ux.fallback.text
    return fallback[1], fallback[2], fallback[3]
end

function Ux.mixToken(a, b, amount)
    local ar, ag, ab = Ux.token(a)
    local br, bg, bb = Ux.token(b)
    return ar + (br - ar) * amount, ag + (bg - ag) * amount, ab + (bb - ab) * amount
end

function Ux.set(target, r, g, b)
    if type(target) ~= "table" then return end
    target.r, target.g, target.b = r, g, b
    if target.a == nil then target.a = 1 end
end

function Ux.beforeBuild()
    local theme = ProjectALife.UI2Theme
    if type(theme) == "table" and type(theme.refresh) == "function" then theme.refresh() end
    local palette = Creator.palette
    if type(palette) ~= "table" then return false end
    palette.HEADING = palette.HEADING or Creator.themed("text")
    palette.FRAME = palette.FRAME or Creator.themed("frame")
    palette.DANGER = palette.DANGER or Creator.themed("danger")
    palette.GOOD = palette.GOOD or Creator.themed("success")
    palette.WARN = palette.WARN or Creator.themed("important")
    Ux.set(palette.ROSE, Ux.token("optSelect"))
    Ux.set(palette.ROSE_DARK, Ux.mixToken("ink", "optSelect", 0.16))
    Ux.set(palette.PANEL_BG, Ux.token("ink"))
    Ux.set(palette.CARD_BG, Ux.token("panel"))
    Ux.set(palette.CONTROL_BG, Ux.token("raised"))
    Ux.set(palette.CONTROL_BORDER, Ux.token("line"))
    Ux.set(palette.TEXT, Ux.token("text"))
    Ux.set(palette.MUTED, Ux.token("dim"))
    Ux.set(palette.HEADING, Ux.mixToken("dim", "optCream", 0.35))
    Ux.set(palette.FRAME, Ux.token("line"))
    Ux.set(palette.DANGER, Ux.token("red"))
    Ux.set(palette.GOOD, Ux.token("dim"))
    Ux.set(palette.WARN, Ux.token("amber"))
    Ux.measure, Ux.measureCount = {}, 0
    return true
end

function Ux.each(node, visit, depth)
    depth = depth or 0
    if node == nil or depth > 24 then return end
    visit(node)
    for _, child in pairs(node.children or {}) do Ux.each(child, visit, depth + 1) end
end

function Ux.guarded()
    local experiments = ProjectALife.Experiments
    return type(experiments) ~= "table" or experiments.enabled("creatorfix_stageguard")
end

function Ux.afterBuild(window)
    window.ux = { builtAt = Ux.now(), failed = {} }
    for _, name in ipairs(Ux.stages) do
        local stage = Ux[name]
        if type(stage) == "function" then
            local ok, err = true, nil
            if Ux.guarded() then ok, err = pcall(stage, window) else stage(window) end
            if not ok then
                window.ux.failed[#window.ux.failed + 1] = name
                print("[ProjectALife] Creator UI stage " .. name .. " failed: " .. tostring(err))
            end
        end
    end
    Ux.showFailed(window)
end

function Ux.showFailed(window)
    local failed, pane = window.ux.failed, window.profilePane
    if #failed == 0 or pane == nil then return end
    local px = Creator.px
    local text = "UI part failed to load: " .. table.concat(failed, ", ") .. " (see console.txt)"
    window.uxErrorLabel = Creator.addLabel(pane, px(14), px(76) + Creator.lift() * 2, text, Creator.palette.DANGER,
        UIFont.Small, pane.width - px(28))
end

Ux.tipText = {
    ["NPC SETTINGS"] = "Edit the people in the selected faction: roster on the left, full editor on the right.",
    ["FACTION SETTINGS"] = "Edit the selected faction itself: identity, relations, spawning, behavior defaults, support and wardrobe.",
    ["IDENTITY"] = "Name, gender, tag, class and spawn weight.",
    ["APPEARANCE"] = "Skin, hair, beard, outfit sets and the clothing slots.",
    ["FACES"] = "Face choices for this NPC.",
    ["LOADOUT"] = "Weapons, attachments and magazines.",
    ["COMBAT"] = "Health, skills, damage, loot and combat support.",
    ["BEHAVIOR"] = "Behavior profile, doctrine and voice.",
    ["MODULES"] = "Per-NPC ability overrides. Empty means inherit from the faction.",
    ["RELATIONS"] = "How this faction treats the player and every other faction.",
    ["SPAWNING"] = "Where, when and how often this faction appears.",
    ["BEHAVIOR DEFAULTS"] = "Ability defaults for every member of this faction.",
    ["SUPPORT"] = "Backup calls: squad size, number of calls and allied factions.",
    ["WARDROBE BY SEASON"] = "Season outfits for the whole faction.",
    ["ROSTER"] = "Back to the faction list and member roster.",
    ["ALL"] = "Show every member.",
    ["RANGED"] = "Show members that carry a firearm.",
    ["MELEE"] = "Show members that carry a melee weapon.",
    ["<<"] = "Make the member list narrower.",
    [">>"] = "Make the member list wider.",
    ["<"] = "Previous page.",
    [">"] = "Next page.",
    ["NEW FOLDER"] = "Create a folder to group factions. Drag a faction onto a folder to file it.",
    ["+ NEW"] = "Create a new faction.",
    ["+ NEW FACTION"] = "Create a new faction.",
    ["+ NEW MEMBER"] = "Add a new NPC preset to the selected faction.",
    ["OPEN SETTINGS"] = "Open the settings of the selected faction.",
    ["DUPLICATE FACTION"] = "Copy the selected faction with all its NPC presets.",
    ["DUPLICATE NPC"] = "Copy the selected NPC preset.",
    ["DELETE"] = "Delete the selected item. Click twice within 3 seconds to confirm.",
    ["SYNC TO SERVER"] = "Send every Creator faction and NPC to the server (multiplayer admins).",
    ["CLOSE"] = "Close the Creator. Pending edits are saved first.",
    ["? HELP"] = "A short guide to every part of the Creator.",
    ["PREVIEW VARIATION"] = "Show the next enabled outfit set on the live model.",
    ["NATIVE"] = "Keep the authored color of the selected clothing item.",
    ["CUSTOM COLOR"] = "Pick any color for the selected clothing slot.",
}

function Ux.installTips(window)
    Ux.each(window, function(node)
        local title = node.baseTitle or node.fullTitle
        if type(title) ~= "string" or node.uxTipped then return end
        local text = Ux.tipText[string.upper(title)]
        if text == nil then
            local base = string.match(string.upper(title), "^ISSUES")
            if base then text = "Members with no weapon or no ammo. Click to show only them." end
        end
        if text == nil then return end
        if node.tooltipMap ~= nil or node.tooltip ~= nil then return end
        Creator.addTooltip(node, text)
        node.uxTipped = true
    end)
end

function Ux.fitSearch(window)
    local search, button = window.profileSearch, window.newMemberButton
    if search == nil or button == nil then return end
    local room = button.x - Creator.px(8) - search.x
    if room > Creator.px(60) and search.width ~= room then search:setWidth(room) end
end

function Ux.installLayout(window)
    Ux.fitSearch(window)
    local prior = window.applyWorkbenchLayout
    if prior ~= nil then
        window.applyWorkbenchLayout = function(factionW, rosterW)
            local result = prior(factionW, rosterW)
            Ux.fitSearch(window)
            return result
        end
    end
end

function Ux.cachedWidth(text, font)
    local key = tostring(font or 1) .. "|" .. tostring(text)
    local hit = Ux.measure[key]
    if hit ~= nil then return hit end
    local width = Ux.rawWidth(text, font)
    if Ux.measureCount > 3000 then Ux.measure, Ux.measureCount = {}, 0 end
    Ux.measure[key] = width
    Ux.measureCount = Ux.measureCount + 1
    return width
end

Ux.rawWidth = Creator.textWidth
Creator.textWidth = Ux.cachedWidth

function Ux.overlayOpen(window)
    return window.itemPicker ~= nil or window.appearancePicker ~= nil or window.folderDialog ~= nil
end

function Ux.closeOverlay(window)
    if window.itemPicker ~= nil then
        Creator.closeItemPicker(window)
        return true
    end
    if window.appearancePicker ~= nil then
        Creator.closeAppearancePicker(window)
        return true
    end
    if window.folderDialog ~= nil then
        Creator.closeFolderDialog(window)
        return true
    end
    return false
end

function Ux.searchFocused(window)
    for _, entry in ipairs({ window.factionSearch, window.profileSearch }) do
        if entry ~= nil and type(entry.isFocused) == "function" and entry:isFocused() then return true end
    end
    return false
end

function Ux.stepFaction(window, direction)
    local current, ordered = nil, {}
    for _, card in ipairs(window.factionCards or {}) do
        if card.record then ordered[#ordered + 1] = card.record.id end
    end
    for index, id in ipairs(ordered) do
        if window.currentFaction ~= nil and window.currentFaction.id == id then current = index end
    end
    if #ordered == 0 then return false end
    local target = (current or 0) + direction
    if target < 1 then target = #ordered elseif target > #ordered then target = 1 end
    return Creator.selectFaction(window, ordered[target]) ~= false
end

function Ux.handleKey(window, key)
    if type(Keyboard) ~= "table" then return false end
    if window.helpBox ~= nil then return false end
    if key == Keyboard.KEY_ESCAPE then
        if Ux.disarmAll ~= nil and Ux.disarmAll(window) then return true end
        return Ux.closeOverlay(window)
    end
    if key ~= Keyboard.KEY_UP and key ~= Keyboard.KEY_DOWN then return false end
    if Ux.overlayOpen(window) or Ux.searchFocused(window) then return false end
    local direction = key == Keyboard.KEY_UP and -1 or 1
    if window.rosterPane ~= nil and window.rosterPane:isMouseOver() and window.currentFaction ~= nil then
        return Creator.stepMember(window, direction) ~= false
    end
    if window.factionPane ~= nil and window.factionPane:isMouseOver() then
        return Ux.stepFaction(window, direction)
    end
    return false
end

Ux.priorKey = Creator.onKeyPressed

function Creator.onKeyPressed(key)
    local window = Creator.window
    if window ~= nil and window:getIsVisible() ~= false and Ux.handleKey(window, key) then return end
    if Ux.priorKey ~= nil then return Ux.priorKey(key) end
end

return Ux
