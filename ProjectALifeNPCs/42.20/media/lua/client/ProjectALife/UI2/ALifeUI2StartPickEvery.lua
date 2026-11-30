require "ProjectALife/Core/ALifeText"
require "ProjectALife/Interface/ALifeMenuPrefs"
require "ProjectALife/UI2/ALifeUI2StartPick"
require "ProjectALife/Interface/ALifeMenuQuiet"

ProjectALife = ProjectALife or {}

local Every = { arming = false, hooked = false, original = nil, skipModes = { Sandbox = true, Multiplayer = true, LastStand = true, Tutorial = true } }
ProjectALife.UI2StartPickEvery = Every

function Every.enabled()
    local prefs = ProjectALife.MenuPrefs
    if ProjectALife.UI2StartPick.lab("startapply_all_modes") then
        return not (prefs ~= nil and type(prefs.startCardsSkip) == "function" and prefs.startCardsSkip() == true)
    end
    return prefs ~= nil and type(prefs.startCardsEvery) == "function" and prefs.startCardsEvery() == true
end

function Every.eligible(profession)
    local Pick = ProjectALife.UI2StartPick
    if not Pick.cardsOn() then return false end
    if not Every.arming or Pick.passing or Pick.panel ~= nil or profession == nil then return false end
    if not Every.enabled() or Pick.isMultiplayer() then return false end
    if type(getWorld) ~= "function" or type(getCore) ~= "function" then return false end
    local world = getWorld()
    if world == nil or Every.skipModes[ProjectALife.UI2StartPick.modeName(world:getGameMode())] == true then return false end
    if getCore():isChallenge() then return false end
    local main = type(MainScreen) == "table" and MainScreen.instance or nil
    if main == nil or main.inGame or main.createWorld ~= true or main.sandOptions == nil then return false end
    if Pick.menuJoypad() and not Pick.padOn() then return false end
    local screen = main.sandOptions
    if Pick.control(screen, "Preset_Difficulty") == nil or Pick.control(screen, "Preset_Population") == nil then return false end
    return true
end

function Every.show(profession, joypadData)
    local Pick = ProjectALife.UI2StartPick
    Pick.passing = true
    Every.original(profession, true, joypadData)
    Pick.passing = false
end

function Every.exit(profession, joypadData)
    return {
        confirm = function(screen)
            local options = getSandboxOptions()
            screen:settingsFromUI(options)
            options:toLua()
            Every.show(profession, joypadData)
        end,
        back = function()
            profession:onOptionMouseDown({ internal = "BACK" })
        end,
        skip = function()
            Every.show(profession, joypadData)
        end,
    }
end

function Every.open(profession, joypadData)
    local screen = MainScreen.instance.sandOptions
    screen:settingsToUI(getSandboxOptions())
    return ProjectALife.UI2StartPick.open(screen, Every.exit(profession, joypadData))
end

function Every.arm(class, name)
    local original = class[name]
    if type(original) ~= "function" then return end
    class[name] = function(self, ...)
        local before = Every.arming
        Every.arming = true
        local results = { pcall(original, self, ...) }
        Every.arming = before
        if not results[1] then error(results[2], 0) end
        return results[2], results[3]
    end
end

function Every.install()
    if Every.hooked then return end
    local class = CharacterCreationProfession
    if type(class) ~= "table" or type(class.setVisible) ~= "function" then return end
    if type(MapSpawnSelect) ~= "table" or type(NewGameScreen) ~= "table" or type(WorldSelect) ~= "table" then return end
    if class.ProjectALifeStartEveryHook then Every.hooked = true return end
    class.ProjectALifeStartEveryHook = true
    Every.hooked = true
    Every.original = class.setVisible
    Every.arm(MapSpawnSelect, "clickNext")
    Every.arm(NewGameScreen, "clickPlay")
    Every.arm(WorldSelect, "clickNext")
    function class:setVisible(visible, joypadData)
        if visible and Every.eligible(self) then
            local ok, opened = pcall(Every.open, self, joypadData)
            if ok and opened then return end
            ProjectALife.UI2StartPick.metrics.failed = ProjectALife.UI2StartPick.metrics.failed + 1
            ProjectALife.UI2StartPick.close()
        end
        return Every.original(self, visible, joypadData)
    end
end

Every.install()
if ProjectALife.MenuQuiet ~= nil then ProjectALife.MenuQuiet.wrapStartPick() end
if not Every.hooked and Events ~= nil and Events.OnMainMenuEnter ~= nil then Events.OnMainMenuEnter.Add(Every.install) end

return Every
