require "ProjectALife/Talk/ALifeTalkUi"
require "ProjectALife/Interface/ALifeMenuPrefs"
require "ProjectALife/Interface/ALifeMenuRules"
require "ProjectALife/Interface/ALifeMenuBuilder"
require "ProjectALife/Interface/ALifePauseMenu"

ProjectALife = ProjectALife or {}

if type(Events) == "table" and Events.OnPreFillWorldObjectContextMenu ~= nil then
    Events.OnPreFillWorldObjectContextMenu.Add(ProjectALife.TalkUi.guarded(ProjectALife.MenuBuilder.fill))
end

if type(Events) == "table" and Events.OnCreatePlayer ~= nil then
    Events.OnCreatePlayer.Add(function(playerIndex, player)
        ProjectALife.MenuPrefs.resetAnnounce()
        ProjectALife.MenuRules.apply(player or getSpecificPlayer(playerIndex or 0))
    end)
end

return true
