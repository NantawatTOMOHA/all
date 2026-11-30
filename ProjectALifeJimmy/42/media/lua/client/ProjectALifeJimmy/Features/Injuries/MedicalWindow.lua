-- Medical Check on an NPC, laid out like the player health panel: right-click near an A-Life NPC
-- who isn't hostile to you > Medical Check: <name>. Vanilla's body diagram (ISBodyPartPanel) with
-- hurt parts coloured by their worst wound, a health bar, moodles (J.moodleProviders: injuries,
-- needs), and the wound list. Right-click a wound (or double-click) for Apply Bandage / Stitch /
-- Splint, done as a timed action with your own supplies (Treat.lua; the server checks and uses
-- them up). Click a body part to show only its wounds. Refreshes every second while open.
-- On A-Life 1.4 with its own wounds (Wounds14.lua, W.on) the window shows A-Life's injury list instead, asked from A-Life
-- every refresh (its npcWounds view), with our flags on it; Apply Bandage and Splint are A-Life's own treatment, Disinfect,
-- Stitch and Remove Bullet ours. On an MP client that runs the patient the body's own list is shown instead (W.ownList),
-- and the record's copy the server answers from is brought level with it (W.syncStored).

require "ISUI/ISCollapsableWindow"
require "ISUI/ISScrollingListBox"
require "ISUI/ISPanel"
require "ISUI/BodyParts/ISBodyPartPanel"
require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Injuries/Injuries"
require "ProjectALifeJimmy/Features/Injuries/Treat"
require "ProjectALifeJimmy/Features/Injuries/Wounds14"
require "ProjectALifeJimmy/Services/Menu"
require "ProjectALifeJimmy/Services/Chrome15"
require "ProjectALifeJimmy/Services/Style"
local J = ProjectALifeJimmy
local C15 = J.Chrome15
local UIFont = J.Chrome15.fonts   -- (A-Life 1.5: its text scale; the game's fonts on 1.4.6)
local Inj = J.Injuries
local T = Inj.treat
local W = J.Wounds14

local M = { window = nil, refreshMs = 1000, radius = 2 }
Inj.medical = M

-- Our six parts on vanilla's seventeen (ISBodyPartPanel's BodyPartType indices).
M.partIndices = { arm_l = { 0, 2, 4 }, arm_r = { 1, 3, 5 }, torso = { 6, 7, 10 }, head = { 8, 9 },
    leg_l = { 11, 13, 15 }, leg_r = { 12, 14, 16 } }
-- Text keys (translated when shown).
M.names = { head = "IGUI_ALJ_Medical_Part_Head", torso = "IGUI_ALJ_Medical_Part_Torso", arm_l = "IGUI_ALJ_Medical_Part_LeftArm",
    arm_r = "IGUI_ALJ_Medical_Part_RightArm", leg_l = "IGUI_ALJ_Medical_Part_LeftLeg", leg_r = "IGUI_ALJ_Medical_Part_RightLeg" }
M.woundNames = { scratch = "IGUI_ALJ_Medical_Wound_Scratch", laceration = "IGUI_ALJ_Medical_Wound_Laceration", deep = "IGUI_ALJ_Medical_Wound_Deep",
    bite = "IGUI_ALJ_Medical_Wound_Bite", bullet = "IGUI_ALJ_Medical_Wound_Bullet", bruise = "IGUI_ALJ_Medical_Wound_Bruise",
    fracture = "IGUI_ALJ_Medical_Wound_Fracture", burn = "IGUI_ALJ_Medical_Wound_Burn" }
M.actionNames = { removeBullet = "IGUI_ALJ_Medical_Action_RemoveBullet", disinfect = "IGUI_ALJ_Medical_Action_Disinfect",
    bandage = "IGUI_ALJ_Medical_Action_Bandage", stitch = "IGUI_ALJ_Medical_Action_Stitch", splint = "IGUI_ALJ_Medical_Action_Splint" }

