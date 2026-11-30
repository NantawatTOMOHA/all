require "ISUI/ISButton"
require "ISUI/ISEquippedItem"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

local Btn = {
    internal = "ALIFEJOURNAL",
    dir = "media/ui/ProjectALife/Sidebar/alife_journal_",
    sizes = { 48, 64, 80, 96, 128 },
    fields = { "invBtn", "healthBtn", "craftingBtn", "buildBtn", "movableBtn", "searchBtn", "zoneBtn", "mapBtn", "debugBtn", "arfBtn", "safetyBtn", "clientBtn", "adminBtn", "warManagerBtn" },
    cache = {},
    failed = 0,
    maxFailed = 3,
    disabled = false,
    defaultGap = 15,
    recheck = 30,
}
ProjectALife.UI2JournalBtn = Btn

function Btn.on()
    if ProjectALife.UiSwitch ~= nil and not ProjectALife.UiSwitch.on("uiJournalButton") then return false end
    local ex = ProjectALife.Experiments
    return ex ~= nil and type(ex.enabled) == "function" and ex.enabled("journalbtn_button") == true
end

function Btn.sizeFor(width)
    local value = tonumber(width)
    if value == nil then return nil end
    local best, gap = nil, nil
    for _, size in ipairs(Btn.sizes) do
        local distance = math.abs(size - value)
        if gap == nil or distance < gap then best, gap = size, distance end
    end
    return best
end

function Btn.textures(width)
    local size = Btn.sizeFor(width)
    if size == nil then return nil end
    local pair = Btn.cache[size]
    if pair ~= nil then return pair end
    if type(getTexture) ~= "function" then return nil end
    local off = getTexture(Btn.dir .. "Off_" .. tostring(size) .. ".png")
    local on = getTexture(Btn.dir .. "On_" .. tostring(size) .. ".png")
    if off == nil or on == nil then return nil end
    pair = { off = off, on = on }
    Btn.cache[size] = pair
    return pair
end

function Btn.open()
    local missions = ProjectALife.UI2Missions
    return missions ~= nil and missions.journal ~= nil
end

function Btn.onClick(equipped, button)
    if Btn.disabled or not Btn.on() then return end
    if type(getSpecificPlayer) ~= "function" or getSpecificPlayer(0) == nil then return end
    local missions = ProjectALife.UI2Missions
    if missions == nil or type(missions.toggleJournal) ~= "function" then return end
    missions.toggleJournal()
end

function Btn.gap(equipped)
    local inv, health = equipped.invBtn, equipped.healthBtn
    if inv == nil or health == nil then return Btn.defaultGap end
    local gap = health:getY() - inv:getBottom()
    if gap < 2 or gap > 64 then return Btn.defaultGap end
    return gap
end

function Btn.lowest(equipped)
    local bottom = 0
    local fields = Btn.fields
    for index = 1, #fields do
        local other = equipped[fields[index]]
        if other ~= nil and other:isVisible() then
            local value = other:getBottom()
            if value > bottom then bottom = value end
        end
    end
    return bottom
end

function Btn.guardOn()
    local ex = ProjectALife.Experiments
    return ex ~= nil and type(ex.enabled) == "function" and ex.enabled("ui_place_guard") == true
end

function Btn.slotPref()
    local prefs = ProjectALife.MenuPrefs
    if prefs == nil or type(prefs.uiButtonSlot) ~= "function" then return "auto" end
    return prefs.uiButtonSlot()
end

function Btn.slotCount(pref)
    if type(pref) ~= "string" then return nil end
    local count = string.match(pref, "^s(%d)$")
    if count == nil then return nil end
    return tonumber(count)
end

