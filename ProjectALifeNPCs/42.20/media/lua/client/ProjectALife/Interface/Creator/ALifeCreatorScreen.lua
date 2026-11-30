require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Talk/ALifeTalkUi"
require "ProjectALife/Interface/Creator/ALifeCreatorCore"
require "ProjectALife/Interface/Creator/ALifeCreatorUx"
require "ProjectALife/Interface/Creator/ALifeCreatorUxStatus"
require "ProjectALife/Interface/Creator/ALifeCreatorUxSafety"
require "ProjectALife/Interface/Creator/ALifeCreatorUxLook"
require "ProjectALife/Interface/Creator/ALifeCreatorUxTabs"
require "ProjectALife/Interface/Creator/ALifeCreatorDense"
require "ProjectALife/Interface/Creator/ALifeCreatorHints"
require "ProjectALife/Interface/Creator/ALifeCreatorQuiet"
require "ProjectALife/Interface/Creator/ALifeCreatorMenuTile"
require "ProjectALife/Interface/Creator/ALifeCreatorIdentity"
require "ProjectALife/Interface/Creator/ALifeCreatorAppearance"
require "ProjectALife/Interface/Creator/ALifeCreatorCompat"
require "ProjectALife/Interface/Creator/ALifeCreatorWardrobe"
require "ProjectALife/Interface/Creator/ALifeCreatorSeasonalActions"
require "ProjectALife/Interface/Creator/ALifeCreatorClothingView"
require "ProjectALife/Interface/Creator/ALifeCreatorOutfitHealth"
require "ProjectALife/Interface/Creator/ALifeCreatorFaces"
require "ProjectALife/Interface/Creator/ALifeCreatorLoadout"
require "ProjectALife/Interface/Creator/ALifeCreatorCombat"
require "ProjectALife/Interface/Creator/ALifeCreatorBehavior"
require "ProjectALife/Interface/Creator/ALifeCreatorModules"
require "ProjectALife/Interface/Creator/ALifeCreatorFactionIdentity"
require "ProjectALife/Interface/Creator/ALifeCreatorFactionRelations"
require "ProjectALife/Interface/Creator/ALifeCreatorFactionSpawning"
require "ProjectALife/Interface/Creator/ALifeCreatorFactionSupport"
require "ProjectALife/Interface/Creator/ALifeCreatorFactionModules"
require "ProjectALife/Interface/Creator/ALifeCreatorHelp"
require "ProjectALife/Interface/Creator/ALifeCreatorSaveQueue"
require "ProjectALife/Interface/Creator/ALifeCreatorLoadProgress"

local Creator = ProjectALife.CreatorScreen

if type(Events) == "table" and Events.OnMainMenuEnter
        and type(Events.OnMainMenuEnter.Add) == "function" then
    Events.OnMainMenuEnter.Add(Creator.onMainMenuEnter)
end

if type(Events) == "table" and Events.OnPreUIDraw
        and type(Events.OnPreUIDraw.Add) == "function" then
    if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnPreUIDraw", "ALifeCreatorScreen", Creator.syncMainMenuBrand) else Events.OnPreUIDraw.Add(Creator.syncMainMenuBrand) end
end
if type(Events) == "table" and Events.OnServerCommand
        and type(Events.OnServerCommand.Add) == "function" then
    Events.OnServerCommand.Add(Creator.onCreatorServerCommand)
end
if type(Events) == "table" and Events.OnKeyPressed
        and type(Events.OnKeyPressed.Add) == "function" then
    Events.OnKeyPressed.Add(Creator.onKeyPressed)
end
return Creator