-- Our key, translated; anything else (text from elsewhere) as it is.
local function tx(s)
    if type(s) == "string" and (string.sub(s, 1, 9) == "IGUI_ALJ_" or string.sub(s, 1, 16) == "ContextMenu_ALJ_") then return J.t(s) end
    return s
end
function M.partName(part) return M.names[part] and J.t(M.names[part]) or tostring(part) end

-- A-Life's own wounds running (W.on): the window reads its list; else ours.
function M.alifeList() return W ~= nil and W.on() end
-- Bleeding: A-Life's own answer for one of its wounds (W.view), ours for ours.
function M.bleeds(injury, hours)
    if injury.alife then return injury.bleeding == true end
    return Inj.bleeding(injury, hours)
end

-- Vanilla-worded wound line: "Left Leg: Bullet Wound, Bleeding".
function M.woundText(injury, hours)
    local bits = { M.woundNames[injury.kind] and J.t(M.woundNames[injury.kind]) or tostring(injury.kind) }
    if M.bleeds(injury, hours) then bits[#bits + 1] = J.t("IGUI_ALJ_Medical_State_Bleeding") end
    if injury.stitched then bits[#bits + 1] = J.t("IGUI_ALJ_Medical_State_Stitched") end
    if injury.bandaged then bits[#bits + 1] = J.t("IGUI_ALJ_Medical_State_Bandaged") end
    if injury.splinted then bits[#bits + 1] = J.t("IGUI_ALJ_Medical_State_Splinted") end
    if injury.lodged then bits[#bits + 1] = J.t("IGUI_ALJ_Medical_State_Lodged") end
    if injury.infected then bits[#bits + 1] = J.t("IGUI_ALJ_Medical_State_Infected") end
    if injury.disinfected then bits[#bits + 1] = J.t("IGUI_ALJ_Medical_State_Disinfected") end
    local healing = math.floor((tonumber(injury.progress) or 0) * 100)
    if healing > 0 then bits[#bits + 1] = J.t("IGUI_ALJ_Medical_State_Healing", string.format("%d%%", healing)) end
    return J.t("IGUI_ALJ_Medical_WoundLine", M.partName(injury.part), table.concat(bits, ", "))
end

-- 0 (fine) - 1 (worst) for colouring a part.
function M.partValue(body, part, hours)
    local worst = 0
    for _, i in ipairs(body and body.injuries or {}) do
        if i.part == part then
            local v = (tonumber(i.severity) or 0) / 100 * (1 - (tonumber(i.progress) or 0) * 0.7)
            if M.bleeds(i, hours) then v = math.max(v, 0.75) end
            if i.kind == "fracture" and not i.splinted then v = math.max(v, 0.8) end
            if i.lodged or i.infected then v = math.max(v, 0.7) end
            worst = math.max(worst, v)
        end
    end
    return worst
end

-- ---------------------------------------------------------------- window
local function write(el, text, x, y, c, font)
    el:drawText(tostring(text), x, y, c[1], c[2], c[3], 1, font or UIFont.Small)
end

-- The window's colours: its own on A-Life 1.4.6, the theme's roles on A-Life 1.5 (Style's palette, from its skins).
M.tones = { bleed = { 0.95, 0.35, 0.3 }, healing = { 0.6, 0.85, 0.6 }, wound = { 1, 0.8, 0.45 }, note = { 0.95, 0.45, 0.35 },
    checking = { 0.7, 0.7, 0.7 }, clear = { 0.6, 0.85, 0.6 }, label = { 0.9, 0.9, 0.9 }, moodle = { 0.85, 0.85, 0.85 } }
M.tones15 = { bleed = "bad", healing = "good", wound = "warn", note = "bad", checking = "muted", clear = "good", label = "name", moodle = "muted" }
function M.tone(name)
    local St = J.Style
    if C15.on() and St ~= nil then
        if St.theme ~= "a15" then St.refresh() end
        local c = St.colors[M.tones15[name]]
        if c ~= nil then return c end
    end
    return M.tones[name]
end

function M.build(player, patient)
    if M.window then pcall(function() M.window:removeFromUIManager() end) end
    if J.Style and C15.on() then J.Style.refresh() end
    local px = C15.px   -- (A-Life 1.5: sizes follow its text scale; the same numbers on 1.4.6)
    local w, h = px(560), px(400)
    local x = math.max(0, (getCore():getScreenWidth() - w) / 2)
    local y = math.max(0, (getCore():getScreenHeight() - h) / 2)
    local window = ISCollapsableWindow:new(x, y, w, h)
    window:initialise()
    window:setResizable(false)
    window:setTitle(J.t("IGUI_ALJ_Medical_Title", tostring(patient.name)))
    C15.window(window)   -- (A-Life 1.5: its plate, title and chips; the game's window on 1.4.6)
    local top = window:titleBarHeight() + 8
    local a15 = C15.on()

    local body = ISBodyPartPanel:new(player, 10, top, M, M.onPart)
    local _, female = J.call(patient.shell, "isFemale")
    body.bFemale = female == true
    body.baseTexture = getTexture(body.bFemale and "media/ui/BodyParts/female_base_white" or "media/ui/BodyParts/male_base_white")
    body.outlineTex = getTexture(body.bFemale and "media/ui/BodyParts/bps_female_outlines" or "media/ui/BodyParts/bps_male_outlines")
    body:initialise()
    body:setColorScheme({ { val = 0, color = Color.new(1, 1, 1, 1) }, { val = 0.4, color = Color.new(1, 0.75, 0.3, 1) },
        { val = 1, color = Color.new(0.85, 0.1, 0.1, 1) } })
    window:addChild(body)

    local listX = px(150)
    local headH = a15 and math.max(px(88), C15.fontH(UIFont.Medium) + C15.fontH(UIFont.Small) + 44) or 88
    local list = ISScrollingListBox:new(listX, top + headH + 8, w - listX - 10, h - top - headH - 18)
    list:initialise()
    list:instantiate()
    list.itemheight = a15 and math.max(24, C15.fontH(UIFont.Small) + 10) or 24
    list.font = UIFont.Small
    list.drawBorder = true
    if a15 then J.Style.panel(list) end   -- (A-Life 1.5: the list in its well)
    list.doDrawItem = function(self, y0, item, alt)
        if self.selected == item.index and C15.rowSoft(self, 0, y0, self:getWidth(), self.itemheight - 1, 2) then
        elseif self.selected == item.index then self:drawRect(0, y0, self:getWidth(), self.itemheight - 1, 0.25, 0.45, 0.68, 1) end
        local c = item.item and item.item.color or { 0.7, 0.7, 0.7 }
        local ty = a15 and y0 + math.floor((self.itemheight - C15.fontH(UIFont.Small)) / 2) or y0 + 4
        self:drawText(item.text, 8, ty, c[1], c[2], c[3], 1, UIFont.Small)
        return y0 + self.itemheight
    end
    list.onRightMouseUp = function(self, mx, my)
        local row = self:rowAt(mx, my)
        if row and row > 0 then self.selected = row M.woundMenu(self.items[row] and self.items[row].item) end
        return true
    end
    list:setOnMouseDoubleClick(M, function(_, item) M.firstTreatment(item) end)
    window:addChild(list)

    local header = ISPanel:new(listX, top, w - listX - 10, headH)
    header:initialise()
    header.background = false
    header.prerender = function(self) pcall(M.drawHeader, self) end
    window:addChild(header)

    window:addToUIManager()
    M.window, M.body, M.list, M.player, M.patient, M.filter, M.nextMs = window, body, list, player, patient, nil, 0
    M.reply = nil
    M.refresh()
    return window
end

function M.onPart(_, bp)
    M.filter = nil
    if bp ~= nil and bp.bodyPartType ~= nil then
        local index = BodyPartType.ToIndex(bp.bodyPartType)
        for part, list in pairs(M.partIndices) do
            for _, i in ipairs(list) do if i == index then M.filter = part end end
        end
    end
    M.refresh()
end

-- Health bar, moodles.
function M.drawHeader(el)
    local p = M.patient
    if p == nil then return end
    local _, health = J.call(p.shell, "getHealth")
    local sim = ProjectALife and ProjectALife.ShellSimulation
    local maximum = sim and type(sim.maximumFor) == "function" and tonumber(sim.maximumFor(p.shell)) or 50
    local frac = math.max(0, math.min(1, (tonumber(health) or 0) / math.max(0.1, maximum)))
    write(el, J.t("IGUI_ALJ_Medical_Health"), 0, 0, M.tone("label"), UIFont.Medium)
    local a15 = C15.on()
    local mh = C15.fontH(UIFont.Medium)
    local labelW = a15 and getTextManager():MeasureStringX(UIFont.Medium, J.t("IGUI_ALJ_Medical_Health")) + 12 or 70
    local bx = math.max(70, labelW)
    local bw = el:getWidth() - bx - 10
    local St = J.Style
    if a15 and St ~= nil then   -- A-Life 1.5: its bar in the theme's good / warn / bad
        local tone = frac > 0.5 and St.colors.good or frac > 0.25 and St.colors.warn or St.colors.bad
        C15.bar(el, bx, math.floor((mh - 12) / 2), bw, 12, frac, tone)
    else
        el:drawRect(70, 6, bw, 12, 0.6, 0.15, 0.15, 0.15)
        local r, g = frac < 0.5 and 0.9 or (1 - frac) * 1.8, frac > 0.5 and 0.8 or frac * 1.6
        el:drawRect(70, 6, math.floor(bw * frac), 12, 0.9, r, g, 0.15)
        el:drawRectBorder(70, 6, bw, 12, 0.6, 0.5, 0.5, 0.5)
    end
    local x = 0
    local iconY, nameY = 30, 64
    if a15 then iconY = mh + 8; nameY = iconY + 34 end
    for _, m in ipairs(M.moodles or {}) do
        local tex = getTexture("media/ui/Moodles/32/" .. m.icon .. ".png")
        local bg = getTexture("media/ui/Moodles/32/_Moodles_BGsolid.png")
        local c = m.bad and { 0.75, 0.2, 0.2 } or { 0.3, 0.6, 0.3 }
        if bg then el:drawTexture(bg, x, iconY, 1, c[1], c[2], c[3]) end
        if tex then el:drawTexture(tex, x, iconY, 1, 1, 1, 1) end
        write(el, m.name, x, nameY, M.tone("moodle"))
        x = x + math.max(40, getTextManager():MeasureStringX(UIFont.Small, m.name) + 8)
    end
end

-- Moodles from every provider: { icon, name, bad }.
function M.moodlesFor(record, shell)
    local out = {}
    for _, provider in ipairs(J.moodleProviders or {}) do
        local ok, list = pcall(provider, record, shell)
        if ok and type(list) == "table" then for _, m in ipairs(list) do out[#out + 1] = m end end
    end
    return out
end

-- Lines from every health-note provider (J.healthNotes: what costs them health with no wound, e.g. Needs' starving):
-- { key, color }, shown above the wounds.
function M.notesFor(record)
    local out = {}
    for _, provider in ipairs(J.healthNotes or {}) do
        local ok, list = pcall(provider, record)
        if ok and type(list) == "table" then for _, n in ipairs(list) do if type(n) == "table" and n.key then out[#out + 1] = n end end end
    end
    return out
end

function M.refresh()
    local p = M.patient
    if p == nil or M.list == nil then return end
    local actors = ProjectALife and ProjectALife.ActorRegistry
    local record = actors and actors.read(p.uid) or p.record
    p.record = record
    if M.alifeList() then
        pcall(W.ask, M.player, { uid = p.uid, view = true })   -- (its reply comes to M.take, which draws it)
        local _, data = W.ownList(p.uid, p.shell)
        if data ~= nil then pcall(W.syncStored, p.uid, data) end
        return M.draw(record, M.alifeBody(record))
    end
    M.draw(record, Inj.body(record and record.memory), J.worldHours())
end

-- A-Life's list for the patient as the window's wounds (our flags read now) and its hour: the body's own where this
-- machine runs them (W.ownList: the server's copy can be behind it), else A-Life's last reply; nil before its first reply.
function M.alifeBody(record)
    local p = M.patient
    local own = p and W.ownList(p.uid, p.shell) or nil
    if own ~= nil then
        local hours = J.worldHours()
        return W.view(own, hours, record and record.memory), hours
    end
    local reply = M.reply
    if reply == nil then return nil, J.worldHours() end
    local hours = tonumber(reply.hours) or J.worldHours()
    return W.view(reply.injuries, hours, record and record.memory), hours
end

function M.draw(record, body, hours)
    local p = M.patient
    for part, list in pairs(M.partIndices) do
        local v = M.partValue(body, part, hours)
        for _, i in ipairs(list) do pcall(function() M.body:setValue(BodyPartType.FromIndex(i), v) end) end
    end
    local keep = M.list.selected
    M.list:clear()
    local inventory = M.player and M.player:getInventory()
    local notes = M.filter == nil and M.notesFor(record) or {}
    for _, note in ipairs(notes) do M.list:addItem(J.t(note.key), { color = note.color or M.tone("note") }) end
    for _, injury in ipairs(body and body.injuries or {}) do
        if M.filter == nil or injury.part == M.filter then
            local color = M.bleeds(injury, hours) and M.tone("bleed") or (injury.progress or 0) > 0.5 and M.tone("healing") or M.tone("wound")
            M.list:addItem(M.woundText(injury, hours), { injury = injury, color = color, inventory = inventory })
        end
    end
    if #M.list.items == #notes then
        if body == nil and M.alifeList() then
            M.list:addItem(J.t("IGUI_ALJ_Medical_Checking"), { color = M.tone("checking") })
        else
            M.list:addItem(M.filter and J.t("IGUI_ALJ_Medical_PartNoWounds", M.partName(M.filter)) or J.t("IGUI_ALJ_Medical_NoWounds"), { color = M.tone("clear") })
        end
    end
    M.list.selected = math.min(math.max(1, keep or 1), #M.list.items)
    M.moodles = M.moodlesFor(record, p and p.shell)
end

-- A-Life's reply to one of our questions (W.claim): a view for the open window is kept and drawn; a treatment's
-- answer is said over the player's head, window open or not.
M.alifeRefusals = { too_far = "IGUI_ALJ_Treat_Refuse_TooFar", hostile = "IGUI_ALJ_Treat_Refuse_Hostile",
    not_needed = "IGUI_ALJ_Treat_Refuse_NotNeeded", no_kit = "IGUI_ALJ_Treat_Refuse_NoKit", no_splint = "IGUI_ALJ_Treat_Refuse_NoKit",
    unavailable = "IGUI_ALJ_Treat_Refuse_NoNpc" }
function M.take(payload)
    if type(payload) ~= "table" then return false end
    if payload.view ~= true then
        local player = M.treater or M.player
        M.treater = nil
        local text
        if payload.reason ~= nil then text = J.t(M.alifeRefusals[payload.reason] or "IGUI_ALJ_Treat_Refuse_NoNpc")
        elseif payload.treated == true then text = J.t("IGUI_ALJ_Medical_AlifeDone", Inj.treatLabel(M.treating or "bandage")) end
        M.treating = nil
        if text ~= nil and player ~= nil then J.call(player, "setHaloNote", text, 200, 220, 120, 300) end
    end
    if M.patient == nil or payload.uid ~= M.patient.uid or payload.reason ~= nil or type(payload.injuries) ~= "table" then return false end
    M.reply = { injuries = payload.injuries, hours = tonumber(payload.hours) }
    if M.window ~= nil and M.list ~= nil then
        local record = M.patient.record
        pcall(function() M.draw(record, M.alifeBody(record)) end)
    end
    return true
end
if W ~= nil then W.client.take = M.take end

-- The treatments a wound needs: { id, label, missing }.
function M.optionsFor(item)
    local out = {}
    local injury = item and item.injury
    if injury == nil then return out end
    if injury.alife then return M.optionsFor14(injury) end
    for _, id in ipairs(Inj.treatmentOrder) do
        local t = Inj.treatments[id]
        if t.needs(injury) then
            out[#out + 1] = { id = id, label = M.actionNames[id] and tx(M.actionNames[id]) or Inj.treatLabel(id),
                missing = Inj.kitIn(M.player:getInventory(), id) == nil and Inj.treatMissing(id) or nil }
        end
    end
    return out
end

-- On A-Life 1.4: the same treatments for one of its wounds (W.treatments); greyed with why where A-Life has nothing
-- that matches (blocked).
function M.optionsFor14(injury)
    local out = {}
    for _, id in ipairs(Inj.treatmentOrder) do
        local t = W.treatments[id]
        if t ~= nil and t.needs(injury) then
            local blocked = t.blocked and t.blocked(injury) or nil
            out[#out + 1] = { id = id, label = M.actionNames[id] and tx(M.actionNames[id]) or Inj.treatLabel(id), blocked = blocked,
                missing = blocked == nil and W.kitIn(M.player:getInventory(), id) == nil and W.treatMissing(id) or nil }
        end
    end
    return out
end

function M.treat(id, injury)
    if M.player == nil or M.patient == nil then return end
    if injury.alife then
        local t = W.treatments[id]
        return T.start(M.player, M.patient, { injuryId = injury.id, treatment = id, route = t and t.route or nil })
    end
    T.start(M.player, M.patient, { injuryId = injury.id, treatment = id })
end

function M.firstTreatment(item)
    for _, o in ipairs(M.optionsFor(item)) do
        if not o.missing and not o.blocked then return M.treat(o.id, item.injury) end
    end
end

function M.woundMenu(item)
    local options = M.optionsFor(item)
    if #options == 0 then return end
    local menu = ISContextMenu.get(M.player:getPlayerNum(), getMouseX(), getMouseY())
    for _, o in ipairs(options) do
        local line = menu:addOption(o.label, o.id, function(id) M.treat(id, item.injury) end)
        if o.blocked then
            line.notAvailable = true
            local tip = ISToolTip:new()
            tip:initialise()
            tip.description = J.t(o.blocked)
            line.toolTip = tip
        elseif o.missing then
            line.notAvailable = true
            local tip = ISToolTip:new()
            tip:initialise()
            tip.description = J.t("IGUI_ALJ_Medical_Needs", tx(o.missing))
            line.toolTip = tip
        end
    end
end

function M.open(player, patient) return M.build(player, patient) end

-- A-Life 1.5's text scale changed: the window is built again at the new sizes, for the same patient, where it was (kept
-- on the screen), with the body part picked, the wound picked and the list's scroll as they were.
function M.onTextScale()
    local window = M.window
    if window == nil or M.patient == nil then return false end
    local _, visible = J.call(window, "isVisible")
    if visible ~= true then return false end
    local _, scroll = J.call(M.list, "getYScroll")
    local keep = { x = tonumber(window.x) or 0, y = tonumber(window.y) or 0, filter = M.filter,
        selected = M.list and M.list.selected or 1, scroll = tonumber(scroll) }
    M.build(M.player, M.patient)
    local win = M.window
    local sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight()
    J.call(win, "setX", math.max(0, math.min(keep.x, sw - (tonumber(win.width) or 0))))
    J.call(win, "setY", math.max(0, math.min(keep.y, sh - (tonumber(win.height) or 0))))
    M.filter = keep.filter
    if M.list ~= nil then M.list.selected = keep.selected end
    M.refresh()
    if keep.scroll ~= nil then J.call(M.list, "setYScroll", keep.scroll) end
    return true
end
C15.onScale("medical", function() return M.onTextScale() end)

-- Live refresh; closes if the patient dies or you walk away.
if Events ~= nil and Events.OnTick then
    Events.OnTick.Add(function()
        if M.window == nil or not M.window:isVisible() then return end
        local now = J.nowMs()
        if now < (M.nextMs or 0) then return end
        M.nextMs = now + M.refreshMs
        local _, dead = J.call(M.patient and M.patient.shell, "isDead")
        if dead == true then M.window:setVisible(false) return end
        pcall(M.refresh)
    end)
end

-- ---------------------------------------------------------------- right-click: Medical Check
-- NPCs near a square: { uid, name, shell, record } (hurt or not).
function M.npcsNear(square, player)
    local found = {}
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if actors == nil then return found end
    for _, near in ipairs(J.Menu.shellsNear(square, M.radius, player)) do
        local record = actors.read(near.uid)
        if record then
            found[#found + 1] = { uid = near.uid, name = J.nameOf(record, J.t("IGUI_ALJ_Common_Someone")), shell = near.shell, record = record }
        end
    end
    return found
end

function M.fill(playerNum, context, worldObjects)
    if not Inj.core() and not M.alifeList() then return end
    local player = getSpecificPlayer(playerNum)
    local object = type(worldObjects) == "table" and worldObjects[1] or nil
    local _, square = J.call(object, "getSquare")
    if player == nil or square == nil then return end
    for _, patient in ipairs(M.npcsNear(square, player)) do
        if T.allowed(patient.record, player) then
            patient.name = J.shownName(patient.record, player, patient.name)   -- (A-Life 1.4 mystery mode: "Stranger")
            J.Menu.tie(J.Menu.addPersonOption(context, J.t("ContextMenu_ALJ_Medical_Check", patient.name), player, function(p) M.open(p, patient) end), patient.shell)
        end
    end
end

if Events ~= nil and Events.OnFillWorldObjectContextMenu then
    Events.OnFillWorldObjectContextMenu.Add(function(playerNum, context, worldObjects, test)
        if test then return end
        pcall(M.fill, playerNum, context, worldObjects)
    end)
end

-- Injuries' own moodles.
J.moodleProviders = J.moodleProviders or {}
table.insert(J.moodleProviders, function(record)
    local alife = M.alifeList() and M.patient ~= nil and record ~= nil and record.uid == M.patient.uid
    local body, hours
    if alife then body, hours = M.alifeBody(record)
    else body, hours = Inj.body(record and record.memory), J.worldHours() end
    if body == nil or #body.injuries == 0 then return {} end
    local out, bleeding = {}, false
    for _, i in ipairs(body.injuries) do if M.bleeds(i, hours) then bleeding = true end end
    if bleeding then out[#out + 1] = { icon = "Status_Bleeding", name = J.t("IGUI_ALJ_Medical_Moodle_Bleeding"), bad = true } end
    local pain = Inj.pain(body)
    if pain >= 10 then out[#out + 1] = { icon = "Mood_Pained", name = pain >= 50 and J.t("IGUI_ALJ_Medical_Moodle_Agony") or J.t("IGUI_ALJ_Medical_Moodle_Pained"), bad = true } end
    local limp
    if alife then limp = W.limps(body, hours) else limp = Inj.effects(body, hours) end
    if limp then out[#out + 1] = { icon = "Status_MovementRestricted", name = J.t("IGUI_ALJ_Medical_Moodle_Limping"), bad = true } end
    out[#out + 1] = { icon = pain >= 40 and "Status_InjuredMajor" or "Status_InjuredMinor", name = J.t("IGUI_ALJ_Medical_Moodle_Injured"), bad = true }
    return out
end)

return M
