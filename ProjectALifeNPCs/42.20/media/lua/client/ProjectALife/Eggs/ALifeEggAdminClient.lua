require "ProjectALife/Admin/ALifeAdminConsole"

ProjectALife = ProjectALife or {}

local Client = {}
ProjectALife.EggAdminClient = Client

function Client.result(arguments)
    if type(arguments) ~= "table" then return end
    local console = ProjectALife.AdminConsole
    local text = type(arguments.text) == "string" and arguments.text or "Egg request finished"
    console.log(0, text, arguments.ok == true and "info" or "error")
end

ProjectALife.AdminConsole.onReply("adminEggsResult", Client.result)

return Client
