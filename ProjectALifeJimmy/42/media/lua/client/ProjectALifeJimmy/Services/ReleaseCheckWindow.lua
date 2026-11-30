-- Release check window (admin: [A-Life Jimmy] > Debug > Self-test > Release check <version>): the steps of
-- shared Services/ReleaseChecks.lua one at a time (what to do, what should happen), with
--   Set it up   the step's setups in order (Services/ReleaseCheckSetups.lua; asks first when one changes the world), and
--               a list of what each did
--   Run test    the step's automatic test (Services/ReleaseCheckAuto.lua): marks it AUTO PASS / AUTO FAIL with what it saw
--   Run all     every automatic test that needs nobody (RC.autoPlan), each after its setups, one after another; on a test
--               save it asks once whether the setups that change the world may run too (else only the safe ones do);
--               Stop while it runs. The summary lists what it left for you and why.
-- Looks good / Looks bad / Skip with a note (needed for Looks bad) still mark a step by hand, over an automatic mark. Back
-- and Next, a summary, and Save report (Zomboid/Lua/alj_release_check_<version>.txt and "[ALIFE-JIMMY] release check:"
-- console lines). Every mark and move is saved at once, so closing the game resumes where it was. Where the window was is
-- kept with WindowGeom. Show finished steps (off by default, kept per player): while off, Back, Next, the step counter,
-- where it opens and Run all pass by the steps marked Looks good or AUTO PASS (RC.isFinished); the summary and the report
-- still list every step.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/ReleaseChecks"
require "ProjectALifeJimmy/Services/ReleaseCheckSetups"
require "ProjectALifeJimmy/Services/ReleaseCheckAuto"
require "ProjectALifeJimmy/Services/Menu"
require "ProjectALifeJimmy/Services/Style"
require "ProjectALifeJimmy/Services/WindowGeom"
local J = ProjectALifeJimmy

local RC = J.ReleaseChecks
local RCSu = J.ReleaseCheckSetups
local RCA = J.ReleaseCheckAuto
local St = J.Style
local Geo = J.WindowGeom

local RCW = J.ReleaseCheckWindow or {}
J.ReleaseCheckWindow = RCW

RCW.geomId = "relcheck"
RCW.w, RCW.h = 600, 560
RCW.pad, RCW.gap, RCW.btnH = 10, 6, 24
RCW.actionW = 140          -- Set it up and Run test
RCW.doneW, RCW.doneH = 200, 20   -- Show finished steps, in the header row
RCW.setups = RCSu.fns      -- (the helpers, by setup id)

