ProjectALife = ProjectALife or {}

local Version = {}
ProjectALife.Version = Version

function Version.number()
    local catalog = ProjectALife.Catalog
    local id = catalog and catalog.MOD_ID or "ProjectALifeNPCs"
    if Version.modId == id and Version.value ~= nil then return Version.value end
    if type(getModInfoByID) == "function" then
        for _, key in ipairs({ id, "\\" .. id }) do
            local info = getModInfoByID(key)
            if info ~= nil and type(info.getModVersion) == "function" then
                local value = tostring(info:getModVersion() or "")
                if value ~= "" then
                    Version.modId, Version.value = id, value
                    return value
                end
            end
        end
    end
    return "unknown"
end

function Version.title(label)
    return tostring(label or "Project A-Life") .. " v" .. Version.number()
end

function Version.clean()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("uifix_clean") == true
end

function Version.creatorTitle()
    if Version.clean() then return "A-Life Creator" end
    return Version.title("A-Life Creator")
end

function Version.calmFont(font)
    if not Version.clean() then return font end
    if font == UIFont.Title then return UIFont.Large end
    if font == UIFont.Large then return UIFont.Medium end
    return font
end

function Version.creatorFont()
    if not Version.clean() then return UIFont.Title or UIFont.Large end
    return UIFont.Large
end

return Version
