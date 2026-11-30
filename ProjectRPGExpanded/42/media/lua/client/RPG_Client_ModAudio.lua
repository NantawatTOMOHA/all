-- Adapted from author 1.10.01: local audio volume; SP unlock sounds retained.
-- SoundManager UI emitter allows per-instance scaling without affecting vanilla UI sound.
-- Options > Mod Options > Survivor PDA; persisted by the game's ModOptions.ini.
local Audio = {}
local LEVELS = { 0.00, 0.25, 0.50, 0.75, 1.00 }
local OPTION_PAGE = 'ProjectRPGExpanded'
local OPTION_NAME = 'SoundVolume'

local function label(key, fallback)
    if getText then
        local ok, s = pcall(getText, key)
        if ok and type(s) == 'string' and s ~= '' and s ~= key then return s end
    end
    return fallback
end

local option
local function registerOptions()
    if not PZAPI or not PZAPI.ModOptions then
        pcall(require, 'PZAPI/ModOptions')
    end
    local api = PZAPI and PZAPI.ModOptions
    if not api or not api.create then return nil end
    local page = api.getOptions and api:getOptions(OPTION_PAGE) or nil
    if not page then page = api:create(OPTION_PAGE, 'Survivor PDA') end
    option = page.getOption and page:getOption(OPTION_NAME) or nil
    if not option then
        option = page:addComboBox(OPTION_NAME,
            label('UI_RPG_SoundVolume', 'RPG sound volume'),
            label('UI_RPG_SoundVolume_Tooltip', 'Volume for RPG sound effects only.'))
        option:addItem('UI_RPG_SoundVolume_0', false)
        option:addItem('UI_RPG_SoundVolume_25', false)
        option:addItem('UI_RPG_SoundVolume_50', false)
        option:addItem('UI_RPG_SoundVolume_75', false)
        option:addItem('UI_RPG_SoundVolume_100', true)
    end
    return option
end

local function register()
    local ok, result = pcall(registerOptions)
    return ok and result or nil
end

-- Register at client Lua load so the main-menu Options screen can discover this page.
register()

function Audio.getVolume()
    local opt = option or register()
    local index = 5 -- 100% by default, including older saves without this option.
    if opt and opt.getValue then
        local ok, n = pcall(function() return opt:getValue() end)
        if ok and n ~= nil then index = math.floor(tonumber(n) or 5) end
    end
    return LEVELS[index] or 1.0
end

function Audio.isMultiplayer()
    -- Dedicated servers never run this client file. On MP clients (including
    -- the host's playing client), isClient() returns true; in SP it is false.
    if not isClient then return false end
    local ok, mp = pcall(isClient)
    return ok and mp == true
end

-- Survivor PDA 1.0.11: the author's level-up cues a bit lower for a quiet game (their scripts stay as they are)
Audio.QUIET = { RPG_LevelUp = 0.65, RPG_SkillUnlock = 0.70 }
function Audio.play(soundName)
    if type(soundName) ~= 'string' or soundName == '' then return false end
    local volume = Audio.getVolume() * (Audio.QUIET[soundName] or 1)
    if volume <= 0 then return false end
    local sm = getSoundManager and getSoundManager()
    if not sm then return false end
    local ok, handle = pcall(function()
        if sm.playUISound then return sm:playUISound(soundName) end
        if sm.PlayUISound then return sm:PlayUISound(soundName) end
    end)
    if not ok or handle == nil or handle == false or handle == -1 then return false end
    if volume < 1.0 then
        -- Limit only the newly played RPG sound, never the global UI volume.
        pcall(function()
            local emitter = sm:getUIEmitter()
            if emitter then emitter:setVolume(handle, volume) end
        end)
    end
    return true
end
return Audio
