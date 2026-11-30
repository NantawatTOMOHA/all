ProjectALife = ProjectALife or {}

local Tools = {
    list = {},
    label = "[DEV] A-Life Tools",
}
ProjectALife.BuilderTools = Tools

function Tools.register(spec)
    if type(spec) ~= "table" or type(spec.id) ~= "string" or type(spec.open) ~= "function" then return false end
    for index = 1, #Tools.list do
        if Tools.list[index].id == spec.id then
            Tools.list[index] = spec
            return true
        end
    end
    Tools.list[#Tools.list + 1] = spec
    return true
end

function Tools.fill(playerNum, context, square)
    if #Tools.list == 0 or context == nil or type(context.addOption) ~= "function" then return false end
    local option = context:addOption(Tools.label, playerNum, nil)
    local sub = type(context.getNew) == "function" and context:getNew(context) or nil
    if sub == nil or type(context.addSubMenu) ~= "function" then return false end
    context:addSubMenu(option, sub)
    for index = 1, #Tools.list do
        local tool = Tools.list[index]
        sub:addOption(tostring(tool.label or tool.id), playerNum, tool.open, square)
    end
    return true
end

return Tools
