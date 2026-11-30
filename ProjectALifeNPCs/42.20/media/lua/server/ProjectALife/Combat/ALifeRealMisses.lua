require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeOptions"

ProjectALife = ProjectALife or {}

if ProjectALife.RealMisses ~= nil then return ProjectALife.RealMisses end

local M = { optionName = "FirearmUseDamageChance", dataKey = "ProjectALifeRealMisses", disabled = 1, adapters = {},
    metrics = { applied = 0, restored = 0, already = 0, skipped = 0, failed = 0 } }
ProjectALife.RealMisses = M

function M.client()
    if type(M.adapters.client) == "function" then return M.adapters.client() end
    return type(isClient) == "function" and isClient() == true
end

function M.out(text)
    if type(M.adapters.out) == "function" then return M.adapters.out(text) end
    print(text)
end

function M.option()
    if type(M.adapters.option) == "function" then return M.adapters.option() end
    if type(getSandboxOptions) ~= "function" then return nil end
    local options = getSandboxOptions()
    if options == nil or type(options.getOptionByName) ~= "function" then return nil end
    local option = options:getOptionByName(M.optionName)
    if option == nil or type(option.getValue) ~= "function" or type(option.setValue) ~= "function" then return nil end
    return option
end

function M.store()
    if type(M.adapters.store) == "function" then return M.adapters.store() end
    if type(ModData) ~= "table" or type(ModData.getOrCreate) ~= "function" then return nil end
    return ModData.getOrCreate(M.dataKey)
end

function M.wanted()
    local options = ProjectALife.Options
    return options ~= nil and type(options.realMissesEnabled) == "function" and options.realMissesEnabled() == true
end

function M.write(option, value)
    local ok = pcall(option.setValue, option, value)
    if not ok or tonumber(option:getValue()) ~= value then return false end
    if type(SandboxVars) == "table" then SandboxVars[M.optionName] = value end
    return true
end

function M.fail(reason)
    M.metrics.failed = M.metrics.failed + 1
    M.out("[ALIFE-ZHP5] realMisses not applied (" .. tostring(reason) .. ")")
    return reason
end

function M.sync()
    if M.client() then
        M.metrics.skipped = M.metrics.skipped + 1
        return "client"
    end
    local option = M.option()
    if option == nil then return M.fail("option missing") end
    local current = tonumber(option:getValue())
    if current == nil then return M.fail("option unreadable") end
    local store = M.store()
    local old = store ~= nil and tonumber(store.old) or nil
    if M.wanted() then
        if current == M.disabled then
            M.metrics.already = M.metrics.already + 1
            return "already"
        end
        if store == nil then return M.fail("no world store to remember the old value") end
        if not M.write(option, M.disabled) then return M.fail("option refused the write") end
        store.old, store.applied = current, M.disabled
        M.metrics.applied = M.metrics.applied + 1
        M.out("[ALIFE-ZHP5] realMisses applied old=" .. tostring(current) .. " new=" .. tostring(M.disabled))
        return "applied"
    end
    if old == nil then return "off" end
    local applied = tonumber(store.applied)
    if current == applied and M.write(option, old) then
        M.metrics.restored = M.metrics.restored + 1
        M.out("[ALIFE-ZHP5] realMisses restored old=" .. tostring(current) .. " new=" .. tostring(old))
    end
    store.old, store.applied = nil, nil
    return "restored"
end

if type(Events) == "table" and ProjectALife.Handlers ~= nil and type(ProjectALife.Handlers.add) == "function" then
    ProjectALife.Handlers.add("OnGameStart", "ALifeRealMisses", M.sync)
    ProjectALife.Handlers.add("OnServerStarted", "ALifeRealMisses", M.sync)
end

return M
