require "ProjectALife/Core/ALifeText"
require "ProjectALife/Novelty/Core/ALifeNoveltyCore"

ProjectALife = ProjectALife or {}

local Novelty = ProjectALife.Novelty

ProjectALife.NoveltyData.notes = {
    numbers = {
        deathChance = 0.30,
        stashShare = 0.45,
        stashMin = 14,
        stashMax = 45,
        houseChance = 0.35,
        houseMin = 25,
        houseMax = 70,
        liveCap = 8,
        stashCap = 5,
        expireDays = 12,
        lootRolls = 3,
        houseEveryHours = 20,
    },
    loot = {
        { "Base.Bandage", 3 }, { "Base.TinnedBeans", 3 }, { "Base.TinnedSoup", 2 }, { "Base.Peanuts", 2 },
        { "Base.Crisps", 2 }, { "Base.Chocolate", 1 }, { "Base.Disinfectant", 2 }, { "Base.Battery", 2 },
        { "Base.Matchbox", 2 }, { "Base.Lighter", 1 }, { "Base.Whiskey", 1 }, { "Base.PillsVitamins", 1 },
        { "Base.AlcoholWipes", 2 }, { "Base.Bullets9mm", 1 }, { "Base.Antibiotics", 1 },
    },
    bag = "Base.Bag_Satchel",
    paper = "Base.Note",
    names = { stash = "Note: a stash", warning = "Note: a warning", letter = "Note: a letter", journal = "Note: a page from a journal" },
    kinds = {
        stash = {
            { "If you are reading this I did not make it", "Left my kit {where}", "Take it, somebody should", "{name}" },
            { "Hid my bag {where}", "Not much in it but it is clean and it is yours now", "{name}" },
            { "Bag is {where}", "I was going back for it", "{name}" },
            { "Whoever finds this, {where}", "Beans, bandages, whatever I could carry", "Eat something for me", "{name}" },
        },
        warning = {
            { "Ran with a crew until this week", "They are still out here {place}", "Do not trust the road after dark", "{name}" },
            { "Stay clear of {place}", "I looked too long and got spotted", "{name}" },
            { "Whatever you hear {place}, do not answer it", "{name}" },
            { "Three of us went {place}, one came back", "That was me, not for long", "{name}" },
        },
        letter = {
            { "{friend}, if you find this", "I am sorry about the radio", "Keep the group together", "{name}" },
            { "{friend}", "You were right about {place}", "I should have listened", "{name}" },
            { "To {friend}", "Stay off the roads at night", "Tell them I held the door", "{name}" },
        },
        journal = {
            { "Day {day}", "A crew moved through {place} twice this week", "Nobody answers the radio anymore", "{name}" },
            { "Day {day}, still here", "Counting cans, counting days", "{name}" },
            { "Day {day}", "Quiet {place}, too quiet", "{name}" },
            { "Day {day}", "Wrote this so somebody knows", "We were here, {name}" },
        },
    },
    order = { "stash", "warning", "letter", "journal" },
    cards = {
        found = "Note read",
        stash = "Stash {where}",
        read = "Somebody wrote this down for a reason",
    },
}

local Text = {}
ProjectALife.NoveltyNotesText = Text

function Text.kindsFor(note)
    local order = {}
    local data = ProjectALife.NoveltyData.notes
    for index = 1, #data.order do
        local kind = data.order[index]
        if #Text.usable(kind, note) > 0 then order[#order + 1] = kind end
    end
    return order
end

function Text.usable(kind, note)
    local rows = ProjectALife.NoveltyData.notes.kinds[kind]
    local list = {}
    if type(rows) ~= "table" then return list end
    for index = 1, #rows do
        local joined = table.concat(rows[index], "|")
        local ok = true
        if string.find(joined, "{faction}", 1, true) ~= nil and (note.fa == nil or note.fa == "") then ok = false end
        if string.find(joined, "{friend}", 1, true) ~= nil and (note.f == nil or note.f == "") then ok = false end
        if string.find(joined, "{where}", 1, true) ~= nil and (tonumber(note.sx) == nil or tonumber(note.sy) == nil) then ok = false end
        if string.find(joined, "{place}", 1, true) ~= nil and (note.p == nil or note.p == "") then ok = false end
        if ok then list[#list + 1] = index end
    end
    return list
end

function Text.render(note, px, py)
    local data = ProjectALife.NoveltyData.notes
    local kinds = data.kinds[note.t]
    if type(kinds) ~= "table" then return nil end
    local variant = kinds[tonumber(note.v) or 1] or kinds[1]
    local where = ""
    if tonumber(note.sx) ~= nil and tonumber(note.sy) ~= nil and px ~= nil and py ~= nil then
        where = Novelty.where(tonumber(note.sx), tonumber(note.sy), px, py)
    end
    local vars = {
        name = tostring(note.n or ""), friend = tostring(note.f or ""), faction = tostring(note.fa or ""),
        place = (note.p ~= nil and note.p ~= "") and tostring(note.p) or ProjectALife.Text.forPlayer("out here"),
        day = tostring(note.d or ""), where = where,
    }
    local lines = {}
    for index = 1, #variant do
        lines[#lines + 1] = Novelty.text(variant[index], vars)
    end
    return { title = Novelty.text(data.names[note.t] or data.names.journal), lines = lines, where = where }
end

return Text
