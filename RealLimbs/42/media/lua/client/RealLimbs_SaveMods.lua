if not LoadGameScreen or type(LoadGameScreen.clickPlay) ~= "function" then return end

RealLimbsSaveMods = RealLimbsSaveMods or {}
local S = RealLimbsSaveMods
S.id = "RealLimbs"
S.asked = S.asked or {}
S.text = "Project Real Limbs\n\nThis save has a mod list of its own, and Project Real Limbs is not in it: in this save zombies react as "
    .. "in the base game. The main menu's mod list is for new games.\n\nTo add it: No, then select the save, MORE..., Choose Mods..., "
    .. "turn on Project Real Limbs and ZombieBuddy, and PLAY.\n\nLoad this save without Real Limbs?"

function S.lacks(item)
    local mods = item and item.activeMods
    if mods == nil then return false end
    local ok, on = pcall(function() return mods:isModActive(S.id) end)
    return ok and on == false
end

local original = S.original or LoadGameScreen.clickPlay
S.original = original

local function answer(screen, button)
    if button and button.internal == "YES" then original(screen) end
end

function LoadGameScreen:clickPlay(...)
    local ok, asking = pcall(function()
        local sel = self.listbox and self.listbox.items and self.listbox.items[self.listbox.selected]
        local item = sel and sel.item
        if not item or not S.lacks(item) then return false end
        local key = tostring(item.gameMode) .. "/" .. tostring(item.saveName)
        if S.asked[key] then return false end
        S.asked[key] = true
        local core = getCore()
        local w, h = 560, 300
        local d = ISModalDialog:new((core:getScreenWidth() - w) / 2, (core:getScreenHeight() - h) / 2, w, h, S.text, true, self, answer)
        d:initialise()
        d:addToUIManager()
        d:setAlwaysOnTop(true)
        if self.joyfocus then
            d.prevFocus = self.joyfocus.focus
            self.joyfocus.focus = d
            updateJoypadFocus(self.joyfocus)
        end
        S.dialog = d
        return true
    end)
    if ok and asking then return end
    return original(self, ...)
end

