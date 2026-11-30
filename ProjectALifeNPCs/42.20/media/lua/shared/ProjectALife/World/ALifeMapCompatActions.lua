require "ProjectALife/Admin/ALifeAdminActions"

ProjectALife = ProjectALife or {}

local Actions = ProjectALife.AdminActions

local function row(extra)
    local copy = { section = "radio", keywords = "map compat usa custom map towns regions rescan scan knox no npcs" }
    for name, value in pairs(extra) do copy[name] = value end
    return copy
end

local list = {
    { "mapcompat_rescan", "Map data: rescan", "Reads the map's town zones again and rebuilds the town table", "safe",
        "Slices the scan over several seconds. The road graph keeps its saved copy until the next start." },
    { "mapcompat_qa", "Map data: counters", "Prints the map mode, town count and the map counters", "safe", "Reads the map data module." },
}

for _, item in ipairs(list) do
    Actions.add("world", item[1], item[2], item[3], item[4], "server",
        row({ command = "adminRadio", args = { action = item[1] }, riskNote = item[5] }))
end

return Actions