function Btn.addRect(list, equipped, left, top, width, height)
    local ex, ey = equipped:getX(), equipped:getY()
    list[#list + 1] = { left = left - ex, top = top - ey, right = left - ex + width, bottom = top - ey + height }
end

Btn.foreign = { { field = "notAloneBtn", gate = "Bridge" } }

function Btn.swmOn()
    local ex = ProjectALife.Experiments
    return ex ~= nil and type(ex.enabled) == "function" and ex.enabled("journalbtn_swm_slot") == true
end

function Btn.spacing(equipped)
    if type(UI_BORDER_SPACING) == "number" then return UI_BORDER_SPACING end
    return Btn.gap(equipped)
end

function Btn.reserve(equipped, list)
    for index = 1, #Btn.foreign do
        local entry = Btn.foreign[index]
        local other = equipped[entry.field]
        if type(other) == "table" and type(other.isVisible) == "function" then
            local w, h = other:getWidth(), other:getHeight()
            if other:isVisible() then
                local cx, cy = other:getX(), other:getY()
                list[#list + 1] = { left = cx, top = cy, right = cx + w, bottom = cy + h }
            elseif type(_G) == "table" and _G[entry.gate] ~= nil then
                local top = Btn.lowest(equipped) + Btn.spacing(equipped) + 5
                list[#list + 1] = { left = 0, top = top, right = w, bottom = top + h }
            end
        end
    end
end

function Btn.signature(equipped)
    local text = ""
    for index = 1, #Btn.foreign do
        local other = equipped[Btn.foreign[index].field]
        if type(other) == "table" and type(other.isVisible) == "function" then
            text = text .. tostring(other:isVisible()) .. ":" .. tostring(other:getX()) .. ":" .. tostring(other:getY()) .. ";"
        end
    end
    return text
end

function Btn.occupied(equipped, btn)
    local list = {}
    local kids = equipped.children
    if type(kids) == "table" then
        for _, child in pairs(kids) do
            if child ~= btn and type(child) == "table" and type(child.isVisible) == "function" and child:isVisible() then
                local cx, cy = child:getX(), child:getY()
                list[#list + 1] = { left = cx, top = cy, right = cx + child:getWidth(), bottom = cy + child:getHeight() }
            end
        end
    end
    if Btn.swmOn() then Btn.reserve(equipped, list) end
    if type(UIManager) ~= "table" or type(UIManager.getUI) ~= "function" then return list end
    local ok, ui = pcall(UIManager.getUI)
    if not ok or ui == nil or type(ui.size) ~= "function" then return list end
    local maxSide = btn:getWidth() * 2
    local own = equipped.javaObject
    for index = 0, ui:size() - 1 do
        local other = ui:get(index)
        if other ~= nil and other ~= own and type(other.isVisible) == "function" and other:isVisible() then
            local w, h = other:getWidth(), other:getHeight()
            if w > 0 and h > 0 and w <= maxSide and h <= maxSide then
                Btn.addRect(list, equipped, other:getX(), other:getY(), w, h)
            end
        end
    end
    return list
end

function Btn.hits(list, left, top, right, bottom)
    local lowest = nil
    for index = 1, #list do
        local r = list[index]
        if r.left < right and r.right > left and r.top < bottom and r.bottom > top then
            if lowest == nil or r.bottom > lowest then lowest = r.bottom end
        end
    end
    return lowest
end

function Btn.freeY(equipped, btn, start, gap)
    local list = Btn.occupied(equipped, btn)
    local left, w, h = btn:getX(), btn:getWidth(), btn:getHeight()
    local limit = 4096
    if type(getCore) == "function" then
        local core = getCore()
        if core ~= nil and type(core.getScreenHeight) == "function" then limit = core:getScreenHeight() - equipped:getY() - 8 end
    end
    local y = start
    for _ = 1, 24 do
        local blocked = Btn.hits(list, left, y, left + w, y + h)
        if blocked == nil then return y end
        y = blocked + gap
        if y + h > limit then return nil end
    end
    return nil
end

function Btn.target(equipped, btn)
    local gap = Btn.gap(equipped)
    local y = Btn.lowest(equipped) + gap
    if not Btn.guardOn() then return y end
    local pref = Btn.slotPref()
    local slots = Btn.slotCount(pref)
    if slots ~= nil then return y + slots * (btn:getHeight() + gap) end
    local free = Btn.freeY(equipped, btn, y, gap)
    if free == nil then return y end
    return free
end

function Btn.place(equipped)
    local btn = equipped.alifeBtn
    if btn == nil then return end
    local age = equipped.alifeSlotAge
    local y = equipped.alifeSlotY
    local sig = nil
    if Btn.swmOn() then
        sig = Btn.signature(equipped)
        if sig ~= equipped.alifeSwmSig then equipped.alifeSwmSig, y = sig, nil end
    end
    if y == nil or age == nil or age >= Btn.recheck or not Btn.guardOn() then
        y = Btn.target(equipped, btn)
        equipped.alifeSlotY, equipped.alifeSlotAge = y, 0
    else
        equipped.alifeSlotAge = age + 1
    end
    if btn:getY() ~= y then btn:setY(y) end
    local need = btn:getBottom()
    if equipped:getHeight() < need then equipped:setHeight(need) end
end

function Btn.attach(equipped)
    if equipped == nil or equipped.alifeBtn ~= nil or equipped.invBtn == nil then return false end
    if type(ISButton) ~= "table" or type(equipped.addChild) ~= "function" then return false end
    local chr = equipped.chr
    if chr ~= nil and type(chr.getPlayerNum) == "function" and chr:getPlayerNum() ~= 0 then return false end
    local inv = equipped.invBtn
    local pair = Btn.textures(inv:getWidth())
    if pair == nil then return false end
    local btn = ISButton:new(inv:getX(), inv:getBottom(), inv:getWidth(), inv:getHeight(), "", equipped, Btn.onClick)
    btn:setImage(pair.off)
    btn.internal = Btn.internal
    btn:initialise()
    btn:instantiate()
    btn:setDisplayBackground(false)
    btn:ignoreWidthChange()
    btn:ignoreHeightChange()
    btn.alifeShown = pair.off
    equipped:addChild(btn)
    equipped.alifeBtn, equipped.alifeTex = btn, pair
    if type(equipped.addMouseOverToolTipItem) == "function" then
        equipped:addMouseOverToolTipItem(btn, ProjectALife.Text.ui("A-Life Journal"))
    end
    Btn.place(equipped)
    return true
end

function Btn.sync(equipped)
    local btn = equipped.alifeBtn
    if not Btn.on() then
        if btn ~= nil and btn:isVisible() then btn:setVisible(false) end
        return
    end
    if btn == nil then
        Btn.attach(equipped)
        return
    end
    local show = equipped.invBtn ~= nil and equipped.invBtn:isVisible()
    if btn:isVisible() ~= show then btn:setVisible(show) end
    if not show then return end
    Btn.place(equipped)
    local pair = equipped.alifeTex
    local want = pair.off
    if Btn.open() then want = pair.on end
    if btn.alifeShown ~= want then
        btn:setImage(want)
        btn.alifeShown = want
    end
end

function Btn.fail()
    Btn.failed = Btn.failed + 1
    if Btn.failed < Btn.maxFailed then return end
    Btn.disabled = true
    local instance = type(ISEquippedItem) == "table" and ISEquippedItem.instance or nil
    if instance ~= nil and instance.alifeBtn ~= nil then instance.alifeBtn:setVisible(false) end
end

function Btn.wrap()
    local class = ISEquippedItem
    if type(class) ~= "table" or type(class.initialise) ~= "function" or type(class.prerender) ~= "function" then return false end
    local baseInit, basePre = class.initialise, class.prerender
    Btn.initFn = function(self)
        baseInit(self)
        if Btn.disabled or not Btn.on() then return end
        local ok = pcall(Btn.attach, self)
        if not ok then Btn.fail() end
    end
    Btn.preFn = function(self)
        basePre(self)
        if Btn.disabled then return end
        local ok = pcall(Btn.sync, self)
        if not ok then Btn.fail() end
    end
    class.initialise, class.prerender = Btn.initFn, Btn.preFn
    return true
end

function Btn.install()
    local class = type(ISEquippedItem) == "table" and ISEquippedItem or nil
    if class == nil then return false end
    if Btn.initFn ~= nil and class.initialise == Btn.initFn and class.prerender == Btn.preFn then return true end
    if Btn.wrapped == true and Btn.rewrapped == true then return false end
    if Btn.wrapped == true then Btn.rewrapped = true end
    local ok, result = pcall(Btn.wrap)
    if ok and result == true then Btn.wrapped = true return true end
    return false
end

function Btn.onStart()
    Btn.install()
    local instance = type(ISEquippedItem) == "table" and ISEquippedItem.instance or nil
    if instance ~= nil and not Btn.disabled and Btn.on() then pcall(Btn.attach, instance) end
end

Btn.install()

if type(Events) == "table" then
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(Btn.onStart) end
    if Events.OnCreatePlayer ~= nil then Events.OnCreatePlayer.Add(Btn.onStart) end
end

return Btn
