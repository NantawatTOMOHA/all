require "ProjectALife/Core/ALifeText"
require "ProjectALife/Interface/Creator/ALifeCreatorUx"

ProjectALife = ProjectALife or {}

local Creator = ProjectALife.CreatorScreen
local Ux = Creator.ux

Ux.demote = {
    ["+ NEW"] = true, ["+ NEW FACTION"] = true, ["OPEN SETTINGS"] = true, ["SYNC TO SERVER"] = true,
    ["+ NEW MEMBER"] = true, ["+"] = true, ["PREVIEW VARIATION"] = true, ["NATIVE"] = true, ["? HELP"] = true,
    ["CHOOSE HAIR"] = true, ["CHOOSE BEARD"] = true, ["CHOOSE"] = true, ["SUGGEST FIX"] = true,
    ["SET UP SPAWNING"] = true, ["SET UP SUPPORT"] = true, ["ADD TAG"] = true, ["PREVIEW"] = true,
    ["APPLY"] = true, ["DONE"] = true, ["CUSTOM COLOR"] = true, ["MODEL"] = true, ["EDIT"] = true,
    ["GENERATE THIS FACTION"] = true, ["FIREARM ATTACHMENTS"] = true, ["PLAYTEST VOICE"] = true,
    ["RESET ALL TO INHERIT"] = true, ["APPLY ABILITIES TO FACTION"] = true, ["REFRESH LIVE"] = true,
}
Ux.danger = { ["DELETE"] = true, ["RESET FACTIONS TO DEFAULT"] = true }

function Ux.mix(a, b, amount)
    return { r = a.r + (b.r - a.r) * amount, g = a.g + (b.g - a.g) * amount, b = a.b + (b.b - a.b) * amount, a = 1 }
end

function Ux.paint(button, background, over, border, text)
    button.backgroundColor = Ux.copy(background)
    button.backgroundColorMouseOver = Ux.copy(over)
    button.borderColor = Ux.copy(border)
    button.textColor = Ux.copy(text)
    if button.borderColorEnabled ~= nil then
        button.borderColorEnabled = Ux.copy(button.borderColor)
        button.backgroundColorEnabled = Ux.copy(button.backgroundColor)
    end
end

function Ux.stylePrimary(button)
    local palette = Creator.palette
    local fill = Ux.mix(palette.PANEL_BG, palette.ROSE, 0.85)
    Ux.paint(button, fill, palette.ROSE, palette.ROSE, palette.PANEL_BG)
end

function Ux.styleDanger(button)
    local palette = Creator.palette
    Ux.paint(button, palette.CONTROL_BG, Ux.mix(palette.CONTROL_BG, palette.DANGER, 0.3), palette.DANGER, palette.TEXT)
end

function Ux.styleButtons(window)
    Ux.each(window, function(node)
        local title = node.baseTitle or node.fullTitle
        if type(title) ~= "string" or node.uxStyled then return end
        if title == "SAVE NOW" then
            node.uxStyled = true
            Ux.stylePrimary(node)
        elseif Ux.danger[title] then
            node.uxStyled = true
            Ux.styleDanger(node)
        elseif Ux.demote[title] and node ~= window.emptyNewMemberButton then
            node.uxStyled = true
            Creator.styleButton(node, false)
        end
    end)
end

function Ux.disarm(button)
    if button.uxArmedUntil == nil then return false end
    button.uxArmedUntil = nil
    local saved = button.uxSaved
    if saved ~= nil then
        Ux.paint(button, saved.background, saved.over, saved.border, saved.text)
    end
    button:setTitle(button.uxIdleTitle or button.fullTitle)
    return true
end

function Ux.armTitle(button)
    local room = button.width - Creator.px(10)
    for _, candidate in ipairs({ "CLICK AGAIN TO CONFIRM", "CLICK TO CONFIRM", "CONFIRM?" }) do
        if Creator.textWidth(candidate, UIFont.Small) <= room then return candidate end
    end
    return "?"
end

function Ux.arm(button)
    local palette = Creator.palette
    button.uxSaved = {
        background = Ux.copy(button.backgroundColor), over = Ux.copy(button.backgroundColorMouseOver),
        border = Ux.copy(button.borderColor), text = Ux.copy(button.textColor),
    }
    button.uxIdleTitle = button.fullTitle
    button.uxArmedUntil = Ux.now() + 3000
    Ux.paint(button, Ux.mix(palette.CONTROL_BG, palette.DANGER, 0.55), palette.DANGER, palette.DANGER, palette.TEXT)
    button:setTitle(Ux.armTitle(button))
end

function Ux.disarmAll(window)
    local any = false
    for _, button in ipairs(window.uxDanger or {}) do
        if Ux.disarm(button) then any = true end
    end
    return any
