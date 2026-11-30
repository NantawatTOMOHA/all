-- Admin: [A-Life Jimmy] > Debug > Self-test: run it, wound the nearest NPC for Medical Check,
-- or undo the test's changes (shared Services/SelfTest.lua). Single player also gets the destructive
-- scenario test (Services/ScenarioTest.lua) and the full test (Services/FullTest.lua and its stations). Both get the
-- release check (Services/ReleaseCheckWindow.lua): a guided manual test of what this release adds.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Menu"
require "ProjectALifeJimmy/Services/SelfTest"
require "ProjectALifeJimmy/Services/ScenarioTest"
require "ProjectALifeJimmy/Services/FullTest"
require "ProjectALifeJimmy/Services/FullTestBase"
require "ProjectALifeJimmy/Services/FullTestPaths"
require "ProjectALifeJimmy/Services/FullTestTrips"
require "ProjectALifeJimmy/Services/FullTestBreach"
require "ProjectALifeJimmy/Services/FullTestLife"
require "ProjectALifeJimmy/Services/FullTestDaily"
require "ProjectALifeJimmy/Services/FullTestPeople"
require "ProjectALifeJimmy/Services/FullTestRest"
require "ProjectALifeJimmy/Services/FullTestChecks"
require "ProjectALifeJimmy/Services/FullTestRelease"
require "ProjectALifeJimmy/Services/ReleaseCheckWindow"
local J = ProjectALifeJimmy

-- A yes/no box; fn runs on yes.
local function confirm(text, fn)
    local w, h = 460, 190
    local dialog = ISModalDialog:new(getCore():getScreenWidth() / 2 - w / 2, getCore():getScreenHeight() / 2 - h / 2, w, h, text, true, nil,
        function(_, button) if button.internal == "YES" then fn() end end)
    dialog:initialise()
    dialog:addToUIManager()
end

-- The test base (the scenario's setup only) changes the world for good too: ask first.
local function confirmSetup(player)
    confirm(J.t("IGUI_ALJ_Scenario_SetupConfirm", J.ScenarioTest.saveName()), function() J.ScenarioTest.setup(player) end)
end

-- The scenario test changes the world for good: ask first (it also refuses outside a test save).
local function confirmScenario(player)
    confirm(J.t("IGUI_ALJ_Scenario_Confirm", J.ScenarioTest.saveName()), function() J.ScenarioTest.start(player) end)
end

-- The full test: all stations, one station, resume, stop, clean up.
local function fullTestMenu(sub, player)
    local F = J.FullTest
    if F.running() then
        sub:addOption(J.t("ContextMenu_ALJ_FullTest_Stop"), player, function(p) F.stop(p) end)
        return
    end
    local minutes = F.minutes(F.plan({}))
    sub:addOption(J.t("ContextMenu_ALJ_FullTest_Run", minutes), player, function(p)
        confirm(J.t("IGUI_ALJ_FullTest_Confirm", J.ScenarioTest.saveName(), minutes), function() F.start(p) end)
    end)
    local retest = { stations = F.retestStations }
    sub:addOption(J.t(F.retestKey), player, function(p)
        local m = F.minutes(F.plan(retest))
        confirm(J.t("IGUI_ALJ_FullTest_Confirm", J.ScenarioTest.saveName(), m), function() F.start(p, retest) end)
    end)
    local option = sub:addOption(J.t("ContextMenu_ALJ_FullTest_Stations"))
    local stations = ISContextMenu:getNew(sub)
    sub:addSubMenu(option, stations)
    for _, st in ipairs(F.normal()) do
        stations:addOption(J.t(st.nameKey), player, function(p)
            local m = F.minutes(F.plan({ only = st.id }))
            confirm(J.t("IGUI_ALJ_FullTest_ConfirmStation", J.t(st.nameKey), J.ScenarioTest.saveName(), m), function() F.start(p, { only = st.id }) end)
        end)
    end
    local nextStation = F.resumeNext()
    if nextStation then
        sub:addOption(J.t("ContextMenu_ALJ_FullTest_Resume", J.t(nextStation.nameKey)), player, function(p) F.start(p, { resume = true }) end)
    end
    sub:addOption(J.t("ContextMenu_ALJ_FullTest_Cleanup"), player, function(p) F.cleanup(p) end)
end

J.Menu.provide(90, function(ctx)
    local debug = ctx.debug()
    if debug == nil then return end
    local option = debug:addOption(J.t("ContextMenu_ALJ_SelfTest_Menu"))
    local sub = ISContextMenu:getNew(debug)
    debug:addSubMenu(option, sub)
    sub:addOption(J.t("ContextMenu_ALJ_SelfTest_Run"), ctx.player, function(p) J.SelfTest.start(p) end)
    sub:addOption(J.t("ContextMenu_ALJ_SelfTest_Wound"), ctx.player, function(p) J.SelfTest.woundNearest(p) end)
    sub:addOption(J.t("ContextMenu_ALJ_SelfTest_Undo"), ctx.player, function(p) J.SelfTest.undo(p) end)
    for _, version in ipairs(J.ReleaseChecks.offered()) do
        sub:addOption(J.t("ContextMenu_ALJ_SelfTest_ReleaseCheck", version), ctx.player, function(p) J.ReleaseCheckWindow.open(p, version) end)
    end
    if not J.isMultiplayer() then
        sub:addOption(J.t("ContextMenu_ALJ_SelfTest_SetupBase"), ctx.player, confirmSetup)
        sub:addOption(J.t("ContextMenu_ALJ_SelfTest_Scenario"), ctx.player, confirmScenario)
        sub:addOption(J.t("ContextMenu_ALJ_SelfTest_ScenarioCleanup"), ctx.player, function(p) J.ScenarioTest.cleanup(p) end)
        fullTestMenu(sub, ctx.player)
    end
end)
