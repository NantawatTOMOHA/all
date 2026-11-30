require "ISUI/ISCollapsableWindow"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Talk/ALifeTalkUi"
require "ProjectALife/Missions/ALifeMissionDefs"
require "ProjectALife/Missions/ALifeMissionRules"
require "ProjectALife/Missions/ALifeMissionRows"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Chrome"
require "ProjectALife/UI2/ALifeUI2Keys"
require "ProjectALife/UI2/ALifeUI2Hud"
require "ProjectALife/UI2/ALifeUI2Prefs"
require "ProjectALife/UI2/ALifeUI2RepBar"

ProjectALife = ProjectALife or {}

local M = { state = nil, seenSeq = nil, toasts = {}, anim = {}, journal = nil, requestedAt = -1 }
ProjectALife.UI2Missions = M

function M.clean(str)
    str = tostring(str or "")
    if not string.find(str, "{", 1, true) then return str end
    str = string.gsub(str, "%s*{%w*}", "")
    str = string.gsub(str, "{%w*}%s*", "")
    str = string.gsub(str, "[{}]", "")
    str = string.gsub(str, "^%s+", "")
    str = string.gsub(str, "%s+$", "")
    return str
end

function M.text(s, vars) return M.clean(ProjectALife.Text.ui(s, vars)) end
function M.clock(ms)
    local seconds = math.max(0, math.ceil(ms / 1000))
    return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end
function M.kit() return ProjectALife.UI2Kit end
function M.theme() return ProjectALife.UI2Theme end
function M.now() return type(getTimestampMs) == "function" and getTimestampMs() or 0 end

M.kindTitles = { new = "NEW TASK", updated = "TASK UPDATED", alert = "AMBUSH", complete = "TASK COMPLETE", failed = "TASK FAILED" }
M.stateWords = { active = "Active", done = "Complete", lost = "Report back", failed = "Failed", abandoned = "Abandoned" }

function M.request()
    local player = getSpecificPlayer(0)
    if player == nil then return end
    M.requestedAt = M.now()
    if type(isClient) == "function" and isClient() then
        sendClientCommand(player, "ProjectALife", "ui2MissionSync", {})
    elseif ProjectALife.UI2MissionServerCommand ~= nil then
        ProjectALife.UI2MissionServerCommand("ProjectALife", "ui2MissionSync", player, {})
    end
end

function M.pickOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("journalui_task") == true
end

function M.track(id)
    local player = getSpecificPlayer(0)
    if player == nil then return end
    if M.pickOn() then M.pick = id end
    if type(isClient) == "function" and isClient() then
        sendClientCommand(player, "ProjectALife", "ui2MissionTrack", { id = id })
    elseif ProjectALife.UI2MissionServerCommand ~= nil then
        ProjectALife.UI2MissionServerCommand("ProjectALife", "ui2MissionTrack", player, { id = id })
    end
end