end

function Ux.confirmNow(open)
    if ISModalDialog == nil then return false end
    local original = ISModalDialog.new
    local captured = nil
    local inert = {
        initialise = function() end, addToUIManager = function() end,
        setAlwaysOnTop = function() end, bringToTop = function() end,
    }
    ISModalDialog.new = function(_, _, _, _, _, _, _, target, callback)
        captured = { target = target, callback = callback }
        return inert
    end
    local ok, failure = pcall(open)
    ISModalDialog.new = original
    if not ok then error(failure) end
    if captured == nil or captured.callback == nil then return false end
    captured.callback(captured.target, { internal = "YES" })
    return true
end

function Ux.multiplayerClient()
    return type(isClient) == "function" and isClient() == true
end

function Ux.snapshotProfile(window, id)
    local custom = ProjectALife.CustomProfiles.get(id)
    local factionId = window.currentFaction ~= nil and window.currentFaction.id or nil
    return { id = id, factionId = factionId, record = custom ~= nil and Creator.deepCopy(custom) or nil }
end

function Ux.undoProfile(window, snapshot)
    local profiles = ProjectALife.CustomProfiles
    profiles.restore(snapshot.id)
    if snapshot.record ~= nil then profiles.save(snapshot.record) end
    Creator.refreshFactions(window, snapshot.factionId)
    Creator.selectProfile(window, snapshot.id)
    if window.statusLabel ~= nil then window.statusLabel:setName(ProjectALife.Text.ui("NPC RESTORED")) end
end

function Ux.perform(window, kind)
    if kind == "profile" then
        local current = window.currentProfile
        if current == nil then return false end
        local id = current.id
        local snapshot = Ux.snapshotProfile(window, id)
        Ux.confirmNow(function() Creator.confirmDeleteProfile(window, id) end)
        if ProjectALife.CustomProfiles.isDeleted(id) and not Ux.multiplayerClient() then
            Ux.toast(window, "NPC deleted.", "UNDO", function() Ux.undoProfile(window, snapshot) end, 10)
        end
        return true
    end
    if kind == "faction" then
        local current = window.currentFaction
        if current == nil then return false end
        local id = current.id
        return Ux.confirmNow(function() Creator.confirmDeleteFaction(window, id) end)
    end
    return Ux.confirmNow(function() Creator.confirmResetFactions(window) end)
end

function Ux.resetNote()
    if Ux.multiplayerClient() then
        return ProjectALife.Text.ui("CLICK AGAIN TO RESET BUILT-IN FACTIONS AND FOLDERS - THE SERVER LIST IS REPLACED")
    end
    return ProjectALife.Text.ui("CLICK AGAIN TO RESET BUILT-IN FACTIONS AND FOLDERS - A .BACKUP.INI COPY IS KEPT")
end

function Ux.press(window, button, kind)
    local now = Ux.now()
    if button.uxArmedUntil ~= nil and now <= button.uxArmedUntil then
        Ux.disarm(button)
        Ux.perform(window, kind)
        return true
    end
    if kind == "profile" and window.currentProfile == nil then return false end
    if kind == "faction" and window.currentFaction == nil then return false end
    Ux.disarmAll(window)
    Ux.arm(button)
    if kind == "reset" and window.statusLabel ~= nil then
        window.statusLabel:setName(Ux.resetNote())
    end
    return true
end

function Ux.installSafety(window)
    window.uxDanger = {}
    local targets = {
        { window.deleteProfileButton, "profile" }, { window.deletePresetButton, "profile" },
        { window.deleteFactionButton, "faction" }, { window.resetFactionsButton, "reset" },
    }
    for _, spec in ipairs(targets) do
        local button, kind = spec[1], spec[2]
        if button ~= nil then
            window.uxDanger[#window.uxDanger + 1] = button
            button.onclick = function()
                Creator.playUiSound(button.fullTitle)
                Ux.press(window, button, kind)
            end
            local prior = button.render
            button.render = function(self)
                if self.uxArmedUntil ~= nil and Ux.now() > self.uxArmedUntil then Ux.disarm(self) end
                prior(self)
            end
            Creator.addTooltip(button, kind == "reset"
                and ProjectALife.Text.ui("Built-in factions go back to default and deleted ones come back. Built-in folders come back and built-in factions move back into them. Factions and folders you made yourself stay as they are. A single-player faction file is kept as a .backup.ini copy. Click twice within 3 seconds to confirm.")
                or "Click twice within 3 seconds to confirm."
                    .. (kind == "profile" and " An NPC delete can be undone right after." or ""))
        end
    end
end

return Ux
