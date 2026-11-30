require "ProjectALife/Admin/ALifeAdminConsole"
require "ProjectALife/Admin/ALifeAdminTabMore"
require "ProjectALife/Companions/ALifeCompanionSheet"

ProjectALife = ProjectALife or {}

local Tab = { id = "companions", order = 55 }
ProjectALife.CompanionSheetAdmin = Tab

function Tab.launch(playerNum)
    local sheet = ProjectALife.CompanionSheet
    if sheet == nil then return nil end
    return sheet.open(nil, "stats")
end

function Tab.register()
    local console = ProjectALife.AdminConsole
    if console == nil or type(console.addTab) ~= "function" then return false end
    local ok = console.addTab({ id = Tab.id, title = "COMPANIONS", order = Tab.order, group = "more",
        tip = "Open the companion sheet: stats, tasks, journal and gear", launcher = Tab.launch, builtin = true,
        description = "The companion sheet lists the survivors travelling with you: health, needs, skills, orders, journal and gear." })
    local more = ProjectALife.AdminMoreTab
    if ok and more ~= nil and type(more.pages) == "table" then
        local present = false
        for _, id in ipairs(more.pages) do
            if id == Tab.id then present = true end
        end
        if not present then more.pages[#more.pages + 1] = Tab.id end
    end
    return ok
end

Tab.register()

return Tab
