-- A button in the left sidebar (the people icon, media/ui/ALifeJimmy/People_Off/On_<64|128>.png) that opens and closes the
-- faction window (your people / your vanilla faction; its Bases section is where bases are set up). The right-click menu entry
-- stays too. Like the game's own buttons it shows its On icon while its window is open.

require "ISUI/ISButton"
require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local B = { button = nil, panel = nil, on = nil, textures = nil }
J.FactionButton = B

local function window() return J.FactionWindow end

function B.onClick()
    local W = window()
    if W == nil then return end
    if B.isOpen() then
        -- (the window, or A-Life 1.5's Journal holding it; the portrait hands back the NPC's body first)
        local ok, err = pcall(W.closeWindow)
        if not ok then J.log("faction window failed to close: " .. tostring(err)) end
    else
        local ok, err = pcall(W.open)
        if not ok then J.log("faction window failed: " .. tostring(err)) end
    end
    B.sync()
end

-- The icon file for a sidebar icon size: the 64 one up to 64 (the game's 48 and 64), the 128 one above (80, 96, 128).
function B.iconSize(size)
    return (tonumber(size) or 0) > 64 and 128 or 64
end

-- { off, on } for a sidebar icon size. Without the new files: the old group icon (or the game's heart) for both.
function B.texturesFor(size)
    local n = B.iconSize(size)
    local off = getTexture("media/ui/ALifeJimmy/People_Off_" .. n .. ".png")
    local on = getTexture("media/ui/ALifeJimmy/People_On_" .. n .. ".png")
    if off == nil then
        off = getTexture("media/ui/ALifeJimmy/Faction_64.png") or getTexture("media/ui/Sidebar/64/Heart_Off_64.png")
        on = nil
    end
    return { off = off, on = on or off }
end

function B.isOpen()
    local W = window()
    if W == nil or type(W.isOpen) ~= "function" then return false end
    local ok, open = pcall(W.isOpen)
    return ok and open == true
end

-- On while the faction window shows, Off otherwise; the image changes only when that does.
function B.sync()
    local button, textures = B.button, B.textures
    if button == nil or textures == nil then return end
    local open = B.isOpen()
    if open == B.on then return end
    B.on = open
    local texture = open and textures.on or textures.off
    if texture then button:setImage(texture) end
end

function B.attach()
    if not (J.enabled("residents") or J.enabled("standing")) then return true end   -- nothing to show
    local panel = J.sidebarPanel()
    if panel == nil then return false end
    if panel == B.panel then return true end   -- already on this sidebar (a new character gets a new one)
    local _, _, size = J.sidebarSize(panel)
    local textures = B.texturesFor(size)
    local button = J.sidebarAdd(panel, textures.off, B, B.onClick)
    button:setTooltip(J.t("IGUI_ALJ_Sidebar_PeopleTooltip"))
    -- The window also closes from its own X and opens from the right-click menu: check once a frame, as the game does.
    local basePrerender = button.prerender
    button.prerender = function(self)
        pcall(B.sync)
        if basePrerender then basePrerender(self) end
    end
    B.button, B.panel, B.textures, B.on = button, panel, textures, false
    return true
end

J.onSidebar(B.attach)

return B