function M.receive(module, command, args)
    if module ~= "ProjectALife" or command ~= "ui2MissionState" or type(args) ~= "table" then return end
    M.state = args
    M.receivedAt = M.now()
    if M.pick ~= nil and args.tracked ~= M.serverTracked then M.pick = nil end
    M.serverTracked = args.tracked
    local top = 0
    for _, event in ipairs(args.events or {}) do top = math.max(top, tonumber(event.seq) or 0) end
    if M.seenSeq == nil then
        M.seenSeq = top
    else
        for _, event in ipairs(args.events or {}) do
            if (tonumber(event.seq) or 0) > M.seenSeq and (ProjectALife.UiSwitch == nil or ProjectALife.UiSwitch.on("uiToasts")) then
                local urgent = event.kind == "alert" or event.kind == "failed"
                if M.toast(event) then
                elseif urgent and #M.toasts > 0 then table.insert(M.toasts, M.toasts[1].at ~= nil and 2 or 1, { event = event })
                else M.toasts[#M.toasts + 1] = { event = event, at = nil } end
            end
        end
        M.seenSeq = math.max(M.seenSeq, top)
    end
    local talk = ProjectALife.UI2Talk
    local panel = talk ~= nil and talk.active or nil
    if panel ~= nil and panel:isVisible() then
        M.recap(panel)
        panel:refreshChoices()
    end
    if M.journal ~= nil and M.journal:isVisible() then M.journal.dirty = true end
end

function M.toast(event)
    local sink = ProjectALife.UI2Notify
    if sink == nil or sink.ready() ~= true then return false end
    local kind = event.kind
    local title = M.text(tostring(event.title or ""))
    local tone, icon, cat, prio = "warn", "task", "task", 2
    if kind == "complete" then tone, icon = "good", "check"
    elseif kind == "failed" then tone, icon = "bad", "alert"
    elseif kind == "alert" then tone, icon, cat, prio = "bad", "alert", "danger", 3 end
    sink.push({ cat = cat, title = title, text = M.text(tostring(event.text or "")), label = M.text(M.kindTitles[kind] or "TASK"),
        tone = tone, icon = icon, prio = prio, key = "task:" .. tostring(kind) .. ":" .. title })
    return true
end

function M.recap(panel)
    if panel.ui2Recap ~= true then return end
    panel.ui2Recap = false
    local Defs = ProjectALife.MissionDefs
    local record = ProjectALife.TalkMenu.recordFor(panel.uid)
    if record == nil then return end
    local state = M.state or {}
    for sceneId, scene in pairs(Defs.scenes) do
        local recaps = Defs.recap[sceneId]
        if recaps ~= nil and M.ownsScene(record, sceneId, scene) then
            local key = recaps[(state.scenes or {})[sceneId] or scene.start]
            local pool = key ~= nil and Defs.lines[key] or nil
            if pool ~= nil and pool[1] ~= nil then panel:append(pool[1], panel.npcName) end
            return
        end
    end
end

function M.ownsScene(record, sceneId, scene)
    if record.factionId ~= scene.faction then return false end
    if scene.profile ~= nil and record.profileId ~= scene.profile then return false end
    local giver = ((M.state or {}).givers or {})[sceneId]
    return giver == nil or giver == record.uid
end

ProjectALife.UI2MissionsReceive = function(module, command, args)
    local ok, err = pcall(M.receive, module, command, args)
    if not ok then print("[ALIFE-UI2] mission state failed: " .. string.sub(tostring(err), 1, 160)) end
end

function M.mission(id)
    local state = M.state
    if state == nil or type(state.missions) ~= "table" then return nil end
    return state.missions[id]
end

function M.tracked()
    local state = M.state
    if state == nil or type(state.missions) ~= "table" then return nil end
    local pick = M.pick
    if pick ~= nil and M.pickOn() then
        if pick == "none" then return nil end
        local chosen = state.missions[pick]
        if chosen ~= nil and (chosen.state == "active" or chosen.state == "lost") then return chosen end
        M.pick = nil
    end
    if state.tracked == "none" then return nil end
    local tracked = state.tracked ~= nil and state.missions[state.tracked] or nil
    if tracked ~= nil and (tracked.state == "active" or tracked.state == "lost") then return tracked end
    for _, mission in pairs(state.missions) do
        if mission.state == "active" or mission.state == "lost" then return mission end
    end
    return nil
end

function M.rowVisible(row, view)
    local Defs = ProjectALife.MissionDefs
    local record = type(view) == "table" and view.record or nil
    local scene = Defs.scenes[row.scene]
    if record == nil or scene == nil or not M.ownsScene(record, row.scene, scene) then return false end
    local state = M.state or {}
    local node = (state.scenes or {})[row.scene] or scene.start
    if row.nodes[node] ~= true then return false end
    local mission = M.mission("left_behind")
    if row.scene == "wade" and (mission == nil or mission.state ~= "active" or mission.stage ~= 4) then return false end
    if row.needBag and (mission == nil or mission.hasBag ~= true) then return false end
    if row.noBag and mission ~= nil and mission.hasBag == true then return false end
    return true
end

function M.chipsFor(win, choice)
    if choice.ui2 == nil or choice.ui2.bluff ~= true then return nil end
    local Rules = ProjectALife.MissionRules
    local mission = M.mission("left_behind")
    local read = Rules.readPlayer(getSpecificPlayer(win.playerNum or 0))
    local chance = Rules.bluffChance(read, mission ~= nil and mission.raidersLeft or 4)
    return { { label = M.text("Bluff") .. " " .. tostring(chance) .. "%", kind = "risky" } }
end

function M.onTalkOpen(panel)
    local record = ProjectALife.TalkMenu.recordFor(panel.uid)
    if record == nil then return end
    local contacts = ProjectALife.UI2Contacts
    if contacts ~= nil and contacts.on() then pcall(contacts.note, panel, record) end
    for _, scene in pairs(ProjectALife.MissionDefs.scenes) do
        if scene.faction == record.factionId then
            panel.ui2Recap = true
            M.request()
            return
        end
    end
end

function M.screenAngle(dx, dy)
    return (math.atan2 or math.atan)((dx + dy) * 0.5, dx - dy)
end

function M.activeMissions()
    local list = {}
    local state = M.state
    if state == nil or type(state.missions) ~= "table" then return list end
    for _, mission in pairs(state.missions) do
        if mission.state == "active" or mission.state == "lost" then list[#list + 1] = mission end
    end
    table.sort(list, function(a, b) return tostring(a.id) < tostring(b.id) end)
    return list
end

function M.trackerText(mission)
    local stages = mission.stages or {}
    local current, at = nil, 0
    for index, stage in ipairs(stages) do if stage.current then current, at = stage, index end end
    local lost = mission.state == "lost"
    local detail = current and current.detail or ""
    if mission.left ~= nil and current ~= nil and current.text == "Clear the warehouse" then
        detail = M.text("{n} left inside", { n = mission.left })
    elseif mission.raidersLeft ~= nil and current ~= nil and current.text == "Get out alive" then
        detail = M.text("Six Mile Boys around you: {n}", { n = mission.raidersLeft })
    end
    local timer = nil
    if mission.remainingMs ~= nil and mission.limitMs ~= nil and not lost then
        timer = math.max(0, mission.remainingMs - (M.now() - (M.receivedAt or M.now())))
    end
    if current ~= nil and current.optional == true then
        detail = ProjectALife.Text.ui("[Optional]") .. (detail ~= "" and (" " .. detail) or "")
    end
    return {
        lost = lost, stages = stages, optional = current ~= nil and current.optional == true, timer = timer, limit = mission.limitMs,
        objective = lost and M.text("Tell Dell what happened") or (current and M.text(current.text) or ""),
        detail = M.text(detail),
        word = lost and M.text("Report") or (tostring(math.max(1, at)) .. "/" .. tostring(#stages)),
    }
end

function M.capLines(font, text, width, limit)
    local Kit = M.kit()
    local lines = Kit.wrap(font, text, width)
    local kept = {}
    for index = 1, math.min(limit, #lines) do kept[index] = lines[index] end
    if #lines > limit then kept[limit] = table.concat(lines, " ", limit) end
    for index, line in ipairs(kept) do kept[index] = Kit.fit(font, line, width) end
    return kept
end

M.trackerExtras = 3

function M.trackerLayout(main, others, sw, sh)
    local Kit = M.kit()
    local px = ProjectALife.TalkUi.px
    local u, med = Kit.fontH(UIFont.Small), Kit.fontH(UIFont.Medium)
    local w = math.min(math.max(px(300), px(math.floor(sw * 0.2))), sw - 40)
    local info = M.trackerText(main)
    local side = w - px(110)
    local L = { w = w, info = info, u = u, med = med, radius = px(22), side = side, extras = {}, more = 0 }
    L.x = math.max(10, sw - w - math.max(80, math.floor(sw * 0.055)))
    L.title = M.capLines(UIFont.Medium, M.text(main.title), w - 28, 2)
    L.objective = M.capLines(UIFont.Medium, info.objective, side, 2)
    L.detail = M.capLines(UIFont.Small, info.detail, side, 2)
    L.titleY = 12 + u + 4
    L.objectiveY = L.titleY + #L.title * (med + 2) + 8
    L.detailY = L.objectiveY + #L.objective * (med + 2) + 2
    L.pipsY = L.detailY + math.max(1, #L.detail) * (u + 2) + 12
    local radarBottom = L.objectiveY + math.floor(med / 2) + 6 + L.radius + 4 + u + 6
    L.pipsY = math.max(L.pipsY, radarBottom)
    L.h = L.pipsY + 12
    L.rowH = u + 6
    L.y = math.max(70, math.floor(sh * 0.12))
    local room = sh - L.y - L.h - 20
    local shown = math.min(#others, M.trackerExtras)
    local function need(n) return 6 + n * L.rowH + (#others > n and L.rowH or 0) end
    while shown > 0 and need(shown) > room do shown = shown - 1 end
    if #others > 0 and need(shown) > room then shown = 0; L.noExtras = true end
    if not L.noExtras then
        for index = 1, shown do L.extras[index] = others[index] end
        L.more = #others - shown
    end
    L.extraRows = L.noExtras and 0 or (shown + (L.more > 0 and 1 or 0))
    L.extraY = L.h
    L.H = L.h + (L.extraRows > 0 and (6 + L.extraRows * L.rowH) or 0)
    if L.y + L.H > sh - 20 then L.y = math.max(20, sh - L.H - 20) end
    return L
end

function M.paintTracker(layer, sw, sh, dt, now)
    if ProjectALife.UI2Prefs.get("tracker") == "off" then return end
    local mission = M.tracked()
    local Kit, T = M.kit(), M.theme()
    local K = T.skin("missions")
    local show = Kit.anim(M.anim, "tracker", mission ~= nil and 1 or 0, 0.85, 0)
    if show < 0.02 or mission == nil then return end
    local player = getSpecificPlayer(0)
    if player == nil then return end
    local others = {}
    for _, other in ipairs(M.activeMissions()) do
        if other.id ~= mission.id then others[#others + 1] = other end
    end
    local L = M.trackerLayout(mission, others, sw, sh)
    M.layout = L
    local info = L.info
    local x, y, w, u, med = L.x + math.floor((1 - show) * 40), L.y, L.w, L.u, L.med
    local a = show * ProjectALife.TalkUi.opacity()
    local sink = ProjectALife.UI2Notify
    if sink ~= nil and type(sink.backdrop) == "function" then
        sink.backdrop(layer, x, y, w, L.H, a, 0.62, true)
    else
        Kit.cutFill(layer, x, y, w, L.H, 6, K.ink, 0.74 * a)
        Kit.cutFrame(layer, x, y, w, L.H, 6, info.lost and K.amber or K.line, 0.95 * a)
    end
    local cx = x + 14
    Kit.shadow(layer, M.text("TASK"), cx, y + 12, info.lost and K.amber or K.dim, a, UIFont.Small)
    if ProjectALife.TaskGlyph ~= nil then
        ProjectALife.TaskGlyph.paint(layer, mission.glyph, cx + Kit.measure(UIFont.Small, M.text("TASK")) + 8, y + 10, u + 4, K.optImportant or K.gold, a)
    end
    local right = x + w - 14
    Kit.textRight(layer, info.word, right, y + 12, info.lost and K.amber or K.dim, a)
    if info.timer ~= nil then
        local late = info.timer < (info.limit or 1) * 0.25
        local tc = late and K.red or K.text
        right = right - Kit.measure(UIFont.Small, info.word) - 14
        Kit.textRight(layer, M.clock(info.timer), right, y + 12, tc, a)
        Kit.rect(layer, x + 14, y + L.h - 6, w - 28, 3, K.black, 0.6 * a)
        Kit.rect(layer, x + 14, y + L.h - 6, math.floor((w - 28) * math.max(0, math.min(1, info.timer / math.max(1, info.limit or 1)))), 3, tc, a)
    end
    for index, line in ipairs(L.title) do
        local ty = y + L.titleY + (index - 1) * (med + 2)
        if sink ~= nil and type(sink.tracked) == "function" then sink.tracked(layer, ProjectALife.UI2Theme.caseText(line), cx, ty, K.optName or K.red, a, UIFont.Medium, 1, w - 28)
        else Kit.shadow(layer, line, cx, ty, K.text, a, UIFont.Medium) end
    end
    local pulse = 0.6 + 0.4 * Kit.pulse(1400)
    local mark = y + L.objectiveY + math.floor(med / 2) - 5
    local text = K.optCream or K.gold
    local mark_c = K.optImportant or K.gold
    Kit.rect(layer, cx, mark, 10, 10, mark_c, (0.75 + 0.25 * pulse) * a)
    Kit.rect(layer, cx + 4, mark + 2, 2, 4, K.ink, a)
    Kit.rect(layer, cx + 4, mark + 7, 2, 1, K.ink, a)
    for index, line in ipairs(L.objective) do
        Kit.shadow(layer, line, cx + 18, y + L.objectiveY + (index - 1) * (med + 2), text, a, UIFont.Medium)
    end
    M.paintRadar(layer, x + w - ProjectALife.TalkUi.px(46), y + L.objectiveY + math.floor(med / 2) + 6, L.radius, player, mission, a, now)
    for index, line in ipairs(L.detail) do
        Kit.text(layer, line, cx + 18, y + L.detailY + (index - 1) * (u + 2), (index == 1 and info.optional) and text or K.dim, a)
    end
    local stages = info.stages
    local pipW = math.max(14, math.floor((w - 28 - ProjectALife.TalkUi.px(90)) / math.max(1, #stages)) - 4)
    for index, stage in ipairs(stages) do
        local px = cx + (index - 1) * (pipW + 4)
        if stage.done then Kit.rect(layer, px, y + L.pipsY + 4, pipW, 4, (K.optImportant or K.gold), 0.9 * a)
        elseif stage.current then
            Kit.rect(layer, px, y + L.pipsY + 4, pipW, 4, (K.optImportant or K.gold), 0.35 * a)
            Kit.rect(layer, px, y + L.pipsY + 4, math.floor(pipW * (0.3 + 0.7 * Kit.pulse(1400))), 4, (K.optImportant or K.gold), 0.8 * a)
        else Kit.rect(layer, px, y + L.pipsY + 4, pipW, 4, K.faint, 0.5 * a) end
    end
    if L.extraRows > 0 then
        local ry = y + L.extraY + 6
        Kit.rect(layer, cx, ry - 3, w - 28, 1, K.hair, 0.6 * a)
        for _, other in ipairs(L.extras) do
            local text = M.trackerText(other)
            local wordW = Kit.measure(UIFont.Small, text.word)
            local rowC = text.lost and K.amber or (K.optName or K.red)
            Kit.frame(layer, cx, ry + math.floor(u / 2) - 3, 8, 8, rowC, 0.9 * a)
            Kit.text(layer, Kit.fit(UIFont.Small, M.text(other.title), w - 28 - wordW - 28), cx + 18, ry + 2, rowC, a)
            Kit.textRight(layer, text.word, x + w - 14, ry + 2, text.lost and K.amber or K.dim, a)
            ry = ry + L.rowH
        end
        if L.more > 0 then
            Kit.text(layer, Kit.fit(UIFont.Small, M.text("+{n}", { n = L.more }), w - 40), cx + 12, ry + 2, K.dim, a)
        end
    end
end

function M.paintRadar(layer, cx, cy, r, player, mission, a, now)
    local Kit, T = M.kit(), M.theme()
    local K = T.skin("missions")
    if mission.target == nil then return end
    local dx, dy = mission.target.x - player:getX(), mission.target.y - player:getY()
    local d = math.sqrt(dx * dx + dy * dy)
    for index = 0, 15 do
        local t = index / 16 * math.pi * 2
        Kit.rect(layer, math.floor(cx + math.cos(t) * r) - 1, math.floor(cy + math.sin(t) * r) - 1, 2, 2, K.hair, 0.45 * a)
    end
    local angle = Kit.anim(M.anim, "radarAngle", M.screenAngle(dx, dy), 0.8)
    if d > 6 then
        local px, py = cx + math.cos(angle) * r, cy + math.sin(angle) * r
        Kit.rect(layer, math.floor(px) - 3, math.floor(py) - 3, 6, 6, K.gold, a)
        Kit.rect(layer, math.floor(cx + math.cos(angle) * r * 0.55) - 1, math.floor(cy + math.sin(angle) * r * 0.55) - 1, 3, 3, K.gold, 0.6 * a)
    else
        Kit.rect(layer, cx - 3, cy - 3, 6, 6, K.gold, (0.5 + 0.5 * Kit.pulse(700)) * a)
    end
    local label = d > 6 and (tostring(math.floor(d / 5 + 0.5) * 5) .. " m") or M.text("Here")
    layer:drawTextCentre(label, cx, cy + r + 4, K.dim.r, K.dim.g, K.dim.b, a, Kit.f(UIFont.Small))
end

M.toastCps, M.writeCps = 80, 140

function M.paintToasts(layer, sw, sh, dt, now)
    local toast = M.toasts[1]
    if toast == nil then return end
    toast.at = toast.at or now
    local life = 4200
    local age = now - toast.at
    if age > life then table.remove(M.toasts, 1); return end
    local Kit, T = M.kit(), M.theme()
    local K = T.skin("missions")
    local inT = math.min(1, age / 350)
    local outT = age > life - 500 and (life - age) / 500 or 1
    local a = math.min(inT, outT)
    local event = toast.event
    local danger = event.kind == "alert" or event.kind == "failed"
    local accent = danger and K.red or K.heading
    local cx = math.floor(sw / 2)
    local y = math.floor(sh * 0.16)
    local titleH, medH, u = Kit.fontH(UIFont.Large), Kit.fontH(UIFont.Medium), Kit.fontH(UIFont.Small)
    local bandH = u + titleH + medH + 34
    local bandW = math.floor(sw * 0.46)
    local slide = math.floor((1 - inT) * 30)
    local Chrome = ProjectALife.UI2Chrome
    local bx, cut = cx - math.floor(bandW / 2), Chrome.px(12)
    Chrome.halo(layer, bx, y - 10, bandW, bandH, Chrome.px(10), a)
    Chrome.cutBR(layer, bx, y - 10, bandW, bandH, cut, K.optPlate, 0.9 * a)
    Kit.rect(layer, bx, y - 10, 3, bandH - cut, accent, a)
    local sweep = math.min(1, age / 700)
    Kit.rect(layer, cx - math.floor(bandW * sweep / 2), y - 10, math.floor(bandW * sweep), 2, accent, a)
    Kit.rect(layer, bx, y - 10 + bandH - 1, math.floor((bandW - cut) * sweep), 1, accent, 0.5 * a)
    local kindText = M.text(M.kindTitles[event.kind] or "TASK")
    Chrome.caps(layer, kindText, cx - math.floor(Chrome.capsWidth(UIFont.Small, kindText, 0) / 2), y + slide, accent, a, UIFont.Small, 0, 0.6)
    Kit.shadowCentre(layer, M.text(tostring(event.title or "")), cx, y + u + 6 + slide, K.optLight, a, UIFont.Large)
    local body = M.text(tostring(event.text or ""))
    local shown = body
    if Kit.animated() then shown = Kit.cut(body, math.max(0, math.floor((age - 350) * M.toastCps / 1000))) end
    Kit.shadow(layer, shown, cx - math.floor(Kit.measure(UIFont.Medium, body) / 2), y + u + titleH + 12 + slide, danger and K.amber or K.dim, a, UIFont.Medium)
end

function M.paintAlert(layer, sw, sh, dt, now)
    local mission = M.mission("left_behind")
    local Kit, T = M.kit(), M.theme()
    local K = T.skin("missions")
    local active = mission ~= nil and mission.state == "active" and mission.stage == 4 and (mission.raidersLeft or 1) > 0
    local strength = Kit.anim(M.anim, "alert", active and 1 or 0, 0.94)
    if strength > 0.02 then Kit.vignette(layer, sw, sh, K.red, strength * 0.5 * (0.5 + 0.5 * Kit.pulse(1300))) end
end

function M.drawSettings(win, x, y, w, h, a)
    local Kit, T, Prefs, Ch = M.kit(), M.theme(), ProjectALife.UI2Prefs, ProjectALife.UI2Chrome
    local K = T.skin("missions")
    local u, med = Kit.fontH(UIFont.Small), Kit.fontH(UIFont.Medium)
    local mx, my = win:getMouseX(), win:getMouseY()
    local rowH, gap = med + Ch.px(18), Ch.px(4)
    local tipH = u * 2 + Ch.px(22)
    local rw = w - Ch.px(14)
    win.hit.settings = {}
    local tip = nil
    local total = #Prefs.rows
    local fits = math.max(1, math.floor((h - tipH - Ch.px(10)) / (rowH + gap)))
    win.settingsFirst = math.max(1, math.min(win.settingsFirst or 1, total - fits + 1))
    win.settingsFits = fits
    local top = y
    for index = win.settingsFirst, math.min(total, win.settingsFirst + fits - 1) do
        local row = Prefs.rows[index]
        local hover = mx >= x and mx <= x + rw and my >= y and my <= y + rowH
        local title = Ch.row(win, x, y, rw, rowH, hover and 2 or 0, a, "normal")
        if hover then tip = row.tip end
        local value = M.text(row.names[Prefs.get(row.key)] or tostring(Prefs.get(row.key)))
        local pillH = rowH - Ch.px(12)
        local vw = Ch.capsWidth(UIFont.Small, value, 0) + Ch.px(26)
        local px0 = x + rw - vw - Ch.px(10)
        local py0 = y + math.floor((rowH - pillH) / 2)
        if hover then
            Kit.rect(win, px0, py0, vw, pillH, K.black, 0.3 * a)
            Kit.frame(win, px0, py0, vw, pillH, K.optOnSelect, 0.7 * a)
            Ch.boldText(win, ProjectALife.UI2Theme.caseText(value), px0 + math.floor((vw - Ch.capsWidth(UIFont.Small, value, 0)) / 2), py0 + math.floor((pillH - u) / 2), K.optLight, a, UIFont.Small)
        else
            Ch.button(win, px0, py0, vw, pillH, value, "ghost", false, a, UIFont.Small)
        end
        local label = Kit.fit(UIFont.Medium, M.text(row.label), px0 - x - Ch.px(34))
        local lx, ly = x + Ch.px(16), y + math.floor((rowH - med) / 2)
        if hover then Kit.text(win, label, lx, ly, title, a, UIFont.Medium) else Ch.softText(win, label, lx, ly, title, a, UIFont.Medium) end
        win.hit.settings[#win.hit.settings + 1] = { x = x, y = y, w = rw, h = rowH, key = row.key }
        y = y + rowH + gap
    end
    Ch.scroll(win, x + w - 3, top, y - top - gap, total, win.settingsFirst, fits, a)
    local lines = Kit.wrap(UIFont.Small, M.text(tip or "Click to change"), w - Ch.px(24))
    if #lines > 2 then lines = { lines[1], Kit.fit(UIFont.Small, table.concat(lines, " ", 2), w - Ch.px(24)) } end
    if #lines < 2 then lines[2] = "" end
    Ch.tip(win, x, top + h - tipH, w, lines, tip and a or 0.55 * a, UIFont.Small)
end

M.Journal = ISCollapsableWindow:derive("ALifeUI2Journal")

function M.Journal:createChildren()
    ISCollapsableWindow.createChildren(self)
    local ui = M.journalUi()
    if ui ~= nil and ui.resizeOn() then M.Journal.setupResize(self, ui) else self:setResizable(false) end
    self.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
    self.borderColor = { r = 0, g = 0, b = 0, a = 0 }
    self.ui, self.hit, self.tab = {}, {}, "active"
    self:setTitle(M.text("Journal"))
end

function M.Journal.setupResize(win, ui)
    local sw, sh = ProjectALife.UI2Hud.screen()
    win:setResizable(true)
    win.alifeResizeOn = true
    win.minimumWidth, win.minimumHeight = ui.minSize(sw, sh)
    if win.resizeWidget2 ~= nil then win.resizeWidget2.resizeFunction = M.Journal.onResizeDrag end
    local grip = win.resizeWidget
    if grip == nil then return end
    grip.resizeFunction = M.Journal.onResizeDrag
    local base = grip.onMouseDown
    grip.onMouseDown = function(self, x, y)
        local now = type(getTimestampMs) == "function" and getTimestampMs() or 0
        local last = win.gripDownAt
        win.gripDownAt = now
        if last ~= nil and now - last <= 400 then
            win.gripDownAt = nil
            M.Journal.resetSize(win)
            return true
        end
        return base(self, x, y)
    end
end

function M.Journal.onResizeDrag(win, w, h)
    local ui = M.journalUi()
    if ui == nil then return end
    local sw, sh = ProjectALife.UI2Hud.screen()
    w, h = ui.clampSize(w, h, sw, sh, win:getX(), win:getY())
    win:setWidth(w)
    win:setHeight(h)
    win.userSized, win.sizeDirty = true, true
end

function M.Journal.flushSize(win)
    if type(isMouseButtonDown) == "function" and isMouseButtonDown(0) == true then return end
    win.sizeDirty = false
    local pos = ProjectALife.UIPos
    if pos ~= nil and type(pos.rememberSize) == "function" then pos.rememberSize(win, "journal") end
end

function M.Journal.resetSize(win)
    local sw, sh = ProjectALife.UI2Hud.screen()
    local w, h = M.journalSize(sw, sh)
    win:setWidth(w)
    win:setHeight(h)
    win:setX(math.floor((sw - w) / 2))
    win:setY(math.floor((sh - h) / 2))
    win.userSized, win.sizeDirty = false, false
    local pos = ProjectALife.UIPos
    if pos ~= nil and type(pos.forgetSize) == "function" then pos.forgetSize("journal") end
    if pos ~= nil and type(pos.remember) == "function" then pos.remember(win) end
end

function M.Journal.refit(win, pw, ph, sw, sh)
    local ui = M.journalUi()
    if ui == nil or not ui.resizeOn() then
        win.userSized = false
        return false
    end
    local fx = (pw ~= nil and pw > 0) and sw / pw or 1
    local fy = (ph ~= nil and ph > 0) and sh / ph or 1
    local x, y = math.floor(win:getX() * fx + 0.5), math.floor(win:getY() * fy + 0.5)
    local w, h = ui.clampSize(win:getWidth() * fx, win:getHeight() * fy, sw, sh, x, y)
    win.minimumWidth, win.minimumHeight = ui.minSize(sw, sh)
    win:setWidth(w)
    win:setHeight(h)
    win:setX(math.max(0, math.min(sw - w, x)))
    win:setY(math.max(0, math.min(sh - h, y)))
    win.sizeDirty = true
    return true
end

function M.Journal:prerender()
end

function M.Journal:render()
    local ok, err = pcall(M.drawJournal, self)
    if not ok and self.failedOnce ~= true then
        self.failedOnce = true
        print("[ALIFE-UI2] journal failed: " .. string.sub(tostring(err), 1, 160))
    end
end

function M.repTabOn()
    local bar = ProjectALife.UI2RepBar
    return bar ~= nil and bar.tabOn() == true
end

function M.logTabOn()
    local sink = ProjectALife.UI2Notify
    return sink ~= nil and type(sink.drawTab) == "function"
end

function M.companionTabOn()
    local ui, data = ProjectALife.CompanionSheetUi, ProjectALife.CompanionSheetData
    return ui ~= nil and data ~= nil and type(ui.drawTab) == "function" and data.enabled()
end

function M.journalRows(tab)
    local list = {}
    local state = M.state
    for _, mission in pairs(state ~= nil and state.missions or {}) do
        local open = mission.state == "active" or mission.state == "lost"
        if (tab == "active" and open) or (tab == "done" and not open) then list[#list + 1] = mission end
    end
    table.sort(list, function(a, b) return tostring(a.title) < tostring(b.title) end)
    return list
end

function M.journalUi()
    local ui = ProjectALife.JournalUi
    if ui ~= nil and ui.on() then return ui end
    return nil
end

function M.tabList()
    local ui = M.journalUi()
    if ui ~= nil then return ui.tabs() end
    local tabList = { { id = "active", label = M.text("Tasks") }, { id = "done", label = M.text("Finished") }, { id = "settings", label = M.text("Settings") } }
    if M.companionTabOn() then table.insert(tabList, 3, { id = "companions", label = M.text("Companions") }) end
    if M.repTabOn() then table.insert(tabList, #tabList, { id = "reputation", label = ProjectALife.Text.ui("Reputation") }) end
    if M.logTabOn() then table.insert(tabList, #tabList, { id = "log", label = ProjectALife.Text.ui("Log") }) end
    return tabList
end

M.stateTone = { active = "optCyan", lost = "amber", done = "optBadge", failed = "optName", abandoned = "faint" }

function M.drawJournal(win)
    local ui = M.journalUi()
    if ui ~= nil then return ui.draw(win) end
    local Kit, T, Ch = M.kit(), M.theme(), ProjectALife.UI2Chrome
    local K = T.skin("missions")
    Kit.tick(win.ui)
    local w, h = win.width, win.height
    local u, med = Kit.fontH(UIFont.Small), Kit.fontH(UIFont.Medium)
    local a = ProjectALife.TalkUi.opacity() * Kit.anim(win.ui, "intro", 1, 0.8, 0)
    local pad = Ch.px(22)
    win.hit = { tabs = {}, rows = {} }
    win.writeTyping = false
    Ch.window(win, 0, 0, w, h, a)
    local _, headH = Ch.heading(win, pad, pad, M.text("Journal"), a, UIFont.Medium)
    local keyH = u + Ch.px(8)
    local closeX, closeW = Ch.closeKey(win, w - pad, pad + math.floor((headH - keyH) / 2), keyH, "Esc", a)
    win.hit.close = { x = closeX, y = pad, w = closeW, h = headH }
    local ty = pad + headH + Ch.px(14)
    local tabH = Ch.tabs(win, pad, ty, w - pad * 2, M.tabList(), win.tab, a, win.hit.tabs)
    local lineY = ty + tabH + Ch.px(8)
    Ch.divider(win, pad, lineY, w - pad * 2, a)
    local top = lineY + Ch.px(16)
    local bottom = h - pad
    if win.tab == "settings" then M.drawSettings(win, pad, top, w - pad * 2, bottom - top, a); return end
    if win.tab == "log" and M.logTabOn() then
        ProjectALife.UI2Notify.drawTab(win, pad, top, w - pad * 2, bottom - top, a)
        return
    end
    if win.tab == "reputation" and M.repTabOn() then
        ProjectALife.UI2RepBar.drawTab(win, pad, top, w - pad * 2, bottom - top, a)
        return
    end
    if win.tab == "companions" and M.companionTabOn() then
        ProjectALife.CompanionSheetUi.drawTab(win, pad, top, w - pad * 2, bottom - top, a)
        return
    end
    local listW = math.floor(w * 0.34)
    Kit.rect(win, pad + listW + Ch.px(12), top, 1, bottom - top, K.line, 0.6 * a)
    local rows = M.journalRows(win.tab)
    if win.selected == nil or M.mission(win.selected) == nil then win.selected = rows[1] and rows[1].id or nil end
    local rowH, gap = med + u + Ch.px(18), Ch.px(4)
    local step = rowH + gap
    local room = bottom - top
    local fits = math.max(1, math.min(#rows, math.floor((room + gap) / step)))
    win.listFirst = math.max(1, math.min(win.listFirst or 1, #rows - fits + 1))
    win.listFits = fits
    local ry = top
    local mx, my = win:getMouseX(), win:getMouseY()
    for index = win.listFirst, math.min(#rows, win.listFirst + fits - 1) do
        local mission = rows[index]
        local on = mission.id == win.selected
        local hover = not on and mx >= pad and mx <= pad + listW and my >= ry and my <= ry + rowH
        local lost = mission.state == "lost"
        local finished = not (mission.state == "active" or lost)
        local title, sub
        if on then
            Ch.rowSoft(win, pad, ry, listW, rowH, 2, a)
            title, sub = K.text, K.optCyan
        else
            title, sub = Ch.row(win, pad, ry, listW, rowH, hover and 1 or 0, a, lost and "important" or "normal")
        end
        local tx = pad + Ch.px(16)
        local word = ProjectALife.UI2Theme.caseText(M.text(M.stateWords[mission.state] or ""))
        local wordC = on and sub or T.skin("missions")[M.stateTone[mission.state] or "faint"]
        Kit.text(win, Kit.fit(UIFont.Medium, M.text(mission.title), listW - Ch.px(32)), tx, ry + Ch.px(7), finished and not on and K.dim or title, a, UIFont.Medium)
        Ch.boldText(win, word, tx, ry + Ch.px(9) + med, wordC, a, UIFont.Small)
        win.hit.rows[#win.hit.rows + 1] = { x = pad, y = ry, w = listW, h = rowH, id = mission.id }
        ry = ry + step
    end
    Ch.scroll(win, pad + listW + Ch.px(5), top, ry - top - gap, #rows, win.listFirst, fits, a)
    if #rows == 0 then M.drawEmpty(win, pad + listW + Ch.px(30), top, w - (pad + listW + Ch.px(30)) - pad, bottom - top, a) end
    local mission = win.selected ~= nil and M.mission(win.selected) or nil
    local dx = pad + listW + Ch.px(30)
    if mission ~= nil then M.drawJournalDetail(win, mission, dx, top, w - dx - pad, bottom - top, a) end
end

function M.writeBudget(win, mission, now)
    local key = tostring(win.tab) .. "|" .. tostring(mission.id)
    if win.writeKey ~= key then win.writeKey, win.writeAt, win.writeSkip = key, now, false end
    if not M.kit().animated() or win.writeSkip == true then return math.huge end
    return math.floor((now - win.writeAt) * M.writeCps / 1000) + 1
end

function M.skipWrite(win)
    if win.writeTyping == true then
        win.writeSkip = true
        return true
    end
    return false
end

function M.marker(win, x, y, size, stage, a)
    local Kit, T = M.kit(), M.theme()
    local K = T.skin("missions")
    local gold = K.optImportant
    local tracker = ProjectALife.UI2Tracker
    if stage.done and tracker ~= nil and type(tracker.tick) == "function" then
        Kit.frame(win, x, y, size, size, K.optCyan, 0.85 * a)
        tracker.tick(win, x, y, size, K.optCyan, a, 1)
    elseif stage.done then
        Kit.cutFill(win, x, y, size, size, 3, gold, 0.5 * a)
        local ox, oy = x + math.floor((size - 11) / 2), y + math.floor((size - 9) / 2)
        for i = 0, 2 do Kit.rect(win, ox + i, oy + 4 + i, 2, 2, K.optOnImportant, a) end
        for i = 0, 5 do Kit.rect(win, ox + 3 + i, oy + 6 - i, 2, 2, K.optOnImportant, a) end
    elseif stage.current then
        Kit.cutFill(win, x, y, size, size, 3, gold, a)
        Kit.rect(win, x + math.floor(size / 2) - 1, y + 2, 2, size - 7, K.optOnImportant, a)
        Kit.rect(win, x + math.floor(size / 2) - 1, y + size - 4, 2, 2, K.optOnImportant, a)
    else
        Kit.cutFrame(win, x, y, size, size, 3, K.faint, 0.8 * a)
    end
end

function M.drawEmpty(win, x, y, w, h, a)
    local Kit, T, Ch = M.kit(), M.theme(), ProjectALife.UI2Chrome
    local K = T.skin("missions")
    local u, large = Kit.fontH(UIFont.Small), Kit.fontH(UIFont.Large)
    local cy = y + math.floor(h * 0.3)
    local size = Ch.px(34)
    local cx = x + math.floor(w / 2)
    Kit.frame(win, cx - math.floor(size / 2), cy, size, size, K.faint, 0.8 * a)
    Kit.rect(win, cx - 2, cy + Ch.px(8), 4, Ch.px(12), K.faint, 0.9 * a)
    Kit.rect(win, cx - 2, cy + Ch.px(23), 4, 4, K.faint, 0.9 * a)
    local head = ProjectALife.Text.ui("No tasks right now")
    Kit.text(win, head, cx - math.floor(Kit.measure(UIFont.Large, head) / 2), cy + size + Ch.px(14), K.text, a, UIFont.Large)
    local hint = ProjectALife.Text.ui("Talk to people. A task starts from a conversation.")
    Kit.text(win, hint, cx - math.floor(Kit.measure(UIFont.Small, hint) / 2), cy + size + Ch.px(18) + large, K.dim, a)
end

function M.hideFuture(stages, last)
    local experiments = ProjectALife.Experiments
    if experiments == nil or experiments.enabled("task_hide_future") ~= true or type(stages) ~= "table" then return last end
    local shown, open = 0, nil
    for index, stage in ipairs(stages) do
        if index > last then break end
        if stage.current or stage.done then shown = index
        elseif open == nil then open = index end
    end
    if shown == 0 then shown = open or last end
    return shown
end

function M.drawJournalDetail(win, mission, x, y, w, h, a)
    local Kit, T, Ch = M.kit(), M.theme(), ProjectALife.UI2Chrome
    local K = T.skin("missions")
    local u, med, large = Kit.fontH(UIFont.Small), Kit.fontH(UIFont.Medium), Kit.fontH(UIFont.Large)
    local budget = M.writeBudget(win, mission, M.now())
    local left, total = budget, 0
    local function typed(line)
        total = total + #line
        local shown = line
        if left < #line then shown = Kit.cut(line, math.max(0, left)) end
        left = left - #line
        return shown
    end
    local bottom = y + h
    for _, line in ipairs(M.capLines(UIFont.Large, M.text(mission.title), w, 2)) do
        Ch.softText(win, line, x, y, K.text, a, UIFont.Large)
        y = y + large + 2
    end
    if mission.subtitle ~= nil then
        Kit.text(win, M.text(mission.subtitle), x, y, T.skin("missions").dim, a)
        y = y + u + 2
    end
    y = y + Ch.px(4)
    local stateC = T.skin("missions")[M.stateTone[mission.state] or "faint"]
    local badgeH = u + Ch.px(8)
    Ch.badge(win, x, y, badgeH, M.text(M.stateWords[mission.state] or ""), stateC, a, UIFont.Small)
    y = y + badgeH + Ch.px(12)
    for _, line in ipairs(M.capLines(UIFont.Small, M.text(mission.summary or ""), w, 4)) do
        Kit.text(win, typed(line), x, y, K.dim, a)
        y = y + u + 2
    end
    y = y + Ch.px(10)
    local open = mission.state == "active" or mission.state == "lost"
    local btnH = u + Ch.px(14)
    local limit = open and (bottom - btnH - Ch.px(12)) or bottom
    local stages = mission.stages or {}
    local function stageLines(stage) return M.capLines(UIFont.Medium, M.text(stage.text), w - Ch.px(26), 2) end
    local function stageHeight(stage)
        local extra = (stage.current and stage.detail ~= nil and stage.detail ~= "") and (u + 4) or 0
        return #stageLines(stage) * (med + 2) + extra + Ch.px(6)
    end
    local need = 0
    local shownLast = M.hideFuture(stages, #stages)
    for index = 1, shownLast do need = need + stageHeight(stages[index]) end
    local first = 1
    while first < shownLast and stages[first].done and y + need + 8 + 2 * u + 15 > limit do
        need = need - stageHeight(stages[first])
        first = first + 1
    end
    local mark = math.max(Ch.px(12), math.floor(med * 0.7))
    for index = first, shownLast do
        local stage = stages[index]
        local lines = stageLines(stage)
        if y + stageHeight(stage) - Ch.px(6) > limit then break end
        local c = stage.done and K.dim or (stage.current and K.optCream or K.faint)
        M.marker(win, x, y + math.floor((med - mark) / 2) + 1, mark, stage, a)
        for _, line in ipairs(lines) do
            local shown = typed(line)
            Kit.text(win, shown, x + Ch.px(26), y, c, stage.done and 0.5 * a or a, UIFont.Medium)
            if stage.done then Kit.rect(win, x + Ch.px(26), y + math.floor(med / 2), Kit.measure(UIFont.Medium, shown), 1, c, 0.5 * a) end
            y = y + med + 2
        end
        if stage.current and stage.detail ~= nil and stage.detail ~= "" then
            Kit.text(win, typed(Kit.fit(UIFont.Small, M.text(stage.detail), w - Ch.px(26))), x + Ch.px(26), y, K.dim, a)
            y = y + u + 4
        end
        y = y + Ch.px(6)
    end
    y = y + Ch.px(6)
    local log = mission.log or {}
    if y + u > limit then
        log = {}
    else
        y = y + Ch.section(win, x, y, w, M.text("LOG"), a, UIFont.Small)
    end
    for index = math.max(1, #log - 5), #log do
        if y + u > limit then break end
        Kit.text(win, typed(Kit.fit(UIFont.Small, "- " .. M.text(log[index]), w)), x, y, K.dim, a)
        y = y + u + 3
    end
    win.writeTyping = budget ~= math.huge and total > budget
    if open then
        local tracked = M.state ~= nil and M.state.tracked == mission.id
        local label = tracked and M.text("Tracked") or M.text("Track")
        local btnW = Ch.buttonWidth(label, UIFont.Small, Ch.px(34))
        local by = bottom - btnH
        local bx = x + w - btnW
        local hot = win:getMouseX() >= bx and win:getMouseX() <= bx + btnW and win:getMouseY() >= by and win:getMouseY() <= by + btnH
        Ch.button(win, bx, by, btnW, btnH, label, tracked and "ghost" or "primary", hot, a, UIFont.Small)
        win.hit.track = { x = bx, y = by, w = btnW, h = btnH, id = tracked and "none" or mission.id }
    end
end

function M.Journal:onMouseDown(x, y)
    M.skipWrite(self)
    local ui = M.journalUi()
    if ui ~= nil and ui.click(self, x, y) then return true end
    local inside = function(r) return r ~= nil and x >= r.x and y >= r.y and x <= r.x + r.w and y <= r.y + r.h end
    if inside(self.hit.close) then self:close(); return true end
    for _, tab in ipairs(self.hit.tabs or {}) do if inside(tab) then self.tab, self.selected = tab.id, nil; return true end end
    if inside((self.hit.tabs or {}).prev) then self:stepTab(-1); return true end
    if inside((self.hit.tabs or {}).next) then self:stepTab(1); return true end
    for _, row in ipairs(self.hit.rows or {}) do if inside(row) then self.selected = row.id; return true end end
    if self.tab == "companions" and M.companionTabOn() and ProjectALife.CompanionSheetUi.tabClick(self, x, y) then return true end
    if self.tab == "log" and M.logTabOn() and ProjectALife.UI2Notify.tabClick(self, x, y) then return true end
    if inside(self.hit.track) then M.track(self.hit.track.id); return true end
    for _, row in ipairs(self.hit.settings or {}) do if inside(row) then ProjectALife.UI2Prefs.cycle(row.key); return true end end
    return ISCollapsableWindow.onMouseDown(self, x, y)
end

function M.Journal:onMouseWheel(delta)
    local ui = M.journalUi()
    if ui ~= nil and ui.wheel(self, delta) then return true end
    if self.tab == "companions" and M.companionTabOn() then return ProjectALife.CompanionSheetUi.tabWheel(self, delta) end
    if self.tab == "log" and M.logTabOn() then return ProjectALife.UI2Notify.tabWheel(self, delta) end
    if self.tab == "settings" then
        self.settingsFirst = math.max(1, (self.settingsFirst or 1) + (delta > 0 and 1 or -1))
        return true
    end
    self.listFirst = math.max(1, (self.listFirst or 1) + (delta > 0 and 1 or -1))
    return true
end

function M.Journal:stepTab(step)
    self.tab, self.selected = ProjectALife.UI2Chrome.cycle(M.tabList(), self.tab, step), nil
end

function M.Journal:isKeyConsumed(key)
    return Keyboard ~= nil and (key == Keyboard.KEY_ESCAPE or key == Keyboard.KEY_Q or key == Keyboard.KEY_E)
end

function M.Journal:onKeyRelease(key)
    M.skipWrite(self)
    if Keyboard == nil then return end
    local ui = M.journalUi()
    if key == Keyboard.KEY_ESCAPE and ui ~= nil and ui.escape(self) then return end
    if key == Keyboard.KEY_ESCAPE then self:close()
    elseif key == Keyboard.KEY_Q then self:stepTab(-1)
    elseif key == Keyboard.KEY_E then self:stepTab(1) end
end

function M.Journal:onJoypadDown(button)
    if type(Joypad) ~= "table" or not (ProjectALife.Experiments == nil or ProjectALife.Experiments.enabled("qaport_ui_keys")) then return end
    if button == Joypad.BButton then self:close()
    elseif button == Joypad.LBumper then self:stepTab(-1)
    elseif button == Joypad.RBumper then self:stepTab(1) end
end

function M.Journal:onJoypadDirUp() self:onMouseWheel(-1) end
function M.Journal:onJoypadDirDown() self:onMouseWheel(1) end

function M.Journal:close()
    ISCollapsableWindow.close(self)
    self:removeFromUIManager()
    if M.journal == self then M.journal = nil end
    if self.joypadData ~= nil and type(setJoypadFocus) == "function" then setJoypadFocus(self.playerNum or 0, nil) end
end

function M.journalSize(sw, sh)
    local ui = M.journalUi()
    if ui ~= nil then return ui.size(sw, sh) end
    local px = ProjectALife.TalkUi.px
    local w = math.min(px(math.min(980, math.floor(sw * 0.62))), sw - 40)
    local h = math.min(px(math.min(640, math.floor(sh * 0.7))), sh - 40)
    return w, h
end

function M.Journal:update()
    ISCollapsableWindow.update(self)
    if self.sizeDirty == true then M.Journal.flushSize(self) end
    local scale = ProjectALife.TalkUi.textScale()
    local sw, sh = ProjectALife.UI2Hud.screen()
    if self.scaleSeen == scale and (self.screenW == sw and self.screenH == sh or not (ProjectALife.Experiments == nil or ProjectALife.Experiments.enabled("qaport_ui_keys"))) then return end
    local prevW, prevH = self.screenW, self.screenH
    self.scaleSeen, self.screenW, self.screenH = scale, sw, sh
    if self.userSized == true and M.Journal.refit(self, prevW, prevH, sw, sh) then return end
    local w, h = M.journalSize(sw, sh)
    self:setWidth(w)
    self:setHeight(h)
    self:setX(math.floor((sw - w) / 2))
    self:setY(math.floor((sh - h) / 2))
end

function M.toggleJournal()
    if M.journal ~= nil then M.journal:close(); return end
    local sw, sh = ProjectALife.UI2Hud.screen()
    local w, h = M.journalSize(sw, sh)
    local dw, dh = w, h
    local ui = M.journalUi()
    local sized = false
    if ui ~= nil and ui.resizeOn() then
        local sw2, sh2 = ui.initialSize(sw, sh)
        if sw2 ~= nil then w, h, sized = sw2, sh2, true end
    end
    local win = M.Journal:new(math.floor((sw - w) / 2), math.floor((sh - h) / 2), w, h)
    win.scaleSeen = ProjectALife.TalkUi.textScale()
    if ui ~= nil and ui.resizeOn() then win.userSized, win.screenW, win.screenH = sized, sw, sh end
    win:initialise()
    win:setWantKeyEvents(true)
    win:addToUIManager()
    if ProjectALife.UIPos ~= nil then ProjectALife.UIPos.attach(win, "journal") end
    if ui ~= nil and ui.resizeOn() then
        win.alifeHomeSize = { w = dw, h = dh }
        if win.alifeHome ~= nil then win.alifeHome = { x = math.floor((sw - dw) / 2), y = math.floor((sh - dh) / 2) } end
    end
    M.journal = win
    M.joypadFocus(win, 0)
    M.request()
end

function M.joypadFocus(win, playerNum)
    if not (ProjectALife.Experiments == nil or ProjectALife.Experiments.enabled("qaport_ui_keys")) or JoypadState == nil or type(JoypadState.players) ~= "table" or type(setJoypadFocus) ~= "function" then return end
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(playerNum) or nil
    if player == nil or type(player.getJoypadBind) ~= "function" or player:getJoypadBind() < 0 then return end
    win.playerNum, win.joypadData = playerNum, JoypadState.players[playerNum + 1]
    if win.joypadData ~= nil then setJoypadFocus(playerNum, win) end
end

M.keyName = "ALife_Journal"

function M.registerKey()
    return ProjectALife.UI2Keys.register(M.keyName, Keyboard ~= nil and Keyboard.KEY_J or nil)
end

function M.onKey(key)
    if key == nil then return end
    local Keys = ProjectALife.UI2Keys
    local hit
    if Keys.registered(M.keyName) then hit = Keys.pressed(M.keyName, key)
    else hit = Keyboard ~= nil and key == Keyboard.KEY_J end
    if not hit or getSpecificPlayer(0) == nil then return end
    M.toggleJournal()
end

function M.fillMenu(playerNum, context, worldobjects, test)
    if test == true or type(context) ~= "table" or type(context.addOption) ~= "function" then return end
    if playerNum ~= 0 then return end
    -- menu group: removed for everyone (sidebar button and J key); row off restores the entry
    local ex = ProjectALife.Experiments
    if ex ~= nil and type(ex.enabled) == "function" and ex.enabled("menu_journal_rightclick_off") then return end
    local builder = ProjectALife.MenuBuilder
    local target = builder ~= nil and type(builder.slot) == "function" and builder.slot(context, worldobjects) or context
    local option = target:addOption(M.text("Journal"), nil, M.toggleJournal)
    if builder ~= nil and type(builder.rank) == "function" and type(builder.RANK) == "table" then builder.rank(target, option, builder.RANK.journal) end
end

function M.onStart()
    M.state, M.seenSeq, M.toasts = nil, nil, {}
    M.request()
end

function M.everyMinute()
    if M.state == nil or M.now() - M.requestedAt > 60000 then M.request() end
end

M.registerKey()

ProjectALife.UI2Hud.register("missionAlert", 12, M.paintAlert)
ProjectALife.UI2Hud.register("missionTracker", 40, M.paintTracker)
ProjectALife.UI2Hud.register("missionToasts", 50, M.paintToasts)

if type(Events) == "table" then
    if Events.OnServerCommand ~= nil then Events.OnServerCommand.Add(ProjectALife.UI2MissionsReceive) end
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(ProjectALife.TalkUi.guarded(M.onStart)) end
    if Events.OnKeyPressed ~= nil then Events.OnKeyPressed.Add(ProjectALife.TalkUi.guarded(M.onKey)) end
    if Events.EveryOneMinute ~= nil then Events.EveryOneMinute.Add(ProjectALife.TalkUi.guarded(M.everyMinute)) end
    if Events.OnFillWorldObjectContextMenu ~= nil then
        Events.OnFillWorldObjectContextMenu.Add(ProjectALife.TalkUi.guarded(M.fillMenu))
    end
end

return M
