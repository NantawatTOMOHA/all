require "ProjectALife/Core/ALifeText"
require "ProjectALife/Novelty/Core/ALifeNoveltyCore"
require "ProjectALife/Novelty/Core/ALifeNoveltyClient"
require "ProjectALife/Talk/ALifeTalkUi"

ProjectALife = ProjectALife or {}

local Novelty = ProjectALife.Novelty

local BoardClient = { metrics = { menus = 0, asked = 0 } }
ProjectALife.NoveltyBoardClient = BoardClient

function BoardClient.isBoard(item)
    if item == nil or type(item.hasModData) ~= "function" or item:hasModData() ~= true then return false end
    return item:getModData().PALBoard == true
end

function BoardClient.boardIn(worldObjects)
    if type(worldObjects) ~= "table" or type(instanceof) ~= "function" then return nil end
    for _, object in ipairs(worldObjects) do
        if instanceof(object, "IsoWorldInventoryObject") and type(object.getItem) == "function" then
            local item = object:getItem()
            if BoardClient.isBoard(item) then return item end
        end
    end
    return nil
end

function BoardClient.ask(playerNum)
    local player = getSpecificPlayer(playerNum or 0)
    if player == nil then return false end
    BoardClient.metrics.asked = BoardClient.metrics.asked + 1
    if type(isClient) == "function" and isClient() == true and type(sendClientCommand) == "function" then
        sendClientCommand(player, "ProjectALife", "noveltyBoardAsk", {})
        return true
    end
    local board = ProjectALife.NoveltyBoard
    if board == nil then return false end
    return board.answer(player, {}) ~= nil
end

function BoardClient.onWorldMenu(playerNum, context, worldObjects)
    if not Novelty.enabled("board") or type(context) ~= "table" or type(context.addOption) ~= "function" then return end
    -- menu group: functional, on by default
    local prefs = ProjectALife.MenuPrefs
    if prefs ~= nil and type(prefs.menuRows) == "function" and not prefs.menuRows() then return end
    if BoardClient.boardIn(worldObjects) == nil then return end
    BoardClient.metrics.menus = BoardClient.metrics.menus + 1
    context:addOption(ProjectALife.Text.ui("Read the notice board"), playerNum, BoardClient.ask)
end

if type(Events) == "table" and Events.OnFillWorldObjectContextMenu ~= nil
        and type(Events.OnFillWorldObjectContextMenu.Add) == "function" then
    Events.OnFillWorldObjectContextMenu.Add(ProjectALife.TalkUi.guarded(BoardClient.onWorldMenu))
end

return BoardClient
