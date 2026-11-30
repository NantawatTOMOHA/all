require "ProjectALife/Core/ALifeHandlers"
require "PZAPI/ModOptions"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeVersion"
require "ProjectALife/Interface/ALifeUiMetrics"
require "ProjectALife/Interface/ALifeDiscordLink"
require "ProjectALife/Interface/ALifeUiSwitch"
require "ProjectALife/Audio/ALifeSoundVolume"

ProjectALife = ProjectALife or {}

local Prefs = {
    fileName = "alife_menu_prefs.ini",
    loaded = false,

    values = { diagnostics = false, recorder = false, diagAutoOff = true, textAnimated = true, rightClick = false, fieldRadio = true, cinematicTalk = true, calm = true,
        repNotify = true, repTab = true },
    legacyKeys = { fieldRadio = "pda" },
    defaultOff = { diagnostics = true, recorder = true, rightClick = true },
    keys = { "diagnostics", "recorder", "diagAutoOff", "textAnimated", "rightClick", "fieldRadio", "cinematicTalk", "calm", "woundPanel",
        "repNotify", "repTab", "peekDoor", "peekLive", "peekLens", "peekFull", "creatorAsyncSave",
        "creatorCompactSave", "creatorSeasonFilter", "talkTheme", "speechBubbles", "compactSpeech",
        "hideMovingSpeech" },
    tickIds = { "speechBubbles", "textAnimated", "rightClick", "diagnostics", "recorder" },

    serverAck = nil,
    announceRefused = nil,
    lastAnnounceMs = nil,
    lastTickMs = nil,
    wasAdmin = nil,
    tickMs = 1000,
    diagAutoMs = 1800000,
    diagOnAtMs = nil,
    autoOffCount = 0,
    announceGapMs = 5000,
    retryGapMs = 3000,
    refusedGapMs = 30000,
    offText = "A-Life diagnostics were off on the server for you - turned on, press again",
    retryText = "A-Life diagnostics were off on the server for you - turned on, retrying",
    disabledText = "A-Life diagnostics are off - Options > Project A-Life",

    optionsId = "ProjectALife",
    textScaleValues = { 1, 1.25, 1.5, 2 },
    textScaleListeners = {},
    maxScaleListeners = 64,
}
ProjectALife.MenuPrefs = Prefs
Prefs.values.woundPanel = true
Prefs.values.peekDoor = true
Prefs.values.peekLive = true
Prefs.values.peekLens = true
Prefs.values.peekFull = true
Prefs.values.creatorAsyncSave = true
Prefs.values.creatorCompactSave = true
Prefs.values.creatorSeasonFilter = true
Prefs.values.talkTheme = true
Prefs.values.speechBubbles = true
Prefs.values.speechBoxV2 = false
Prefs.values.sandboxFullV2 = false
Prefs.values.compactSpeech = true
Prefs.values.speechSize = "small"
Prefs.values.hideMovingSpeech = true
Prefs.values.textScale = 1
Prefs.values.Map_SquadRoutes = false
Prefs.defaultOff.Map_SquadRoutes = true
Prefs.keys[#Prefs.keys + 1] = "Map_SquadRoutes"
Prefs.tickIds[#Prefs.tickIds + 1] = "Map_SquadRoutes"
Prefs.values.startCardsEvery = false
Prefs.defaultOff.startCardsEvery = true
Prefs.keys[#Prefs.keys + 1] = "startCardsEvery"
Prefs.tickIds[#Prefs.tickIds + 1] = "startCardsEvery"
Prefs.values.startCardsSkip = false
Prefs.defaultOff.startCardsSkip = true
Prefs.keys[#Prefs.keys + 1] = "startCardsSkip"
Prefs.tickIds[#Prefs.tickIds + 1] = "startCardsSkip"
Prefs.values.sandboxFull = true
Prefs.keys[#Prefs.keys + 1] = "sandboxFull"
Prefs.tickIds[#Prefs.tickIds + 1] = "sandboxFull"
Prefs.values.menuCard = true
Prefs.keys[#Prefs.keys + 1] = "menuCard"
Prefs.tickIds[#Prefs.tickIds + 1] = "menuCard"
Prefs.values.devRows = false
Prefs.defaultOff.devRows = true
Prefs.keys[#Prefs.keys + 1] = "devRows"
Prefs.tickIds[#Prefs.tickIds + 1] = "devRows"
Prefs.values.perfHud = false
Prefs.defaultOff.perfHud = true
Prefs.keys[#Prefs.keys + 1] = "perfHud"
Prefs.tickIds[#Prefs.tickIds + 1] = "perfHud"
Prefs.devKeys = { diagnostics = true, recorder = true, perfHud = true, devRows = true }
Prefs.devIds = { "perfHud", "devRows" }
Prefs.values.spawnCount = 0
Prefs.spawnCounts = { 1, 2, 3, 4, 5, 6, 8, 10 }
Prefs.values.uiClassic = false
Prefs.defaultOff.uiClassic = true
Prefs.keys[#Prefs.keys + 1] = "uiClassic"
Prefs.values.uiButtonSlot = "auto"
Prefs.slotChoices = { "auto", "s1", "s2", "s3", "s4", "s5", "s6" }
Prefs.interfaceKeys = { "uiHud", "uiSideButtons", "uiJournalButton", "uiRepBar", "menuRows", "uiInventoryRows", "uiToasts", "startCard", "uiCompanionRows" }
for _, key in ipairs(Prefs.interfaceKeys) do
    Prefs.values[key] = true
    Prefs.keys[#Prefs.keys + 1] = key
end
Prefs.soundIds = ProjectALife.SoundVolume.ids
Prefs.soundPrefix = "vol_"
for _, id in ipairs(Prefs.soundIds) do Prefs.values[Prefs.soundPrefix .. id] = 100 end
Prefs.values.Map_Labels = "smart"
Prefs.values.Map_Search = ""
Prefs.choices = { speechSize = { small = true, medium = true, large = true }, Map_Labels = { smart = true, all = true, none = true },
    uiButtonSlot = { auto = true, s1 = true, s2 = true, s3 = true, s4 = true, s5 = true, s6 = true } }
Prefs.mapChips = { "Friendly", "Neutral", "Hostile", "Vehicles", "Outposts" }
for _, chip in ipairs(Prefs.mapChips) do
    Prefs.values["Map_Show" .. chip] = true
    Prefs.keys[#Prefs.keys + 1] = "Map_Show" .. chip
end

function Prefs.clampScale(value)
    local number = tonumber(value)
    if number == nil or number ~= number then return 1 end
    local choices = Prefs.textScaleValues
    if number <= choices[1] then return choices[1] end
    if number >= choices[#choices] then return choices[#choices] end
    local best, gap = 1, nil
    for _, choice in ipairs(Prefs.textScaleValues) do
        local distance = math.abs(choice - number)
        if gap == nil or distance < gap then best, gap = choice, distance end
    end
    return best
end

function Prefs.clampPercent(value)
    local number = tonumber(value)
    if number == nil or number ~= number then return 100 end
    if number < 0 then return 0 end
    if number > 100 then return 100 end
    return math.floor(number + 0.5)
end

-- 0 means the spawn window default count; any other value is one of Prefs.spawnCounts.
function Prefs.clampSpawnCount(value)
    local number = tonumber(value)
    if number == nil or number ~= number or number < 1 then return 0 end
    local best, gap = nil, nil
    for _, choice in ipairs(Prefs.spawnCounts) do
        local distance = math.abs(choice - number)
        if gap == nil or distance < gap then best, gap = choice, distance end
    end
    return best or 0
end

function Prefs.spawnCount()
    return Prefs.clampSpawnCount(Prefs.load().spawnCount)
end

function Prefs.setSpawnCount(value)
    local values = Prefs.load()
    values.spawnCount = Prefs.clampSpawnCount(value)
    Prefs.persist()
    return values.spawnCount
end

function Prefs.soundPercent(id)
    return Prefs.clampPercent(Prefs.load()[Prefs.soundPrefix .. tostring(id)])
end

function Prefs.setSoundPercent(id, value)
    local key = Prefs.soundPrefix .. tostring(id)
    local values = Prefs.load()
    if values[key] == nil then return nil end
    values[key] = Prefs.clampPercent(value)
    return values[key]
end

function Prefs.load()
    if Prefs.loaded then return Prefs.values end
    Prefs.loaded = true
    if type(getFileReader) ~= "function" then return Prefs.values end
    local stale = false
    pcall(function()
        local reader = getFileReader(Prefs.fileName, true)
        if reader == nil then return end
        local legacy, seenCurrent = nil, false
        while true do
            local line = reader:readLine()
            if line == nil then break end
            local key, value = string.match(line, "^%s*([%a%d_]+)%s*=%s*([%w%.]+)%s*$")

            if key ~= nil and key == Prefs.legacyKeys.fieldRadio then
                legacy = value == "true"
            elseif key == "textScale" then
                Prefs.values.textScale = Prefs.clampScale(value)
            elseif key == "spawnCount" then
                Prefs.values.spawnCount = Prefs.clampSpawnCount(value)
            elseif key ~= nil and string.sub(key, 1, #Prefs.soundPrefix) == Prefs.soundPrefix and Prefs.values[key] ~= nil then
                Prefs.values[key] = Prefs.clampPercent(value)
            elseif key ~= nil and Prefs.values[key] ~= nil then
                if Prefs.choices[key] ~= nil then
                    if Prefs.choices[key][value] == true then Prefs.values[key] = value end
                elseif key == "Map_Search" then
                    Prefs.values[key] = string.gsub(string.sub(value, 1, 24), "%.", " ")
                else Prefs.values[key] = value == "true" end
                if key == "fieldRadio" then seenCurrent = true end
            end
        end
        reader:close()
        if not seenCurrent and legacy ~= nil then Prefs.values.fieldRadio = legacy end
        stale = legacy ~= nil
        if not Prefs.values.sandboxFullV2 then
            Prefs.values.sandboxFull = true
            Prefs.values.sandboxFullV2 = true
            stale = true
        end
        if not Prefs.values.speechBoxV2 then
            Prefs.values.speechBubbles = true
            Prefs.values.speechBoxV2 = true
            stale = true
        end
    end)
    if stale then
        Prefs.persist()
    end
    return Prefs.values
end

function Prefs.persist()
    if type(getFileWriter) ~= "function" then return false end
    local ok, written = pcall(function()
        local writer = getFileWriter(Prefs.fileName, true, false)
        if writer == nil then return false end
        for _, key in ipairs(Prefs.keys) do
            local on
            if Prefs.defaultOff[key] then on = Prefs.values[key] == true else on = Prefs.values[key] ~= false end
            writer:write(key .. " = " .. tostring(on) .. "\n")
        end
        writer:write("speechBoxV2 = true\n")
        writer:write("sandboxFullV2 = true\n")
        writer:write("speechSize = " .. Prefs.values.speechSize .. "\n")
        writer:write("Map_Labels = " .. Prefs.mapLabels() .. "\n")
        writer:write("uiButtonSlot = " .. Prefs.uiButtonSlot() .. "\n")
        local search = string.gsub(string.gsub(Prefs.mapSearch(), "[^%w ]", ""), " ", ".")
        if search ~= "" then writer:write("Map_Search = " .. search .. "\n") end
        writer:write("textScale = " .. string.format("%.2f", Prefs.clampScale(Prefs.values.textScale)) .. "\n")
        writer:write("spawnCount = " .. string.format("%.0f", Prefs.clampSpawnCount(Prefs.values.spawnCount)) .. "\n")
        for _, id in ipairs(Prefs.soundIds) do
            writer:write(Prefs.soundPrefix .. id .. " = " .. string.format("%.0f", Prefs.soundPercent(id)) .. "\n")
        end
        writer:close()
        return true
    end)
    return ok and written == true
end

function Prefs.diagnostics()
    return Prefs.load().diagnostics == true and Prefs.devOk()
end

function Prefs.recorder()
    local values = Prefs.load()
    return values.diagnostics == true and values.recorder == true and Prefs.devOk()
end

function Prefs.rightClickOn()
    local values = Prefs.load()
    if values.diagnostics == true and values.rightClick ~= true and not Prefs.devOk() then return false end
    return values.rightClick == true or values.diagnostics == true
end

-- DevMode decides who may run diagnostics; without it (row off, tests) the saved prefs count as before
function Prefs.devOk(player)
    local dev = ProjectALife.DevMode
    if type(dev) ~= "table" or type(dev.allowed) ~= "function" then return true end
    return dev.allowed(player) == true
end

function Prefs.devRowOn()
    local dev = ProjectALife.DevMode
    return type(dev) == "table" and type(dev.gateOn) == "function" and dev.gateOn() == true
end

function Prefs.devTip(new, old)
    if Prefs.devRowOn() then return new end
    return old
end

function Prefs.menuRows()
    return ProjectALife.UiSwitch == nil or ProjectALife.UiSwitch.on("menuRows")
end

-- Main menu A-LIFE CREATOR card. Row off or a missing pref reads ON.
function Prefs.menuCardOn()
    local ex = ProjectALife.Experiments
    if ex == nil or type(ex.enabled) ~= "function" or not ex.enabled("menu_card_toggle") then return true end
    return Prefs.load().menuCard ~= false
end

function Prefs.openCreator()
    local creator = ProjectALife.CreatorScreen
    if creator == nil or type(creator.open) ~= "function" then return false end
    local ok, opened = pcall(creator.open)
    return ok and opened == true
end

function Prefs.devRowsAllowed(player)
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" or lab.enabled("fix5_dev_rows") ~= true then return true end
    if Prefs.load().devRows == true and Prefs.devOk(player) then return true end
    if player == nil and type(getSpecificPlayer) == "function" then player = getSpecificPlayer(0) end
    return Prefs.adminAccess(player) == true
end

function Prefs.menuDevRows(player)
    return Prefs.diagnostics() and Prefs.devRowsAllowed(player)
end

-- A square holding a plain infected and no A-Life body gets no A-Life rows.
function Prefs.zombieClick(worldobjects, square)
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" or lab.enabled("fix5_dev_rows") ~= true then return false end
    if type(instanceof) ~= "function" then return false end
    local plain = false
    local function look(candidate)
        if candidate == nil or not instanceof(candidate, "IsoZombie") then return false end
        local data = nil
        if type(candidate.getModData) == "function" then
            local ok, found = pcall(candidate.getModData, candidate)
            if ok then data = found end
        end
        if type(data) == "table" and data.ProjectALifeOwned == true then return true end
        plain = true
        return false
    end
    for _, object in ipairs(type(worldobjects) == "table" and worldobjects or {}) do
        if look(object) then return false end
    end
    local moving = nil
    if square ~= nil and type(square.getMovingObjects) == "function" then
        local ok, list = pcall(square.getMovingObjects, square)
        if ok then moving = list end
    end
    local count = 0
    if moving ~= nil then
        local ok, size = pcall(moving.size, moving)
        if ok then count = tonumber(size) or 0 end
    end
    for index = 0, count - 1 do
        local ok, object = pcall(moving.get, moving, index)
        if ok and look(object) then return false end
    end
    return plain
end

function Prefs.radioPanelOn()
    return Prefs.load().fieldRadio ~= false
end

function Prefs.talkStyle()
    if Prefs.load().cinematicTalk == false then return "Classic" end
    return "Cinematic"
end

function Prefs.setTalkStyle(style)
    Prefs.load().cinematicTalk = style ~= "Classic"
    Prefs.persist()
    Prefs.syncOptions()
    return Prefs.talkStyle()
end

function Prefs.talkTheme()
    if Prefs.load().talkTheme == false then return "Classic" end
    return "A-Life"
end

function Prefs.setTalkTheme(theme)
    Prefs.load().talkTheme = theme ~= "Classic"
    Prefs.persist()
    Prefs.syncOptions()
    return Prefs.talkTheme()
end

Prefs.talkWindowChoices = { "new", "classic", "server" }
Prefs.talkWindowLabels = { new = "New", classic = "Classic", server = "Server default" }

function Prefs.talkWindowOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("ui3_talk_window") == true
end

function Prefs.talkWindowIndex()
    local ui = ProjectALife.UI2Prefs
    local value = ui ~= nil and type(ui.get) == "function" and ui.get("talkWindow") or "server"
    for index, key in ipairs(Prefs.talkWindowChoices) do
        if key == value then return index end
    end
    return #Prefs.talkWindowChoices
end

function Prefs.applyTalkWindow(options)
    if not Prefs.talkWindowOn() then return false end
    local ui = ProjectALife.UI2Prefs
    local option = options:getOption("talkWindow")
    if ui == nil or option == nil or type(ui.setTalkWindow) ~= "function" then return false end
    local key = Prefs.talkWindowChoices[option:getValue()]
    if key == nil or key == ui.get("talkWindow") then return false end
    return ui.setTalkWindow(key)
end

function Prefs.moveUiOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("ui3_move_ui") == true
end

function Prefs.resetUi()
    local place = ProjectALife.UIPos
    if place == nil or type(place.resetAll) ~= "function" then return false end
    return place.resetAll()
end

function Prefs.calmOn()
    return Prefs.load().calm ~= false
end

function Prefs.speechBubblesOn()
    return Prefs.load().speechBubbles ~= false
end

function Prefs.compactSpeechOn()
    return Prefs.load().compactSpeech ~= false
end

function Prefs.speechSize()
    local value = Prefs.load().speechSize
    if value == "large" then return 3 end
    if value == "medium" then return 2 end
    return 1
end

function Prefs.textAnimated()
    return Prefs.load().textAnimated ~= false
end

function Prefs.setTextAnimated(enabled)
    Prefs.load().textAnimated = enabled == true
    Prefs.persist()
    Prefs.syncOptions()
    return Prefs.textAnimated()
end

function Prefs.uiButtonSlot()
    local value = Prefs.load().uiButtonSlot
    if Prefs.choices.uiButtonSlot[value] == true then return value end
    return "auto"
end

function Prefs.uiButtonSlotIndex()
    local value = Prefs.uiButtonSlot()
    for index, key in ipairs(Prefs.slotChoices) do
        if key == value then return index end
    end
    return 1
end

function Prefs.comboOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("relfix_options_combo") == true
end

-- the saved choice of a page combo box; the page shows it on every open, so Accept keeps it
function Prefs.comboIndex(id)
    if id == "textScale" then return Prefs.textScaleIndex(Prefs.textScale()) end
    if Prefs.comboOn() then
        if id == "talkWindow" then return Prefs.talkWindowIndex() end
        if id == "uiButtonSlot" then return Prefs.uiButtonSlotIndex() end
    end
    return Prefs.speechSize()
end

function Prefs.sandboxFull()
    return Prefs.tickState("sandboxFull")
end

function Prefs.startCardsEvery()
    return Prefs.tickState("startCardsEvery")
end

function Prefs.startCardsSkip()
    return Prefs.tickState("startCardsSkip")
end

function Prefs.squadRoutesOn()
    return Prefs.tickState("Map_SquadRoutes")
end

function Prefs.setSquadRoutes(enabled)
    Prefs.load().Map_SquadRoutes = enabled == true
    Prefs.persist()
    Prefs.syncOptions()
    return Prefs.squadRoutesOn()
end

function Prefs.mapLabels()
    local value = Prefs.load().Map_Labels
    if type(value) == "string" and Prefs.choices.Map_Labels[value] == true then return value end
    return "smart"
end

function Prefs.setMapLabels(value)
    if Prefs.choices.Map_Labels[value] ~= true then value = "smart" end
    Prefs.load().Map_Labels = value
    Prefs.persist()
    return value
end

function Prefs.mapShow(name)
    return Prefs.load()["Map_Show" .. tostring(name)] ~= false
end

function Prefs.setMapShow(name, enabled)
    local values = Prefs.load()
    if values["Map_Show" .. tostring(name)] == nil then return false end
    values["Map_Show" .. tostring(name)] = enabled == true
    Prefs.persist()
    return enabled == true
end

function Prefs.mapSearch()
    local value = Prefs.load().Map_Search
    if type(value) ~= "string" then return "" end
    return value
end

function Prefs.setMapSearch(text)
    local clean = string.gsub(tostring(text or ""), "[^%w ]", "")
    Prefs.load().Map_Search = string.sub(clean, 1, 24)
    Prefs.persist()
    return Prefs.mapSearch()
end

function Prefs.hideMovingSpeechOn()
    return Prefs.load().hideMovingSpeech ~= false
end

function Prefs.woundPanelOn()
    return Prefs.load().woundPanel ~= false
end

function Prefs.repNotifyOn()
    return Prefs.load().repNotify ~= false
end

function Prefs.repTabOn()
    return Prefs.load().repTab ~= false
end

function Prefs.peekDoorOn()
    return Prefs.load().peekDoor ~= false
end

function Prefs.peekLiveOn()
    return Prefs.load().peekLive ~= false
end

function Prefs.peekLensOn()
    return Prefs.load().peekLens ~= false
end

function Prefs.peekFullOn()
    return Prefs.load().peekFull ~= false
end

function Prefs.creatorAsyncSaveOn()
    return Prefs.load().creatorAsyncSave ~= false
end

function Prefs.creatorCompactSaveOn()
    return Prefs.load().creatorCompactSave ~= false
end

function Prefs.creatorSeasonFilterOn()
    return Prefs.load().creatorSeasonFilter ~= false
end

function Prefs.textScale()
    return Prefs.clampScale(Prefs.load().textScale)
end

function Prefs.onTextScale(callback)
    if type(callback) ~= "function" then return false end
    local list = Prefs.textScaleListeners
    for _, known in ipairs(list) do
        if known == callback then return false end
    end
    if #list >= Prefs.maxScaleListeners then table.remove(list, 1) end
    list[#list + 1] = callback
    return true
end

function Prefs.offTextScale(callback)
    local list = Prefs.textScaleListeners
    for index = #list, 1, -1 do
        if list[index] == callback then
            table.remove(list, index)
            return true
        end
    end
    return false
end

function Prefs.notifyTextScale(scale)
    local copy = {}
    for index, callback in ipairs(Prefs.textScaleListeners) do copy[index] = callback end
    for _, callback in ipairs(copy) do pcall(callback, scale) end
    return #copy
end

function Prefs.setTextScale(value)
    local values = Prefs.load()
    local scale = Prefs.clampScale(value)
    local changed = values.textScale ~= scale
    values.textScale = scale
    Prefs.persist()
    Prefs.syncOptions()
    if changed then Prefs.notifyTextScale(scale) end
    return scale
end

function Prefs.textScaleIndex(scale)
    scale = Prefs.clampScale(scale)
    for index, value in ipairs(Prefs.textScaleValues) do
        if value == scale then return index end
    end
    return 1
end

function Prefs.setRightClick(enabled)
    Prefs.load().rightClick = enabled == true
    Prefs.persist()
    Prefs.syncOptions()
    return Prefs.values.rightClick
end

function Prefs.setDiagnostics(enabled)
    enabled = enabled == true and Prefs.devOk()
    Prefs.load().diagnostics = enabled
    if enabled then Prefs.diagTickedLaunch = true end
    Prefs.syncDiagClock()
    Prefs.persist()
    Prefs.syncOptions()
    return Prefs.diagnostics()
end

function Prefs.warnSlow()
    if not Prefs.diagnostics() then return false end
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if player == nil then return false end
    local line = "A-Life Diagnostics is ON and slows the game. Turn it off in Options > Project A-Life"
    local text = type(ProjectALife) == "table" and ProjectALife.Text or nil
    if type(text) == "table" and type(text.ui) == "function" then
        local ok, translated = pcall(text.ui, line)
        if ok and type(translated) == "string" then line = translated end
    end
    if ProjectALife.Notice ~= nil and ProjectALife.Notice.line("system", line, "warn", "system:diag", { prio = 2, ttl = 8000 }) then return true end
    if HaloTextHelper == nil or type(HaloTextHelper.addText) ~= "function" then return false end
    return pcall(HaloTextHelper.addText, player, line) == true
end

function Prefs.diagAutoOffOn()
    local log = ProjectALife.PerfLog
    if log ~= nil and log.keepsDiagnostics() then return false end
    return Prefs.load().diagAutoOff ~= false
end

function Prefs.syncDiagClock(nowMs)
    if not Prefs.diagnostics() then
        Prefs.diagOnAtMs = nil
        return false
    end
    if Prefs.diagOnAtMs == nil then
        Prefs.diagOnAtMs = tonumber(nowMs) or (type(getTimestampMs) == "function" and getTimestampMs() or 0)
    end
    return true
end

function Prefs.autoOffDue(nowMs)
    if not Prefs.diagnostics() or not Prefs.diagAutoOffOn() or Prefs.diagOnAtMs == nil then return false end
    local now = tonumber(nowMs) or 0
    return now >= Prefs.diagOnAtMs and now - Prefs.diagOnAtMs >= Prefs.diagAutoMs
end

function Prefs.say(line)
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if player == nil then return false end
    local text = type(ProjectALife) == "table" and ProjectALife.Text or nil
    if type(text) == "table" and type(text.ui) == "function" then
        local ok, translated = pcall(text.ui, line)
        if ok and type(translated) == "string" then line = translated end
    end
    if ProjectALife.Notice ~= nil and ProjectALife.Notice.line("system", line, "info") then return true end
    if HaloTextHelper == nil or type(HaloTextHelper.addText) ~= "function" then return false end
    return pcall(HaloTextHelper.addText, player, line) == true
end

function Prefs.autoOff(reason)
    if not Prefs.diagnostics() then return false end
    Prefs.setDiagnostics(false)
    Prefs.setRecorder(false)
    Prefs.autoOffCount = Prefs.autoOffCount + 1
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    local rules = ProjectALife.MenuRules
    if player ~= nil and rules ~= nil and type(rules.apply) == "function" then pcall(rules.apply, player) end
    Prefs.say("Diagnostics turned off automatically, re-enable it in A-Life settings")
    return true
end

function Prefs.onStart()
    if not Prefs.diagnostics() then return false end
    if Prefs.diagTickedLaunch ~= true and Prefs.diagAutoOffOn() then return Prefs.autoOff("start") end
    Prefs.syncDiagClock()
    return false
end

function Prefs.setRecorder(enabled)
    Prefs.load().recorder = enabled == true and Prefs.devOk()
    Prefs.persist()
    Prefs.syncOptions()
    return Prefs.recorder()
end

function Prefs.optionValue(id)
    if id == "streamerMode" then return Prefs.streamerOn() end
    if Prefs.devKeys[id] == true and not Prefs.devOk() then return false end
    return Prefs.load()[id] == true
end

function Prefs.streamerRow()
    local streamer = ProjectALife.StreamerMode
    return streamer ~= nil and type(streamer.rowOn) == "function" and streamer.rowOn() == true
end

function Prefs.streamerOn()
    local streamer = ProjectALife.StreamerMode
    return streamer ~= nil and type(streamer.on) == "function" and streamer.on() == true
end

function Prefs.applyStreamer(options)
    local streamer = ProjectALife.StreamerMode
    if streamer == nil or options == nil or type(options.getOption) ~= "function" then return false end
    local option = options:getOption("streamerMode")
    if option == nil or type(option.getValue) ~= "function" then return false end
    local wanted = option:getValue() == true
    if wanted == Prefs.streamerOn() then return false end
    return streamer.setOn(wanted)
end

function Prefs.tickState(id)
    local values = Prefs.load()
    if Prefs.devKeys[id] == true and not Prefs.devOk() then return false end
    if Prefs.defaultOff[id] then return values[id] == true end
    return values[id] ~= false
end

function Prefs.syncOptions()
    local api = PZAPI and PZAPI.ModOptions
    if api == nil or type(api.Dict) ~= "table" then return false end
    local options = api.Dict[Prefs.optionsId]
    if options == nil or type(options.getOption) ~= "function" then return false end
    for _, id in ipairs(Prefs.tickIds) do
        local option = options:getOption(id)
        if option ~= nil and type(option.setValue) == "function" then option:setValue(Prefs.tickState(id)) end
    end
    local speechSize, textScale = options:getOption("speechSize"), options:getOption("textScale")
    if speechSize ~= nil then speechSize:setValue(Prefs.speechSize()) end
    if textScale ~= nil then textScale:setValue(Prefs.textScaleIndex(Prefs.textScale())) end
    local slotOption = options:getOption("uiButtonSlot")
    if slotOption ~= nil then slotOption:setValue(Prefs.uiButtonSlotIndex()) end
    local talkOption = options:getOption("talkWindow")
    if talkOption ~= nil and type(talkOption.setValue) == "function" then talkOption:setValue(Prefs.talkWindowIndex()) end
    local streamer = options:getOption("streamerMode")
    if streamer ~= nil and type(streamer.setValue) == "function" then streamer:setValue(Prefs.streamerOn()) end
    for _, id in ipairs(Prefs.soundIds) do
        local slider = options:getOption(Prefs.soundPrefix .. id)
        if slider ~= nil and type(slider.setValue) == "function" then slider:setValue(Prefs.soundPercent(id)) end
    end
    Prefs.followDiagnostics(options, Prefs.diagnostics())
    return true
end

function Prefs.followDiagnostics(options, enabled)
    if options == nil or type(options.getOption) ~= "function" then return end
    local recorder = options:getOption("recorder")
    if recorder ~= nil and type(recorder.setEnabled) == "function" then recorder:setEnabled(enabled == true) end
    local rightClick = options:getOption("rightClick")
    if rightClick ~= nil and type(rightClick.setEnabled) == "function" then rightClick:setEnabled(enabled ~= true) end
    Prefs.followBlock(options)
end

function Prefs.diagBlock(player)
    local dev = Prefs.devBlock(player)
    if dev ~= nil then return dev end
    local experiments = ProjectALife.Experiments
    if experiments ~= nil and type(experiments.enabled) == "function" and not experiments.enabled("diag_menu_honest") then return nil end
    if player == nil then return nil end
    if not Prefs.permitted(player) then return "Needs admin on this server" end
    if not Prefs.adminAccess(player) and not Prefs.sandboxWanted() then return "The server disabled it" end
    return nil
end

-- the reason the Options page greys the developer rows in game; the main menu (no player) keeps them open
function Prefs.devBlock(player)
    if player == nil or Prefs.devOk(player) then return nil end
    if type(isClient) == "function" and isClient() then return "Needs admin on this server" end
    return "Needs debug mode"
end

function Prefs.followDev(options, player)
    if not Prefs.devRowOn() then return end
    local open = Prefs.devBlock(player) == nil
    for _, id in ipairs(Prefs.devIds) do
        local option = options:getOption(id)
        if option ~= nil and type(option.setEnabled) == "function" then option:setEnabled(open) end
    end
end

function Prefs.followBlock(options)
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    local reason = Prefs.diagBlock(player)
    local diag = options:getOption("diagnostics")
    if diag ~= nil and type(diag.setEnabled) == "function" then diag:setEnabled(reason == nil) end
    Prefs.followDev(options, player)
    if reason == nil then
        Prefs.blockLogged = nil
        return nil
    end
    reason = ProjectALife.Text.ui(reason)
    if diag ~= nil and diag.element ~= nil then diag.element.tooltip = reason end
    if Prefs.blockLogged ~= reason then
        Prefs.blockLogged = reason
        print("[A-Life] Diagnostics right-click tools unavailable: " .. reason)
    end
    return reason
end

function Prefs.toggleDiagnostics()
    return Prefs.setDiagnostics(not Prefs.diagnostics())
end

function Prefs.toggleRecorder()
    return Prefs.setRecorder(not (Prefs.load().recorder == true))
end

function Prefs.sandboxWanted()
    local sandbox = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    if type(sandbox) ~= "table" then return true end
    local value = sandbox.Debug_ShowAdminTools
    if value == nil then return true end
    return value == true
end

function Prefs.serverAdmin(player)
    if type(isAdmin) == "function" and isAdmin() then return true end

    if player == nil or type(player.getAccessLevel) ~= "function" then return false end
    local ok, level = pcall(player.getAccessLevel, player)
    level = ok and string.lower(tostring(level or "")) or ""
    return level == "admin"
end

function Prefs.adminAccess(player)

    if Prefs.serverAdmin(player) then return true end
    return type(isDebugEnabled) == "function" and isDebugEnabled() == true
end

function Prefs.permitted(player)
    if Prefs.adminAccess(player) then return true end
    return type(isClient) ~= "function" or not isClient()
end

function Prefs.allowed(player)
    if not Prefs.permitted(player) then return false end
    if not Prefs.diagnostics() then return false end
    if Prefs.adminAccess(player) then return true end
    return Prefs.sandboxWanted()
end

function Prefs.safehouseTools(player)
    return Prefs.rightClickOn() and Prefs.permitted(player)
end

function Prefs.resetAnnounce()
    Prefs.serverAck = nil
    Prefs.announceRefused = nil
    Prefs.lastAnnounceMs = nil
    Prefs.lastTickMs = nil
    Prefs.wasAdmin = nil
end

function Prefs.announceDue(nowMs, gapMs)
    if Prefs.serverAck == true then return false end
    local now, last = tonumber(nowMs) or 0, tonumber(Prefs.lastAnnounceMs)
    if last ~= nil and now >= last
            and now - last < (tonumber(gapMs) or Prefs.announceGapMs) then
        return false
    end
    Prefs.lastAnnounceMs = now
    return true
end

function Prefs.reannounce(player, nowMs, gapMs)
    local rules = ProjectALife.MenuRules
    if player == nil or rules == nil or type(rules.apply) ~= "function" then return false end
    if not Prefs.allowed(player) or not Prefs.announceDue(nowMs, gapMs) then return false end
    return rules.apply(player) == true
end

function Prefs.acknowledge(reply)
    if type(reply) ~= "table" then return false end
    local refused = nil
    if reply.ok ~= true then refused = tostring(reply.reason or "refused") end
    local changed = refused ~= nil and refused ~= Prefs.announceRefused
    Prefs.serverAck = reply.ok == true and reply.enabled == true
    Prefs.announceRefused = refused
    return changed
end

function Prefs.diagnosticsRefused(player, nowMs)
    local now, last = tonumber(nowMs) or 0, tonumber(Prefs.lastAnnounceMs)

    if last == nil or now < last or now - last >= Prefs.retryGapMs then
        Prefs.serverAck = nil
    end
    Prefs.reannounce(player, now, Prefs.retryGapMs)
    if player ~= nil and Prefs.allowed(player) then return Prefs.lastAnnounceMs end
    return nil
end

function Prefs.refusedText(player)
    if player ~= nil and Prefs.allowed(player) then return ProjectALife.Text.ui(Prefs.offText) end
    return ProjectALife.Text.ui(Prefs.disabledText)
end

function Prefs.serviceForgot(player)
    if player == nil or (type(isClient) == "function" and isClient()) then return false end
    local service = ProjectALife.DebugService
    if service == nil or type(service.diagnosticsAllowed) ~= "function" then return false end
    return service.diagnosticsAllowed(player) ~= true
end

function Prefs.announceTick()
    if not Prefs.diagnostics() then return false end
    local now = type(getTimestampMs) == "function" and getTimestampMs() or 0
    local last = Prefs.lastTickMs
    if last ~= nil and now >= last and now - last < Prefs.tickMs then return false end
    Prefs.lastTickMs = now
    Prefs.syncDiagClock(now)
    if Prefs.autoOffDue(now) then return Prefs.autoOff("timer") end
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    local admin = player ~= nil and Prefs.serverAdmin(player)
    if Prefs.wasAdmin ~= nil and admin ~= Prefs.wasAdmin then
        Prefs.serverAck = nil
        Prefs.announceRefused = nil
        Prefs.lastAnnounceMs = nil
    end
    Prefs.wasAdmin = admin
    if Prefs.serverAck == true and Prefs.serviceForgot(player) then Prefs.serverAck = nil end
    if player == nil or not Prefs.permitted(player) then
        local rules = ProjectALife.MenuRules
        if rules ~= nil and type(rules.apply) == "function" then rules.apply(player, true) end
        return false
    end
    if Prefs.serverAck == true then return false end
    local gap = Prefs.announceGapMs
    if Prefs.announceRefused ~= nil then gap = Prefs.refusedGapMs end
    return Prefs.reannounce(player, now, gap)
end

if type(Events) == "table" and Events.OnTick ~= nil
        and type(Events.OnTick.Add) == "function" then
    if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeMenuPrefs", Prefs.announceTick) else Events.OnTick.Add(Prefs.announceTick) end
end

function Prefs.soundRows(Text)
    return {
        { id = "master", name = Text.ui("A-Life master volume"), tip = Text.ui("Scales every A-Life sound. It is also multiplied by the game's own sound volume.") },
        { id = "ambient", name = Text.ui("Ambient and nature"), tip = Text.ui("Ocean, forest and the outpost ambience.") },
        { id = "meta", name = Text.ui("World events"), tip = Text.ui("Distant gunfire, artillery, sirens, bells, car crashes, eerie sounds and number stations.") },
        { id = "heli", name = Text.ui("Helicopters"), tip = Text.ui("Helicopter rotors, flybys, crashes and the rescue ride.") },
        { id = "combat", name = Text.ui("Guns and combat"), tip = Text.ui("NPC gunshots, bullet whizz, impacts and melee hits.") },
        { id = "radio", name = Text.ui("Radio and broadcasts"), tip = Text.ui("The field radio, TV and police radio, outpost radio and announcements.") },
        { id = "phones", name = Text.ui("Phones"), tip = Text.ui("Ringing house phones, carried phones and alarms.") },
        { id = "npc", name = Text.ui("NPC voices and footsteps"), tip = Text.ui("NPC speech sounds, cries, reactions and footsteps.") },
        { id = "music", name = Text.ui("Music"), tip = Text.ui("Camp music, helicopter music and the ending.") },
        { id = "interface", name = Text.ui("Interface sounds"), tip = Text.ui("Menu clicks, creator previews and cue sounds.") },
    }
end

function Prefs.addSoundSliders(options, Text)
    options:addTitle(Text.ui("A-Life sound volume"))
    for _, row in ipairs(Prefs.soundRows(Text)) do
        options:addSlider(Prefs.soundPrefix .. row.id, row.name, 0, 100, 5, Prefs.soundPercent(row.id), row.tip)
    end
    options:addDescription(Text.ui("Applies on this computer only. On a dedicated server, sounds the server plays for everyone follow only the game's own volume."))
end

function Prefs.registerOptions()
    local api = PZAPI and PZAPI.ModOptions
    if api == nil then return false end
    local Text = ProjectALife.Text
    local options = api:getOptions("ProjectALife")
    if options == nil then
        options = api:create("ProjectALife", Text.ui("Project A-Life"))
        options:addTitle(Text.ui("Text"))
        local scale = options:addComboBox("textScale", Text.ui("Text size"),
            Text.ui("Makes A-Life windows and NPC talk bigger. Applies as soon as you accept."))
        for index, choice in ipairs(Prefs.textScaleChoices) do
            scale:addItem(choice.label, Prefs.textScaleIndex(Prefs.textScale()) == index)
        end
        options:addTickBox("speechBubbles", Text.ui("Boxed NPC speech"), Prefs.speechBubblesOn(),
            Text.ui("On: named speech boxes. Off: the game's plain floating text above NPC heads. Applies at once on this computer only, including multiplayer."))
        options:addTickBox("textAnimated", Text.ui("Animated text"), Prefs.textAnimated(),
            Text.ui("On: text writes itself like a typewriter, and a click or a key skips it. Off: text appears at once. Also in the journal settings."))
        if Prefs.talkWindowOn() then
            local talk = options:addComboBox("talkWindow", Text.ui("Talk window"),
                Text.ui("New is the minimal talk strip. Classic is the older talk window with numbered answers. Server default follows the host. Applies to the next talk. Also in the journal settings"))
            local at = Prefs.talkWindowIndex()
            for index, key in ipairs(Prefs.talkWindowChoices) do
                talk:addItem(Text.ui(Prefs.talkWindowLabels[key]), at == index)
            end
        end
        if Prefs.moveUiOn() then
            options:addButton("resetUi", Text.ui("Reset UI positions"),
                Text.ui("Puts every moved A-Life window and screen element back to its default place"), Prefs.resetUi)
            options:addDescription(Text.ui("To move screen elements: journal, Settings, Move UI elements. Windows can always be dragged by their title bar"))
        end
        local slot = options:addComboBox("uiButtonSlot", Text.ui("Journal button position"),
            Text.ui("Auto moves the A-Life journal button to a free spot on the left bar so it never covers another mod's icon. The other choices move it down by that many slots."))
        local slotLabels = { Text.ui("Auto"), Text.ui("Down 1"), Text.ui("Down 2"), Text.ui("Down 3"), Text.ui("Down 4"), Text.ui("Down 5"), Text.ui("Down 6") }
        for index, label in ipairs(slotLabels) do
            slot:addItem(label, Prefs.uiButtonSlotIndex() == index)
        end
        options:addTickBox("sandboxFull", Text.ui("Show every A-Life sandbox option"), Prefs.sandboxFull(),
            Text.ui("Off: the new-game sandbox screen lists only the main A-Life options. On: it lists all of them (long). Server admin panels always list all. Applies the next time the sandbox screen is built."))
        options:addTickBox("Map_SquadRoutes", Text.ui("Squad route lines on the map"), Prefs.squadRoutesOn(),
            Text.ui("Admin squad map: draws a thin arrow line from each squad to where it is going. Dashed means planned, solid means moving now. Also a button on the map."))
        if ProjectALife.SoundVolume.on() then Prefs.addSoundSliders(options, Text) end
        options:addTitle(Text.ui("New game"))
        if ProjectALife.Experiments ~= nil and ProjectALife.Experiments.enabled("startapply_all_modes") then
            options:addTickBox("startCardsSkip", Text.ui("Skip the difficulty cards in game modes"), Prefs.startCardsSkip(),
                Text.ui("The difficulty and population cards open after the spawn point in every single player game mode. Tick this to go straight to character creation with the game mode settings. Custom sandbox always shows them"))
        else
            options:addTickBox("startCardsEvery", Text.ui("Difficulty cards on every new game"), Prefs.startCardsEvery(),
                Text.ui("Shows the difficulty and population cards after the spawn point on every new single player game, not only in custom sandbox. Your pick is written to the same A-Life options. Esc keeps the game mode settings"))
        end
        if Prefs.streamerRow() then
            options:addTickBox("streamerMode", Text.ui("Streamer Mode"), Prefs.streamerOn(),
                Text.ui("On: A-Life skips music that may be copyrighted. Sounds and voices stay. The same switch is in the journal settings"))
        end
        options:addTitle(Text.ui("Main menu"))
        options:addTickBox("menuCard", Text.ui("Show A-Life main menu button"), Prefs.menuCardOn(),
            Text.ui("On: the A-LIFE CREATOR card shows at the bottom right of the main menu. Off: it is hidden and an Open A-Life Creator button appears here instead. Applies when you return to the main menu."))
        options:addButton("openCreator", Text.ui("Open A-Life Creator"),
            Text.ui("Opens the Factions and NPC settings. Shown while the main menu button is hidden."),
            Prefs.openCreator)
        options:addTitle(Text.ui("Right-click menu"))
        options:addTickBox("rightClick", Text.ui("Show A-Life in the right-click menu"),
            Prefs.load().rightClick == true,
            Text.ui("Adds World Status, Report a bug and the Discord link to the right-click menu. The admin tools in it need Diagnostics. NPC talk is always available."))
        options:addTitle(Text.ui("Diagnostics"))
        options:addTickBox("diagnostics", Text.ui("Diagnostics (SLOWS THE GAME, KEEP OFF)"), Prefs.diagnostics(),
            Prefs.devTip(Text.ui("WARNING: THIS TANKS PERFORMANCE WHILE IT IS ON. Leave it off unless you are testing. It needs debug mode, or admin rights on a server. Shows the A-Life admin tools in the right-click menu: dumps, spawner, map layers and the Creator. Bug reports do not need it: use A-Life > Report a bug."),
                Text.ui("WARNING: THIS TANKS PERFORMANCE WHILE IT IS ON. Leave it off unless you are testing or sending a bug report. Shows the A-Life admin tools in the right-click menu: dumps, spawner, map layers and the Creator. In multiplayer the server accepts them only from an admin.")))
        options:addTickBox("recorder", Text.ui("Flight recorder (blackbox)"),
            Prefs.optionValue("recorder"),
            Prefs.devTip(Text.ui("Off by default. Records NPC activity for testing. Needs Diagnostics and slows the game while on. Costs nothing while off."), Text.ui("Off by default. Records NPC activity for bug reports. Needs Diagnostics and slows the game while on. Costs nothing while off.")))
        options:addTickBox("devRows", Text.ui("Developer rows in the right-click menu"), Prefs.optionValue("devRows"),
            Text.ui("Off by default. Shows the spawn, test companion, special spawn and admin rows in the A-Life right-click menu while Diagnostics is on. Admins and debug mode always see them."))
        options:addTickBox("perfHud", Text.ui("Performance HUD"), Prefs.optionValue("perfHud"),
            Text.ui("Off by default. Shows a small box with the A-Life performance verdict, CPU, FPS, game memory and load counts. For admins and debug mode. Memory is the whole game, not only A-Life"))
        options:addDescription(Prefs.devTip(Text.ui("Diagnostics also turns on the A-Life right-click menu. It is greyed in game without debug mode, or on a server where you are not an admin."),
            Text.ui("Diagnostics also turns on the A-Life right-click menu. It is greyed here when this server only allows admins.")))
        options:addDescription(Prefs.devTip(Text.ui("Turn these on only to test. For a bug report, turn on Show A-Life in the right-click menu and use A-Life > Report a bug."),
            Text.ui("Turn these on only to test or to send a bug report. The dumps are under A-Life > Diagnostics.")))
        options:addDescription(Text.ui("Diagnostics switches itself off when the game starts and after 30 minutes."))
        options:addTitle(Text.ui("Help"))
        options:addButton("discord", Text.ui("Join our Discord for more help"),
            Text.ui("Opens discord.gg/alife in your browser or the Steam overlay."),
            ProjectALife.DiscordLink.onButton)
        options:addDescription(Text.ui("Questions and bug reports: discord.gg/alife. In game, use A-Life > Report a bug."))
        options:addDescription(Prefs.versionLine())
    end
    function options:apply()
        return ProjectALife.MenuPrefs.applyOptions(self)
    end
    Prefs.syncOptions()
    return true
end

function Prefs.buildChoices()
    local Text = ProjectALife.Text
    Prefs.textScaleChoices = {
        { value = 1, label = Text.ui("Normal") },
        { value = 1.25, label = Text.ui("Large") },
        { value = 1.5, label = Text.ui("Larger") },
        { value = 2, label = Text.ui("Huge") },
    }
    return Prefs.textScaleChoices
end

function Prefs.previewLine()
    return ProjectALife.Text.ui("This is how A-Life text will look.")
end

function Prefs.versionLine()
    local Text = ProjectALife.Text
    local version = "unknown"
    if ProjectALife.Version ~= nil and type(ProjectALife.Version.number) == "function" then
        version = ProjectALife.Version.number()
    end
    local catalog = ProjectALife.Catalog
    local stamp = type(catalog) == "table" and catalog.BUILD_STAMP or nil
    if type(stamp) == "string" and stamp ~= "" then
        return Text.ui("Project A-Life {version}, build {build}", { version = version, build = stamp })
    end
    return Text.ui("Project A-Life {version}", { version = version })
end

function Prefs.optionSnapshot(values)
    local snapshot = {}
    for _, id in ipairs(Prefs.tickIds) do snapshot[id] = values[id] end
    snapshot.speechSize, snapshot.textScale = values.speechSize, values.textScale
    snapshot.uiButtonSlot = values.uiButtonSlot
    for _, id in ipairs(Prefs.soundIds) do snapshot[Prefs.soundPrefix .. id] = values[Prefs.soundPrefix .. id] end
    return snapshot
end

function Prefs.readOptions(options, values)
    for _, id in ipairs(Prefs.tickIds) do
        local option = options:getOption(id)
        if option ~= nil then values[id] = option:getValue() == true end
    end
    local speechSize = options:getOption("speechSize")
    if speechSize ~= nil then
        local size = speechSize:getValue()
        values.speechSize = size == 3 and "large" or (size == 2 and "medium" or "small")
    end
    local slotOption = options:getOption("uiButtonSlot")
    if slotOption ~= nil then
        local key = Prefs.slotChoices[slotOption:getValue()]
        if key ~= nil then values.uiButtonSlot = key end
    end
    for _, id in ipairs(Prefs.soundIds) do
        local slider = options:getOption(Prefs.soundPrefix .. id)
        if slider ~= nil and type(slider.getValue) == "function" then Prefs.setSoundPercent(id, slider:getValue()) end
    end
    local scale = options:getOption("textScale")
    if scale ~= nil then
        local choice = Prefs.textScaleChoices and Prefs.textScaleChoices[scale:getValue()]
        values.textScale = Prefs.clampScale(choice and choice.value or values.textScale)
    end
end

function Prefs.applyOptions(options)
    local values = Prefs.load()
    local before = Prefs.optionSnapshot(values)
    Prefs.readOptions(options, values)
    Prefs.applyTalkWindow(options)
    if ProjectALife.TalkCinema ~= nil then ProjectALife.TalkCinema.disabled = false end
    if not Prefs.persist() then
        for id, value in pairs(before) do values[id] = value end
        Prefs.syncOptions()
        print("[A-Life] Could not save A-Life settings.")
        return false
    end
    if ProjectALife.SoundVolume ~= nil and type(ProjectALife.SoundVolume.retune) == "function" then
        pcall(ProjectALife.SoundVolume.retune)
    end
    if values.speechBubbles ~= before.speechBubbles or values.speechSize ~= before.speechSize then
        local bubbles = ProjectALife.SpeechBubbles
        if bubbles ~= nil and type(bubbles.restart) == "function" then bubbles.restart() end
    end
    Prefs.applyStreamer(options)
    Prefs.followDiagnostics(options, values.diagnostics == true and Prefs.devOk())
    if values.diagnostics == true and before.diagnostics ~= true then Prefs.diagTickedLaunch = true end
    Prefs.syncDiagClock()
    if values.textScale ~= before.textScale then Prefs.notifyTextScale(values.textScale) end
    local rules = ProjectALife.MenuRules
    if rules == nil or type(rules.apply) ~= "function" then return true end
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if not Prefs.permitted(player) then
        rules.apply(player, true)
        return true
    end
    local count = type(getNumActivePlayers) == "function" and getNumActivePlayers() or 1
    for index = 0, math.max(1, count) - 1 do
        local subject = type(getSpecificPlayer) == "function" and getSpecificPlayer(index) or nil
        rules.apply(subject)
    end
    return true
end

function Prefs.installTab()
    if type(MainOptions) ~= "table" or type(MainOptions.addModOptionsPanel) ~= "function" then return false end
    local hook = ProjectALife.MenuPrefsTab
    if hook ~= nil and (hook.target == MainOptions or MainOptions.addModOptionsPanel == hook.wrapper) then return true end
    hook = { base = MainOptions.addModOptionsPanel, target = MainOptions }
    hook.wrapper = function(screen, ...)
        local prefs = ProjectALife.MenuPrefs
        if prefs == nil or type(prefs.addPanels) ~= "function" then return hook.base(screen, ...) end
        return prefs.addPanels(screen, hook.base, ...)
    end
    ProjectALife.MenuPrefsTab = hook
    MainOptions.addModOptionsPanel = hook.wrapper
    return true
end

function Prefs.tabTitle()
    return ProjectALife.Text.ui("PROJECT A-LIFE")
end

function Prefs.literalPercentLabel(name)
    if type(name) ~= "string" or not string.find(name, "%", 1, true) then return name end
    for _, prefix in ipairs({ "UI_", "Moodles_", "SurvivalGuide_", "Farming_", "IGUI_", "ContextMenu_",
            "GameSound_", "Sandbox_", "Tooltip_", "Challenge_", "MakeUp", "Stash_", "RM_",
            "SurvivorName_", "SurvivorSurname_", "Attributes_", "Fluid_", "Print_Media_", "Print_Text_",
            "EC_", "RD_", "BODYPART_", "MapLabel_", "credits_", "AEBS_" }) do
        if string.sub(name, 1, #prefix) == prefix then return name end
    end
    local parts, index = {}, 1
    while index <= #name do
        local char = string.sub(name, index, index)
        if char == "%" then
            parts[#parts + 1] = "%%"
            if string.sub(name, index + 1, index + 1) == "%" then index = index + 1 end
        else
            parts[#parts + 1] = char
        end
        index = index + 1
    end
    return table.concat(parts)
end

function Prefs.prepareSliderLabels(options)
    local changed = {}
    for _, group in ipairs(options) do
        if type(group.data) == "table" then
            for _, option in ipairs(group.data) do
                for _, field in ipairs({ "name", "tooltip", "text" }) do
                    local value = option[field]
                    local safe = Prefs.literalPercentLabel(value)
                    if safe ~= value then
                        changed[#changed + 1] = { option = option, field = field, value = value }
                        option[field] = safe
                    end
                end
            end
        end
    end
    return changed
end

function Prefs.addPanels(screen, base, ...)
    if Prefs.buildingFor ~= nil and Prefs.buildingFor == screen then return base(screen, ...) end
    local api = PZAPI and PZAPI.ModOptions
    local all = api ~= nil and api.Data or nil
    local ours = api ~= nil and type(api.Dict) == "table" and api.Dict[Prefs.optionsId] or nil
    if type(all) ~= "table" or ours == nil or type(screen) ~= "table"
            or type(screen.addPage) ~= "function" or type(screen.addYesNo) ~= "function"
            or type(screen.addHorizontalLine) ~= "function" or type(screen.gameOptions) ~= "table"
            or type(GameOption) ~= "table" or type(MainOptions) ~= "table" or type(MainOptions.style) ~= "table" then
        return base(screen, ...)
    end
    local others = {}
    for index = 1, #all do
        if all[index] ~= ours then others[#others + 1] = all[index] end
    end
    Prefs.buildingFor = screen
    if #others > 0 then
        local labels = Prefs.prepareSliderLabels(others)
        api.Data = others
        local ok, failure = pcall(base, screen, ...)
        for _, label in ipairs(labels) do label.option[label.field] = label.value end
        api.Data = all
        if not ok then
            Prefs.buildingFor = nil
            error(failure)
        end
    elseif type(api.load) == "function" then

        api:load()
    end
    local built, failure = pcall(Prefs.buildPage, screen, ours)
    Prefs.buildingFor = nil
    Prefs.syncOptions()
    if not built then print("[A-Life] options page: " .. tostring(failure)) end
    return true
end

function Prefs.buildPage(screen, options)
    local style = MainOptions.style
    screen:addPage(Prefs.tabTitle())
    local y = tonumber(style.initialY) or 0
    screen.addY = 0
    local x = screen:getWidth() / 3
    Prefs.previewPanel = nil
    for index = 1, #options.data do
        local option = options.data[index]
        if option.type == "title" then screen:addHorizontalLine(y, getText(option.name))
        elseif option.type == "tickbox" then Prefs.addTickRow(screen, options, option, x, y)
        elseif option.type == "combobox" then Prefs.addComboRow(screen, options, option, x, y)
        elseif option.type == "slider" then Prefs.addSliderRow(screen, options, option, x, y)
        elseif option.type == "button" then
            if option.id ~= "openCreator" or not Prefs.menuCardOn() then Prefs.addLinkRow(screen, option, x, y) end
        elseif option.type == "description" then Prefs.addNoteRow(screen, option, x, y) end
    end
    local panel = screen.mainPanel
    if panel ~= nil and type(panel.setScrollHeight) == "function" then
        panel:setScrollHeight(y + (tonumber(screen.addY) or 0) + 20)
    end
    return true
end

function Prefs.addLinkRow(screen, option, x, y)
    if type(screen.addButton) ~= "function" then return nil end
    local button = screen:addButton(x - 20, y, getText(option.name))
    option.element = button
    if type(button.enableAcceptColor) == "function" then button:enableAcceptColor() end
    if type(button.setOnClick) == "function" then button:setOnClick(option.onclick) end
    if option.tooltip and type(button.setTooltip) == "function" then button:setTooltip(getText(option.tooltip)) end
    return button
end

function Prefs.addNoteRow(screen, option, x, y)
    if type(screen.addDescription) ~= "function" then return nil end
    screen:addDescription(x, y, ProjectALife.UI2Theme.rgbTag("textMuted") .. " " .. tostring(option.text))
    return true
end

function Prefs.addTickRow(screen, options, option, x, y)
    local height = MainOptions.style.buttonHeight
    local box = screen:addYesNo(x, y, height, height, getText(option.name))
    if option.tooltip then box.tooltip = getText(option.tooltip) end
    option.element = box
    if not option.isEnabled then box:disableOption("", true) end
    local row = GameOption:new(options.modOptionsID .. "." .. option.id, box)
    function row.toUI(self)
        local prefs = ProjectALife.MenuPrefs
        local value = prefs.optionValue(option.id)
        option.value = value
        self.control:setSelected(1, value)
        if option.id == "diagnostics" then prefs.followDiagnostics(options, value) end
    end
    function row.apply(self)
        local selected = self.control:isSelected(1)
        if option.onChangeApply and option.value ~= selected then option:onChangeApply(selected) end
        option.value = selected
    end
    function row.onChange(self, index, selected)
        if option.id == "diagnostics" then ProjectALife.MenuPrefs.followDiagnostics(options, selected) end
        if option.onChange then option:onChange(selected) end
    end
    screen.gameOptions:add(row)
    return box
end

function Prefs.addSliderRow(screen, options, option, x, y)
    if type(screen.addSlider) ~= "function" then return nil end
    local id = string.sub(option.id, #Prefs.soundPrefix + 1)
    local slider = screen:addSlider(x, y, screen:getWidth() / 3, getText(option.name), option.min, option.max, option.step,
        Prefs.soundPercent(id))
    if option.tooltip then slider.tooltip = getText(option.tooltip) end
    option.element = slider
    local row = GameOption:new(options.modOptionsID .. "." .. option.id, slider)
    function row.toUI(self)
        local value = ProjectALife.MenuPrefs.soundPercent(id)
        option.value = value
        self.control.label:setName(tostring(value))
        self.control:setCurrentValue(value, true)
    end
    function row.apply(self) option.value = self.control:getCurrentValue() end
    function row.onChange(self, value) self.control.label:setName(tostring(value)) end
    screen.gameOptions:add(row)
    return slider
end

function Prefs.onScaleCombo(_, combo)
    local panel = Prefs.previewPanel
    local choice = Prefs.textScaleChoices and combo and Prefs.textScaleChoices[combo.selected]
    if panel ~= nil and choice ~= nil then panel.scale = choice.value end
end

function Prefs.addPreview(screen, x, y)
    local panel = screen.mainPanel
    if type(panel) ~= "table" or type(panel.addChild) ~= "function" or type(ISPanel) ~= "table"
            or type(getTextManager) ~= "function" then return nil end
    local metrics = ProjectALife.UiMetrics
    local spacing = tonumber(MainOptions.style.borderSpacing) or 10
    local biggest = Prefs.textScaleValues[#Prefs.textScaleValues]
    local height = math.ceil(getTextManager():getFontHeight(UIFont.Small) * biggest) + 8
    local preview = ISPanel:new(x + 20, y + screen.addY, math.max(200, screen:getWidth() - x - 120), height)
    preview.background = false
    preview.scale = Prefs.textScale()
    preview.render = function(self)
        local K = ProjectALife.UI2Theme.skin("ui")
        local zoom = self.scale or 1
        if metrics ~= nil then
            metrics.draw(self, Prefs.previewLine(), 0, 4, K.text.r, K.text.g, K.text.b, 1, UIFont.Small, zoom)
        else
            self:drawText(Prefs.previewLine(), 0, 4, K.text.r, K.text.g, K.text.b, 1, UIFont.Small)
        end
    end
    preview:initialise()
    panel:addChild(preview)
    screen.addY = screen.addY + height + spacing
    Prefs.previewPanel = preview
    return preview
end

function Prefs.addComboRow(screen, options, option, x, y)
    local scaleRow = option.id == "textScale"
    local selected = Prefs.comboIndex(option.id)
    local box
    if scaleRow then
        box = screen:addCombo(x, y, 220, MainOptions.style.buttonHeight, getText(option.name), option.values,
            selected, Prefs, Prefs.onScaleCombo)
    else
        box = screen:addCombo(x, y, 220, MainOptions.style.buttonHeight, getText(option.name), option.values, selected)
    end
    option.element, box.tooltip = box, option.tooltip
    local row = GameOption:new(options.modOptionsID .. "." .. option.id, box)
    function row.toUI(self)
        local prefs = ProjectALife.MenuPrefs
        option.selected = prefs.comboIndex(option.id)
        self.control.selected = option.selected
        if option.id == "textScale" then prefs.onScaleCombo(nil, self.control) end
    end
    function row.apply(self) option.selected = self.control.selected end
    screen.gameOptions:add(row)
    if scaleRow then Prefs.addPreview(screen, x, y) end
    return box
end

Prefs.installTab()
if type(Events) == "table" and Events.OnGameBoot ~= nil
        and type(Events.OnGameBoot.Add) == "function" then
    Events.OnGameBoot.Add(Prefs.installTab)
end

Prefs.buildChoices()
Prefs.registerOptions()
if type(Events) == "table" and Events.OnGameStart ~= nil and type(Events.OnGameStart.Add) == "function" then
    Events.OnGameStart.Add(Prefs.onStart)
    Events.OnGameStart.Add(Prefs.warnSlow)
end

return Prefs
