-- NPC safety button: in single player (or on a server without the game's safety system)
-- a safety button at the bottom of the left sidebar, like the multiplayer one: green = on,
-- you won't hurt NPCs who aren't hostile to you. Also [A-Life Jimmy] > Safety on/off.
-- On servers with the safety system, the game's own button is used (NpcSafety.lua).

require "ISUI/ISButton"
require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Menu"
require "ProjectALifeJimmy/Features/NpcSafety/NpcSafety"
local J = ProjectALifeJimmy
local S = J.NpcSafety

local B = { button = nil, panel = nil }
S.buttonUi = B

-- Does the game provide its own button here?
function B.vanilla()
    if not (type(isClient) == "function" and isClient()) then return false end
    local ok, system = pcall(function() return getServerOptions():getBoolean("SafetySystem") end)
    return ok and system == true
end

function B.set(player, on)
    S.on = on == true
    local _, data = J.call(player, "getModData")
    if type(data) == "table" then data.jimmySafety = S.on end
    if J.isMultiplayerClient() then sendClientCommand(player, J.MODULE, "npcSafety", { on = S.on }) end
    J.call(player, "setHaloNote", S.on and J.t("IGUI_ALJ_NpcSafety_NoteOn") or J.t("IGUI_ALJ_NpcSafety_NoteOff"),
        S.on and 120 or 220, S.on and 220 or 160, 120, 200)
    B.paint()
end

function B.paint()
    local button = B.button
    if button == nil then return end
    local c = S.on and { r = 0.3, g = 0.9, b = 0.3, a = 1 } or { r = 0.75, g = 0.3, b = 0.3, a = 1 }
    button:setTextureRGBA(c.r, c.g, c.b, c.a)
    button:setTooltip(S.on and J.t("IGUI_ALJ_NpcSafety_TooltipOn") or J.t("IGUI_ALJ_NpcSafety_TooltipOff"))
end

function B.onClick()
    local player = getSpecificPlayer(0)
    if player then B.set(player, not S.on) end
end

-- Add the button under the sidebar once it exists.
function B.attach()
    if not J.enabled("npc_safety") or B.vanilla() then return true end
    local panel = J.sidebarPanel()
    if panel == nil then return false end
    if panel == B.panel then return true end   -- already on this sidebar (a new character gets a new one)
    local texture = getTexture("media/ui/Sidebar/64/Safety_Tintable_64.png") or getTexture("media/ui/Sidebar/48/Safety_Tintable_48.png")
    B.button, B.panel = J.sidebarAdd(panel, texture, B, B.onClick), panel
    local player = getSpecificPlayer(0)
    local _, pdata = J.call(player, "getModData")
    if type(pdata) == "table" and pdata.jimmySafety ~= nil then S.on = pdata.jimmySafety == true end
    B.paint()
    return true
end

J.onSidebar(B.attach)

-- The faction window's side menu shows the switch at its foot and flips it, through events (features never call each
-- other): npcSafetyState fills { shown, on }, npcSafetyToggle does what a click on the button does. Shown only where this
-- button exists (not on a server that has the game's own safety button).
J.on("npcSafetyState", function(out)
    if type(out) ~= "table" then return end
    out.shown = J.enabled("npc_safety") and not B.vanilla()
    out.on = S.on == true
end)

J.on("npcSafetyToggle", function()
    if J.enabled("npc_safety") and not B.vanilla() then B.onClick() end
end)

J.Menu.provide(5, function(ctx)
    if ctx.menu == nil or not J.enabled("npc_safety") or B.vanilla() then return end
    local player = getSpecificPlayer(ctx.playerNum)
    if player == nil then return end
    ctx.menu:addOption(S.on and J.t("ContextMenu_ALJ_NpcSafety_On") or J.t("ContextMenu_ALJ_NpcSafety_Off"), player, function(p) B.set(p, not S.on) end)
end)

return B
