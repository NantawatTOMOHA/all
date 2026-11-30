require "ProjectALife/Admin/ALifeAdminConsole"
require "ProjectALife/Admin/ALifeAdminUI"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Chrome"

ProjectALife = ProjectALife or {}

local Tab = { pages = { "population", "cars", "reputation", "diagnostics", "settings", "cleanup", "tools" } }
ProjectALife.AdminMoreTab = Tab

function Tab.entries()
    local list = {}
    for _, id in ipairs(Tab.pages) do
        local tab = ProjectALife.AdminConsole.tab(id)
        if tab ~= nil then list[#list + 1] = { id = id, title = tab.title, line = tab.tip } end
    end
    return list
end

function Tab.columns(width)
    local UI = ProjectALife.AdminUI
    return math.max(1, math.min(3, math.floor((width + 10) / (UI.px(220) + 10))))
end

function Tab.tileHeight()
    local UI = ProjectALife.AdminUI
    local med = getTextManager():getFontHeight(UI.font(UIFont.Medium))
    return med + UI.metrics().fontH + 26
end

function Tab.layout(panel, width, height)
    local gap = 10
    local columns = Tab.columns(width)
    local w = math.floor((width - gap * (columns - 1)) / columns)
    local h = Tab.tileHeight()
    panel.rects = {}
    for index = 1, #panel.entries do
        local column, row = (index - 1) % columns, math.floor((index - 1) / columns)
        panel.rects[index] = { x = column * (w + gap), y = row * (h + gap), w = w, h = h }
    end
end

function Tab.paint(panel)
    ISPanel.prerender(panel)
    local UI, Kit, Ch = ProjectALife.AdminUI, ProjectALife.UI2Kit, ProjectALife.UI2Chrome
    local colors, theme = UI.colors, ProjectALife.UI2Theme.skin("misc")
    local mx, my = panel:getMouseX(), panel:getMouseY()
    local small, medium = UI.font(UIFont.Small), UI.font(UIFont.Medium)
    local u = UI.metrics().fontH
    panel.hover = nil
    for index, entry in ipairs(panel.entries) do
        local r = panel.rects and panel.rects[index]
        if r ~= nil then
            local hot = mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h
            if hot then panel.hover = index end
            local title, sub = Ch.row(panel, r.x, r.y, r.w, r.h, hot and 2 or 0, 1, "normal")
            if not hot then Kit.rect(panel, r.x + 2, r.y, r.w - 2, r.h, theme.optPlate, 0.9) end
            panel:drawText(UI.fit(entry.title, r.w - 40), r.x + 14, r.y + 9, title.r, title.g, title.b, 1, medium)
            local line = hot and sub or colors.muted
            panel:drawText(UI.fit(entry.line, r.w - 40), r.x + 14, r.y + r.h - u - 9, line.r, line.g, line.b, 1, small)
            Kit.chevron(panel, r.x + r.w - 18, r.y + math.floor(r.h / 2) - 4, 4, "right", hot and sub or colors.border, 1)
        end
    end
end

function Tab.onMouseDown(panel, x, y)
    for index, entry in ipairs(panel.entries) do
        local r = panel.rects and panel.rects[index]
        if r ~= nil and x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h then
            panel.window:showTab(entry.id)
            return true
        end
    end
    return false
end

function Tab.build(panel, window)
    panel.window = window
    panel.entries = Tab.entries()
    panel.prerender = Tab.paint
    panel.onMouseDown = Tab.onMouseDown
    panel.layout = Tab.layout
end

function Tab.register()
    local tab = ProjectALife.AdminActions.tab("more")
    return ProjectALife.AdminConsole.addTab({ id = "more", title = tab.title, order = tab.order, tip = tab.tip, builtin = true, build = Tab.build })
end

Tab.register()

return Tab
