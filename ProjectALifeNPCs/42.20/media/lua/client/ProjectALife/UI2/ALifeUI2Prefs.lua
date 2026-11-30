require "ProjectALife/Core/ALifeText"

ProjectALife = ProjectALife or {}

local Prefs = { fileName = "alife_ui2_prefs.txt", loaded = false }
ProjectALife.UI2Prefs = Prefs

Prefs.rows = {
    { key = "talkWindow", label = "Talk window", values = { "server", "new", "classic" },
        names = { server = "Server default", new = "New", classic = "Classic" },
        tip = "New is the minimal talk strip. Classic is the older window with numbered answers. Server default follows the sandbox option. Kept for you on this computer, applies the next talk" },
    { key = "textMode", label = "Text", values = { "animated", "static" },
        names = { animated = "Animated", static = "Static" }, tip = "Typed out, or all at once" },
    { key = "talkSide", label = "Talk panel", values = { "centre", "right", "left" },
        names = { centre = "Centre", right = "Right", left = "Left" }, tip = "Where it sits on the screen" },
    { key = "talkAnim", label = "Talk animation", values = { "normal", "slow", "fast" },
        names = { normal = "Normal", slow = "Slow", fast = "Fast" }, tip = "How long the selection fill and the opening take" },
    { key = "talkBar", label = "Timed answer bar", values = { "on", "off" },
        names = { on = "On", off = "Off" }, tip = "Shows how long a timed question stays open" },
    { key = "talkWidth", label = "Panel width", values = { "normal", "narrow" },
        names = { normal = "Normal", narrow = "Narrow" }, tip = "Narrow covers less of the view" },
    { key = "promptReach", label = "Talk prompts", values = { "normal", "near" },
        names = { normal = "Normal", near = "Near" }, tip = "Near: only within 4 tiles" },
    { key = "closeOnHit", label = "Close when hurt", values = { "on", "off" },
        names = { on = "On", off = "Off" }, tip = "Leave the talk when you are hit" },
    { key = "background", label = "Subtitle band", values = { "light", "strong", "off" },
        names = { light = "Light", strong = "Strong", off = "Off" }, tip = "Dark band behind subtitles" },
    { key = "talkSubs", label = "Talk subtitles in 3D", values = { "on", "off" },
        names = { on = "On", off = "Off" }, tip = "Needs Viewpoint" },
    { key = "barkSubs", label = "Shout subtitles in 3D", values = { "on", "off" },
        names = { on = "On", off = "Off" }, tip = "Needs Viewpoint" },
    { key = "confirm", label = "Risky replies", values = { "hold", "press" },
        names = { hold = "Hold", press = "One press" }, tip = "Hold or tap twice to confirm" },
    { key = "motion", label = "Motion", values = { "full", "reduced" },
        names = { full = "Full", reduced = "Reduced" }, tip = "Reduced: no shake, pulse or slide" },
    { key = "tracker", label = "Task tracker", values = { "on", "off" },
        names = { on = "On", off = "Off" }, tip = "The task you track, in a screen corner" },
    { key = "notify", label = "Popups", values = { "full", "important", "off" },
        names = { full = "All", important = "Important", off = "Off" }, tip = "Left side. Off still shows danger. Log tab keeps all" },
    { key = "notifyMax", label = "Popups at once", values = { "three", "two", "one" },
        names = { three = "3", two = "2", one = "1" }, tip = "More wait in line" },
    { key = "trackerMode", label = "Tracker size", values = { "auto", "full", "compact" },
        names = { auto = "Auto", full = "Full", compact = "One line" }, tip = "Auto: full after a change, then one line" },
    { key = "intro", label = "Intro cards", values = { "once", "off", "always" },
        names = { once = "Once", off = "Off", always = "Always" }, tip = "Three hints at the start" },
    { key = "uiStyle", label = "Interface style", values = { "new", "classic" },
        names = { new = "New", classic = "Classic" },
        tip = "Classic brings back the older talk window with numbered answers. Takes effect the next time you open a talk" },
}

Prefs.values = {}
for _, row in ipairs(Prefs.rows) do Prefs.values[row.key] = row.values[1] end

function Prefs.row(key)
    for _, row in ipairs(Prefs.rows) do if row.key == key then return row end end
    return nil
end

