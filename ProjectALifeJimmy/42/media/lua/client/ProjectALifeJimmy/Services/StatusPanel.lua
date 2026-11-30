-- Right-click > [A-Life Jimmy] Status: a window showing the sections features
-- contribute (your standing, base areas, ...). Admins also see which patch
-- features installed and world totals.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Menu"
require "ProjectALifeJimmy/Services/Status"
require "ProjectALifeJimmy/Services/Chrome15"
local J = ProjectALifeJimmy
local C15 = J.Chrome15

local Panel = { window = nil }
J.StatusPanel = Panel


-- keep (a text-scale change): { x, y, scroll } of the window shown before, put back.
function Panel.show(report, keep)
    local text = J.Status.format(report)
    if Panel.window ~= nil then pcall(function() Panel.window:removeFromUIManager() end) end
    Panel.report = report
    local w, h = C15.px(540), C15.px(560)   -- (A-Life 1.5: its text scale; 540 x 560 on 1.4.6)
    local x = math.max(0, (getCore():getScreenWidth() - w) / 2)
    local y = math.max(0, (getCore():getScreenHeight() - h) / 2)
    local window = ISCollapsableWindow:new(x, y, w, h)
    window:initialise()
    window:setTitle(J.t("IGUI_ALJ_Status_Title"))
    C15.window(window)   -- (A-Life 1.5: its plate, title and chips)
    local top = window:titleBarHeight()
    local body = ISRichTextPanel:new(0, top, w, h - top - 8)
    body:initialise()
    body.autosetheight = false
    body.clip = true
    body.background = false
    body:setMargins(12, 8, 12, 8)
    body:addScrollBars()
    if C15.on() and body.defaultFont ~= nil then body.defaultFont = C15.font(body.defaultFont) end
    body.text = text
    body:paginate()
    window:addChild(body)
    if type(keep) == "table" then
        local sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight()
        J.call(window, "setX", math.max(0, math.min(keep.x, sw - w)))
        J.call(window, "setY", math.max(0, math.min(keep.y, sh - h)))
    end
    window:addToUIManager()
    if type(keep) == "table" and keep.scroll ~= nil then J.call(body, "setYScroll", keep.scroll) end
    Panel.window, Panel.body = window, body
end

-- A-Life 1.5's text scale changed: shown again at the new sizes.
function Panel.onTextScale()
    local window = Panel.window
    if window == nil or Panel.report == nil then return false end
    local _, visible = J.call(window, "isVisible")
    if visible ~= true then return false end
    local _, scroll = J.call(Panel.body, "getYScroll")
    Panel.show(Panel.report, { x = tonumber(window.x) or 0, y = tonumber(window.y) or 0, scroll = tonumber(scroll) })
    return true
end
C15.onScale("status", function() return Panel.onTextScale() end)

function Panel.request(player)
    if J.isMultiplayerClient() then
        sendClientCommand(player, J.MODULE, "status", {})
        return
    end
    Panel.show(J.Status.build(J.playerKey(player) or "?", true))
end

function Panel.fill(playerNum, context)
    local player = getSpecificPlayer(playerNum)
    if player == nil then return end
    context:addOption(J.t("ContextMenu_ALJ_Status"), player, Panel.request)
end

if Events ~= nil then
    if Events.OnServerCommand then
        Events.OnServerCommand.Add(function(module, command, args)
            if module ~= J.MODULE or command ~= "status" or type(args) ~= "table" then return end
            local ok, err = pcall(Panel.show, args)
            if not ok then J.log("status panel failed: " .. tostring(err)) end
        end)
    end
end


J.Menu.provide(10, function(ctx)
    local parent = ctx.menu
    if parent then Panel.fill(ctx.playerNum, parent) end
end)

return Panel
