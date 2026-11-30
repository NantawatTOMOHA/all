require "ISUI/ISCollapsableWindow"
require "ProjectALife/Talk/ALifeTalkMenu"
require "ProjectALife/Talk/ALifeTalkCinema"
require "ProjectALife/Talk/ALifeTalkUi"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Read"
require "ProjectALife/UI2/ALifeUI2Viewpoint"
require "ProjectALife/UI2/ALifeUI2Hud"
require "ProjectALife/UI2/ALifeUI2Prefs"
require "ProjectALife/UI2/ALifeUI2Rows"
require "ProjectALife/UI2/ALifeUI2TalkTone"
require "ProjectALife/UI2/ALifeUI2TalkPlace"
require "ProjectALife/UI2/ALifeUI2TalkLook"
require "ProjectALife/UI2/ALifeUI2TalkBar"
require "ProjectALife/UI2/ALifeTalkSurface"
require "ProjectALife/UI2/ALifeUI2TalkUx"
require "ProjectALife/UI2/ALifeUI2TalkStyle"
require "ProjectALife/Talk/ALifeTalkChecks"

ProjectALife = ProjectALife or {}

local Talk2 = { disabled = false, slots = 4, placeMs = 150, holdMs = 650, cps = 62, active = nil, opened = 0, failures = 0 }
ProjectALife.UI2Talk = Talk2

local Menu = ProjectALife.TalkMenu
if type(Menu) ~= "table" or Menu.Window == nil or type(Menu.open) ~= "function" then return Talk2 end

Talk2.Base = Menu.Window
local W = Talk2.Base:derive("ALifeUI2TalkWindow")
Talk2.Window = W
Talk2.chrome = { "closeButton", "infoButton", "pinButton", "collapseButton", "resizeWidget", "resizeWidget2" }
Talk2.jobGroup = { id = "Job", label = "Job" }

function Talk2.kit() return ProjectALife.UI2Kit end
function Talk2.theme() return ProjectALife.UI2Theme end
function Talk2.text(s, vars) return ProjectALife.Text.ui(s, vars) end
function Talk2.ux() return ProjectALife.TalkUx end
function Talk2.fx() return ProjectALife.UI2TalkFx end
function Talk2.style() return ProjectALife.TalkStyle end

function Talk2.cyber()
    local style = ProjectALife.TalkStyle
    return style ~= nil and style.on() == true
end

function Talk2.pagerShown(win)
    return (win.pageCount or 1) > 1 and not Talk2.cyber()
end

function W:createChildren()
    ISCollapsableWindow.createChildren(self)
    self:setResizable(false)
    for _, name in ipairs(Talk2.chrome) do
        if self[name] ~= nil then self[name]:setVisible(false) end
    end
    self.pin = true
    self.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
    self.borderColor = { r = 0, g = 0, b = 0, a = 0 }
    self.ui, self.thread, self.buttons, self.tabs, self.hit = {}, {}, {}, {}, {}
    self.topic, self.turn, self.page = Menu.groups(self)[1].id, Menu.visits, 1
    self.choiceSlots = Talk2.slots
    local ux = Talk2.ux()
    if ux ~= nil then ux.attach(self) end
    self.fontHeight = getTextManager():getFontHeight(UIFont.Small)
    local win = self
    self.more = { isVisible = function() return (win.pageCount or 1) > 1 end, enable = true }
    self.s = {
        say = Talk2.text("Say"), topic = Talk2.text("Topic"), leave = Talk2.text("Leave"), confirm = Talk2.text("Confirm"),
        tapAgain = Talk2.text("Tap again"), padAgain = Talk2.text("A again"), waiting = Talk2.text("Waiting"),
        pending = Talk2.text("They asked"), holdKey = Talk2.text("Hold {n}"), select = ProjectALife.Text.ui("Select"),
    }
    self:refreshChoices()
    self:refreshTitle()
    self:refreshDoLine()
end

function W:prerender()
end

function W:render()
    if self.failed ~= nil then return end
    local ok, err = pcall(Talk2.draw, self)
    if not ok then self.failed = tostring(err) end
end

