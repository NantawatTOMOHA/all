-- WolfBondMoodlesInLuaPatch v1
-- Separate optional add-on for WolfCompanion v30a.
-- Registers a WolfBond themed Moodles In Lua border/icon texture pack.
-- Does not edit WolfCompanion core or any other patch.

-- polished: load banner removed

WolfBondMoodlesInLuaPatch = WolfBondMoodlesInLuaPatch or {}
WolfBondMoodlesInLuaPatch.version = "v1"
WolfBondMoodlesInLuaPatch.enabled = WolfBondMoodlesInLuaPatch.enabled ~= false
WolfBondMoodlesInLuaPatch.debug = WolfBondMoodlesInLuaPatch.debug == true
WolfBondMoodlesInLuaPatch.autoSelect = WolfBondMoodlesInLuaPatch.autoSelect == true
WolfBondMoodlesInLuaPatch.registeredBorder = WolfBondMoodlesInLuaPatch.registeredBorder == true
WolfBondMoodlesInLuaPatch.registeredIcon = WolfBondMoodlesInLuaPatch.registeredIcon == true
WolfBondMoodlesInLuaPatch.lastStatus = WolfBondMoodlesInLuaPatch.lastStatus or "not_run"

local Patch = WolfBondMoodlesInLuaPatch

Patch.customMoodles = Patch.customMoodles or {
    WolfBondCloseness = "WolfBondCloseness",
    WolfBondSeparation = "WolfBondSeparation",
    WolfBondHygiene = "WolfBondHygiene",
    WolfBondSleepWarmth = "WolfBondSleepWarmth",
    WolfBondBathroom = "WolfBondBathroom",
    WolfBondCycleSupport = "WolfBondCycleSupport",
}

local function log(msg)
    if Patch.debug == true then
        print("WolfBondMoodlesInLuaPatch: " .. tostring(msg))
    end
end

local function safe(label, fn)
    local ok, a, b, c = pcall(fn)
    if not ok then
        print("WolfBondMoodlesInLuaPatch ERROR [" .. tostring(label) .. "]: " .. tostring(a))
        return false, nil
    end
    return true, a, b, c
end

local function hasNamedSet(list, name)
    if type(list) ~= "table" then return false end
    for _, entry in ipairs(list) do
        if entry and entry.name == name then return true end
    end
    return false
end

function Patch.providerActive()
    return ISMoodlesInLuaHandle ~= nil
        and type(ISMoodlesInLuaHandle.registerBorderTextureSet) == "function"
        and type(ISMoodlesInLuaHandle.registerIconTextureSet) == "function"
end

function Patch.patchCustomIconNames()
    local handle = ISMoodlesInLuaHandle
    if not handle then return false end
    handle.iconPaths = handle.iconPaths or {}
    for moodleName, iconName in pairs(Patch.customMoodles) do
        handle.iconPaths[moodleName] = iconName
    end
    return true
end

function Patch.registerTexturePacks()
    if Patch.enabled ~= true then
        Patch.lastStatus = "disabled"
        return false
    end
    if not Patch.providerActive() then
        Patch.lastStatus = "MoodlesInLua not active"
        return false
    end

    local handle = ISMoodlesInLuaHandle
    Patch.patchCustomIconNames()

    if not hasNamedSet(handle.borderTextureSets, "WolfBond") then
        safe("registerBorderTextureSet", function()
            handle:registerBorderTextureSet("WolfBond", "media/ui/WolfBondMIL/Borders", {
                iconOffsetX = 0,
                iconOffsetY = 0,
                moodleAlpha = 0.96,
                moodlesDistance = 10,
                tooltipPadding = 2,
                tooltipOffsetX = 6,
            })
        end)
    end
    Patch.registeredBorder = hasNamedSet(handle.borderTextureSets, "WolfBond")

    if not hasNamedSet(handle.iconTextureSets, "WolfBond") then
        safe("registerIconTextureSet", function()
            handle:registerIconTextureSet("WolfBond", "media/ui/WolfBondMIL/Icons")
        end)
    end
    Patch.registeredIcon = hasNamedSet(handle.iconTextureSets, "WolfBond")

    if Patch.autoSelect == true then
        safe("autoSelect", function()
            if handle.clearTextureCache then handle:clearTextureCache() end
            if handle.updateMoodleBorderType then handle:updateMoodleBorderType("WolfBond") end
            if handle.updateMoodleIconType then handle:updateMoodleIconType("WolfBond") end
            if MF and MF.ISMoodle and MF.ISMoodle.updateTextures then
                MF.ISMoodle.updateTextures()
            end
        end)
    end

    Patch.lastStatus = "registered border=" .. tostring(Patch.registeredBorder) ..
        " icon=" .. tostring(Patch.registeredIcon) ..
        " autoSelect=" .. tostring(Patch.autoSelect)
    log(Patch.lastStatus)
    return Patch.registeredBorder or Patch.registeredIcon
