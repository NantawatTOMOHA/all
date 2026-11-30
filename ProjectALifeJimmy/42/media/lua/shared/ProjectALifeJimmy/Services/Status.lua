-- Status service for the in-game panel. Built on the server (or in single
-- player). Each feature contributes a section through its `status(ctx)`
-- provider (ctx = { player = key, admin = bool }); admins also get which
-- features installed and world totals.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Diagnostics"
local J = ProjectALifeJimmy

local Status = {}
J.Status = Status

function Status.build(playerKey, isAdmin)
    local ctx = { player = playerKey, admin = isAdmin == true }
    local report = { version = J.version, player = playerKey, admin = ctx.admin, sections = {} }
    J.eachFeature(function(def)
        if type(def.status) ~= "function" then return end
        local ok, section = pcall(def.status, ctx)
        if ok and type(section) == "table" and type(section.lines) == "table"
                and (ctx.admin or section.adminOnly ~= true) then
            report.sections[#report.sections + 1] = { title = section.title or def.id, lines = section.lines,
                order = section.order or 50 }
        end
    end)
    table.sort(report.sections, function(a, b) return a.order < b.order end)
    if ctx.admin then
        local features = {}
        for name, state in pairs(J.status) do features[#features + 1] = name .. ": " .. tostring(state) end
        table.sort(features)
        report.features = features
        report.world = J.Diagnostics.peekWorld()
    end
    return report
end

-- Rich text for ISRichTextPanel.
function Status.format(report)
    local out = {}
    local function line(text) out[#out + 1] = tostring(text) .. " <LINE> " end
    local function heading(text) out[#out + 1] = " <H2> " .. tostring(text) .. " <LINE> <TEXT> " end
    for _, section in ipairs(report.sections or {}) do
        heading(section.title)
        for _, text in ipairs(section.lines) do line(text) end
    end
    if report.admin then
        heading(J.t("IGUI_ALJ_Status_Patch", tostring(report.version)))
        for _, text in ipairs(report.features or {}) do line(text) end
        heading(J.t("IGUI_ALJ_Status_World"))
        local keys = {}
        for key in pairs(report.world or {}) do keys[#keys + 1] = key end
        table.sort(keys)
        for _, key in ipairs(keys) do line(key .. " = " .. tostring(report.world[key])) end
    end
    return table.concat(out)
end

J.command("status", function(player, args)
    local admin = J.isAdminPlayer(player)
    local key = J.username(player) or "?"
    if admin and type(args) == "table" and type(args.player) == "string" and args.player ~= "" then key = args.player end
    J.reply(player, "status", Status.build(key, admin))
end)

return Status
