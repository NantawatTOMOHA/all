--[[
    Stay With Me: Sim Life - "How to" guide, in the style of the game's Survival Guide:
    topics on the left, a picture and short text on the right, "Show the guide on startup", CLOSE.
    Opens once at the start of a game (if ticked) and from their menu ("How to (guide)").
    Text works for he / she / they.
]]
require "ISUI/ISCollapsableWindow"
require "ISUI/ISScrollingListBox"
require "ISUI/ISRichTextPanel"
require "ISUI/ISButton"
require "ISUI/ISTickBox"

SWMGuide = ISCollapsableWindow:derive("SWMGuide")
local PIC = "media/textures/SWMGuide/guide_main.png"

local PAGES = {
    { header = "Start here" },
    { "CHANGE ME HERE", pic = "guide_change", "Want them to look different? Click the house button on the left of your screen, then press Change next to Appearance.\n\nChange their look whenever you like.\n\nTheir sex can't change.\n\nWant someone different? On Story find or Surprise boxes, pick \"Leave me alone\". On Join with you, you're stuck with each other." },
    { header = "Talking" },
    { "Talk to them", pic = "guide_talk", "Look at them and press your talk key (the ` key under Esc to start with), or right-click them. Their menu opens.\n\nYou can change the talk key in Options > Mods.\n\nThey only hear you when you're close." },
    { header = "Home" },
    { "This is home", pic = "guide_thishome", "Inside the house you want to live in, open their menu and pick \"This is home\". They remember the building and the floor you're on.\n\nThey use every floor of it: sofa, bed, kitchen, bathroom, jobs. To smoke they go out a door on your floor or the ground floor, only when it's safe.\n\nBasement base: they live down there and take the stairs up to go out and smoke.\n\nBunker (stairs down to fresh air): all bunker floors are home. They climb up to the exit to smoke. No door out at all? They smoke by a window.\n\nNormal house: basement, ground and upstairs are all home. They sleep in the bed nearest yours.\n\nFlats or a tower block: home is just your flat, on your floor. High up, they smoke by a window instead of going all the way down." },
    { "We're home, go chill", pic = "guide_home", "Back at home? Pick \"We're home, go chill\".\n\nThey live there: cook, clean, shower, sleep, watch TV and react to you.\n\nThey say good morning and good night, read on the sofa when the TV's off, fuss over your animals, and check on you when you're sad, scared or hurt.\n\nTogether or just friends: you pick once, right after man or woman. Together, they share your bed. Just friends, they sleep in their own room: after \"This is home\", stand in a bedroom and pick \"This is your room\" (once per home). A server can set Just friends only." },
    { "Come with me", pic = "guide_come", "Pick \"Come with me\" and they leave home and follow you again." },
    { "Moving home", pic = "guide_moving", "Pick \"Come on, we're moving home\" (bottom of their menu).\n\nThen pick \"This is home\" in the new place." },
    { "TV time and their noises", pic = "guide_tv", "They never change your channel. Leave it on Life and Living: when a skill show starts, they come and get you.\n\nWhen they watch with nothing on, the show sounds, their laughing and gasping, cooking, the washer and the shower are just for you. Zombies can't hear them.\n\nOnly a real broadcast (words coming out of the TV) is the real TV, same as yours.\n\nDon't want to hear them? Pick \"Keep it down\" in their menu: no noise from them at all.\n\nLess chat? Untick \"Chatty\" in Options > Mods > How they fight." },
    { "Smoke and work out together", pic = "guide_menu", "\"Come smoke with me\": they follow you and sit with you. Light up and they light up too.\n\nWork out at home and they drop everything and join you: treadmill, weights, sit-ups, push-ups, squats." },
    { header = "Lost?" },
    { "LOST ME?", pic = "guide_arrow", "Can't find them? Press your talk key (the ` key to start with) when they're far away.\n\nA white arrow at the top of your screen shows which way they are, and how far.\n\nIt turns off when you reach them.\n\nYou can change the talk key in Options > Mods." },
    { header = "Fighting" },
    { "Fight style", pic = "guide_fight", "Options > Mods > How they fight.\n\nHelper: you do the work, they back you up.\nNormal: as their mod does it.\nHunter: they go after everything.\n\nChatty (same page): untick it and they stop the chit-chat about your skills, kills and what you're doing." },
    { "Kills", pic = "guide_kills", "Ask them \"How many kills?\" from their menu.\n\nThey leave the zombie you're fighting to you." },
    { header = "Help" },
    { "Keys", pic = "guide_keys", "Options > Mods > Stay With Me - Her Keys.\n\nTalk to them / Where are they: the ` key to start with. Change it to any key you like.\n\nEvery order can have its own key. None are set to start with.\n\nClear and loot this floor: they kill and loot every room on your floor, and stay till you call them.\nFill trunk: they fill the trunk of the last car you drove.\nBoth are in their menu too.\n\nGo get them: they clear every zombie around you straight away, then come back to you (at home they sweep the house first).\nDrag a body: they grab another one and drop it on your pile.\nAt home they clean with a mop, broom or sponge if you have one." },
    { "Stuck?", pic = "guide_stuck", "Pick \"Stand up (unstick)\" at the bottom of their menu." },
}

