
require "WolfBondIntimacy/WBI_Init"
local Handler = require "WolfBondIntimacy/WBI_AnimationHandler"

WolfBondIntimacy.ActionEvents = Handler.ActionEvents or {
    Perform = {},
    WaitToStart = {},
    Start = {},
    Stop = {},
    Update = {},
}
Handler.ActionEvents = WolfBondIntimacy.ActionEvents

local AE = WolfBondIntimacy.ActionEvents

local function bucket(name)
    name = tostring(name or "")
    if not AE[name] then AE[name] = {} end
    return AE[name]
end

function AE.Register(name, fn)
    if type(fn) ~= "function" then return false end
    table.insert(bucket(name), fn)
    return true
end
AE.RegisterEvent = AE.Register

function AE.Trigger(name, action)
    local list = bucket(name)
    local any = false
    for i = 1, #list do
        local fn = list[i]
        if type(fn) == "function" then
            local ok, err = pcall(fn, action)
            if not ok then print("[WolfBondIntimacyPlatform] ActionEvents." .. tostring(name) .. " error: " .. tostring(err)) end
            any = true
        elseif WolfBondIntimacy and WolfBondIntimacy.Config and WolfBondIntimacy.Config.Debug == true and fn ~= nil then
            print("[WolfBondIntimacyPlatform] ActionEvents." .. tostring(name) .. " skipped non-function: " .. tostring(fn))
        end
    end
    return any
end

function AE.Clear(name)
    if name then AE[name] = {} else
        AE.Perform, AE.WaitToStart, AE.Start, AE.Stop, AE.Update = {}, {}, {}, {}, {}
    end
    return true
end

return AE