function W:available(topic)
    local Intents = ProjectALife.TalkIntents
    if type(self.giftPicker) == "table" then
        local picked = {}
        if topic ~= self.topic then return picked end
        for _, row in ipairs(self.giftPicker.rows) do picked[#picked + 1] = Menu.pickerRow(row, self.giftPicker.intent) end
        picked[#picked + 1] = { id = "GIFT_CANCEL", text = Talk2.text("Cancel"), localOnly = true }
        if topic == self.topic then self.marks = {} end
        return picked
    end
    local view = self:view()
    view.topic = topic
    local list = {}
    for _, choice in ipairs(Intents.choices) do
        if not choice.hidden and not Intents.followHidden(choice) and not choice.door
                and ((self.pending ~= nil and choice.answer and Intents.answers(choice, self.pending))
                or (choice.answerTo ~= nil and Intents.answers(choice, self.pending))
                or (self.pending == nil and Intents.offered(choice, view))) then
            list[#list + 1] = choice
        end
    end
    local rows = ProjectALife.TalkSocialRows
    local shapeMarks = nil
    if topic ~= "Job" and rows ~= nil and type(rows.arrange) == "function" then
        local arranged, marks = rows.arrange(list, view)
        list = arranged
        shapeMarks = marks
        if topic == self.topic then self.marks = marks or {} end
    elseif topic == self.topic then
        self.marks = {}
    end
    local style = Talk2.style()
    if style ~= nil then list = style.shape(self, list, shapeMarks, topic) end
    local checks = ProjectALife.TalkChecks
    if checks ~= nil then list = checks.shape(self, list) end
    local leave = ProjectALife.UI2TalkExit
    if leave ~= nil and leave.on() and self.pending == nil then
        local hidden
        list, hidden = leave.arrange(list, self.choiceSlots)
        if hidden and type(leave.keep) == "function" and leave.keep(self) then list, hidden = leave.restore(list, self.choiceSlots), false end
        if topic == self.topic then self.exitHidden = hidden end
    elseif topic == self.topic then
        self.exitHidden = false
    end
    return Menu.capChoices(list)
end

function Talk2.groupsFor(win)
    local list = {}
    for _, group in ipairs(Menu.groups(win)) do list[#list + 1] = group end
    if win.pending == nil and #win:available("Job") > 0 then table.insert(list, 1, Talk2.jobGroup) end
    local shown = {}
    for _, group in ipairs(list) do
        local count = group.id == win.topic and -1 or #win:available(group.id)
        if win.pending ~= nil or count ~= 0 then shown[#shown + 1] = { topic = group.id, label = Menu.groupLabel(group), count = count } end
    end
    return shown
end

function W:refreshBody()
    self.tabs = Talk2.groupsFor(self)
    local hasJob = false
    for _, tab in ipairs(self.tabs) do if tab.topic == "Job" then hasJob = true end end
    if hasJob and self.jobShown ~= true and self.pending == nil then
        self.jobShown, self.topic, self.page = true, "Job", 1
    end
    if self.handInShown ~= true and self.pending == nil and self.topic ~= "Job" and Talk2.handInReady(self) then
        self.handInShown, self.topic, self.page = true, "Tasks", 1
    end
    local choices = self:available(self.topic)
    if #choices == 0 and self.pending == nil and #self.tabs > 0 and self.tabs[1].topic ~= self.topic then
        self.topic = self.tabs[1].topic
        choices = self:available(self.topic)
    end
    for _, tab in ipairs(self.tabs) do if tab.topic == self.topic then tab.count = #choices end end
    self:buildButtons(choices)
end

function W:refreshChoices()
    Menu.refresh(self, W.refreshBody)
end

function W:buildButtons(choices)
    local Intents, Cinema = ProjectALife.TalkIntents, ProjectALife.TalkCinema
    local ready = self.waitingAt == nil and not self.interrupted
    self.pageCount = math.max(1, math.ceil(#choices / self.choiceSlots))
    self.choiceTotal = #choices
    self.page = math.min(self.page or 1, self.pageCount)
    self.buttons = {}
    for index = 1, self.choiceSlots do
        local choice = choices[(self.page - 1) * self.choiceSlots + index]
        if choice ~= nil then
            local label = choice.visitor and choice.text or Talk2.text(Intents.choiceLabel(choice, self.turn))
            if type(Intents.pendingLabel) == "function" and Intents.pendingLabel(choice, self.pending, self.turn) ~= nil then
                label = Talk2.text(Intents.pendingLabel(choice, self.pending, self.turn))
            elseif self.pending == "NPC_OPEN" then
                label = choice.id == "YES" and Talk2.text("Yeah... I'm doing alright.") or Talk2.text("No. Not really.")
            end
            local mark = self.marks ~= nil and self.marks[choice.id] or nil
            local chips = {}
            if Cinema ~= nil and type(Cinema.chipsFor) == "function" and choice.ui2 == nil then
                chips = Cinema.chipsFor(choice)
                local shown = Talk2.shownMark(mark)
                if shown ~= nil then chips = Cinema.markedChips(chips, shown) end
            end
            chips = Talk2.extraChips(self, choice, chips)
            local emptyPick = self.giftEmpty == true and not choice.gift and Menu.pickIntents[choice.id] == true
            local style = Talk2.style()
            local impact = style ~= nil and style.on() and style.isImpact(choice, mark) or false
            local tone = ProjectALife.UI2TalkTone.of(choice, mark, self.stance)
            local asked = style ~= nil and style.on() and style.isAsked(self, choice, mark) or false
            self.buttons[#self.buttons + 1] = {
                choice = choice, spokenText = label, label = label, chips = chips, mark = mark, index = index,
                impact = impact, tone = tone, asked = asked,
                styleTag = style ~= nil and style.on() and choice.styleTag or nil,
                exit = ProjectALife.UI2TalkExit ~= nil and ProjectALife.UI2TalkExit.on() and ProjectALife.UI2TalkExit.isExit(choice),
                locked = choice.locked == true or choice.checkLocked == true or Talk2.unmet(choice),
                tag = type(choice.tag) == "string" and choice.tag ~= "" and choice.tag or nil, check = choice.check,
                repReq = choice.repReq, checkLocked = choice.checkLocked == true,
                risky = choice.order ~= nil or ProjectALife.UI2TalkTone.confirms(tone),
                enable = ready and choice.info ~= true and not emptyPick and choice.checkLocked ~= true and not Talk2.unmet(choice),
                tip = choice.ui2 ~= nil and choice.ui2.tip or nil,
                isVisible = Talk2.yes, setJoypadFocused = Talk2.noop,
            }
        end
    end
    self:clampCursor()
end

function Talk2.badgeOf(choice)
    local check = choice.check
    if type(check) == "table" then return check end
    local rep = choice.repReq
    if type(rep) == "table" and rep.level ~= nil then
        return { icon = "reputation", value = rep.level, met = rep.met ~= false, label = nil }
    end
    return nil
end

function Talk2.badgeKey(badge)
    if badge == nil then return "" end
    return tostring(badge.value) .. tostring(badge.label) .. tostring(badge.met) .. tostring(badge.icon)
end

function Talk2.unmet(choice)
    local badge = Talk2.badgeOf(choice)
    return badge ~= nil and badge.met == false
end

function Talk2.shownMark(mark)
    if type(mark) ~= "table" or mark.risky ~= true then return mark end
    if mark.asked or mark.sug or mark.new or mark.later then
        return { asked = mark.asked, sug = mark.sug, new = mark.new, later = mark.later }
    end
    return nil
end

function Talk2.yes() return true end
function Talk2.noop() end

function Talk2.extraChips(win, choice, chips)
    local list = {}
    for _, chip in ipairs(chips or {}) do list[#list + 1] = { label = chip.label, kind = chip.kind } end
    if choice.order ~= nil then
        local chance = type(win.orderChances) == "table" and tonumber(win.orderChances[choice.id]) or nil
        if chance ~= nil then
            list[#list + 1] = { label = tostring(math.floor(math.max(0, math.min(100, chance)) + 0.5)) .. "%", kind = "order" }
        end
    end
    if choice.ui2 ~= nil and type(choice.ui2.chips) == "table" then
        for _, chip in ipairs(choice.ui2.chips) do list[#list + 1] = { label = Talk2.text(chip.label), kind = chip.kind } end
    end
    local missions = ProjectALife.UI2Missions
    if choice.ui2 ~= nil and missions ~= nil and type(missions.chipsFor) == "function" then
        for _, chip in ipairs(missions.chipsFor(win, choice) or {}) do list[#list + 1] = chip end
    end
    while #list > 3 do table.remove(list, 1) end
    return list
end

function W:usableButtons()
    local list = {}
    for _, button in ipairs(self.buttons or {}) do
        if button.choice ~= nil then list[#list + 1] = button end
    end
    return list
end

function W:clampCursor()
    local list = self:usableButtons()
    self.cursor = math.max(1, math.min(tonumber(self.cursor) or 1, math.max(1, #list)))
end

function W:cycleTopic(delta)
    if self.pending ~= nil or #self.tabs == 0 then return end
    local at = 1
    for index, tab in ipairs(self.tabs) do if tab.topic == self.topic then at = index end end
    at = (at - 1 + delta + #self.tabs) % #self.tabs + 1
    self.cursor, self.topic, self.page = 1, self.tabs[at].topic, 1
    self:showTopic()
end

function W:showTopic()
    for _, tab in ipairs(self.tabs) do
        if tab.topic == "Job" and self.jobShown ~= true then return self:refreshChoices() end
    end
    local choices = self:available(self.topic)
    if #choices == 0 then return self:refreshChoices() end
    for _, tab in ipairs(self.tabs) do if tab.topic == self.topic then tab.count = #choices end end
    self:buildButtons(choices)
end

function W:selectTopic(tab)
    if tab == nil or tab.topic == nil or self.pending ~= nil then return end
    self.topic, self.page, self.cursor = tab.topic, 1, 1
    self:showTopic()
end

function W:pushThread(kind, text, name)
    self.thread[#self.thread + 1] = { kind = kind, text = text, name = name, at = getTimestampMs() }
    while #self.thread > 6 do table.remove(self.thread, 1) end
end

function W:append(text, speaker)
    if ProjectALife.AudioPolicy ~= nil and type(ProjectALife.AudioPolicy.caption) == "function" then
        text = ProjectALife.AudioPolicy.caption(text)
    end
    if text == nil then return end
    if ProjectALife.Speech ~= nil and type(ProjectALife.Speech.genderedFor) == "function" then
        text = ProjectALife.Speech.genderedFor(text, getSpecificPlayer(self.playerNum))
    end
    if text == self.lastText then return end
    self.lastText = text
    text = string.gsub(string.gsub(text, "<", "("), ">", ")")
    if speaker == "A-LIFE" then
        self:pushThread("note", text)
        self.note = { text = text, at = getTimestampMs() }
    elseif speaker == "You" then
        if self.npcLine ~= nil then self:pushThread("npc", self.npcLine, self.npcSpeaker) end
        self:pushThread("you", text)
        self.youEcho = { text = text, at = getTimestampMs() }
    else
        if self.npcLine ~= nil and self.npcLine ~= text then self:pushThread("npc", self.npcLine, self.npcSpeaker) end
        self.npcLine, self.npcSpeaker, self.typeAt, self.skip = text, speaker, getTimestampMs(), false
        self.capWrap = nil
    end
end

function W:takeExtras(args)
    local opinion = args.opinion
    if type(opinion) == "table" and tonumber(opinion.value) ~= nil then
        self.opinion = {
            value = math.max(-100, math.min(100, tonumber(opinion.value))),
            label = type(opinion.label) == "string" and opinion.label or nil,
            reason = type(opinion.reason) == "string" and opinion.reason or nil,
        }
    end
    if type(args.orderChances) == "table" then self.orderChances = args.orderChances end
    if type(args.checkFacts) == "table" then self.checkFacts = args.checkFacts end
    self:refreshDoLine()
    self:refreshChoices()
end

Talk2.stanceValue = { friendly = 55, neutral = 0, careful = -35, hostile = -80 }

function W:opinionValue()
    if type(self.opinion) == "table" and tonumber(self.opinion.value) ~= nil then return tonumber(self.opinion.value), true end
    return Talk2.stanceValue[self.stance or ""] or 0, false
end

function W:opinionWord()
    if type(self.opinion) == "table" and type(self.opinion.label) == "string" and self.opinion.label ~= "" then
        return Talk2.text(self.opinion.label)
    end
    local Cinema = ProjectALife.TalkCinema
    local value = self:opinionValue()
    if Cinema ~= nil and type(Cinema.opinionWord) == "function" then return Cinema.opinionWord(value) end
    return tostring(math.floor(value))
end

function W:stanceWord()
    local Cinema = ProjectALife.TalkCinema
    if Cinema ~= nil and type(Cinema.stanceWord) == "function" then return Cinema.stanceWord(self.stance) end
    return tostring(self.stance or "")
end

function W:update()
    Talk2.Base.update(self)
    if self.failed ~= nil then Talk2.fallback(self, self.failed) end
    if self.exitRebuild == true and ProjectALife.UI2TalkExit ~= nil and type(ProjectALife.UI2TalkExit.tick) == "function" then
        ProjectALife.UI2TalkExit.tick(self)
    end
    local ux = Talk2.ux()
    if ux ~= nil and self.ux ~= nil and self.ux.closing ~= nil then
        ux.finishClose(self, getTimestampMs())
        return
    end
    self.hurtStore = self.hurtStore or {}
    if ProjectALife.UI2Prefs.get("closeOnHit") == "on" and ProjectALife.UI2Kit.hurtNow(self.hurtStore, self.player) then
        self.closeWhy = ProjectALife.UI2Kit.hurtWhy(self.hurtStore)
        self:close()
    end
end

function W:close()
    local ux = Talk2.ux()
    if ux ~= nil and ux.deferClose(self) then return end
    ProjectALife.UI2Keys.eatHeld(self)
    Talk2.Base.close(self)
    if Talk2.active == self then Talk2.active = nil end
end

function Talk2.consumes(key)
    local k = Keyboard
    if type(k) ~= "table" or key == nil or k.KEY_1 == nil then return false end
    if key >= k.KEY_1 and key <= k.KEY_9 then return true end
    if Talk2.numpadIndex(key) ~= nil then return true end
    if key == k.KEY_Q or key == k.KEY_E then return true end
    if key == k.KEY_SPACE or key == k.KEY_ESCAPE or key == k.KEY_TAB or key == k.KEY_UP or key == k.KEY_DOWN
            or key == k.KEY_LEFT or key == k.KEY_RIGHT or key == k.KEY_NEXT or key == k.KEY_PRIOR or key == k.KEY_RETURN then
        return true
    end
    return Talk2.boundKey(key)
end

function Talk2.boundKey(key)
    local ux = Talk2.ux()
    return ux ~= nil and ux.bound(key) == true
end

function W:isClosing()
    return self.ux ~= nil and self.ux.closing ~= nil
end

function W:isKeyConsumed(key)
    if self.failed ~= nil or not self:isVisible() then return false end
    if self:isClosing() then
        return ProjectALife.UI2Keys.closingEats(self.ux.closing.at, getTimestampMs()) and Talk2.consumes(key)
    end
    return Talk2.consumes(key)
end

function Talk2.holdTime(win)
    local p = ProjectALife.UI2Read.player(win.playerNum)
    if p.ok and p.panic >= 45 then return math.floor(Talk2.holdMs * 1.6) end
    return Talk2.holdMs
end

function Talk2.press(win, index, key)
    local button = win.buttons[index]
    if button ~= nil and button.checkLocked == true and win.waitingAt == nil then
        win.cursor = index
        ProjectALife.TalkChecks.refuse(win, button)
        return
    end
    if button ~= nil and button.enable ~= true and type(Menu.ignored) == "function" then Menu.ignored(win, button, "locked") end
    if button == nil or button.enable ~= true then return end
    win.cursor = index
    if win.typing then win.skip = true end
    if button.risky and ProjectALife.UI2Prefs.get("confirm") ~= "press" then
        local armed = win.armed
        if armed ~= nil and armed.index == index and getTimestampMs() - armed.at < 1500 then
            win.armed = nil
            Talk2.commit(win, index)
            return
        end
        if key == "joy" then
            win.armed, win.holdHint, win.holdPad = { index = index, at = getTimestampMs() }, getTimestampMs(), true
            return
        end
        win.hold = { index = index, at = getTimestampMs(), ms = Talk2.holdTime(win), key = key }
        return
    end
    Talk2.commit(win, index)
end

function Talk2.release(win, key)
    local hold = win.hold
    if hold == nil then return end
    if key ~= nil and hold.key ~= nil and key ~= hold.key then return end
    win.hold = nil
    win.holdHint, win.holdPad = getTimestampMs(), nil
    win.armed = { index = hold.index, at = getTimestampMs() }
end

function Talk2.commit(win, index)
    win.hold = nil
    local button = win.buttons[index]
    if button == nil or button.enable ~= true then return end
    win.picked = { index = index, at = getTimestampMs() }
    local ux = Talk2.ux()
    if ux ~= nil then ux.onPick(win, button) end
    win:choose(button)
end

function Talk2.numpadIndex(key)
    local k = Keyboard
    if k.KEY_NUMPAD1 == nil or k.KEY_NUMPAD2 == nil or key == nil then return nil end
    local order = { k.KEY_NUMPAD1, k.KEY_NUMPAD2, k.KEY_NUMPAD3, k.KEY_NUMPAD4, k.KEY_NUMPAD5, k.KEY_NUMPAD6, k.KEY_NUMPAD7, k.KEY_NUMPAD8, k.KEY_NUMPAD9 }
    for index, code in ipairs(order) do if code == key then return index end end
    return nil
end

function W:moveCursor(delta)
    self.cursor = math.max(1, math.min(#self:usableButtons(), (self.cursor or 1) + delta))
end

function W:onKeyPress(key)
    if self:isKeyConsumed(key) then ProjectALife.UI2Keys.hold(self, key) end
    if self.failed ~= nil or not self:isVisible() or self:isClosing() or not Talk2.consumes(key) then return end
    local k = Keyboard
    if Talk2.boundKey(key) then
        local ux = Talk2.ux()
        if ux.keyReady(self.ux ~= nil and self.ux.openedAt or nil, getTimestampMs()) and not Talk2.advanceCaption(self) then
            Talk2.press(self, self.cursor or 1, key)
        end
    elseif key >= k.KEY_1 and key <= k.KEY_9 then
        Talk2.press(self, key - k.KEY_1 + 1, key)
    elseif Talk2.numpadIndex(key) ~= nil then
        Talk2.press(self, Talk2.numpadIndex(key), key)
    elseif key == k.KEY_SPACE or key == k.KEY_RETURN then
        if not Talk2.advanceCaption(self) then Talk2.press(self, self.cursor or 1, key) end
    elseif key == k.KEY_UP then
        self:moveCursor(-1)
    elseif key == k.KEY_DOWN then
        self:moveCursor(1)
    elseif key == k.KEY_LEFT or key == k.KEY_Q then
        self:cycleTopic(-1)
    elseif key == k.KEY_RIGHT or key == k.KEY_TAB or key == k.KEY_E then
        self:cycleTopic(1)
    elseif (key == k.KEY_NEXT or key == k.KEY_PRIOR) and (self.pageCount or 1) > 1 then
        self:nextPage()
    end
end

function W:onJoypadDirUp() self:moveCursor(-1) end
function W:onJoypadDirDown() self:moveCursor(1) end
function W:onJoypadDirLeft() self:cycleTopic(-1) end
function W:onJoypadDirRight() self:cycleTopic(1) end

function W:onJoypadDown(button)
    if self.failed ~= nil or not self:isVisible() or type(Joypad) ~= "table" then return end
    if button == Joypad.AButton then
        if not Talk2.advanceCaption(self) then Talk2.press(self, self.cursor or 1, "joy") end
    elseif button == Joypad.BButton then
        self.closeWhy = "joy_b"
        self:close()
    elseif button == Joypad.LBumper then
        self:cycleTopic(-1)
    elseif button == Joypad.RBumper then
        self:cycleTopic(1)
    elseif button == Joypad.YButton and (self.pageCount or 1) > 1 then
        self:nextPage()
    end
end

function W:onKeyRelease(key)
    ProjectALife.UI2Keys.drop(self, key)
    if self.failed ~= nil or not self:isVisible() or self:isClosing() then return end
    if Keyboard ~= nil and key == Keyboard.KEY_ESCAPE then self.closeWhy = "key_escape" end
    if Keyboard ~= nil and key == Keyboard.KEY_ESCAPE then self:close(); return end
    Talk2.release(self, key)
end

function Talk2.inside(rect, x, y)
    return rect ~= nil and x >= rect.x and y >= rect.y and x <= rect.x + rect.w and y <= rect.y + rect.h
end

function W:onMouseDown(x, y)
    if self:isClosing() then return true end
    local hit = self.hit or {}
    for _, tab in ipairs(hit.tabs or {}) do
        if Talk2.inside(tab, x, y) then self:selectTopic(tab.tab); return true end
    end
    for _, row in ipairs(hit.rows or {}) do
        if Talk2.inside(row, x, y) then Talk2.press(self, row.index, "mouse"); return true end
    end
    if Talk2.inside(hit.more, x, y) then self:nextPage(); return true end
    if Talk2.inside(hit.caption, x, y) then Talk2.advanceCaption(self); return true end
    return true
end

function W:onMouseUp(x, y)
    Talk2.release(self, "mouse")
    return true
end

function W:onMouseUpOutside(x, y)
    Talk2.release(self, "mouse")
    return true
end

function W:onMouseMove(dx, dy) return true end
function W:onMouseMoveOutside(dx, dy) return true end

function W:onMouseWheel(delta)
    local ux = Talk2.ux()
    if ux ~= nil then
        if self:isClosing() then return true end
        ux.wheelWindow(self, delta > 0 and 1 or -1)
    else
        self:moveCursor(delta > 0 and 1 or -1)
    end
    return true
end

function W:onRightMouseDown(x, y)
    local ux = Talk2.ux()
    if ux ~= nil then return ux.windowRightDown(self) end
    self.closeWhy = "right_click"
    self:close()
    return true
end

function W:onRightMouseUp(x, y)
    local ux = Talk2.ux()
    if ux ~= nil then return ux.windowRightUp(self) end
    return true
end

function Talk2.fonts()
    local _, sh = ProjectALife.UI2Hud.screen()
    return ProjectALife.UI2TalkLook.fonts(sh)
end

function Talk2.calm()
    local prefs = ProjectALife.UI2Prefs
    return prefs ~= nil and prefs.calm() == true
end

function Talk2.metrics(win)
    local sw, sh = ProjectALife.UI2Hud.screen()
    local scale = ProjectALife.TalkUi.textScale()
    local heights = ProjectALife.UI2Kit.fontHeights
    local c = Talk2.metricCache
    if c ~= nil and c.sw == sw and c.sh == sh and c.scale == scale and c.heights == heights then return c.m end
    local m = ProjectALife.UI2TalkLook.metrics(sw, sh, scale)
    local px = ProjectALife.TalkUi.px
    m.badge, m.pad = ProjectALife.UI2Rows.badgeWidth(px, m.fh), m.padL
    Talk2.metricCache = { sw = sw, sh = sh, scale = scale, heights = heights, m = m }
    return m
end

function Talk2.width()
    local sw = ProjectALife.UI2Hud.screen()
    local ui = ProjectALife.TalkUi
    local scale = ui.textScale()
    local narrow = ProjectALife.UI2Prefs.get("talkWidth") == "narrow"
    if scale == 1 then
        local base = math.max(420, math.min(560, math.floor(sw * 0.3)))
        return narrow and math.max(320, math.floor(base * 0.78)) or base
    end
    local wide = math.max(ui.px(420), math.min(ui.px(560), math.floor(sw * 0.3 * scale)))
    if narrow then wide = math.floor(wide * 0.78) end
    return math.max(320, math.min(wide, sw - 60))
end

function Talk2.panelX(sw, width, block)
    local side = ProjectALife.UI2Prefs.get("talkSide")
    local margin = math.max(24, math.floor(sw * 0.03))
    local x
    if side == "right" then x = sw - width - margin
    elseif side == "left" then x = margin
    else x = math.floor(sw * 0.478 - (block or width) / 2) end
    return math.max(0, math.min(x, sw - width))
end

function Talk2.tagName(win)
    local name = tostring(win:shownName() or "")
    local first = string.match(name, "%S+") or name
    if #first > 14 then first = string.sub(first, 1, 14) end
    return string.upper(first)
end

function Talk2.keyLabel(win)
    if win.joypadData ~= nil then return "A" end
    local ux = Talk2.ux()
    if ux ~= nil and ux.hasKey() then return string.upper(ux.keyLabel()) end
    return "K"
end

function Talk2.listMax(m)
    local limit = math.floor(math.min(m.sw * 0.46, 860 * m.k))
    if ProjectALife.UI2Prefs.get("talkWidth") == "narrow" then limit = math.floor(limit * 0.78) end
    return limit
end

function Talk2.badgeFields(button)
    local check, rep = button.check, button.repReq
    if type(check) == "table" then return check.value, check.label, check.met, check.icon end
    if type(rep) == "table" and rep.level ~= nil then return rep.level, nil, rep.met ~= false, "reputation" end
    return nil, nil, nil, nil
end

function Talk2.layoutSame(win, m)
    local sig = win.layoutSig
    local buttons = win.buttons
    if sig == nil or buttons == nil or sig.sh ~= m.sh or sig.k ~= m.k or sig.n ~= #buttons or sig.tabs ~= #win.tabs
            or sig.name ~= Talk2.labelOf(win, "name") or sig.key ~= Talk2.labelOf(win, "key") then return false end
    for index = 1, #buttons do
        local button, s = buttons[index], sig[index]
        local value, label, met, icon = Talk2.badgeFields(button)
        if s.tag ~= button.tag or s.label ~= button.label or s.styleTag ~= button.styleTag or s.tone ~= button.tone
                or s.value ~= value or s.cl ~= label or s.met ~= met or s.icon ~= icon then return false end
    end
    return true
end

function Talk2.layoutRemember(win, m)
    local buttons = win.buttons or {}
    local sig = { sh = m.sh, k = m.k, n = #buttons, tabs = #win.tabs, name = Talk2.labelOf(win, "name"), key = Talk2.labelOf(win, "key") }
    for index = 1, #buttons do
        local button = buttons[index]
        local value, label, met, icon = Talk2.badgeFields(button)
        sig[index] = { tag = button.tag, label = button.label, styleTag = button.styleTag, tone = button.tone, value = value, cl = label, met = met, icon = icon }
    end
    win.layoutSig = sig
end

function Talk2.labelOf(win, which)
    local now = type(getTimestampMs) == "function" and getTimestampMs() or 0
    local at = win.labelsAt
    if at == nil or now - at >= 250 or now < at then
        win.labelsAt, win.labelName, win.labelKey = now, Talk2.tagName(win), Talk2.keyLabel(win)
    end
    if which == "name" then return win.labelName end
    return win.labelKey
end

function Talk2.leadOf(button)
    local tag, style = button.tag, button.styleTag
    if tag ~= nil and style ~= nil and style ~= "" then return tag .. " " .. style end
    if tag ~= nil then return tag end
    if style ~= nil and style ~= "" then return style end
    return nil
end

function Talk2.measureRows(win, m)
    if not Talk2.layoutSame(win, m) then
        local Kit, Look = Talk2.kit(), ProjectALife.UI2TalkLook
        local fonts = Talk2.fonts()
        local font = fonts.row
        local items = {}
        for index, button in ipairs(win.buttons or {}) do
            items[index] = { text = button.label, lead = Talk2.leadOf(button), check = Talk2.badgeOf(button), glyph = Look.hasGlyph(button.tone) and button.tone or nil }
        end
        local tagW = Look.boldWidth(fonts.tag, Talk2.tagName(win), Look.track(m.k)) + Look.s(26, m.k)
        win.tagW, win.keyW, win.keyText = tagW, m.tagH, Talk2.keyLabel(win)
        win.listGeo = Look.layout(items, { padL = m.padL, padR = m.padR, badgeGap = m.badgeGap, hgap = m.hgap, rowH = m.row, gap = m.gap,
            vpad = Look.s(4, m.k), maxW = Talk2.listMax(m) - tagW - m.tagH - m.hgap * 2, minText = Look.s(120, m.k),
            measure = function(str) return Kit.measure(font, str) end, boldMeasure = function(str, track) return Look.boldWidth(font, str, track) end,
            labelTrack = 1, actionW = m.iconW + m.leadGap, lineH = m.lineH, tagW = tagW, keyW = m.tagH, iconW = m.iconW, iconGap = m.iconGap, leadGap = m.leadGap })
        Talk2.layoutRemember(win, m)
    end
    local geo = win.listGeo
    for index, button in ipairs(win.buttons or {}) do
        local row = geo.rows[index]
        button.lines, button.h, button.place = row.lines, row.h, row
    end
    local tabs = Talk2.tabsLayout(win, m, 100000)
    win.wantWidth = math.min(math.max(geo.width, tabs.single), math.max(geo.width, Talk2.listMax(m)))
    return (#win.buttons == 0) and m.row or geo.rowsH, geo
end

function Talk2.topTags(factors)
    local list = {}
    for _, f in ipairs(factors) do
        if f.kind ~= "rep" then list[#list + 1] = f end
        if #list >= 2 then break end
    end
    return list
end

function Talk2.feetPoint(win)
    local shell = win.shell
    if shell == nil or type(shell.getX) ~= "function" then return nil end
    local ok, sx, sy = pcall(ProjectALife.UI2Hud.project, shell:getX(), shell:getY(), shell:getZ())
    if ok and sx ~= nil then return sx, sy end
    return nil
end

function Talk2.lying(shell)
    if shell == nil then return false end
    if type(shell.isOnFloor) == "function" and shell:isOnFloor() == true then return true end
    if type(shell.isDead) == "function" and shell:isDead() == true then return true end
    return false
end

function Talk2.keepPoints(win)
    local Place = ProjectALife.UI2TalkPlace
    local scale = ProjectALife.TalkUi.textScale()
    local list = {}
    local hx, hy = Talk2.headPoint(win)
    if hx ~= nil then
        local fx, fy = Talk2.feetPoint(win)
        local feet = nil
        if fx ~= nil then feet = { x = fx, y = fy } end
        for _, rect in ipairs(Place.bodyRects({ x = hx, y = hy }, feet, scale, Talk2.lying(win.shell))) do list[#list + 1] = rect end
    end
    local player = win.player
    if player ~= nil and type(player.getX) == "function" then
        local ok, px, py = pcall(ProjectALife.UI2Hud.project, player:getX(), player:getY(), player:getZ() + 0.9)
        if ok and px ~= nil then
            local okFeet, fx, fy = pcall(ProjectALife.UI2Hud.project, player:getX(), player:getY(), player:getZ())
            local feet = nil
            if okFeet and fx ~= nil then feet = { x = fx, y = fy } end
            for _, rect in ipairs(Place.bodyRects({ x = px, y = py }, feet, scale, false)) do list[#list + 1] = rect end
        end
    end
    if win.capRect ~= nil then list[#list + 1] = win.capRect end
    local sw, sh = ProjectALife.UI2Hud.screen()
    local _, vanilla = Place.vanilla(sw, sh)
    for _, rect in ipairs(vanilla) do list[#list + 1] = rect end
    return list
end

function Talk2.onScreen(sw, sh, x, y, w, h)
    local m = ProjectALife.UI2TalkPlace.margin
    return x >= m and y >= m and x + w <= sw - m and y + h <= sh - m
end

function Talk2.safeSpot(win, sw, sh, x, y, height, scale)
    local Place = ProjectALife.UI2TalkPlace
    local last = win.placed
    local now = type(getTimestampMs) == "function" and getTimestampMs() or 0
    local same = last ~= nil and last.h == height and last.w == win.width and last.px == x and last.py == y
    if same and last.at ~= nil and now >= last.at and now - last.at < Talk2.placeMs then return last.x, last.y end
    local points = Talk2.keepPoints(win)
    local lab = ProjectALife.Experiments
    local steady = lab ~= nil and lab.enabled("ghsync2_talk_place") == true
    if not steady then
        if same and Place.fits(last.x, last.y, win.width, height, points, scale) then
            last.at = now
            return last.x, last.y
        end
    elseif last ~= nil and Talk2.onScreen(sw, sh, last.x, last.y, win.width, height)
            and Place.fits(last.x, last.y, win.width, height, points, scale) then
        last.at, last.w, last.h, last.px, last.py = now, win.width, height, x, y
        return last.x, last.y
    end
    local px, py = nil, nil
    if steady and last ~= nil then px, py = Place.nearest(sw, sh, win.width, height, last, points, scale) end
    if px == nil then px, py = Place.choose(sw, sh, win.width, height, x, y, points, scale) end
    win.placed = { x = px, y = py, w = win.width, h = height, px = x, py = y, at = now }
    return px, py
end

function Talk2.place(win, height, rowsH)
    local sw, sh = ProjectALife.UI2Hud.screen()
    local scale = ProjectALife.TalkUi.textScale()
    local want = math.floor(win.wantWidth or Talk2.width())
    if win.width ~= want then win:setWidth(want) end
    win.scaleSeen = scale
    local geo = win.listGeo
    local x = Talk2.panelX(sw, win.width, geo ~= nil and geo.width or win.width)
    local y = math.floor(sh * 0.75 - (rowsH or height) / 2)
    if y + height > sh - 10 then y = math.max(10, sh - 10 - height) end
    x, y = Talk2.safeSpot(win, sw, sh, x, y, height, scale)
    if math.abs(win.height - height) > 1 then win:setHeight(height) end
    if math.abs(win:getX() - x) > 1 then win:setX(x) end
    if math.abs(win:getY() - y) > 1 then win:setY(y) end
end

function Talk2.tabsLayout(win, m, width)
    local cache = win.tabsCache
    local fresh = cache ~= nil and cache.tabs == win.tabs and cache.geo == win.listGeo and cache.n == #win.tabs and cache.k == m.k and cache.sig == win.layoutSig
    if fresh then
        for index, tab in ipairs(win.tabs) do
            if cache.labels[index] ~= tab.label then fresh = false end
        end
    end
    if not fresh then
        cache = { tabs = win.tabs, geo = win.listGeo, n = #win.tabs, k = m.k, sig = win.layoutSig, byWidth = {}, labels = {} }
        for index, tab in ipairs(win.tabs) do cache.labels[index] = tab.label end
        win.tabsCache = cache
    end
    local out = cache.byWidth[width]
    if out == nil then
        out = Talk2.tabsBuild(win, m, width)
        cache.byWidth[width] = out
    end
    return out
end

function Talk2.tabsBuild(win, m, width)
    local Kit = Talk2.kit()
    local out = { places = {}, rows = 0, single = 0 }
    if #win.tabs < 2 or win.listGeo == nil then return out end
    local geo = win.listGeo
    local font = Talk2.fonts().small
    local gap = ProjectALife.UI2TalkLook.s(8, m.k)
    local start = geo.leadX - 2
    local x0 = start + m.tabH + gap
    local tx, row = x0, 0
    for _, tab in ipairs(win.tabs) do
        local w = math.min(width - x0 - m.tabH - gap * 2, Kit.measure(font, tab.label) + ProjectALife.UI2TalkLook.s(18, m.k))
        if tx > x0 and tx + w + gap + m.tabH > width then tx, row = x0, row + 1 end
        out.places[#out.places + 1] = { tab = tab, x = tx, row = row, w = w }
        out.single = out.single + w + gap
        tx = tx + w + gap
    end
    out.single = out.single + x0 + m.tabH
    out.rows, out.endX, out.startX, out.gap = row + 1, tx, start, gap
    return out
end

function Talk2.draw(win)
    local Kit, T, Look = Talk2.kit(), Talk2.theme(), ProjectALife.UI2TalkLook
    local K = T.skin("talk")
    local dt, now = Kit.tick(win.ui)
    local m = Talk2.metrics(win)
    local Read = ProjectALife.UI2Read
    local p = Read.player(win.playerNum)
    local rowsH, geo = Talk2.measureRows(win, m)
    local tabs = Talk2.tabsLayout(win, m, math.floor(win.wantWidth))
    local status = Talk2.statusText(win, now)
    local tabsH = tabs.rows > 0 and (m.gap * 3 + tabs.rows * m.tabH + (tabs.rows - 1) * m.gap) or 0
    local leaveRow = win.exitHidden == true and win.pending == nil and tabs.rows == 0
    if leaveRow then tabsH = m.gap * 3 + m.tabH end
    local height = math.max(rowsH, m.tagH) + tabsH + (status ~= nil and (m.u + 8) or 0)
    Talk2.place(win, height, rowsH)
    win.tension = Read.tension(win.stance, win:opinionValue(), p, win.surrendered)
    local ux = Talk2.ux()
    local intro
    if ux ~= nil then intro = ux.windowAlpha(win, now) else intro = Kit.anim(win.ui, "intro", 1, 0.8, 0) end
    local alpha = ProjectALife.TalkUi.opacity() * intro
    win.hit = { rows = {}, tabs = {} }
    win.capColor = win.capColor or Talk2.captionColor(win)
    local fonts = Talk2.fonts()
    local relation = Look.relationColor(win.stance, win.capColor)
    Look.nameTag(win, 0, 0, win.tagW, m.tagH, Talk2.labelOf(win, "name"), relation, alpha, m.tagCut, fonts.tag, Look.track(m.k))
    local keyX = win.tagW + m.hgap
    Look.keyChip(win, keyX, 0, m.tagH, win.keyText, alpha, fonts.tag, false)
    if #win.tabs >= 2 then Look.pip(win, keyX + m.tagH + Look.s(3, m.k), math.floor(m.tagH * 0.58), Look.s(8, m.k), K.optSelect, 0.9 * alpha) end
    Talk2.drawRows(win, m, 0, alpha, now, p)
    if win.askEmbed ~= nil then ProjectALife.UI2TalkBar.draw(win, win.askEmbed, geo.leadX, 0, m.sw, m.k, alpha, fonts.small) end
    local tabsAlpha = alpha
    if ux ~= nil then tabsAlpha = alpha * ux.rowAlpha(win, "tabs", #win.buttons + 1, now)
    elseif not Talk2.calm() then tabsAlpha = alpha * Kit.anim(win.ui, "tabs", 1, 0.7, 0) end
    Talk2.drawTabs(win, m, tabs, math.max(rowsH, m.tagH) + m.gap * 3, tabsAlpha, now)
    if win.exitHidden == true and win.pending == nil then Talk2.drawLeaveHint(win, m, tabs, math.max(rowsH, m.tagH) + m.gap * 3, tabsAlpha) end
    if status ~= nil then Kit.text(win, Kit.fit(fonts.small, status.text, win.width - geo.leadX), geo.leadX, height - m.u - 4, status.color, alpha, fonts.small) end
end

function Talk2.drawLeaveHint(win, m, tabs, y, alpha)
    local Look, Kit, Text = ProjectALife.UI2TalkLook, Talk2.kit(), ProjectALife.Text
    local font = Talk2.fonts().small
    local label = Text.ui("Leave")
    local textW = Kit.measure(font, label)
    local gap = Look.s(6, m.k)
    local keyW = math.max(m.tabH, Kit.measure(font, "Esc") + Look.s(14, m.k))
    local total = keyW + gap + textW
    local x = win.width - total - m.padR
    local startX = tabs.rows > 0 and (tabs.endX + m.tabH + tabs.gap * 2) or win.listGeo.leadX
    local row = tabs.rows > 0 and (tabs.rows - 1) or 0
    if not ProjectALife.UI2TalkExit.hintFits(x, total, win.width, startX) then
        if type(ProjectALife.UI2TalkExit.noRoom) == "function" then ProjectALife.UI2TalkExit.noRoom(win) end
        return
    end
    local ty = y + row * (m.tabH + (tabs.gap or 0))
    Look.keyChip(win, x, ty, m.tabH, "Esc", 0.9 * alpha, font, true)
    Kit.text(win, label, x + keyW + gap, ty + math.floor((m.tabH - Kit.fontH(font)) / 2), Talk2.theme().s.textMuted, alpha, font)
end

-- talk_click_feedback: an ignored click and the risky row Tap again hint beat the hover tip
function Talk2.clickNote(win, now, K)
    if type(Menu.feedbackOn) ~= "function" or not Menu.feedbackOn() then return nil end
    local text = Menu.noteText(win, now)
    if text ~= nil then return { text = string.upper(text), color = K.amber } end
    if win.holdHint ~= nil and now - win.holdHint < 1600 then
        return { text = string.upper(win.holdPad and win.s.padAgain or win.s.tapAgain), color = K.amber }
    end
    return nil
end

function Talk2.statusText(win, now)
    local T = Talk2.theme()
    local K = T.skin("talk")
    local note = Talk2.clickNote(win, now, K)
    if note ~= nil then return note end
    if win.hoverTip ~= nil then return { text = win.hoverTip, color = K.dim } end
    if win.waitingAt ~= nil then return { text = string.upper(win.s.waiting) .. string.rep(".", math.floor(now / 320) % 4), color = K.faint } end
    if win.holdHint ~= nil and now - win.holdHint < 1600 then
        return { text = string.upper(win.holdPad and win.s.padAgain or win.s.tapAgain), color = K.amber }
    end
    if win.pending ~= nil then return { text = string.upper(win.s.pending), color = K.accent } end
    return nil
end

function Talk2.drawTabs(win, m, tabs, y, alpha, now)
    local Look = ProjectALife.UI2TalkLook
    if tabs.rows == 0 then return y end
    local font = Talk2.fonts().small
    Look.keyChip(win, tabs.startX, y, m.tabH, win.joypadData ~= nil and "LB" or "Q", 0.9 * alpha, font, true)
    for _, place in ipairs(tabs.places) do
        local tab = place.tab
        local ty = y + place.row * (m.tabH + tabs.gap)
        local label = Talk2.kit().fit(font, tab.label, place.w - 8)
        Look.chip(win, place.x, ty, place.w, m.tabH, label, tab.topic == win.topic, alpha, font)
        win.hit.tabs[#win.hit.tabs + 1] = { x = place.x, y = ty, w = place.w, h = m.tabH, tab = tab }
    end
    local last = tabs.rows - 1
    Look.keyChip(win, tabs.endX, y + last * (m.tabH + tabs.gap), m.tabH, win.joypadData ~= nil and "RB" or "E", 0.9 * alpha, font, true)
    return y + tabs.rows * m.tabH
end

function Talk2.drawRows(win, m, y, alpha, now, p)
    local Kit, T, Look = Talk2.kit(), Talk2.theme(), ProjectALife.UI2TalkLook
    local mx, my = win:getMouseX(), win:getMouseY()
    local ux = Talk2.ux()
    local moved = ux == nil or ux.hoverMoved(win, mx, my)
    local fading = ux ~= nil and ux.fadeOn()
    local shaking = p.ok and p.panic >= 45 and not Talk2.calm()
    local waiting = win.waitingAt ~= nil
    local geo = win.listGeo
    local fonts = Talk2.fonts()
    win.hoverTip = nil
    local count = #win.buttons
    local anim = ProjectALife.UI2TalkAnim
    local store = win.ui
    local current = win.buttons[win.cursor or 1]
    local hotId = current ~= nil and current.enable and tostring(current.choice.id) or nil
    local fx = Talk2.fx()
    local smooth = fading and fx ~= nil and fx.on()
    if smooth then fx.handover(store, hotId, Talk2.calm(), now) end
    if fading and not smooth and hotId ~= store.hotId then
        if store.lastHot ~= nil and hotId ~= nil and store.hotId ~= nil and not Talk2.calm() then
            local last = store.lastHot
            store.ghost = { y = last.y, h = last.h, w = last.w, fill = last.fill, at = now }
            store.snapId = store.hotId
        end
        store.hotId = hotId
    end
    local target = geo.rows[win.cursor or 1]
    if smooth then fx.ghost(win, m, y, alpha, now, geo)
    elseif store.ghost ~= nil and target ~= nil then
        local eased, raw = anim.slide(store.ghost, now)
        if eased == nil then
            store.ghost, store.snapId = nil, nil
        else
            local from = store.ghost
            local gh = math.floor(from.h + (target.h - from.h) * eased + 0.5)
            local gw = math.floor(from.w + (target.fillW - from.w) * eased + 0.5)
            local gy = math.floor(from.y + (y + target.y - from.y) * eased + 0.5)
            Look.cutBR(win, geo.leadX, gy, gw, gh, m.cut, from.fill, alpha * (1 - 0.65 * raw))
        end
    end
    if count > 0 then
        local first = win.buttons[1]
        local guideA = alpha
        if ux ~= nil then guideA = alpha * ux.rowAlpha(win, "row1:" .. tostring(first.choice.id), 1, now) end
        Look.guide(win, geo, geo.leadX, y, guideA)
        Look.thumb(win, geo, geo.leadX, y, win.choiceSlots or 4, win.choiceTotal or count, ((win.page or 1) - 1) * (win.choiceSlots or 4) + 1, guideA)
    end
    for index, button in ipairs(win.buttons) do
        local row = geo.rows[index]
        local ry = y + row.y
        local id = button.idText
        if id == nil or button.idFor ~= button.choice.id then
            id = tostring(button.choice.id)
            button.idText, button.idFor, button.rowKeys = id, button.choice.id, nil
        end
        local keys = button.rowKeys
        if keys == nil or keys.index ~= index then
            keys = { index = index, row = "row" .. index .. ":" .. id, w = "w:" .. id }
            button.rowKeys = keys
        end
        local rowKey = keys.row
        local appear = 1
        if ux ~= nil then appear = ux.rowAlpha(win, rowKey, index, now)
        elseif not Talk2.calm() then appear = Kit.anim(win.ui, rowKey, 1, 0.7, 0) end
        local rect = { x = geo.leadX - 2, y = ry, w = geo.bodyW + 2, h = row.h, index = index }
        if Talk2.inside(rect, mx, my) then
            if moved then win.cursor = index end
            win.hoverTip = button.tip
        end
        local hot = win.cursor == index and button.enable
        local rx = geo.leadX
        if shaking and button.enable then rx = rx + math.floor(math.sin(now / 37 + index * 1.7) * 1.4) end
        local a = alpha * appear * (button.enable and 1 or Look.offAlpha) * (waiting and 0.6 or 1)
        if ux ~= nil then a = a * ux.othersAlpha(win, button.choice.id, now) end
        if button.exit == true then
            a = a * 0.78
            if index > 1 then Kit.rect(win, geo.leadX, ry - math.floor(m.gap / 2) - 1, geo.bodyW, 1, T.s.divider, 0.7 * a) end
        end
        local sel, wash, glow = hot and 1 or 0, 0, 0
        if fading then
            local st = store[keys.w]
            if st == nil then
                st = {}
                store[keys.w] = st
            end
            if smooth then sel, wash, glow = fx.select(st, hot, now, store.snapId == id and store.ghost ~= nil, store.carry)
            else sel, wash, glow = anim.select(st, hot, now, store.snapId == id and store.ghost ~= nil) end
        end
        local hold = win.hold
        local holdProgress = nil
        if hold ~= nil and hold.index == index then
            holdProgress = (now - hold.at) / math.max(1, hold.ms)
            if holdProgress >= 1 then Talk2.commit(win, index) end
        end
        local flash = ux ~= nil and ux.flashAlpha(win, button.choice.id, now) or 0
        local picked = win.picked
        if flash <= 0 and not fading and picked ~= nil and picked.index == index and now - picked.at < 400 then
            flash = 0.57 * (1 - (now - picked.at) / 400)
        end
        if hot and fading then
            local last = store.lastHot
            if last == nil then
                last = {}
                store.lastHot = last
            end
            last.y, last.h, last.w = ry, row.h, math.max(m.cut + 2, math.floor(row.fillW * sel))
            last.fill = Look.palette(button.tone, true).fill
            last.sel, last.t = sel, now
        end
        Look.row(win, geo, row, { x = rx, y = ry, tone = button.tone, sel = sel, wash = wash, glow = glow, asked = button.asked, enable = button.enable, locked = button.locked, alpha = a,
            cut = m.cut, check = Talk2.badgeOf(button), glyph = Look.hasGlyph(button.tone) and button.tone or nil, lead = Talk2.leadOf(button),
            font = fonts.row, fh = m.fh, hold = holdProgress, flash = flash })
        win.hit.rows[#win.hit.rows + 1] = rect
    end
    for _, chip in ipairs(win.hit.chips or {}) do
        if Talk2.inside(chip, mx, my) then win.hoverTip = chip.tip end
    end
    return y + geo.rowsH
end

function Talk2.headPoint(win)
    local shell = win.shell
    if shell == nil or type(shell.getX) ~= "function" then return nil end
    local layout = ProjectALife.SpeechBubbleLayout
    local rise = layout ~= nil and type(layout.settings) == "table" and tonumber(layout.settings.headRise) or 0.9
    local ok, sx, sy = pcall(ProjectALife.UI2Hud.project, shell:getX(), shell:getY(), shell:getZ() + rise)
    if ok then return sx, sy end
    return nil
end

Talk2.lineChars = 44
Talk2.readCps = 15

function Talk2.captionPages(win, font, maxW)
    local Kit = Talk2.kit()
    local quoted = tostring(win.npcLine)
    if win.capFor == quoted and win.capWrapW == maxW then return win.capPages end
    local lines = Kit.wrap(font, quoted, maxW)
    local pages = {}
    for index = 1, #lines, 2 do
        local page = { lines[index] }
        if lines[index + 1] ~= nil then page[2] = lines[index + 1] end
        local chars = 0
        for _, line in ipairs(page) do chars = chars + #line end
        page.chars = chars
        pages[#pages + 1] = page
    end
    win.capFor, win.capWrapW, win.capPages = quoted, maxW, pages
    win.capPage, win.capPageAt, win.capDoneAt = 1, win.typeAt, nil
    return pages
end

function Talk2.advanceCaption(win)
    local pages = win.capPages
    if pages == nil then return false end
    if win.typing then win.skip = true; return true end
    if (win.capPage or 1) < #pages then
        win.capPage, win.capPageAt, win.capDoneAt, win.skip = win.capPage + 1, getTimestampMs(), nil, false
        return true
    end
    return false
end

function Talk2.paintPlate(layer, sw, sh, dt, now)
    local win = Talk2.active
    if win == nil or not win:isVisible() or win.failed ~= nil or win.listGeo == nil then return end
    local Look = ProjectALife.UI2TalkLook
    local opa = ProjectALife.TalkUi.opacity()
    local ux = Talk2.ux()
    if ux ~= nil then opa = opa * ux.windowAlpha(win, now) end
    local k = Look.scale(sh, ProjectALife.TalkUi.textScale())
    local leave = ProjectALife.UI2TalkExit
    if leave ~= nil and leave.tight() then
        local m = Talk2.metrics(win)
        local head, body = leave.plates(win.listGeo.leadX, m.hgap, m.tagH, math.min(win.width, win.listGeo.width), win.height)
        Look.plate(layer, win:getX() + head.x, win:getY() + head.y, head.w, head.h, Look.s(22, k), opa)
        Look.plate(layer, win:getX() + body.x, win:getY() + body.y, body.w, body.h, Look.s(22, k), opa)
        return
    end
    Look.plate(layer, win:getX(), win:getY(), math.min(win.width, win.listGeo.width), win.height, Look.s(22, k), opa)
end

function Talk2.captionColor(win)
    local bubbles = ProjectALife.SpeechBubbles
    if bubbles ~= nil and type(bubbles.colorOf) == "function" then
        local r, g, b = bubbles.colorOf(nil, win.uid)
        return ProjectALife.UI2TalkLook.lift(r, g, b)
    end
    return Talk2.theme().c.optName
end

function Talk2.paintCaption(layer, sw, sh, dt, now)
    local win = Talk2.active
    if win == nil or not win:isVisible() or win.failed ~= nil then return end
    local Kit, T, Look = Talk2.kit(), Talk2.theme(), ProjectALife.UI2TalkLook
    local K = T.skin("talk")
    local view = ProjectALife.UI2Viewpoint.current(win.playerNum or 0)
    if view ~= "iso" and ProjectALife.UI2Prefs.get("talkSubs") == "off" then
        win.capRect = nil
        return
    end
    local opa = ProjectALife.TalkUi.opacity()
    local ux = Talk2.ux()
    if ux ~= nil then opa = opa * ux.windowAlpha(win, now) end
    local font = Talk2.fonts().sub
    win.capColor = win.capColor or Talk2.captionColor(win)
    if win.npcLine == nil then
        win.capRect = nil
        if win.waitingAt ~= nil then
            Kit.shadowCentre(layer, string.rep(".", math.floor(now / 300) % 4 + 1), math.floor(sw / 2), math.floor(sh * 0.9), K.optSubText, opa, UIFont.Large)
        end
        return
    end
    local speaker = win.npcSpeaker
    if speaker == nil or speaker == "" then speaker = win:shownName() end
    local nameText = tostring(speaker) .. ": "
    local maxW = math.floor(sw * 0.42)
    local _, _, nameW = Look.subtitleSize(nameText, {}, font)
    local wrapW = maxW - nameW - 24
    local pages = Talk2.captionPages(win, font, wrapW)
    local pageIndex = math.max(1, math.min(#pages, win.capPage or 1))
    local page = pages[pageIndex]
    local count, done = page.chars + #page, true
    if win.skip ~= true and Kit.animated() then count, done = Kit.typed(table.concat(page, " "), win.capPageAt or win.typeAt, Talk2.cps) end
    win.typing = not done
    if win.typing and ProjectALife.AudioWireClient ~= nil then win.wireKeyAt = ProjectALife.AudioWireClient.talkKey(count, win.wireKeyAt) end
    if done and win.capDoneAt == nil then win.capDoneAt = now end
    if done and pageIndex < #pages and now - (win.capDoneAt or now) >= math.max(1500, page.chars * 1000 / Talk2.readCps) then
        win.capPage, win.capPageAt, win.capDoneAt, win.skip = pageIndex + 1, now, nil, false
    end
    local w, h, _, lineH = Look.subtitleSize(nameText, page, font)
    local x = math.floor((sw - w) / 2)
    local top = math.min(math.floor(sh * 0.92 - lineH / 2 - 5), sh - h - 8)
    local panels = ProjectALife.UI2TalkPlace.vanilla(sw, sh, now)
    local tightCaption = ProjectALife.UI2TalkExit ~= nil and ProjectALife.UI2TalkExit.tight()
    if tightCaption then top = ProjectALife.UI2TalkExit.captionTop(top, h, sh, panels.hotbar, ProjectALife.TalkUi.px(64)) end
    for _ = 1, 2 do
        local hotbar = panels.hotbar
        if hotbar ~= nil and hotbar.x < x + w and hotbar.x + hotbar.w > x then top = math.min(top, hotbar.y - h - 6) end
        for _, left in ipairs({ panels.chat or false, panels.sidebar or false }) do
            if left ~= false and left.x + left.w < sw / 2 and left.y < top + h and left.y + left.h > top and left.x + left.w > x then
                x = math.min(left.x + left.w + 8, sw - w - 8)
            end
        end
    end
    local color = Look.relationColor(win.stance, win.capColor)
    Look.subtitle(layer, x, top, nameText, color, page, count, opa, font, ProjectALife.UI2Prefs.backgroundAlpha(0.30))
    local cells = ProjectALife.UI2BubbleArrow
    if view ~= "iso" and win.shell ~= nil and cells ~= nil and cells.on() then cells.shellCell(layer, win.shell, x - 8, top + math.floor(h / 2), opa) end
    local change = win.opDelta
    if type(change) == "table" and now - (change.at or 0) < 2600 then
        local age = now - change.at
        local fade = age < 1800 and 1 or (2600 - age) / 800
        local good = change.n > 0
        Kit.shadow(layer, (good and "+" or "") .. tostring(change.n), x + w + 8, top + 4 - math.floor(age / 120), good and K.green or K.red, fade * opa, font)
    end
    if #pages > 1 then
        for index = 1, #pages do
            local on = index == pageIndex
            Kit.rect(layer, x + 10 + (index - 1) * 9, top + h + 3, on and 6 or 3, on and 2 or 1, on and K.optSubText or K.dim, (on and 1 or 0.7) * opa)
        end
    end
    win.capRect = { x = x, y = top, w = w, h = h + (#pages > 1 and 8 or 0) }
    local echo = win.youEcho
    if echo ~= nil then
        local age = now - echo.at
        if age >= 0 and age < 2400 then
            local fade = age < 1600 and 1 or (2400 - age) / 800
            Kit.shadow(layer, Kit.fit(Talk2.fonts().small, echo.text, w), x, top - Kit.fontH(Talk2.fonts().small) - 8, K.dim, fade * opa * 0.85, Talk2.fonts().small)
        end
    end
end

function Talk2.paintEdges(layer, sw, sh, dt, now)
    local win = Talk2.active
    if win == nil or not win:isVisible() then return end
    local Kit, T = Talk2.kit(), Talk2.theme()
    local K = T.skin("talk")
    local p = ProjectALife.UI2Read.player(win.playerNum)
    if not p.ok then return end
    local fear = math.max(0, math.min(1, (p.panic - 25) / 75))
    local hurt = math.max(0, math.min(1, (65 - p.health) / 65))
    if p.bleeding > 0 then hurt = math.max(hurt, 0.45) end
    local tense = math.max(0, math.min(1, ((win.tension or 0) - 55) / 45))
    local store = win.ui
    fear = Kit.anim(store, "edgeFear", fear, 0.95)
    hurt = Kit.anim(store, "edgeHurt", hurt, 0.95)
    tense = Kit.anim(store, "edgeTense", tense, 0.95)
    if fear > 0.02 then Kit.vignette(layer, sw, sh, K.black, fear * (0.7 + 0.3 * Kit.pulse(1100))) end
    if hurt > 0.02 then Kit.vignette(layer, sw, sh, K.blood, hurt * (0.6 + 0.4 * Kit.pulse(1700))) end
    if tense > 0.02 then Kit.vignette(layer, sw, sh, K.red, tense * 0.45 * Kit.pulse(900)) end
end

function Talk2.classicReason(uid)
    if Talk2.disabled then return "disabled" end
    local style, source = ProjectALife.UI2Prefs.talkStyle()
    if style == "classic" then return source == "journal" and "preference" or "server" end
    local record = Menu.recordFor(uid)
    if record ~= nil and ProjectALife.TalkUi.visitStamp(record) ~= nil then return "visitor" end
    if record ~= nil and type(record.memory) == "table" and type(record.memory.person) == "table" then return "person" end
    return nil
end

function Talk2.handInReady(win)
    local offer = type(win.treeOffer) == "table" and win.treeOffer.Tasks or nil
    if type(offer) ~= "table" or type(win.treeRun) == "table" then return false end
    local tabbed = false
    for _, tab in ipairs(win.tabs or {}) do if tab.topic == "Tasks" then tabbed = true end end
    if not tabbed then return false end
    for _, row in ipairs(offer) do
        if type(row) == "table" and row.handIn == true then return true end
    end
    return false
end

Talk2.classicLogged = {}

function Talk2.logClassic(reason)
    local key = tostring(reason)
    if key == "visitor" or key == "person" or key == "door" or Talk2.classicLogged[key] == true then return false end
    Talk2.classicLogged[key] = true
    local why = key == "preference" and "Journal > Settings > Talk window is set to Classic" or key
    print("[ALIFE-UI2] using the older talk window: " .. why)
    return true
end

function Talk2.wanted(playerNum, uid)
    return Talk2.classicReason(uid) == nil
end

function Talk2.open(playerNum, uid, shell, name, faction, role, known, doorChoice)
    if doorChoice ~= nil then return nil end
    local Intents = ProjectALife.TalkIntents
    local firstChoice = Intents.choices[1]
    if Menu.instance ~= nil then
        local ux = Talk2.ux()
        if ux ~= nil then ux.harden(Menu.instance) end
        Menu.instance.closeWhy = "replaced"
        Menu.instance:close()
        Menu.instance:removeFromUIManager()
    end
    local sw, sh = ProjectALife.UI2Hud.screen()
    local m = Talk2.metrics(nil)
    local width = Talk2.width()
    local height = 360
    local panel = W:new(sw - width - math.max(24, math.floor(sw * 0.03)), math.floor(sh * 0.9) - height, width, height)
    panel:setWantKeyEvents(true)
    panel.isUI2 = true
    panel.uid, panel.playerNum, panel.player = uid, playerNum, getSpecificPlayer(playerNum)
    panel.shell, panel.npcName, panel.factionName, panel.roleName = shell, name, faction, role
    panel.openArgs = { playerNum = playerNum, uid = uid, shell = shell, name = name, faction = faction, role = role, known = known }
    if known ~= nil then panel.known = known == true end
    Menu.maskIdentity(panel)
    Menu.prepareVisitor(panel, Menu.recordFor(uid))
    if panel.visitor ~= nil or panel.doorPeer == true then return nil end
    if JoypadState ~= nil and type(JoypadState.players) == "table" then
        panel.joypadData = JoypadState.players[(tonumber(playerNum) or 0) + 1]
    end
    Menu.visits = Menu.visits + 1
    panel.sessionId = tostring(getTimestampMs()) .. ":" .. tostring(Menu.visits)
    return Menu.batch(panel, Talk2.start, panel, playerNum, firstChoice)
end

function Talk2.start(panel, playerNum, firstChoice)
    panel:initialise()
    panel:addToUIManager()
    Menu.instance, Talk2.active = panel, panel
    Talk2.opened = Talk2.opened + 1
    ProjectALife.UI2Hud.ensure()
    if panel.joypadData ~= nil and type(setJoypadFocus) == "function" then setJoypadFocus(playerNum, panel) end
    panel:choose({ choice = firstChoice })
    if ProjectALife.UI2Missions ~= nil and type(ProjectALife.UI2Missions.onTalkOpen) == "function" then
        pcall(ProjectALife.UI2Missions.onTalkOpen, panel)
    end
    return true
end

function Talk2.fallback(panel, reason)
    if panel.fellBack == true then return end
    panel.fellBack = true
    Talk2.failures = Talk2.failures + 1
    if Talk2.failures >= 2 then Talk2.disabled = true end
    print("[ALIFE-UI2] talk panel failed, using the older window: " .. string.sub(tostring(reason), 1, 160))
    local args = panel.openArgs
    panel.closeWhy = "failed"
    pcall(panel.close, panel)
    if Menu.instance == panel then Menu.instance = nil end
    if Talk2.active == panel then Talk2.active = nil end
    if args ~= nil and Talk2.previousOpen ~= nil then
        pcall(Talk2.previousOpen, args.playerNum, args.uid, args.shell, args.name, args.faction, args.role, args.known)
    end
end

Talk2.previousOpen = Menu.open

function Menu.open(playerNum, uid, shell, name, faction, role, known, doorChoice)
    local ux = Talk2.ux()
    if ux ~= nil then ux.harden(Menu.instance) end
    local surface = ProjectALife.TalkSurface
    local reason = nil
    if doorChoice ~= nil then reason = "door" else reason = Talk2.classicReason(uid) end
    local carried = surface.claim(playerNum, reason == nil and "ui2" or "classic", uid)
    if reason == nil then
        local ok, result = pcall(Talk2.open, playerNum, uid, shell, name, faction, role, known, doorChoice)
        if ok and result == true then
            surface.adopt(Menu.instance, carried)
            return true
        end
        reason = "failed"
        if not ok then
            Talk2.failures = Talk2.failures + 1
            print("[ALIFE-UI2] talk panel failed to open: " .. string.sub(tostring(result), 1, 160))
        end
        local stray = Menu.instance
        if stray ~= nil and stray.isUI2 == true then
            pcall(stray.removeFromUIManager, stray)
            Menu.instance = nil
            Talk2.active = nil
        end
    end
    surface.noteClassic(reason)
    Talk2.logClassic(reason)
    local opened = Talk2.previousOpen(playerNum, uid, shell, name, faction, role, known, doorChoice)
    surface.adopt(Menu.instance, carried)
    return opened
end

function Talk2.onReply(module, command, args)
    if module ~= "ProjectALife" or command ~= "talkResult" or type(args) ~= "table" then return end
    local panel = Menu.instance
    if panel == nil or panel.isUI2 ~= true or panel.failed ~= nil or not panel:isVisible()
            or tostring(args.uid) ~= panel.uid or args.sessionId ~= panel.sessionId then return end
    panel:takeExtras(args)
end

function Talk2.guardedReply(module, command, args)
    local ok, err = pcall(Talk2.onReply, module, command, args)
    if not ok then
        local panel = Menu.instance
        if panel ~= nil and panel.isUI2 == true then panel.failed = tostring(err) end
    end
end

Talk2.previousReceive = ProjectALife.TalkClientReceive

function Talk2.receive(module, command, args)
    if Talk2.previousReceive ~= nil then Talk2.previousReceive(module, command, args) end
    Talk2.guardedReply(module, command, args)
end

ProjectALife.TalkClientReceive = Talk2.receive

ProjectALife.UI2Hud.register("talkEdges", 10, Talk2.paintEdges)
ProjectALife.UI2Hud.register("talkPlate", 12, Talk2.paintPlate)
ProjectALife.UI2Hud.register("talkCaption", 20, Talk2.paintCaption)

if type(Events) == "table" and Events.OnServerCommand ~= nil then Events.OnServerCommand.Add(Talk2.guardedReply) end

return Talk2
