--[[
    Stay With Me: Sim Life - sandbox page tidy-up.
    Settings that don't apply to the "How you meet them" you picked are greyed out (and locked):
    Story find settings only for Story find, box rarity only for Surprise boxes,
    "Who they are" not for Surprise boxes (the box asks you when you open it).
]]
require "OptionScreens/SandboxOptions"

local STORY = { ["SWMLife.FindDelayHours"] = true, ["SWMLife.NextFindHours"] = true }
local BOXES = { ["SWMLife.LootChance"] = true }
local NOT_BOXES = { ["SWMLife.Who"] = true }

local function unusedSetGrey(label, control, grey)
    if grey then label:setColor(0.4, 0.4, 0.4) end
    pcall(function()
        if control.Type == "ISTextEntryBox" then
            local v = grey and 0.4 or 1
            control:getJavaObject():setTextColor(ColorInfo.new(v, v, v, 1))
            control:setEditable(not grey)
        elseif control.Type == "ISComboBox" then
            control.disabled = grey
        end
    end)
end

-- the screen's page panel is private to the game's file, so we tidy each page as it's made.
-- Settings that don't apply are HIDDEN, and the rest move up so there are no gaps.
local function tidy(panel)
    local meet = panel.controls and panel.controls["SWMLife.MeetMode"]
    if not meet then return end
    local mode = meet.selected or 1     -- 1 join with you, 2 story find, 3 surprise boxes
    -- remember where everything was laid out, once
    if not panel.swmRows then
        panel.swmRows = {}
        for _, name in ipairs(panel.settingNames or {}) do
            local l, c = panel.labels[name], panel.controls[name]
            if l and c then table.insert(panel.swmRows, { name = name, l = l, c = c, ly = l:getY(), cy = c:getY() }) end
        end
        table.sort(panel.swmRows, function(a, b) return a.cy < b.cy end)
    end
    local rows = panel.swmRows
    if #rows == 0 then return end
    local step = (#rows > 1) and (rows[2].cy - rows[1].cy) or 40
    local slot = 0
    for _, r in ipairs(rows) do
        local hide = (STORY[r.name] and mode ~= 2) or (BOXES[r.name] and mode ~= 3) or (NOT_BOXES[r.name] and mode == 3)
        r.l:setVisible(not hide)
        r.c:setVisible(not hide)
        if not hide then
            local dy = slot * step
            r.l:setY(rows[1].ly + dy + (r.ly - r.cy) - (rows[1].ly - rows[1].cy))
            r.c:setY(rows[1].cy + dy)
            slot = slot + 1
        end
    end
end

if SandboxOptionsScreen and SandboxOptionsScreen.createPanel and not SandboxOptionsScreen.SWMGreyHooked then
    SandboxOptionsScreen.SWMGreyHooked = true
    local base = SandboxOptionsScreen.createPanel
    SandboxOptionsScreen.createPanel = function(self, page, ...)
        local panel = base(self, page, ...)
        if panel and panel.controls and panel.controls["SWMLife.MeetMode"] then
            local pre = panel.prerender
            panel.prerender = function(p, ...)
                pre(p, ...)
                pcall(tidy, p)
            end
        end
        return panel
    end
end

-- Host / server settings: the same tidy-up on its Sandbox page (it builds its pages in its own way)
pcall(require, "OptionScreens/ServerSettingsScreen")
if ServerSettingsScreen and ServerSettingsScreen.create and not ServerSettingsScreen.SWMTidyHooked then
    ServerSettingsScreen.SWMTidyHooked = true
    local baseCreate = ServerSettingsScreen.create
    ServerSettingsScreen.create = function(self, ...)
        baseCreate(self, ...)
        pcall(function()
            local items = self.pageEdit and self.pageEdit.listbox and self.pageEdit.listbox.items or {}
            for _, it in ipairs(items) do
                local panel = it.item and it.item.panel
                if panel and panel.controls and panel.controls["SWMLife.MeetMode"] and not panel.swmTidy then
                    panel.swmTidy = true
                    local pre = panel.prerender
                    panel.prerender = function(p, ...)
                        pre(p, ...)
                        pcall(tidy, p)
                    end
                end
            end
        end)
    end
end