-- ---------------------------------------------------------------- state (no UI: the tests drive these)
-- RCW.s = { version, steps, progress, at, player, message, messageArgs, did = { [step id] = { { id, key, arg } } }, allDone }
-- progress.showDone: Show finished steps (RC.load fills it from the player's setting).
function RCW.begin(player, version)
    local steps = RC.steps(version)
    local progress = RC.load(version, player)
    progress.showDone = progress.showDone == true
    RCW.s = { version = version, steps = steps, progress = progress, player = player, at = RC.resumeAt(steps, progress, progress.showDone), did = {} }
    return RCW.s
end

local function showDone() return RCW.s ~= nil and RCW.s.progress.showDone == true end

-- Run all's skip: with finished steps hidden, a finished step isn't run again.
function RCW.skipFinished(step)
    return not showDone() and RCW.s ~= nil and RC.isFinished(RC.markOf(RCW.s.progress, step))
end

function RCW.step()
    local s = RCW.s
    if s == nil or RC.isSummary(s.at, #s.steps) then return nil end
    return s.steps[s.at]
end

local function save()
    local s = RCW.s
    s.progress.at = s.at
    RC.save(s.version, s.player, s.progress)
end

-- The message line: a key and its arguments (keyed ones shown in this game's language).
function RCW.say(key, ...)
    local s = RCW.s
    if s == nil then return end
    s.message, s.messageArgs = key, { ... }
    s.messageArg = s.messageArgs[1]
end

function RCW.text(key, args)
    local shown = {}
    for i, v in ipairs(type(args) == "table" and args or {}) do shown[i] = J.shown(v) end
    return J.t(key, unpack(shown))
end

-- "back", "next", "summary", or a step's number. Saved at once.
function RCW.go(where)
    local s = RCW.s
    if s == nil then return nil end
    local n = #s.steps
    if where == "back" then s.at = RC.prevShown(s.steps, s.progress, s.at, showDone())
    elseif where == "next" then s.at = RC.nextShown(s.steps, s.progress, s.at, showDone())
    elseif where == "summary" then s.at = n + 1
    elseif tonumber(where) then s.at = math.max(1, math.min(n + 1, math.floor(tonumber(where)))) end
    s.message, s.messageArg, s.messageArgs = nil, nil, nil
    save()
    return s.at
end

-- Show finished steps on or off (saved). Turned off on a finished step, it moves to the next step shown (the summary when
-- every step is finished).
function RCW.toggleDone()
    local s = RCW.s
    if s == nil then return nil end
    s.progress.showDone = not showDone()
    if not RC.isSummary(s.at, #s.steps) and not RC.isShown(s.steps, s.progress, s.at, s.progress.showDone) then
        s.at = RC.resumeAt(s.steps, s.progress, false)
    end
    s.message, s.messageArg, s.messageArgs = nil, nil, nil
    save()
    return s.progress.showDone
end

-- Mark the step shown and move on. False (and the reason in s.message) when it can't: Looks bad with no note.
function RCW.mark(result, note)
    local s, step = RCW.s, RCW.step()
    if step == nil then return false end
    local ok, why = RC.mark(s.progress, step, result, note)
    if not ok then
        RCW.say(why)
        return false
    end
    RCW.go("next")
    return true
end

-- The report's lines, as things stand.
function RCW.reportLines()
    local s = RCW.s
    local info = { version = s.version, mod = J.version, alife = RC.alifeVersion(), mode = RC.mode(), date = RC.now(),
        player = RC.playerKey(s.player) }
    return RC.reportLines(info, s.steps, s.progress, function(k) return J.t(k) end)
end

function RCW.saveReport()
    local s = RCW.s
    if s == nil then return false end
    local ok = RC.writeReport(s.version, RCW.reportLines())
    RCW.say(ok and "IGUI_ALJ_RelCheck_Saved" or "IGUI_ALJ_RelCheck_SaveFailed", RC.reportFile(s.version))
    J.call(s.player, "setHaloNote", J.t(s.message, RC.reportFile(s.version)), 200, 220, 120, 300)
    return ok
end

-- ---------------------------------------------------------------- Set it up, Run test, Run all
-- A yes/no box; fn runs on yes, onNo (if any) on no. (The tests replace it.)
function RCW.confirm(text, fn, onNo)
    local w, h = 480, 220
    local dialog = ISModalDialog:new(getCore():getScreenWidth() / 2 - w / 2, getCore():getScreenHeight() / 2 - h / 2, w, h, text, true, nil,
        function(_, button)
            if button.internal == "YES" then fn() elseif type(onNo) == "function" then onNo() end
        end)
    dialog:initialise()
    dialog:addToUIManager()
    return dialog
end

-- What the confirmation lists: each setup that changes the world (one a line: the dialog splits on line breaks).
function RCW.confirmText(step)
    local parts = {}
    for _, id in ipairs(RC.confirmIds(step, J.isMultiplayer())) do parts[#parts + 1] = "- " .. J.t(RC.setups[id].hint) end
    return J.t("IGUI_ALJ_RelCheck_ConfirmSetup") .. "\n" .. table.concat(parts, "\n")
end

function RCW.setUp(confirmed)
    local s, step = RCW.s, RCW.step()
    if step == nil or #RC.setupIds(step) == 0 then return nil end
    if RCA.busy() then RCW.say("IGUI_ALJ_RelCheck_Busy") return nil end
    if RC.needsConfirm(step, J.isMultiplayer()) and confirmed ~= true then
        RCW.confirm(RCW.confirmText(step), function()
            if RCW.s == s and RCW.step() == step then RCW.setUp(true) RCW.refresh() end
        end)
        return "confirm"
    end
    RCW.say("IGUI_ALJ_RelCheck_SettingUp")
    RCA.runSetups(s.player, step, nil, function(job)
        s.did[step.id] = job.did
        local only = #job.did == 1 and job.did[1] or nil
        if only ~= nil then RCW.say(only.key, only.arg) else RCW.say("IGUI_ALJ_RelCheck_SetupFinished", #job.did) end
        RCW.refresh()
    end)
    return s.message
end

function RCW.runTest()
    local s, step = RCW.s, RCW.step()
    if step == nil or step.check == nil then return nil end
    if RCA.busy() then RCW.say("IGUI_ALJ_RelCheck_Busy") return nil end
    RCW.say("IGUI_ALJ_RelCheck_Testing")
    local job = RCA.runCheck(s.player, step, function(_, pass, evidence)
        s.did[step.id] = nil   -- (what the last Set it up did counts for this run only: the next one judges as it finds it)
        RC.markAuto(s.progress, step, pass, evidence)
        save()
        RCW.say((pass == RC.NOT_SET_UP and "IGUI_ALJ_RelCheck_TestNotSetUp") or (pass == true and "IGUI_ALJ_RelCheck_TestPassed") or "IGUI_ALJ_RelCheck_TestFailed")
        RCW.refresh()
    end, nil, s.did and s.did[step.id] or nil)
    if job == nil then RCW.say("IGUI_ALJ_RelCheck_NoTest") end
    return job
end

-- May Run all run the setups that change the world? Only on a single-player test save (the scenario test's own guard):
-- never on a world that matters.
function RCW.worldAllowed()
    if J.isMultiplayer() then return false end
    local S = J.ScenarioTest
    return S ~= nil and type(S.allowed) == "function" and S.allowed() == true
end

-- What Run all's question lists: each setup it would run that changes the world (one a line).
function RCW.runAllText(ids)
    local parts = {}
    for _, id in ipairs(ids) do parts[#parts + 1] = "- " .. J.t(RC.setups[id].hint) end
    return J.t("IGUI_ALJ_RelCheck_ConfirmRunAll") .. "\n" .. table.concat(parts, "\n") .. "\n" .. J.t("IGUI_ALJ_RelCheck_ConfirmRunAllChoice")
end

-- Run all, or Stop while it runs. withWorld: nil asks first (on a test save, when a setup would change the world), true
-- runs those setups too, false only the safe ones.
function RCW.runAll(withWorld)
    local s = RCW.s
    if s == nil then return nil end
    if RCA.busy() then
        RCA.stop()
        RCW.say("IGUI_ALJ_RelCheck_Stopped")
        return nil
    end
    if withWorld == nil and RCW.worldAllowed() then
        local ids = RC.worldChanges(RC.autoPlan(s.steps, true, true, RCW.skipFinished))
        if #ids > 0 then
            local function go(yes) if RCW.s == s and not RCA.busy() then RCW.runAll(yes) RCW.refresh() end end
            RCW.confirm(RCW.runAllText(ids), function() go(true) end, function() go(false) end)
            return "confirm"
        end
    end
    RCW.say("IGUI_ALJ_RelCheck_RunningAll")
    return RCA.runAll(s.player, s.steps, not J.isMultiplayer(), function(step, pass, evidence)
        local had = RC.markOf(s.progress, step)
        if had ~= nil and not RC.isAuto(had) then return end   -- (a mark made by hand stays; Run test on the step overrides it)
        RC.markAuto(s.progress, step, pass, evidence)
        save()
        RCW.refresh()
    end, function(all)
        s.allDone = all
        local passed, failed, left = 0, 0, 0
        for _, r in ipairs(all.results) do
            if not r.run or r.pass == RC.NOT_SET_UP then left = left + 1 elseif r.pass == true then passed = passed + 1 else failed = failed + 1 end
        end
        s.at = #s.steps + 1
        save()
        RCW.say("IGUI_ALJ_RelCheck_AllDone", passed, failed, left)
        RCW.refresh()
    end, nil, withWorld == true, RCW.skipFinished)
end

-- The line under the header while something runs.
function RCW.statusLine(now)
    now = now or J.nowMs()
    local all, job = RCA.all, RCA.active
    if all ~= nil then
        local title = all.current and all.current.step and J.t(all.current.step.title) or ""
        return J.t("IGUI_ALJ_RelCheck_AllProgress", all.done or 0, all.total or 0, title)
    end
    if job == nil then return nil end
    if job.kind == "setup" then return J.t("IGUI_ALJ_RelCheck_SettingUpN", math.min(job.i, #job.ids), #job.ids) end
    return J.t("IGUI_ALJ_RelCheck_TestingFor", math.floor((now - job.startMs) / 1000), math.floor((job.deadline - job.startMs) / 1000))
end

-- ---------------------------------------------------------------- the step's text
local function rgb(c) return string.format(" <RGB:%.2f,%.2f,%.2f> ", c[1], c[2], c[3]) end

local function markTone(mark)
    local c = St.colors
    if mark == nil then return c.dim end
    if mark.r == "good" or mark.r == "autopass" then return c.good end
    if mark.r == "bad" or mark.r == "autofail" then return c.bad end
    if mark.r == "notsetup" then return c.warn end
    return c.muted
end

-- The step as rich text: title, a multiplayer-only note, what to do, what should happen, what Set it up does (each
-- setup, single player only ones marked in multiplayer), what Run test checks, what Set it up did, and the mark so far.
-- Translated text goes through RC.plain (angle brackets are tags there).
function RCW.stepText(step, mark, singlePlayer, did)
    local c = St.colors
    local function t(k, ...) return RC.plain(J.t(k, ...)) end
    local out = { "<SIZE:medium> ", rgb(c.name), t(step.title), " <LINE> <SIZE:small> " }
    if step.mp then
        out[#out + 1] = rgb(c.warn) .. t(singlePlayer and "IGUI_ALJ_RelCheck_MpOnlySkip" or "IGUI_ALJ_RelCheck_MpOnly") .. " <LINE> "
    end
    out[#out + 1] = " <LINE> " .. rgb(c.accent) .. t("IGUI_ALJ_RelCheck_Todo") .. " <LINE> " .. rgb(c.text) .. t(step.todo) .. " <LINE> "
    out[#out + 1] = " <LINE> " .. rgb(c.accent) .. t("IGUI_ALJ_RelCheck_Expect") .. " <LINE> " .. rgb(c.text) .. t(step.expect) .. " <LINE> "
    local ids = RC.setupIds(step)
    if #ids > 0 then
        out[#out + 1] = " <LINE> " .. rgb(c.accent) .. t("IGUI_ALJ_RelCheck_SetupDoes") .. " <LINE> "
        for _, id in ipairs(ids) do
            local def = RC.setups[id]
            if def ~= nil then
                out[#out + 1] = rgb(c.muted) .. "- " .. t(def.hint) .. ((def.spOnly and not singlePlayer) and (" " .. t("IGUI_ALJ_RelCheck_SetupSpOnly")) or "")
                    .. (def.confirm and (" " .. t("IGUI_ALJ_RelCheck_AsksFirst")) or "") .. " <LINE> "
            end
        end
    end
    local check = step.check and RC.checks[step.check] or nil
    if check ~= nil then
        out[#out + 1] = " <LINE> " .. rgb(c.accent) .. t("IGUI_ALJ_RelCheck_TestDoes") .. " <LINE> " .. rgb(c.muted) .. t(check.hint)
            .. " " .. t("IGUI_ALJ_RelCheck_Kind_" .. check.kind, math.floor(RC.timeoutOf(step.check) / 1000)) .. " <LINE> "
    end
    if type(did) == "table" and #did > 0 then
        out[#out + 1] = " <LINE> " .. rgb(c.accent) .. t("IGUI_ALJ_RelCheck_SetupDid") .. " <LINE> "
        for _, d in ipairs(did) do out[#out + 1] = rgb(c.text) .. "- " .. RC.plain(RCW.text(d.key, { d.arg })) .. " <LINE> " end
    end
    if mark ~= nil then
        out[#out + 1] = " <LINE> " .. rgb(markTone(mark)) .. t("IGUI_ALJ_RelCheck_MarkedAs", J.t(RC.resultKeys[mark.r]))
            .. (mark.note ~= "" and (": " .. RC.plain(mark.note)) or "") .. " <LINE> "
    end
    return table.concat(out)
end

-- The summary as rich text: the counts, what the last Run all left for you, then each step with its mark and note.
function RCW.summaryText(steps, progress, allDone)
    local c = St.colors
    local n = RC.counts(steps, progress)
    local counts = (n.autopass + n.autofail + n.notsetup > 0) and J.t("IGUI_ALJ_RelCheck_CountsAuto", n.good, n.bad, n.skip, n.open, n.autopass, n.autofail, n.notsetup)
        or J.t("IGUI_ALJ_RelCheck_Counts", n.good, n.bad, n.skip, n.open)
    local out = { "<SIZE:medium> ", rgb(c.name), RC.plain(J.t("IGUI_ALJ_RelCheck_Summary")), " <LINE> <SIZE:small> ", rgb(c.text),
        RC.plain(counts), " <LINE> " }
    if type(allDone) == "table" then
        local left = {}
        for _, r in ipairs(allDone.results or {}) do
            if not r.run then left[#left + 1] = rgb(c.muted) .. r.at .. ". " .. RC.plain(J.t(r.step.title)) .. " - " .. RC.plain(J.t(r.why or "")) end
        end
        if #left > 0 then out[#out + 1] = " <LINE> " .. rgb(c.accent) .. RC.plain(J.t("IGUI_ALJ_RelCheck_LeftForYou")) .. " <LINE> " .. table.concat(left, " <LINE> ") .. " <LINE> " end
    end
    for i, step in ipairs(steps) do
        local m = RC.markOf(progress, step)
        local word = m == nil and J.t("IGUI_ALJ_RelCheck_NotDone") or J.t(RC.resultKeys[m.r])
        out[#out + 1] = " <LINE> " .. rgb(markTone(m)) .. i .. ". " .. RC.plain(word) .. "  " .. rgb(c.text) .. RC.plain(J.t(step.title))
        if m ~= nil and m.note ~= "" then out[#out + 1] = " <LINE> " .. rgb(c.muted) .. "    " .. RC.plain(m.note) end
    end
    return table.concat(out) .. " <LINE> "
end

-- ---------------------------------------------------------------- the window
-- Messages shown in the good colour (the rest: warnings, or the bad colour).
RCW.goodNews = { IGUI_ALJ_RelCheck_Saved = true, IGUI_ALJ_RelCheck_SetupDone_Traders = true, IGUI_ALJ_RelCheck_SetupDone_Tired = true,
    IGUI_ALJ_RelCheck_SetupDone_Zombies = true, IGUI_ALJ_RelCheck_SetupFinished = true, IGUI_ALJ_RelCheck_TestPassed = true,
    IGUI_ALJ_RelCheck_AllDone = true }
RCW.badNews = { IGUI_ALJ_RelCheck_NeedWhy = true, IGUI_ALJ_RelCheck_TestFailed = true }   -- (NOT SET UP is a warning)

local function player() return RCW.s and RCW.s.player or nil end

function RCW.saveGeom(window)
    local g = Geo.geometry(window or RCW.window)
    if g == nil then return false end
    local sig = Geo.sig(g)
    if sig == RCW.geomSaved then return false end
    RCW.geomSaved = sig
    return Geo.save(RCW.geomId, player(), g)
end

function RCW.close()
    local window = RCW.window
    if window == nil then return end
    pcall(RCW.saveGeom, window)
    pcall(function() window:removeFromUIManager() end)
    RCW.window = nil
    if not RCA.busy() then pcall(J.ReleaseCheckSetups.dropTempPreset) end   -- (no test can run on the made-up preset now)
end

local function show(el, on)
    if el ~= nil then J.call(el, "setVisible", on == true) end
end

-- Fill the window from the state: the step (or the summary), the note box, which buttons show.
function RCW.refresh()
    local s, c = RCW.s, RCW.ctl
    if s == nil or c == nil then return end
    local n = #s.steps
    local step = RCW.step()
    local summary = step == nil
    local mark = step and RC.markOf(s.progress, step) or nil
    c.body.text = summary and RCW.summaryText(s.steps, s.progress, s.allDone)
        or RCW.stepText(step, mark, not J.isMultiplayer(), s.did[step.id])
    J.call(c.body, "paginate")
    J.call(c.body, "setYScroll", 0)
    if not summary then J.call(c.note, "setText", (mark and not RC.isAuto(mark)) and mark.note or "") end
    show(c.setup, not summary and #RC.setupIds(step) > 0)
    show(c.test, not summary and step.check ~= nil and RCA.checks[step.check] ~= nil)
    J.call(c.all, "setTitle", J.t(RCA.all ~= nil and "IGUI_ALJ_RelCheck_Stop" or "IGUI_ALJ_RelCheck_RunAll"))
    for _, el in ipairs({ c.note, c.good, c.bad, c.skip }) do show(el, not summary) end
    J.call(c.back, "setEnable", RC.prevShown(s.steps, s.progress, s.at, showDone()) ~= s.at)
    J.call(c.next, "setEnable", not summary)
    J.call(c.summary, "setEnable", not summary)
    J.call(c.done, "setTitle", RCW.doneTitle())
    RCW.header = summary and J.t("IGUI_ALJ_RelCheck_Summary") or RCW.counter()
end

-- "Step n of m": with finished steps hidden, n and m count the steps shown, and "k finished hidden" when there are any.
function RCW.counter()
    local s = RCW.s
    if showDone() then return J.t("IGUI_ALJ_RelCheck_StepOf", s.at, #s.steps) end
    local pos = RC.position(s.steps, s.progress, s.at, false)
    if pos.hidden > 0 then return J.t("IGUI_ALJ_RelCheck_StepOfHidden", pos.at or 0, pos.total, pos.hidden) end
    return J.t("IGUI_ALJ_RelCheck_StepOf", pos.at or 0, pos.total)
end

function RCW.doneTitle()
    return J.t("IGUI_ALJ_RelCheck_ShowDone", J.t(showDone() and "IGUI_ALJ_RelCheck_On" or "IGUI_ALJ_RelCheck_Off"))
end

function RCW.prerender(window)
    J.Chrome15.windowPre(window)   -- (the game's frame, or A-Life 1.5's plate and title)
    local s, cl = RCW.s, St.colors
    local top = window:titleBarHeight()
    if RCW.header then window:drawText(RCW.header, RCW.pad, top + 6, cl.name[1], cl.name[2], cl.name[3], 1, UIFont.Small) end
    local status = RCW.statusLine()
    if status ~= nil then
        window:drawText(status, RCW.pad, top + 24, cl.accent[1], cl.accent[2], cl.accent[3], 1, UIFont.Small)
    elseif s and s.message then
        local tone = RCW.goodNews[s.message] and cl.good or (RCW.badNews[s.message] and cl.bad or cl.warn)
        window:drawText(RCW.text(s.message, s.messageArgs), RCW.pad, top + 24, tone[1], tone[2], tone[3], 1, UIFont.Small)
    end
    if RCW.ctl and RCW.step() ~= nil then
        local note = RCW.ctl.note
        window:drawText(J.t("IGUI_ALJ_RelCheck_NoteLabel"), RCW.pad, note.y - 18, cl.muted[1], cl.muted[2], cl.muted[3], 1, UIFont.Small)
    end
    if RCW.ctl and RCW.allShown ~= (RCA.all ~= nil) then
        RCW.allShown = RCA.all ~= nil
        J.call(RCW.ctl.all, "setTitle", J.t(RCW.allShown and "IGUI_ALJ_RelCheck_Stop" or "IGUI_ALJ_RelCheck_RunAll"))
    end
    if not Geo.dragging(window) then pcall(RCW.saveGeom, window) end
end

function RCW.open(p, version)
    version = version or RC.current()
    if version == nil then return nil end
    RCW.close()
    St.refresh()
    RCW.begin(p, version)
    local screenW, screenH = getCore():getScreenWidth(), getCore():getScreenHeight()
    local w, h = RCW.w, RCW.h
    local g = Geo.restore(Geo.read(RCW.geomId, p), w, h, screenW, screenH)
        or { x = math.floor(math.max(0, (screenW - w) / 2)), y = math.floor(math.max(0, (screenH - h) / 2)), w = w, h = h }
    g.w, g.h = w, h
    RCW.geomSaved = Geo.sig(g)
    local window = ISCollapsableWindow:new(g.x, g.y, w, h)
    window:initialise()
    J.call(window, "setResizable", false)
    window:setTitle(J.t("IGUI_ALJ_RelCheck_Title", version))
    St.window(window)
    window.close = function() RCW.close() end
    window.prerender = RCW.prerender
    local pad, gap, bh = RCW.pad, RCW.gap, RCW.btnH
    local top = window:titleBarHeight() + 44
    local c = {}
    -- from the bottom up: the move row, the mark row, the note box (its label above it), Set it up / Run test / Run all
    local navY = h - pad - bh
    local markY = navY - gap - bh
    local noteY = markY - gap - bh
    local setupY = noteY - 22 - bh
    local bodyH = setupY - gap - top
    local function button(x, y, bw, key, fn, primary)
        local b = ISButton:new(x, y, bw, bh, J.t(key), RCW, function() fn() RCW.refresh() end)
        b:initialise()
        St.button(b, primary)
        window:addChild(b)
        return b
    end
    c.body = ISRichTextPanel:new(pad, top, w - 2 * pad, bodyH)
    c.body:initialise()
    c.body.autosetheight = false
    c.body.clip = true
    c.body:setMargins(10, 8, 10, 8)
    St.panel(c.body)
    c.body.background = true
    window:addChild(c.body)
    J.call(c.body, "addScrollBars")
    local aw = RCW.actionW
    c.setup = button(pad, setupY, aw, "IGUI_ALJ_RelCheck_SetUp", function() RCW.setUp() end)
    c.test = button(pad + aw + gap, setupY, aw, "IGUI_ALJ_RelCheck_RunTest", function() RCW.runTest() end)
    c.all = button(pad + 2 * (aw + gap), setupY, w - 2 * pad - 2 * (aw + gap), "IGUI_ALJ_RelCheck_RunAll", function() RCW.runAll() end)
    -- Show finished steps: right of the step counter, above the message line
    c.done = button(w - pad - RCW.doneW, window:titleBarHeight() + 2, RCW.doneW, "IGUI_ALJ_RelCheck_ShowDone", function() RCW.toggleDone() end)
    J.call(c.done, "setHeight", RCW.doneH)
    c.note = ISTextEntryBox:new("", pad, noteY, w - 2 * pad, bh)
    c.note:initialise()
    c.note:instantiate()
    J.call(c.note, "setPlaceholderText", J.t("IGUI_ALJ_RelCheck_NoteHint"))
    St.entry(c.note)
    window:addChild(c.note)
    local third = math.floor((w - 2 * pad - 2 * gap) / 3)
    local function noteText() return c.note:getText() end
    c.good = button(pad, markY, third, "IGUI_ALJ_RelCheck_Good", function() RCW.mark("good", noteText()) end, true)
    c.bad = button(pad + third + gap, markY, third, "IGUI_ALJ_RelCheck_Bad", function() RCW.mark("bad", noteText()) end, true)
    c.skip = button(pad + 2 * (third + gap), markY, w - 2 * pad - 2 * (third + gap), "IGUI_ALJ_RelCheck_Skip", function() RCW.mark("skip", noteText()) end)
    local quarter = math.floor((w - 2 * pad - 3 * gap) / 4)
    c.back = button(pad, navY, quarter, "IGUI_ALJ_RelCheck_Back", function() RCW.go("back") end)
    c.next = button(pad + quarter + gap, navY, quarter, "IGUI_ALJ_RelCheck_Next", function() RCW.go("next") end)
    c.summary = button(pad + 2 * (quarter + gap), navY, quarter, "IGUI_ALJ_RelCheck_ToSummary", function() RCW.go("summary") end)
    c.report = button(pad + 3 * (quarter + gap), navY, w - 2 * pad - 3 * (quarter + gap), "IGUI_ALJ_RelCheck_SaveReport", function() RCW.saveReport() end, true)
    RCW.ctl, RCW.window = c, window
    RCW.allShown = nil
    window:addToUIManager()
    RCW.refresh()
    return window
end

return RCW