-- remember the "Show the guide on startup" tick (for all saves)
local FILE = "SWMGuide.ini"
local function readShow()
    local show = true
    pcall(function()
        local r = getFileReader(FILE, false)
        if r then
            local l = r:readLine()
            if l and l:find("show=false") then show = false end
            r:close()
        end
    end)
    return show
end
local function writeShow(show)
    pcall(function()
        local w = getFileWriter(FILE, true, false)
        w:write(show and "show=true" or "show=false")
        w:close()
    end)
end

function SWMGuide:new(x, y, w, h)
    local o = ISCollapsableWindow.new(self, x, y, w, h)
    o.title = "Stay With Me - Guide"
    o.resizable = false
    o.tex = getTexture(PIC)
    o.texCache = {}
    o.page = nil
    return o
end

function SWMGuide:createChildren()
    ISCollapsableWindow.createChildren(self)
    local th = self:titleBarHeight()
    local w, h = self:getWidth(), self:getHeight()
    local listW = 260
    self.list = ISScrollingListBox:new(0, th, listW, h - th - 34)
    self.list:initialise()
    self.list:instantiate()
    self.list.itemheight = 32
    self.list.drawBorder = true
    self.list.font = UIFont.Medium
    self.list.doDrawItem = SWMGuide.drawItem
    self.list:setOnMouseDownFunction(self, SWMGuide.onPick)
    self:addChild(self.list)
    for i, p in ipairs(PAGES) do
        self.list:addItem(p.header or p[1], { header = p.header ~= nil, page = i })
    end

    local rx = listW + 2
    self.picY = th
    self.picH = math.floor((h - th - 34) * 0.5)
    self.text = ISRichTextPanel:new(rx, th + self.picH, w - rx, h - th - 34 - self.picH)
    self.text:initialise()
    self.text.backgroundColor = { r = 0, g = 0, b = 0, a = 0.85 }
    self.text.autosetheight = false
    self.text.clip = true
    self.text:addScrollBars()
    self:addChild(self.text)

    self.tick = ISTickBox:new(8, h - 28, 22, 22, "", self, SWMGuide.onTick)
    self.tick:initialise()
    self.tick:addOption("Show the guide on startup")
    self.tick:setSelected(1, readShow())
    self:addChild(self.tick)

    self.close = ISButton:new(w - 108, h - 30, 100, 26, "CLOSE", self, SWMGuide.onCloseBtn)
    self.close:initialise()
    self.close.backgroundColor = { r = 0.55, g = 0.08, b = 0.08, a = 1 }
    self:addChild(self.close)

    self:showPage(2)
end

