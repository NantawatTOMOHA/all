require "ProjectALife/Core/ALifeText"
require "ProjectALife/Novelty/Core/ALifeNoveltyCore"
require "ProjectALife/Novelty/Core/ALifeNoveltyClient"
require "ProjectALife/Novelty/Notes/ALifeNoveltyNotesData"

ProjectALife = ProjectALife or {}

local Novelty = ProjectALife.Novelty

local Reader = { metrics = { read = 0, menus = 0 } }
ProjectALife.NoveltyNotesClient = Reader

function Reader.noteOf(item)
    if item == nil or type(item.hasModData) ~= "function" or item:hasModData() ~= true then return nil end
    local note = item:getModData().PALNote
    if type(note) == "table" and type(note.t) == "string" then return note end
    return nil
end

function Reader.flatten(items)
    if type(items) ~= "table" then return {} end
    if type(ISInventoryPane) == "table" and type(ISInventoryPane.getActualItems) == "function" then
        return ISInventoryPane.getActualItems(items)
    end
    local list = {}
    for _, entry in ipairs(items) do
        if type(entry) == "table" and type(entry.items) == "table" then list[#list + 1] = entry.items[2] or entry.items[1]
        else list[#list + 1] = entry end
    end
    return list
end

function Reader.read(playerNum, item)
    local note = Reader.noteOf(item)
    local player = getSpecificPlayer(playerNum or 0)
    if note == nil or player == nil then return false end
    local page = ProjectALife.NoveltyNotesText.render(note, player:getX(), player:getY())
    if page == nil then return false end
    Reader.metrics.read = Reader.metrics.read + 1
    ProjectALife.NoveltyPaper.open({ title = page.title, lines = page.lines })
    if note.t == "stash" and page.where ~= "" then
        local data = ProjectALife.NoveltyData.notes
        ProjectALife.NoveltyClient.card({ title = Novelty.text(data.cards.found), text = Novelty.text(data.cards.stash, { where = page.where }),
            icon = "task", tone = "warn", label = ProjectALife.Text.forPlayer("NOTE"), key = "novelty:note:" .. tostring(note.n) })
    end
    return true
end

function Reader.onInventoryMenu(playerNum, context, items)
    if not Novelty.enabled("notes") or type(context) ~= "table" or type(context.addOption) ~= "function" then return end
    -- menu group: functional, on by default
    local prefs = ProjectALife.MenuPrefs
    if prefs ~= nil and type(prefs.menuRows) == "function" and not prefs.menuRows() then return end
    if ProjectALife.UiSwitch ~= nil and not ProjectALife.UiSwitch.on("uiInventoryRows") then return end
    local list = Reader.flatten(items)
    for index = 1, #list do
        if Reader.noteOf(list[index]) ~= nil then
            Reader.metrics.menus = Reader.metrics.menus + 1
            context:addOption(ProjectALife.Text.ui("Read the note"), playerNum, Reader.read, list[index])
            return
        end
    end
end

if type(Events) == "table" and Events.OnFillInventoryObjectContextMenu ~= nil
        and type(Events.OnFillInventoryObjectContextMenu.Add) == "function" then
    Events.OnFillInventoryObjectContextMenu.Add(Reader.onInventoryMenu)
end

return Reader