end

function Patch.printStatus()
    local handle = ISMoodlesInLuaHandle
    local borderSet = handle and tostring(handle.currentMoodleBorderSet) or "nil"
    local iconSet = handle and tostring(handle.currentMoodleIconSet) or "nil"
    print("WolfBondMoodlesInLuaPatch STATUS enabled=" .. tostring(Patch.enabled) ..
        " providerActive=" .. tostring(Patch.providerActive()) ..
        " registeredBorder=" .. tostring(Patch.registeredBorder) ..
        " registeredIcon=" .. tostring(Patch.registeredIcon) ..
        " autoSelect=" .. tostring(Patch.autoSelect) ..
        " currentBorder=" .. borderSet ..
        " currentIcon=" .. iconSet ..
        " lastStatus=" .. tostring(Patch.lastStatus))
end

function Patch.toggleEnabled()
    Patch.enabled = not Patch.enabled
    print("WolfBondMoodlesInLuaPatch: enabled=" .. tostring(Patch.enabled))
end

function Patch.toggleAutoSelect()
    Patch.autoSelect = not Patch.autoSelect
    print("WolfBondMoodlesInLuaPatch: autoSelect=" .. tostring(Patch.autoSelect))
    Patch.registerTexturePacks()
end

function Patch.toggleDebug()
    Patch.debug = not Patch.debug
    print("WolfBondMoodlesInLuaPatch: debug=" .. tostring(Patch.debug))
end

local function onGameStart()
    Patch.registerTexturePacks()
end

local function onCreatePlayer(playerNum, player)
    Patch.registerTexturePacks()
end

local function addContextOption(context, label, fn)
    if context and context.addOption then
        context:addOption(label, nil, fn)
    end
end

local function onFillWorldObjectContextMenu(playerNum, context, worldobjects, test)
    if test then return end
    if not context or not context.addOption then return end
    local root = context:addOption("Moodles Patch Debug", nil, nil)
    local sub = context:getNew(context)
    context:addSubMenu(root, sub)
    addContextOption(sub, "Print Moodles In Lua Patch Status", Patch.printStatus)
    addContextOption(sub, "Register WolfBond MIL Textures Now", Patch.registerTexturePacks)
    addContextOption(sub, (Patch.enabled and "Disable" or "Enable") .. " Moodles In Lua Patch", Patch.toggleEnabled)
    addContextOption(sub, (Patch.autoSelect and "Disable" or "Enable") .. " Auto Select WolfBond Texture Pack", Patch.toggleAutoSelect)
    addContextOption(sub, (Patch.debug and "Disable" or "Enable") .. " Debug Logging", Patch.toggleDebug)
end

if Events then
    if Events.OnGameStart then Events.OnGameStart.Add(onGameStart) end
    if Events.OnCreatePlayer then Events.OnCreatePlayer.Add(onCreatePlayer) end
    if Events.OnFillWorldObjectContextMenu then
        -- polished: debug/test context menu registration removed
    end
end