function SWMGuide.drawItem(list, y, item, alt)
    local h = list.itemheight
    local d = item.item
    if list.selected == item.index then
        list:drawRect(0, y, list:getWidth(), h, 0.6, 0.45, 0.22, 0.12)
    elseif d.header then
        list:drawRect(0, y, list:getWidth(), h, 0.35, 0.1, 0.1, 0.1)
    end
    list:drawRectBorder(0, y, list:getWidth(), h, 0.4, 0.4, 0.4, 0.4)
    local font = d.header and UIFont.Large or UIFont.Medium
    local fh = getTextManager():getFontHeight(font)
    list:drawText(item.text, d.header and 10 or 18, y + (h - fh) / 2, 1, 1, 1, 1, font)
    return y + h
end

function SWMGuide:showPage(i)
    local p = PAGES[i]
    if not p then return end
    if p.header then return self:showPage(i + 1) end
    self.page = i
    pcall(function() self.list.selected = i end)
    self.title = "Stay With Me - " .. p[1]
    local body = p[2]:gsub("\n", " <LINE> ")
    self.text:setText(" <SIZE:large> " .. body)
    self.text:paginate()
end

function SWMGuide:onPick(data)
    if type(data) == "table" and data.page then self:showPage(data.page) end
end

function SWMGuide:onTick(index, selected)
    writeShow(selected == true)
end

function SWMGuide:onCloseBtn()
    self:setVisible(false)
    self:removeFromUIManager()
    SWMGuide.instance = nil
end

function SWMGuide:close()
    self:onCloseBtn()
end

function SWMGuide:render()
    ISCollapsableWindow.render(self)
    local rx = 262
    local w = self:getWidth() - rx
    self:drawRect(rx, self.picY, w, self.picH, 1, 0.25, 0.25, 0.25)
    local pg = PAGES[self.page or 2]
    local tex = (pg and pg.pic and self.texCache[pg.pic]) or self.tex
    if tex then
        -- keep the picture's shape, centred
        local tw, th2 = tex:getWidth(), tex:getHeight()
        local s = math.min(w / tw, self.picH / th2)
        local dw, dh = tw * s, th2 * s
        self:drawTextureScaled(tex, rx + (w - dw) / 2, self.picY + (self.picH - dh) / 2, dw, dh, 1, 1, 1, 1)
    end
    local p = PAGES[self.page or 2]
    if p and p.pic then
        self.texCache[p.pic] = self.texCache[p.pic] or getTexture("media/textures/SWMGuide/" .. p.pic .. ".png")
    end
    if p and p[1] then
        local f = UIFont.Large
        local tw = getTextManager():MeasureStringX(f, p[1])
        self:drawRect(rx + (w - tw) / 2 - 10, self.picY + 6, tw + 20, getTextManager():getFontHeight(f) + 4, 0.75, 0, 0, 0)
        self:drawText(p[1], rx + (w - tw) / 2, self.picY + 8, 1, 1, 1, 1, f)
    end
end

function SWMGuide.open()
    if SWMGuide.instance then
        SWMGuide.instance:bringToTop()
        return SWMGuide.instance
    end
    local sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight()
    local w, h = math.min(1240, sw - 80), math.min(720, sh - 80)
    local g = SWMGuide:new((sw - w) / 2, (sh - h) / 2, w, h)
    g:initialise()
    g:addToUIManager()
    SWMGuide.instance = g
    return g
end

-- once at the start of a game (after they've joined you), if "Show the guide on startup" is ticked
local shown, waitTicks = false, 0
Events.OnTick.Add(function()
    if shown then return end
    waitTicks = waitTicks + 1
    if waitTicks < 300 then return end                 -- let the game settle first
    if SWMLife and SWMLife.met and not SWMLife.met() then return end
    if SWMAppearanceOpen or (BridgeAppearance and BridgeAppearance.instance) then return end   -- after the look editor
    shown = true
    if readShow() then pcall(SWMGuide.open) end
end)

print("[SWMGuide] ready: guide opens at start (if ticked) and from their menu")
