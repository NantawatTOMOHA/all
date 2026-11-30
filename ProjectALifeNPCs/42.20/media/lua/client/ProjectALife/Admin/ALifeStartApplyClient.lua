require "ProjectALife/Admin/ALifeAdminConsole"

ProjectALife = ProjectALife or {}

local Client = {}
ProjectALife.StartApplyClient = Client

function Client.result(arguments)
    if type(arguments) ~= "table" then return end
    local console = ProjectALife.AdminConsole
    local lines = arguments.lines
    if arguments.ok == true and type(lines) == "table" and #lines > 0 then
        for index = 1, #lines do console.log(0, tostring(lines[index]), "info") end
        return
    end
    local text = arguments.text
    if type(text) ~= "string" then text = "Start settings request finished" end
    console.log(0, text, arguments.ok == true and "info" or "error")
end

ProjectALife.AdminConsole.onReply("adminStartApplyResult", Client.result)

return Client
