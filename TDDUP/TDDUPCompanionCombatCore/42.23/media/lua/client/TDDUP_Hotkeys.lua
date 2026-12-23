-- HF98: native client-side key bindings, saved by PZAPI.ModOptions.
TDDUPHotkeys = TDDUPHotkeys or {}
local H = TDDUPHotkeys
if H.installed then return H end
H.installed = true

function H.register()
    if H.options then return true end
    if not PZAPI or not PZAPI.ModOptions or not PZAPI.ModOptions.create then return false end
    local opts = PZAPI.ModOptions:create("TDDUPHotkeys", "TDDUP - Keyboard Shortcuts")
    if not opts then return false end
    H.swap = opts:addKeyBind("SwitchCharacters", "TDDUP: Switch characters", 0,
        "Toggle between the player and spouse. Select an unused key. Vehicle safety checks remain active.")
    H.exit = opts:addKeyBind("PartnerVehicleExit", "TDDUP: Partner vehicle exit", 0,
        "Order the other partner out of a stopped vehicle. Select a different unused key.")
    H.options = opts
    return true
end

local function value(option)
    if not option then return 0 end
    local ok, v = pcall(function() return option:getValue() end)
    if ok then return tonumber(v) or 0 end
    return 0
end

function H.matches(action, key)
    if not H.options or type(key) ~= "number" or key <= 0 then return false end
    local swap, exit = value(H.swap), value(H.exit)
    -- Never execute two orders from one key, even with conflicting saved settings.
    if swap == exit then return false end
    local wanted = action == "swap" and swap or (action == "exit" and exit or 0)
    if key ~= wanted then return false end
    if isClient and isClient() then return false end
    if isGamePaused and isGamePaused() then return false end
    local ok, visible = pcall(function()
        return MainOptions and MainOptions.instance and MainOptions.instance:isVisible()
    end)
    if ok and visible then return false end
    return true
end

local function register()
    local ok, result = pcall(H.register)
    if not ok then print("[TDDUP HF98 Hotkeys] registration failed: " .. tostring(result)) end
end
register()
if Events then
    if Events.OnGameBoot then Events.OnGameBoot.Add(register) end
    if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(register) end
    if Events.OnGameStart then Events.OnGameStart.Add(register) end
end
return H