function Prefs.addRow(row)
    if type(row) ~= "table" or Prefs.row(row.key) ~= nil then return false end
    Prefs.rows[#Prefs.rows + 1] = row
    Prefs.values[row.key] = row.values[1]
    Prefs.loaded = false
    return true
end

function Prefs.load()
    if Prefs.loaded then return Prefs.values end
    Prefs.loaded = true
    if type(getFileReader) ~= "function" then return Prefs.values end
    pcall(function()
        local reader = getFileReader(Prefs.fileName, true)
        if reader == nil then return end
        while true do
            local line = reader:readLine()
            if line == nil then break end
            local key, value = string.match(line, "^%s*([%a]+)%s*=%s*([%a]+)%s*$")
            local row = key ~= nil and Prefs.row(key) or nil
            if key == "introSeen" and value == "yes" then Prefs.seen = true end
            if key == "textSize" and (value == "normal" or value == "large" or value == "small") then Prefs.legacyTextSize = value end
            if key == "talkWindowSet" and value == "yes" then Prefs.talkSet = true end
            if row ~= nil then
                for _, allowed in ipairs(row.values) do
                    if allowed == value then Prefs.values[key] = value end
                end
            end
        end
        reader:close()
    end)
    Prefs.migrateTalk()
    Prefs.migrate()
    Prefs.migrateStyle()
    return Prefs.values
end

function Prefs.migrate()
    local legacy = Prefs.legacyTextSize
    if legacy == nil then return false end
    local global = ProjectALife.MenuPrefs
    if type(global) ~= "table" or type(global.setTextScale) ~= "function" or type(global.textScale) ~= "function" then return false end
    Prefs.legacyTextSize = nil
    if legacy == "large" and global.textScale() == 1 then global.setTextScale(1.25) end
    Prefs.save()
    return true
end

function Prefs.save()
    if type(getFileWriter) ~= "function" then return false end
    return pcall(function()
        local writer = getFileWriter(Prefs.fileName, true, false)
        if writer == nil then return end
        for _, row in ipairs(Prefs.rows) do
            if row.key ~= "textMode" and row.key ~= "uiStyle" and row.virtual ~= true then writer:write(row.key .. " = " .. tostring(Prefs.values[row.key]) .. "\n") end
        end
        if Prefs.seen then writer:write("introSeen = yes\n") end
        writer:write("talkWindowSet = yes\n")
        writer:close()
    end)
end

function Prefs.migrateTalk()
    if Prefs.talkSet ~= true and Prefs.values.talkWindow == "new" and Prefs.row("talkWindow").values[1] == "server" then
        Prefs.values.talkWindow = "server"
        return true
    end
    return false
end

function Prefs.serverStyle()
    local vars = SandboxVars ~= nil and SandboxVars.ALife or nil
    local value = vars ~= nil and tonumber(vars.Talk_WindowStyle) or nil
    if value == nil or value < 1 or value > 4 then value = 1 end
    local style = "new"
    if value == 2 or value == 4 then style = "classic" end
    return style, value >= 3
end

function Prefs.talkWindowRow()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("ui3_talk_window") == true
end

-- The old master Interface style (MenuPrefs.uiClassic) folds into the Talk window pref once, so one setting rules.
function Prefs.migrateStyle()
    if not Prefs.talkWindowRow() then return false end
    local master = ProjectALife.UiSwitch
    if master == nil or type(master.classic) ~= "function" or not master.classic() then return false end
    if type(master.setClassic) ~= "function" then return false end
    Prefs.values.talkWindow = "classic"
    Prefs.talkSet = true
    master.setClassic(false)
    Prefs.save()
    return true
end

function Prefs.setTalkWindow(value)
    local row = Prefs.row("talkWindow")
    if row == nil then return false end
    for _, allowed in ipairs(row.values) do
        if allowed == value then
            Prefs.load()
            Prefs.values.talkWindow = value
            Prefs.talkSet = true
            Prefs.save()
            return true
        end
    end
    return false
end

function Prefs.talkStyle()
    local style, forced = Prefs.serverStyle()
    local master = ProjectALife.UiSwitch
    if not Prefs.talkWindowRow() and not forced and master ~= nil and type(master.classic) == "function" and master.classic() then return "classic", "journal" end
    local mine = Prefs.get("talkWindow")
    if forced or (mine ~= "new" and mine ~= "classic") then return style, forced and "server" or "default" end
    return mine, "journal"
end

function Prefs.introSeen()
    Prefs.load()
    return Prefs.seen == true
end

function Prefs.markIntroSeen()
    Prefs.load()
    if Prefs.seen == true then return false end
    Prefs.seen = true
    Prefs.save()
    return Prefs.seen == true
end

function Prefs.textMode()
    local menu = ProjectALife.MenuPrefs
    if type(menu) == "table" and type(menu.textAnimated) == "function" and not menu.textAnimated() then return "static" end
    return "animated"
end

function Prefs.uiStyle()
    local master = ProjectALife.UiSwitch
    if master ~= nil and type(master.classic) == "function" and master.classic() then return "classic" end
    return "new"
end

function Prefs.get(key)
    if key == "textMode" then return Prefs.textMode() end
    if key == "uiStyle" then return Prefs.uiStyle() end
    local virtual = Prefs.row(key)
    if virtual ~= nil and type(virtual.read) == "function" then return virtual.read() end
    local values = Prefs.load()
    if Prefs.legacyTextSize ~= nil then Prefs.migrate() end
    return values[key]
end

function Prefs.cycle(key)
    local row = Prefs.row(key)
    if row == nil then return end
    if key == "textMode" then
        local menu = ProjectALife.MenuPrefs
        if type(menu) == "table" and type(menu.setTextAnimated) == "function" then menu.setTextAnimated(Prefs.textMode() == "static") end
        return
    end
    if row.press ~= nil then
        row.press()
        return
    end
    if key == "uiStyle" then
        local master = ProjectALife.UiSwitch
        if master ~= nil and type(master.flipClassic) == "function" then master.flipClassic() end
        return
    end
    Prefs.load()
    local at = 1
    for index, value in ipairs(row.values) do if value == Prefs.values[key] then at = index end end
    Prefs.values[key] = row.values[at % #row.values + 1]
    Prefs.save()
    local kit = ProjectALife.UI2Kit
    if kit ~= nil then kit.widths, kit.widthCount = {}, 0 end
end

function Prefs.backgroundAlpha(base)
    local value = Prefs.get("background")
    if value == "off" then return 0 end
    if value == "strong" then return 0.68 end
    return base
end

function Prefs.calm()
    return Prefs.get("motion") == "reduced"
end

-- The mod options page is built before this file loads on some orders: let it pick the saved Talk window up.
if ProjectALife.MenuPrefs ~= nil and type(ProjectALife.MenuPrefs.syncOptions) == "function" then pcall(ProjectALife.MenuPrefs.syncOptions) end

return Prefs
