-- Release check: a guided manual test of what a release adds, run by the developer before uploading (admin:
-- [A-Life Jimmy] > Debug > Self-test > Release check <version>, window in client Services/ReleaseCheckWindow.lua).
-- The steps are data, one list per version: { id, title, todo, expect, setup, check, mp = true for multiplayer-only }.
--   setup  a RC.setups id or a list of them, run in order by "Set it up" (client Services/ReleaseCheckSetups.lua): it
--          stages the step with our debug machinery (the test base, the clock, spawns, items, a tired or wounded resident)
--          and the window lists what each one did.
--   check  a RC.checks id: "Run test" (client Services/ReleaseCheckAuto.lua) reads the game's state and marks the step
--          AUTO PASS or AUTO FAIL with what it saw as the note, or NOT SET UP when what it needs isn't there (no resident
--          trader, no standing, a setup that couldn't stage it): that's no verdict, the step stays to do; Looks good / bad
--          still overrides it.
-- Texts are keys (IG_UI.json). Progress is kept per version in Zomboid/Lua/alj_release_check_progress.txt, written under the
-- character who made each mark but read as one for the release (a world, and its character, can be thrown away between
-- steps: step 1 asks for a fresh start), the report goes to
-- Zomboid/Lua/alj_release_check_<version>.txt. Everything here is plain functions on plain tables, so the tests can drive
-- it without the game.

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local RC = J.ReleaseChecks or {}
J.ReleaseChecks = RC

RC.progressFile = "alj_release_check_progress.txt"
RC.results = { "good", "bad", "skip", "autopass", "autofail", "notsetup" }
RC.resultKeys = { good = "IGUI_ALJ_RelCheck_Good", bad = "IGUI_ALJ_RelCheck_Bad", skip = "IGUI_ALJ_RelCheck_Skip",
    autopass = "IGUI_ALJ_RelCheck_AutoPass", autofail = "IGUI_ALJ_RelCheck_AutoFail", notsetup = "IGUI_ALJ_RelCheck_NotSetUp" }
RC.reportWords = { good = "LOOKS GOOD", bad = "LOOKS BAD", skip = "skipped", autopass = "AUTO PASS", autofail = "AUTO FAIL",
    notsetup = "NOT SET UP" }
-- What a test's verdict returns (instead of true / false) when its precondition isn't there: RC.markAuto marks it NOT SET UP.
RC.NOT_SET_UP = "notsetup"

-- The "Set it up" helpers a step may name, in the order it lists them (the client runs them: ReleaseCheckSetups.lua).
--   hint     what it does, shown with the step
--   confirm  it changes the world in a way that sticks (the clock, a teleport, spawns, wounds, store contents): the window
--            asks first, and "Run all automatic tests" runs it only on a test save, after asking once for all of them
--   spOnly   it works only in single player: in multiplayer it's skipped, and says so
RC.setups = {
    testbase = { hint = "IGUI_ALJ_RelCheck_Setup_TestBase", spOnly = true, confirm = true },
    night = { hint = "IGUI_ALJ_RelCheck_Setup_Night", confirm = true },
    day = { hint = "IGUI_ALJ_RelCheck_Setup_Day", confirm = true },
    traders = { hint = "IGUI_ALJ_RelCheck_Setup_Traders" },
    hostiles = { hint = "IGUI_ALJ_RelCheck_Setup_Hostiles", confirm = true },
    zombies = { hint = "IGUI_ALJ_RelCheck_Setup_Zombies", spOnly = true, confirm = true },
    quarters = { hint = "IGUI_ALJ_RelCheck_Setup_Quarters", spOnly = true, confirm = true },
    home = { hint = "IGUI_ALJ_RelCheck_Setup_Home", spOnly = true, confirm = true },
    away = { hint = "IGUI_ALJ_RelCheck_Setup_Away", spOnly = true, confirm = true },
    tired = { hint = "IGUI_ALJ_RelCheck_Setup_Tired" },
    vitamins = { hint = "IGUI_ALJ_RelCheck_Setup_Vitamins" },
    follow = { hint = "IGUI_ALJ_RelCheck_Setup_Follow", spOnly = true },
    radio = { hint = "IGUI_ALJ_RelCheck_Setup_Radio" },
    equip_kit = { hint = "IGUI_ALJ_RelCheck_Setup_EquipKit" },
    equip_bag = { hint = "IGUI_ALJ_RelCheck_Setup_EquipBag" },
    vest = { hint = "IGUI_ALJ_RelCheck_Setup_Vest" },
    gun = { hint = "IGUI_ALJ_RelCheck_Setup_Gun" },
    neutral_npc = { hint = "IGUI_ALJ_RelCheck_Setup_NeutralNpc", confirm = true },
    creator_npc = { hint = "IGUI_ALJ_RelCheck_Setup_CreatorNpc", confirm = true },
    dry_gun = { hint = "IGUI_ALJ_RelCheck_Setup_DryGun", spOnly = true, confirm = true },
    medical_store = { hint = "IGUI_ALJ_RelCheck_Setup_MedicalStore", confirm = true },
    wound_resident = { hint = "IGUI_ALJ_RelCheck_Setup_WoundResident", confirm = true },
    down_resident = { hint = "IGUI_ALJ_RelCheck_Setup_DownResident", spOnly = true, confirm = true },
    hurt_me = { hint = "IGUI_ALJ_RelCheck_Setup_HurtMe", spOnly = true, confirm = true },
    rep_snapshot = { hint = "IGUI_ALJ_RelCheck_Setup_RepSnapshot" },
    make_medic = { hint = "IGUI_ALJ_RelCheck_Setup_MakeMedic", confirm = true },
    make_stealth = { hint = "IGUI_ALJ_RelCheck_Setup_MakeStealth", spOnly = true, confirm = true },
    -- the release check's own hostile spawn removed and the base alarm ended: a step after the base alarm's starts calm
    calm = { hint = "IGUI_ALJ_RelCheck_Setup_Calm", confirm = true },
    -- "Call the medic" made for you, as the right-click entry does (after hurt_me)
    call_medic = { hint = "IGUI_ALJ_RelCheck_Setup_CallMedic", confirm = true },
    standing = { hint = "IGUI_ALJ_RelCheck_Setup_Standing", confirm = true },
    trader_stay = { hint = "IGUI_ALJ_RelCheck_Setup_TraderStay", confirm = true },
    to_neutral = { hint = "IGUI_ALJ_RelCheck_Setup_ToNeutral", spOnly = true, confirm = true },
    -- 0.7.6: a refugee party sent now (the traders' debug command: the beds count, the roll and the hours don't)
    refugees = { hint = "IGUI_ALJ_RelCheck_Setup_Refugees", confirm = true },
    -- the quartermaster (0.8.0): a drop box with things to sort, a quartermaster at work, rotten food
    dropbox = { hint = "IGUI_ALJ_RelCheck_Setup_Dropbox", confirm = true },
    quartermaster = { hint = "IGUI_ALJ_RelCheck_Setup_Quartermaster", confirm = true },
    rotten_food = { hint = "IGUI_ALJ_RelCheck_Setup_RottenFood", confirm = true },
    -- jobs (0.8.0): a tool in the Tools store, a resident at work at a job now
    axe = { hint = "IGUI_ALJ_RelCheck_Setup_Axe", confirm = true },
    saw = { hint = "IGUI_ALJ_RelCheck_Setup_Saw", confirm = true },
    watering_can = { hint = "IGUI_ALJ_RelCheck_Setup_WateringCan", confirm = true },
    woodcutter = { hint = "IGUI_ALJ_RelCheck_Setup_Woodcutter", confirm = true },
    carpenter = { hint = "IGUI_ALJ_RelCheck_Setup_Carpenter", confirm = true },
    forager = { hint = "IGUI_ALJ_RelCheck_Setup_Forager", confirm = true },
    farmer = { hint = "IGUI_ALJ_RelCheck_Setup_Farmer", confirm = true },
    -- 0.8.0: the resident nearest you dying of thirst (Needs at 100: it costs health until the next game hour's tick)
    thirsty = { hint = "IGUI_ALJ_RelCheck_Setup_Thirsty", confirm = true },
    -- 0.8.0: a message of ours shown the way the server's are (J.showNotice: A-Life 1.5's journal, else a halo note)
    jeem_notice = { hint = "IGUI_ALJ_RelCheck_Setup_JeemNotice" },
}

-- The automatic tests a step may name ("Run test": ReleaseCheckAuto.lua RCA.checks has each one's reading and verdict).
--   hint       what it checks, shown with the step
--   kind       "state": it reads how things are once the step is set up (Run all runs it);
--              "after": it reads the result of what you did (do the step, then Run test; Run all leaves it);
--              "watch": it watches while you do the step (Run test, then do it; Run all leaves it)
--   timeoutMs  how long it keeps looking (real time) before it fails; a watch's whole window
--   bare       it means something without its step's setup, so Run all runs it even when that setup needs asking
--   longestMs  a test that may keep looking past timeoutMs while what it waits on says it's still coming (the door trader
--              while A-Life loads its visitors: VisitsDoor's wait, then our walk-up) stops at this at the latest
RC.checks = {
    features = { hint = "IGUI_ALJ_RelCheck_Check_Features", kind = "state", bare = true, timeoutMs = 20000 },
    house_base = { hint = "IGUI_ALJ_RelCheck_Check_HouseBase", kind = "after" },
    trader_visit = { hint = "IGUI_ALJ_RelCheck_Check_TraderVisit", kind = "state", timeoutMs = 180000, longestMs = 600000 },
    alarm = { hint = "IGUI_ALJ_RelCheck_Check_Alarm", kind = "state", timeoutMs = 180000 },
    beds = { hint = "IGUI_ALJ_RelCheck_Check_Beds", kind = "state", timeoutMs = 150000 },
    no_aim = { hint = "IGUI_ALJ_RelCheck_Check_NoAim", kind = "watch", timeoutMs = 30000 },
    tower_guard = { hint = "IGUI_ALJ_RelCheck_Check_TowerGuard", kind = "watch", timeoutMs = 60000 },
    tower_shot = { hint = "IGUI_ALJ_RelCheck_Check_TowerShot", kind = "watch", timeoutMs = 90000 },
    follow_jog15 = { hint = "IGUI_ALJ_RelCheck_Check_FollowJog15", kind = "watch", timeoutMs = 60000 },
    rearm = { hint = "IGUI_ALJ_RelCheck_Check_Rearm", kind = "state", timeoutMs = 120000 },
    caffeine = { hint = "IGUI_ALJ_RelCheck_Check_Caffeine", kind = "after", timeoutMs = 30000 },
    escort = { hint = "IGUI_ALJ_RelCheck_Check_Escort", kind = "watch", timeoutMs = 45000 },
    lost = { hint = "IGUI_ALJ_RelCheck_Check_Lost", kind = "state", bare = true },
    night_lights = { hint = "IGUI_ALJ_RelCheck_Check_NightLights", kind = "state", timeoutMs = 20000 },
    creator_name = { hint = "IGUI_ALJ_RelCheck_Check_CreatorName", kind = "state", timeoutMs = 60000 },
    options = { hint = "IGUI_ALJ_RelCheck_Check_Options", kind = "state", bare = true },
    radio_status = { hint = "IGUI_ALJ_RelCheck_Check_RadioStatus", kind = "after", timeoutMs = 60000 },
    radio_come = { hint = "IGUI_ALJ_RelCheck_Check_RadioCome", kind = "after", timeoutMs = 300000 },
    radio_alarm = { hint = "IGUI_ALJ_RelCheck_Check_RadioAlarm", kind = "after", timeoutMs = 60000 },
    equip_lent = { hint = "IGUI_ALJ_RelCheck_Check_EquipLent", kind = "after" },
    equip_back = { hint = "IGUI_ALJ_RelCheck_Check_EquipBack", kind = "after", timeoutMs = 60000 },
    vest_armor = { hint = "IGUI_ALJ_RelCheck_Check_VestArmor", kind = "after" },
    home_calm = { hint = "IGUI_ALJ_RelCheck_Check_HomeCalm", kind = "state", timeoutMs = 30000 },
    wake_home = { hint = "IGUI_ALJ_RelCheck_Check_WakeHome", kind = "watch", timeoutMs = 480000 },
    road_names = { hint = "IGUI_ALJ_RelCheck_Check_RoadNames", kind = "after", timeoutMs = 30000 },
    base_edge = { hint = "IGUI_ALJ_RelCheck_Check_BaseEdge", kind = "watch", timeoutMs = 120000 },
    onerep_parts = { hint = "IGUI_ALJ_RelCheck_Check_OneRepParts", kind = "state", bare = true },
    onerep_carried = { hint = "IGUI_ALJ_RelCheck_Check_OneRepCarried", kind = "after" },
    onerep_hit = { hint = "IGUI_ALJ_RelCheck_Check_OneRepHit", kind = "after", timeoutMs = 15000 },
    onerep_kept = { hint = "IGUI_ALJ_RelCheck_Check_OneRepKept", kind = "after" },
    onerep_off = { hint = "IGUI_ALJ_RelCheck_Check_OneRepOff", kind = "after" },
    rt_joined = { hint = "IGUI_ALJ_RelCheck_Check_RtJoined", kind = "after" },
    rt_stall = { hint = "IGUI_ALJ_RelCheck_Check_RtStall", kind = "state", timeoutMs = 120000 },
    rt_credit = { hint = "IGUI_ALJ_RelCheck_Check_RtCredit", kind = "after" },
    rt_off = { hint = "IGUI_ALJ_RelCheck_Check_RtOff", kind = "after" },
    disarmed = { hint = "IGUI_ALJ_RelCheck_Check_Disarmed", kind = "after" },
    medic_treated = { hint = "IGUI_ALJ_RelCheck_Check_MedicTreated", kind = "state", timeoutMs = 180000 },
    -- 0.8.0, A-Life 1.5: each says NOT SET UP (needs A-Life 1.5) on 1.4.6
    ui2_talk = { hint = "IGUI_ALJ_RelCheck_Check_Ui2Talk", kind = "watch", timeoutMs = 90000 },
    journal_notice = { hint = "IGUI_ALJ_RelCheck_Check_JournalNotice", kind = "watch", timeoutMs = 30000 },
    menu_place = { hint = "IGUI_ALJ_RelCheck_Check_MenuPlace", kind = "after", bare = true },
    medic_me = { hint = "IGUI_ALJ_RelCheck_Check_MedicMe", kind = "state", timeoutMs = 180000 },
    relay_admin = { hint = "IGUI_ALJ_RelCheck_Check_RelayAdmin", kind = "state", bare = true },
    trade_blocked = { hint = "IGUI_ALJ_RelCheck_Check_TradeBlocked", kind = "state", timeoutMs = 30000 },
    refugee_party = { hint = "IGUI_ALJ_RelCheck_Check_RefugeeParty", kind = "state", timeoutMs = 60000 },
    refugee_taken = { hint = "IGUI_ALJ_RelCheck_Check_RefugeeTaken", kind = "after", timeoutMs = 30000 },
    alife15_ours = { hint = "IGUI_ALJ_RelCheck_Check_Alife15Ours", kind = "state", timeoutMs = 20000 },
    refugee_away = { hint = "IGUI_ALJ_RelCheck_Check_RefugeeAway", kind = "after", timeoutMs = 30000 },
    refugee_door = { hint = "IGUI_ALJ_RelCheck_Check_RefugeeDoor", kind = "watch", timeoutMs = 300000 },
    -- 0.8.1, A-Life 1.5's Journal: each says NOT SET UP (needs A-Life 1.5) on 1.4.6; journal_fallback the other way round
    journal_tab = { hint = "IGUI_ALJ_RelCheck_Check_JournalTab", kind = "state", timeoutMs = 20000 },
    journal_home = { hint = "IGUI_ALJ_RelCheck_Check_JournalSection", kind = "state", timeoutMs = 20000 },
    journal_people = { hint = "IGUI_ALJ_RelCheck_Check_JournalSection", kind = "state", timeoutMs = 20000 },
    journal_schedule = { hint = "IGUI_ALJ_RelCheck_Check_JournalSection", kind = "state", timeoutMs = 20000 },
    journal_bases = { hint = "IGUI_ALJ_RelCheck_Check_JournalSection", kind = "state", timeoutMs = 20000 },
    journal_missions = { hint = "IGUI_ALJ_RelCheck_Check_JournalSection", kind = "state", timeoutMs = 20000 },
    journal_reputation = { hint = "IGUI_ALJ_RelCheck_Check_JournalSection", kind = "state", timeoutMs = 20000 },
    journal_news = { hint = "IGUI_ALJ_RelCheck_Check_JournalSection", kind = "state", timeoutMs = 20000 },
    journal_size = { hint = "IGUI_ALJ_RelCheck_Check_JournalSize", kind = "state", timeoutMs = 20000 },
    journal_fallback = { hint = "IGUI_ALJ_RelCheck_Check_JournalFallback", kind = "state", timeoutMs = 20000 },
    journal_portrait = { hint = "IGUI_ALJ_RelCheck_Check_JournalPortrait", kind = "state", timeoutMs = 20000 },
    qm_sorted = { hint = "IGUI_ALJ_RelCheck_Check_QmSorted", kind = "state", timeoutMs = 240000 },
    qm_kept = { hint = "IGUI_ALJ_RelCheck_Check_QmKept", kind = "watch", timeoutMs = 90000 },
    qm_composted = { hint = "IGUI_ALJ_RelCheck_Check_QmComposted", kind = "state", timeoutMs = 240000 },
    work_tool = { hint = "IGUI_ALJ_RelCheck_Check_WorkTool", kind = "state", timeoutMs = 240000 },
}
-- ---------------------------------------------------------------- the clock
-- The game's world hours (GameTime.getWorldAgeHours, read from the jar): nights survived x 24 plus the hours since 07:00.
-- setTimeOfDay alone changes only the time of day, so a clock set to an earlier hour moved the world back in time, and
-- every timer kept in world hours with it: an alarm raised at 23:10 and the clock set back to 23:00 ran ten minutes
-- longer, and Run all's "day" after a night step (or putting the clock back at the end) left a 15-minute alarm up for
-- the next 13 hours. The night only moves the clock forward: an earlier hour is the next day's (nights survived + 1),
-- as if the time had passed. A clock already within `within` hours past the hour is left as it is.
function RC.worldAge(nights, hour)
    hour = tonumber(hour) or 0
    return (tonumber(nights) or 0) * 24 + (hour >= 7 and hour - 7 or hour + 17)
end

-- What setting the clock to `hour` takes from (tod, nights): "keep" (already there, within `within`), "set" (later
-- today: the time of day alone), or "next" (earlier: the time of day, and nights survived + 1).
function RC.clockPlan(tod, nights, hour, within)
    tod, hour = tonumber(tod), tonumber(hour)
    if tod == nil or hour == nil then return "set" end
    local w = tonumber(within) or 0
    if w > 0 and J.mod(tod - hour, 24) < w then return "keep" end
    if RC.worldAge(nights, hour) < RC.worldAge(nights, tod) then return "next" end
    return "set"
end

-- Set the clock on this machine's GameTime by RC.clockPlan. Returns the plan ("keep", "set", "next"), or nil when there's
-- no game time.
function RC.setClock(hour, within)
    if type(getGameTime) ~= "function" then return nil end
    local ok, gt = pcall(getGameTime)
    if not ok or gt == nil then return nil end
    local _, tod = J.call(gt, "getTimeOfDay")
    local _, nights = J.call(gt, "getNightsSurvived")
    local plan = RC.clockPlan(tod, nights, hour, within)
    if plan == "keep" then return plan end
    if plan == "next" then J.call(gt, "setNightsSurvived", (tonumber(nights) or 0) + 1) end
    J.call(gt, "setTimeOfDay", hour)
    return plan
end

RC.checkTimeoutMs = 5000   -- a check that names no timeout looks this long
RC.kinds = { state = true, after = true, watch = true }

-- A step's setups as a list (none: empty).
function RC.setupIds(step)
    local s = type(step) == "table" and step.setup or nil
    if type(s) == "string" then return { s } end
    if type(s) ~= "table" then return {} end
    local out = {}
    for _, id in ipairs(s) do out[#out + 1] = id end
    return out
end

-- The step's setups that ask first (in multiplayer, not the single-player-only ones: they're skipped there).
function RC.confirmIds(step, multiplayer)
    local out = {}
    for _, id in ipairs(RC.setupIds(step)) do
        local def = RC.setups[id]
        if def ~= nil and def.confirm and not (def.spOnly and multiplayer) then out[#out + 1] = id end
    end
    return out
end

function RC.needsConfirm(step, multiplayer) return #RC.confirmIds(step, multiplayer) > 0 end

RC.versions = {
    ["0.7.1"] = {
        { id = "load", title = "IGUI_ALJ_RelCheck_071_Load_Title", todo = "IGUI_ALJ_RelCheck_071_Load_Todo",
            expect = "IGUI_ALJ_RelCheck_071_Load_Expect", setup = "testbase", check = "features" },
        { id = "house_base", title = "IGUI_ALJ_RelCheck_071_HouseBase_Title", todo = "IGUI_ALJ_RelCheck_071_HouseBase_Todo",
            expect = "IGUI_ALJ_RelCheck_071_HouseBase_Expect", check = "house_base" },
        { id = "door_trader", title = "IGUI_ALJ_RelCheck_071_DoorTrader_Title", todo = "IGUI_ALJ_RelCheck_071_DoorTrader_Todo",
            expect = "IGUI_ALJ_RelCheck_071_DoorTrader_Expect", setup = { "day", "traders" }, check = "trader_visit" },
        { id = "trade_talk", title = "IGUI_ALJ_RelCheck_071_TradeTalk_Title", todo = "IGUI_ALJ_RelCheck_071_TradeTalk_Todo",
            expect = "IGUI_ALJ_RelCheck_071_TradeTalk_Expect", setup = "neutral_npc" },
        { id = "base_alarm", title = "IGUI_ALJ_RelCheck_071_BaseAlarm_Title", todo = "IGUI_ALJ_RelCheck_071_BaseAlarm_Todo",
            expect = "IGUI_ALJ_RelCheck_071_BaseAlarm_Expect", setup = { "night", "hostiles" }, check = "alarm" },
        { id = "beds", title = "IGUI_ALJ_RelCheck_071_Beds_Title", todo = "IGUI_ALJ_RelCheck_071_Beds_Todo",
            expect = "IGUI_ALJ_RelCheck_071_Beds_Expect", setup = { "night", "calm", "quarters" }, check = "beds" },
        { id = "resident_talk", title = "IGUI_ALJ_RelCheck_071_ResidentTalk_Title", todo = "IGUI_ALJ_RelCheck_071_ResidentTalk_Todo",
            expect = "IGUI_ALJ_RelCheck_071_ResidentTalk_Expect", setup = "home" },
        { id = "no_gun_raise", title = "IGUI_ALJ_RelCheck_071_NoGunRaise_Title", todo = "IGUI_ALJ_RelCheck_071_NoGunRaise_Todo",
            expect = "IGUI_ALJ_RelCheck_071_NoGunRaise_Expect", setup = "night", check = "no_aim" },
        { id = "tower_guard", title = "IGUI_ALJ_RelCheck_071_TowerGuard_Title", todo = "IGUI_ALJ_RelCheck_071_TowerGuard_Todo",
            expect = "IGUI_ALJ_RelCheck_071_TowerGuard_Expect", setup = "hostiles", check = "tower_guard" },
        { id = "rearm", title = "IGUI_ALJ_RelCheck_071_Rearm_Title", todo = "IGUI_ALJ_RelCheck_071_Rearm_Todo",
            expect = "IGUI_ALJ_RelCheck_071_Rearm_Expect", setup = "dry_gun", check = "rearm" },
        { id = "caffeine", title = "IGUI_ALJ_RelCheck_071_Caffeine_Title", todo = "IGUI_ALJ_RelCheck_071_Caffeine_Todo",
            expect = "IGUI_ALJ_RelCheck_071_Caffeine_Expect", setup = { "tired", "vitamins" }, check = "caffeine" },
        { id = "escort", title = "IGUI_ALJ_RelCheck_071_Escort_Title", todo = "IGUI_ALJ_RelCheck_071_Escort_Todo",
            expect = "IGUI_ALJ_RelCheck_071_Escort_Expect", setup = "follow", check = "escort" },
        { id = "lost_residents", title = "IGUI_ALJ_RelCheck_071_LostResidents_Title", todo = "IGUI_ALJ_RelCheck_071_LostResidents_Todo",
            expect = "IGUI_ALJ_RelCheck_071_LostResidents_Expect", check = "lost" },
        { id = "night_details", title = "IGUI_ALJ_RelCheck_071_NightDetails_Title", todo = "IGUI_ALJ_RelCheck_071_NightDetails_Todo",
            expect = "IGUI_ALJ_RelCheck_071_NightDetails_Expect", setup = "night", check = "night_lights" },
        { id = "creator_names", title = "IGUI_ALJ_RelCheck_071_CreatorNames_Title", todo = "IGUI_ALJ_RelCheck_071_CreatorNames_Todo",
            expect = "IGUI_ALJ_RelCheck_071_CreatorNames_Expect", setup = "creator_npc", check = "creator_name" },
        { id = "new_options", title = "IGUI_ALJ_RelCheck_071_NewOptions_Title", todo = "IGUI_ALJ_RelCheck_071_NewOptions_Todo",
            expect = "IGUI_ALJ_RelCheck_071_NewOptions_Expect", check = "options" },
        { id = "store_swap", title = "IGUI_ALJ_RelCheck_071_StoreSwap_Title", todo = "IGUI_ALJ_RelCheck_071_StoreSwap_Todo",
            expect = "IGUI_ALJ_RelCheck_071_StoreSwap_Expect", mp = true },
        { id = "languages", title = "IGUI_ALJ_RelCheck_071_Languages_Title", todo = "IGUI_ALJ_RelCheck_071_Languages_Todo",
            expect = "IGUI_ALJ_RelCheck_071_Languages_Expect", mp = true },
    },
}

-- 0.7.2: 0.7.1 never went to the Workshop, so 0.7.2's check starts with 0.7.1's steps and goes on with the blocks below
-- (worked on as 0.7.3, hence their keys' 073). 0.7.1's own list stays for its saved report.
RC.versions["0.7.2"] = RC.versions["0.7.2"] or {}
for _, step in ipairs(RC.versions["0.7.1"]) do table.insert(RC.versions["0.7.2"], step) end

-- 0.7.2: the walkie-talkie (Residents/Radio.lua). Its own block, appended to the version's list, so other 0.7.2 work
-- can add steps beside it.
RC.versions["0.7.2"] = RC.versions["0.7.2"] or {}
for _, step in ipairs({
    { id = "radio_status", title = "IGUI_ALJ_RelCheck_073_RadioStatus_Title", todo = "IGUI_ALJ_RelCheck_073_RadioStatus_Todo",
        expect = "IGUI_ALJ_RelCheck_073_RadioStatus_Expect", setup = { "radio", "away" }, check = "radio_status" },
    { id = "radio_come", title = "IGUI_ALJ_RelCheck_073_RadioCome_Title", todo = "IGUI_ALJ_RelCheck_073_RadioCome_Todo",
        expect = "IGUI_ALJ_RelCheck_073_RadioCome_Expect", setup = { "radio", "away" }, check = "radio_come" },
    { id = "radio_orders", title = "IGUI_ALJ_RelCheck_073_RadioOrders_Title", todo = "IGUI_ALJ_RelCheck_073_RadioOrders_Todo",
        expect = "IGUI_ALJ_RelCheck_073_RadioOrders_Expect", setup = { "radio", "night" }, check = "radio_alarm" },
    { id = "radio_range", title = "IGUI_ALJ_RelCheck_073_RadioRange_Title", todo = "IGUI_ALJ_RelCheck_073_RadioRange_Todo",
        expect = "IGUI_ALJ_RelCheck_073_RadioRange_Expect", setup = "radio" },
    { id = "radio_mp", title = "IGUI_ALJ_RelCheck_073_RadioMp_Title", todo = "IGUI_ALJ_RelCheck_073_RadioMp_Todo",
        expect = "IGUI_ALJ_RelCheck_073_RadioMp_Expect", setup = "radio", mp = true },
}) do table.insert(RC.versions["0.7.2"], step) end

-- 0.7.2: equip escorts (HandGifts/Equip.lua). Each 0.7.2 feature adds its steps in a block of its own.
do
    local steps = RC.versions["0.7.2"] or {}
    RC.versions["0.7.2"] = steps
    local add = {
        { id = "equip_lend", title = "IGUI_ALJ_RelCheck_073_EquipLend_Title", todo = "IGUI_ALJ_RelCheck_073_EquipLend_Todo",
            expect = "IGUI_ALJ_RelCheck_073_EquipLend_Expect", setup = { "follow", "equip_kit" }, check = "equip_lent" },
        { id = "equip_talk", title = "IGUI_ALJ_RelCheck_073_EquipTalk_Title", todo = "IGUI_ALJ_RelCheck_073_EquipTalk_Todo",
            expect = "IGUI_ALJ_RelCheck_073_EquipTalk_Expect", setup = "follow" },
        { id = "equip_take", title = "IGUI_ALJ_RelCheck_073_EquipTake_Title", todo = "IGUI_ALJ_RelCheck_073_EquipTake_Todo",
            expect = "IGUI_ALJ_RelCheck_073_EquipTake_Expect", check = "equip_back" },
        { id = "equip_auto", title = "IGUI_ALJ_RelCheck_073_EquipAuto_Title", todo = "IGUI_ALJ_RelCheck_073_EquipAuto_Todo",
            expect = "IGUI_ALJ_RelCheck_073_EquipAuto_Expect", setup = { "follow", "equip_kit" }, check = "equip_back" },
        { id = "equip_mp", title = "IGUI_ALJ_RelCheck_073_EquipMp_Title", todo = "IGUI_ALJ_RelCheck_073_EquipMp_Todo",
            expect = "IGUI_ALJ_RelCheck_073_EquipMp_Expect", setup = "equip_kit", mp = true },
    }
    for _, step in ipairs(add) do steps[#steps + 1] = step end
end

-- 0.7.5: lent bags are worn (HandGifts/EquipWear.lua). How it looks on them takes a person's eyes: no automatic test.
RC.versions["0.7.5"] = RC.versions["0.7.5"] or {}
for _, step in ipairs({
    { id = "equip_bag", title = "IGUI_ALJ_RelCheck_075_EquipBag_Title", todo = "IGUI_ALJ_RelCheck_075_EquipBag_Todo",
        expect = "IGUI_ALJ_RelCheck_075_EquipBag_Expect", setup = { "follow", "equip_bag" } },
    { id = "equip_bag_back", title = "IGUI_ALJ_RelCheck_075_EquipBagBack_Title", todo = "IGUI_ALJ_RelCheck_075_EquipBagBack_Todo",
        expect = "IGUI_ALJ_RelCheck_075_EquipBagBack_Expect" },
    { id = "equip_bag_mp", title = "IGUI_ALJ_RelCheck_075_EquipBagMp_Title", todo = "IGUI_ALJ_RelCheck_075_EquipBagMp_Todo",
        expect = "IGUI_ALJ_RelCheck_075_EquipBagMp_Expect", setup = "equip_bag", mp = true },
    -- a take-back hands each lend over once, after the write that ends it (Equip.lua E.takeBack); the count in your
    -- inventory and the jacket coming off take a person's eyes, the nobody-still-carries-it part is automatic
    { id = "equip_take_once", title = "IGUI_ALJ_RelCheck_075_EquipTakeOnce_Title", todo = "IGUI_ALJ_RelCheck_075_EquipTakeOnce_Todo",
        expect = "IGUI_ALJ_RelCheck_075_EquipTakeOnce_Expect", setup = { "follow", "equip_kit" }, check = "equip_back" },
}) do table.insert(RC.versions["0.7.5"], step) end

-- 0.7.5: clothes protect A-Life's people (its NPC armour). The vest goes on through the Clothes row, which takes a person
-- (a Clothing store to put it in, the menu); the test reads A-Life's own protection value for the vest's wearer.
RC.versions["0.7.5"] = RC.versions["0.7.5"] or {}
for _, step in ipairs({
    { id = "vest_armor", title = "IGUI_ALJ_RelCheck_075_Armor_Title", todo = "IGUI_ALJ_RelCheck_075_Armor_Todo",
        expect = "IGUI_ALJ_RelCheck_075_Armor_Expect", setup = "vest", check = "vest_armor" },
}) do table.insert(RC.versions["0.7.5"], step) end

-- 0.7.5: at home, at ease (Residents/HomeCalm.lua). A stealth resident at home not sneaking is read off their body; a
-- guard keeping their post through noises and lost zombies outside the fence takes watching over minutes: no automatic test.
RC.versions["0.7.5"] = RC.versions["0.7.5"] or {}
for _, step in ipairs({
    { id = "home_no_sneak", title = "IGUI_ALJ_RelCheck_075_HomeSneak_Title", todo = "IGUI_ALJ_RelCheck_075_HomeSneak_Todo",
        expect = "IGUI_ALJ_RelCheck_075_HomeSneak_Expect", setup = { "home", "calm", "make_stealth" }, check = "home_calm" },
    { id = "home_posts", title = "IGUI_ALJ_RelCheck_075_HomePosts_Title", todo = "IGUI_ALJ_RelCheck_075_HomePosts_Todo",
        expect = "IGUI_ALJ_RelCheck_075_HomePosts_Expect", setup = { "home", "calm" } },
}) do table.insert(RC.versions["0.7.5"], step) end

-- 0.7.5: residents stored at home come back at home (Residents/Server.lua R.keptHold): held stored while a player could
-- see the spot instead of going to A-Life's own search, which put them on other buildings' roofs or outside the base.
-- Where each one comes on is read off the server's records as you walk back in; when they come is the walk's.
RC.versions["0.7.5"] = RC.versions["0.7.5"] or {}
for _, step in ipairs({
    { id = "wake_home", title = "IGUI_ALJ_RelCheck_075_WakeHome_Title", todo = "IGUI_ALJ_RelCheck_075_WakeHome_Todo",
        expect = "IGUI_ALJ_RelCheck_075_WakeHome_Expect", setup = "away", check = "wake_home" },
}) do table.insert(RC.versions["0.7.5"], step) end

-- 0.7.5: someone of yours met on a trip is themselves (Missions.lua M.carryIdentity). No setup: the party has to walk out
-- of sight and leave the map before A-Life can bring it on again near you, which takes a person and some minutes.
RC.versions["0.7.5"] = RC.versions["0.7.5"] or {}
for _, step in ipairs({
    { id = "road_names", title = "IGUI_ALJ_RelCheck_075_RoadNames_Title", todo = "IGUI_ALJ_RelCheck_075_RoadNames_Todo",
        expect = "IGUI_ALJ_RelCheck_075_RoadNames_Expect", check = "road_names" },
}) do table.insert(RC.versions["0.7.5"], step) end

-- 0.7.5: the base edge (Residents/BaseEdge.lua). Zombies at the fence: residents at home fight from inside it. The test
-- watches the residents this machine runs: one with nothing sending them out seen past the fence fails; a fight seen
-- passes at the end. Whether they still come out to a zombie on you takes a second step, watched by a person.
RC.versions["0.7.5"] = RC.versions["0.7.5"] or {}
for _, step in ipairs({
    { id = "base_edge", title = "IGUI_ALJ_RelCheck_075_BaseEdge_Title", todo = "IGUI_ALJ_RelCheck_075_BaseEdge_Todo",
        expect = "IGUI_ALJ_RelCheck_075_BaseEdge_Expect", setup = { "calm", "zombies" }, check = "base_edge" },
    { id = "base_edge_help", title = "IGUI_ALJ_RelCheck_075_BaseEdgeHelp_Title", todo = "IGUI_ALJ_RelCheck_075_BaseEdgeHelp_Todo",
        expect = "IGUI_ALJ_RelCheck_075_BaseEdgeHelp_Expect" },
}) do table.insert(RC.versions["0.7.5"], step) end

-- 0.7.5: the newest A-Life only, and the options for what A-Life now does itself gone. Loading a save made with 0.7.4
-- takes a person (another save, a restart of the game): no automatic test.
RC.versions["0.7.5"] = RC.versions["0.7.5"] or {}
for _, step in ipairs({
    { id = "old_save", title = "IGUI_ALJ_RelCheck_075_OldSave_Title", todo = "IGUI_ALJ_RelCheck_075_OldSave_Todo",
        expect = "IGUI_ALJ_RelCheck_075_OldSave_Expect" },
}) do table.insert(RC.versions["0.7.5"], step) end

-- 0.8.0 (planned as 0.7.6): a running generator is the base's own noise (SafeBase's C.machineNoise, BaseAlarm's BA.ownNoise). Starting one
-- takes a person (fuel, a generator in the base); the stealth resident staying upright and off searches is read off them.
RC.versions["0.8.0"] = RC.versions["0.8.0"] or {}
for _, step in ipairs({
    { id = "home_generator", title = "IGUI_ALJ_RelCheck_076_Generator_Title", todo = "IGUI_ALJ_RelCheck_076_Generator_Todo",
        expect = "IGUI_ALJ_RelCheck_076_Generator_Expect", setup = { "home", "calm", "make_stealth" }, check = "home_calm" },
    -- Refugees (Traders/Refugees.lua): a party comes to a base with a free bed and asks to be taken in. The walk-up and the
    -- door are the party's arrival; taking them in and turning them away are the answers (RefugeeJoin.lua).
    { id = "refugees_walkup", title = "IGUI_ALJ_RelCheck_076_RefugeesWalkup_Title", todo = "IGUI_ALJ_RelCheck_076_RefugeesWalkup_Todo",
        expect = "IGUI_ALJ_RelCheck_076_RefugeesWalkup_Expect", setup = { "testbase", "refugees" }, check = "refugee_party" },
    { id = "refugees_join", title = "IGUI_ALJ_RelCheck_076_RefugeesJoin_Title", todo = "IGUI_ALJ_RelCheck_076_RefugeesJoin_Todo",
        expect = "IGUI_ALJ_RelCheck_076_RefugeesJoin_Expect", setup = "rep_snapshot", check = "refugee_taken" },
    { id = "refugees_away", title = "IGUI_ALJ_RelCheck_076_RefugeesAway_Title", todo = "IGUI_ALJ_RelCheck_076_RefugeesAway_Todo",
        expect = "IGUI_ALJ_RelCheck_076_RefugeesAway_Expect", setup = { "rep_snapshot", "refugees" }, check = "refugee_away" },
    { id = "refugees_door", title = "IGUI_ALJ_RelCheck_076_RefugeesDoor_Title", todo = "IGUI_ALJ_RelCheck_076_RefugeesDoor_Todo",
        expect = "IGUI_ALJ_RelCheck_076_RefugeesDoor_Expect", setup = "refugees", check = "refugee_door" },
}) do table.insert(RC.versions["0.8.0"], step) end

-- 0.8.0: jobs (docs/jobs-plan.md), in the order a player meets them: work you can see, tools, woodlots and felling, the
-- farmer, the quartermaster, the clock, the reasons. What only eyes can judge (the acts, the props, a tree's fall, a plot's
-- sprite, the plan's drawing, the card's words) stays manual; the rules behind them are covered offline (tests/run.lua
-- "work acts:", "stations:", "tools:", "felling:", "farmer:", "quartermaster", "clock:"). work_tool reads the tool a
-- worker holds and the one their act shows; the quartermaster's are read off the server's containers.
RC.versions["0.8.0"] = RC.versions["0.8.0"] or {}
local function s080(id, name, setup, check, extra)
    local step = { id = id, title = "IGUI_ALJ_RelCheck_080_" .. name .. "_Title", todo = "IGUI_ALJ_RelCheck_080_" .. name .. "_Todo",
        expect = "IGUI_ALJ_RelCheck_080_" .. name .. "_Expect", setup = setup, check = check }
    for k, v in pairs(extra or {}) do step[k] = v end
    return step
end
for _, step in ipairs({
    s080("work_acts", "WorkActs", { "day", "saw", "carpenter" }, "work_tool"),
    s080("forage_spots", "Forage", { "day", "forager" }),
    s080("tools_axe", "Tools", { "day", "woodcutter" }),
    s080("tools_off", "ToolsOff", { "day", "woodcutter" }),
    s080("woodlot_mark", "Woodlot"),
    s080("felling_tree", "Felling", { "day", "axe", "woodcutter" }, "work_tool"),
    s080("felling_outside", "FellingOutside", { "day", "axe", "woodcutter" }),
    s080("felling_replant", "FellingReplant", { "day", "axe", "woodcutter" }),
    s080("farmer", "Farmer", { "day", "watering_can", "farmer" }, "work_tool"),
    s080("farmer_seed", "FarmerSeed", { "day", "watering_can", "farmer" }),
    s080("farmer_no_can", "FarmerNoCan", { "day", "farmer" }),
    s080("farmer_idle", "FarmerIdle", { "day", "farmer" }),
    s080("qm_sort", "QmSort", { "day", "dropbox", "quartermaster" }, "qm_sorted"),
    s080("qm_near", "QmNear", { "day", "dropbox", "quartermaster" }, "qm_kept"),
    s080("qm_compost", "QmCompost", { "day", "dropbox", "rotten_food", "quartermaster" }, "qm_composted"),
    s080("shift_clock", "Clock", { "axe", "woodcutter" }),
    s080("job_reasons", "Reasons"),
}) do table.insert(RC.versions["0.8.0"], step) end

-- 0.8.0 (planned as 0.7.6): "Come live at our base" with more than one base asks which (Residents' R.talkInvite, InvitePick.lua). The test
-- base plus your own make two; the list, its words and the answer in the talk window take a person's eyes (the server's
-- side has its tests in tests/run.lua).
RC.versions["0.8.0"] = RC.versions["0.8.0"] or {}
for _, step in ipairs({
    { id = "invite_pick", title = "IGUI_ALJ_RelCheck_076_InvitePick_Title", todo = "IGUI_ALJ_RelCheck_076_InvitePick_Todo",
        expect = "IGUI_ALJ_RelCheck_076_InvitePick_Expect", setup = { "testbase", "neutral_npc" } },
}) do table.insert(RC.versions["0.8.0"], step) end

-- 0.8.0: trading fixes. What a player reads or feels: the notice for traders coming to the door (sent once A-Life has started
-- the visit), what first aid is worth in the Trade window, the window's speed with a full inventory, and rounds kept in an
-- ammo can. The rules behind them are covered offline (tests/run.lua "1.4: traders at the door", "worth:", "trade window:",
-- "store kinds:").
RC.versions["0.8.0"] = RC.versions["0.8.0"] or {}
for _, step in ipairs({
    s080("trade_on_the_way", "TradeOnTheWay", { "testbase", "traders" }),
    s080("trade_first_aid", "TradeFirstAid", { "neutral_npc" }),
    s080("trade_big_inventory", "TradeBig", { "neutral_npc" }),
    s080("trade_ammo_can", "TradeAmmoCan"),
}) do table.insert(RC.versions["0.8.0"], step) end

-- 0.8.0: an escort waits where it stands when you get into a vehicle (Missions.escortCar), and says so once. The note and
-- the walk (or the lack of one) are for a person's eyes; the order it writes is covered offline ("missions: the player gets
-- into a car").
RC.versions["0.8.0"] = RC.versions["0.8.0"] or {}
for _, step in ipairs({
    s080("escort_car", "EscortCar", { "testbase" }),
}) do table.insert(RC.versions["0.8.0"], step) end

-- 0.8.0: the bed count (Residents' R.countBeds): a tile counts once, a bed counts once with or without a sprite grid, a
-- building counts its own floors, and an area never counted no longer voids the base's count. What a count comes to in a
-- real house, and the words when part of it is uncounted, take a person's eyes (the rules have their tests in tests/run.lua).
RC.versions["0.8.0"] = RC.versions["0.8.0"] or {}
for _, step in ipairs({
    { id = "beds_count", title = "IGUI_ALJ_RelCheck_080_Beds_Title", todo = "IGUI_ALJ_RelCheck_080_Beds_Todo",
        expect = "IGUI_ALJ_RelCheck_080_Beds_Expect", setup = { "testbase" } },
}) do table.insert(RC.versions["0.8.0"], step) end

-- 0.8.0: guards at upstairs windows and in watchtowers shoot down (Residents/TowerShot.lua on A-Life 1.4.6; A-Life 1.5's own
-- window rule and floor fire, with the stopgap off). Posting a guard upstairs and starting a fight take a person; the test
-- watches this machine's counts of lines opened and refused for upper-post guards (in multiplayer, the machine running that
-- guard's AI); on 1.5 there is nothing of ours to count, so the shots are judged by eye.
RC.versions["0.8.0"] = RC.versions["0.8.0"] or {}
for _, step in ipairs({
    { id = "tower_shot", title = "IGUI_ALJ_RelCheck_080_TowerShot_Title", todo = "IGUI_ALJ_RelCheck_080_TowerShot_Todo",
        expect = "IGUI_ALJ_RelCheck_080_TowerShot_Expect", setup = { "gun", "zombies" }, check = "tower_shot" },
}) do table.insert(RC.versions["0.8.0"], step) end

-- 0.8.0, A-Life 1.5: a follower jogs to close a gap of 4-8 tiles while you move (Friendlies' F.dropCatchup: 1.5's follow
-- catch-up walks them inside 8 tiles). The test watches this machine's count of catch-ups dropped for a run of ours; on
-- A-Life 1.4.6 (no catch-up rule) it says it needs 1.5. How the jog looks takes a person's eyes.
RC.versions["0.8.0"] = RC.versions["0.8.0"] or {}
for _, step in ipairs({
    { id = "follow_jog15", title = "IGUI_ALJ_RelCheck_080_FollowJog15_Title", todo = "IGUI_ALJ_RelCheck_080_FollowJog15_Todo",
        expect = "IGUI_ALJ_RelCheck_080_FollowJog15_Expect", setup = "follow", check = "follow_jog15" },
}) do table.insert(RC.versions["0.8.0"], step) end

-- 0.8.1: playtest notes. Each step's setup and test are added here with it (RC.setups / RC.checks), so this block stands
-- alone beside the other 0.8.1 work.
-- The pantry takes the food closest to spoiling first (Residents/Stores.lua S.pantryFood): the setup puts four tagged foods
-- in the Food store in the reverse order, and the test reads the order the pantry would take them in, off the real items'
-- ages (the rule itself is covered offline: tests/run.lua "pantry order:").
RC.setups.pantry_food = { hint = "IGUI_ALJ_RelCheck_Setup_PantryFood", confirm = true }
RC.checks.pantry_order = { hint = "IGUI_ALJ_RelCheck_Check_PantryOrder", kind = "state", timeoutMs = 20000 }
RC.versions["0.8.1"] = RC.versions["0.8.1"] or {}
for _, step in ipairs({
    { id = "pantry_order", title = "IGUI_ALJ_RelCheck_081_PantryOrder_Title", todo = "IGUI_ALJ_RelCheck_081_PantryOrder_Todo",
        expect = "IGUI_ALJ_RelCheck_081_PantryOrder_Expect", setup = { "testbase", "pantry_food" }, check = "pantry_order" },
}) do table.insert(RC.versions["0.8.1"], step) end

-- Store roles when you open a container (client BaseAreas/StoreLabels.lua): the test reads the loot window's buttons and
-- title while it watches; the words in the tooltip take a person's eyes (the labels are covered offline: tests/run.lua
-- "store labels:").
RC.checks.store_label = { hint = "IGUI_ALJ_RelCheck_Check_StoreLabel", kind = "watch", timeoutMs = 60000 }
RC.versions["0.8.1"] = RC.versions["0.8.1"] or {}
for _, step in ipairs({
    { id = "store_label", title = "IGUI_ALJ_RelCheck_081_StoreLabel_Title", todo = "IGUI_ALJ_RelCheck_081_StoreLabel_Todo",
        expect = "IGUI_ALJ_RelCheck_081_StoreLabel_Expect", setup = { "testbase" }, check = "store_label" },
}) do table.insert(RC.versions["0.8.1"], step) end

-- Jewellery has trade value (Services/GiftWorth.lua W.jewellery, TraderGoods' "valuables" demand): the test makes real
-- items here and reads their kind and worth, and what every trader type pays; the Trade window's rows and a gift's notice
-- take a person's eyes (the rule is covered offline: tests/run.lua "jewellery:").
RC.checks.jewellery_worth = { hint = "IGUI_ALJ_RelCheck_Check_JewelleryWorth", kind = "state", bare = true }
RC.versions["0.8.1"] = RC.versions["0.8.1"] or {}
for _, step in ipairs({
    { id = "jewellery_worth", title = "IGUI_ALJ_RelCheck_081_Jewellery_Title", todo = "IGUI_ALJ_RelCheck_081_Jewellery_Todo",
        expect = "IGUI_ALJ_RelCheck_081_Jewellery_Expect", setup = { "neutral_npc" }, check = "jewellery_worth" },
}) do table.insert(RC.versions["0.8.1"], step) end

-- Followers match your gait (Friendlies F.paceFor, F.sneakFor): a walk for a walk (a catch-up run past 10 tiles), a run for
-- a run, a sneak for a sneak. The test watches this machine's followers (in multiplayer, the machine running their AI) and
-- compares their pace and sneaking with your gait as it was read; how they look takes a person's eyes (the rules are covered
-- offline: tests/run.lua "gait:"). On A-Life 1.5 the 0.8.0 follower jog step's test now passes on a run of yours.
RC.checks.follow_gait = { hint = "IGUI_ALJ_RelCheck_Check_FollowGait", kind = "watch", timeoutMs = 120000 }
RC.versions["0.8.1"] = RC.versions["0.8.1"] or {}
for _, step in ipairs({
    { id = "follow_gait", title = "IGUI_ALJ_RelCheck_081_FollowGait_Title", todo = "IGUI_ALJ_RelCheck_081_FollowGait_Todo",
        expect = "IGUI_ALJ_RelCheck_081_FollowGait_Expect", setup = "follow", check = "follow_gait" },
}) do table.insert(RC.versions["0.8.1"], step) end

-- 0.8.1: saving a stranger from zombies (Features/AimCalm "rescue", Standing's rescue verdict). The setup puts zombies on a
-- neutral NPC beside you (single player). rescue_aim watches this machine's aim checks while you aim at the zombies on them
-- (Aim calm's answer, A-Life's AIMED_AT count, their hostility); rescue_hit reads Standing's verdict on your first hit or
-- kill on them once a stray catches them. What they say and how they look take a person's eyes; the rules are covered
-- offline (tests/run.lua "aim calm (rescue)", "rescue:").
RC.setups.rescue_zombies = { hint = "IGUI_ALJ_RelCheck_Setup_RescueZombies", spOnly = true, confirm = true }
RC.checks.rescue_aim = { hint = "IGUI_ALJ_RelCheck_Check_RescueAim", kind = "watch", timeoutMs = 60000 }
RC.checks.rescue_hit = { hint = "IGUI_ALJ_RelCheck_Check_RescueHit", kind = "watch", timeoutMs = 120000 }
RC.versions["0.8.1"] = RC.versions["0.8.1"] or {}
-- (no loop: this chunk is near the game's 200-locals limit)
table.insert(RC.versions["0.8.1"], { id = "rescue_aim", title = "IGUI_ALJ_RelCheck_081_RescueAim_Title", todo = "IGUI_ALJ_RelCheck_081_RescueAim_Todo",
    expect = "IGUI_ALJ_RelCheck_081_RescueAim_Expect", setup = { "gun", "neutral_npc", "to_neutral", "rescue_zombies" }, check = "rescue_aim" })
table.insert(RC.versions["0.8.1"], { id = "rescue_hit", title = "IGUI_ALJ_RelCheck_081_RescueHit_Title", todo = "IGUI_ALJ_RelCheck_081_RescueHit_Todo",
    expect = "IGUI_ALJ_RelCheck_081_RescueHit_Expect", setup = { "gun", "neutral_npc", "to_neutral", "rescue_zombies" }, check = "rescue_hit" })

-- 0.8.0: safety. Needs costing a resident health named (Medical Check's line, one News line an episode); residents keeping
-- out of animal pens; a death at the turn while A-Life's NPC wounds are off named a bite death; no zombie beside each NPC
-- after a dedicated server's restart. The words, the walk round a pen and the zombie that isn't there take a person's
-- eyes; the rules are covered offline (tests/run.lua "needs:", "animal pens:", "zombie bites (wounds off)", "restart spots:").
RC.versions["0.8.0"] = RC.versions["0.8.0"] or {}
for _, step in ipairs({
    s080("needs_weak", "NeedsWeak", { "thirsty" }),
    s080("animal_pens", "AnimalPens", { "day", "forager" }),
    s080("bite_death", "BiteDeath"),
    s080("restart_ghosts", "RestartGhosts"),
}) do table.insert(RC.versions["0.8.0"], step) end

-- 0.8.0: works with A-Life 1.5 (its talk window, journal and right-click menu), still on 1.4.6. Each step needs 1.5 and
-- says so: on 1.4.6 its test is NOT SET UP and the step is skipped. The tests read that the hooks are in, that a message of
-- ours reached the journal's Log, and where the last person entry went; the words and the look take a person's eyes.
RC.versions["0.8.0"] = RC.versions["0.8.0"] or {}
for _, step in ipairs({
    s080("alife15_trade", "Alife15Trade", { "neutral_npc" }, "ui2_talk"),
    s080("alife15_journal", "Alife15Journal", { "jeem_notice" }, "journal_notice"),
    s080("alife15_menu", "Alife15Menu", nil, "menu_place"),
}) do table.insert(RC.versions["0.8.0"], step) end

-- 0.8.0: works with A-Life 1.5 (Features/Ownership; Residents, Missions, Needs and Injuries leave its companions alone).
-- Residents keep the kit we gave them (no Evolution gear swap as they're made again) and their days (no A-Life day trip):
-- the test reads both for every resident. Turning away someone's companion takes a companion and a person's eyes on the
-- line. Both need A-Life 1.5: on 1.4.6 the test says so (NOT SET UP) and the step is to be skipped. The rules are covered
-- offline (tests/run.lua "ours:", "evolution:", "day trips:", "side jobs:", "tower war:", "residents: someone's companion").
RC.versions["0.8.0"] = RC.versions["0.8.0"] or {}
for _, step in ipairs({
    s080("alife15_kit", "Alife15Kit", { "testbase" }, "alife15_ours"),
    s080("alife15_companion", "Alife15Companion"),
}) do table.insert(RC.versions["0.8.0"], step) end

-- 0.8.0: works with A-Life 1.5 (Services/Chrome15.lua): our windows wear its window chrome, theme and text scale. Needs 1.5:
-- on 1.4.6 the step says so and is skipped. The look takes a person's eyes; that the chrome is used where it's there and
-- not where it isn't, and that a text-scale change lays the windows out again, is covered offline (tests/run.lua
-- "1.5 chrome:").
RC.versions["0.8.0"] = RC.versions["0.8.0"] or {}
for _, step in ipairs({
    s080("alife15_chrome", "Alife15Chrome", { "testbase" }),
    s080("alife15_sandbox", "Alife15Sandbox"),
}) do table.insert(RC.versions["0.8.0"], step) end

-- 0.8.1: My people in A-Life 1.5's Journal (Residents/JournalTab.lua, JournalPeople.lua) and the Journal resizing
-- (Services/JournalSize.lua). The tests read that our tab is listed and showing, the section asked for is the one shown
-- with its panel in the journal (People: drawn in the Companions look), and that the journal opened at the size kept for
-- you; on 1.4.6 that My people opened as its own window with nothing marked missing. Each section's buttons and menus,
-- the look, the layout at a new size and A-Life's own tabs take a person's eyes. Offline: tests/run.lua "journal tab:",
-- "journal size:".
RC.versions["0.8.1"] = RC.versions["0.8.1"] or {}
local function s081(id, name, setup, check)
    return { id = id, title = "IGUI_ALJ_RelCheck_081_" .. name .. "_Title", todo = "IGUI_ALJ_RelCheck_081_" .. name .. "_Todo",
        expect = "IGUI_ALJ_RelCheck_081_" .. name .. "_Expect", setup = setup, check = check }
end
for _, step in ipairs({
    s081("journal_tab", "JournalTab", { "testbase" }, "journal_tab"),
    s081("journal_home", "JournalHome", nil, "journal_home"),
    s081("journal_people", "JournalPeople", nil, "journal_people"),
    s081("journal_portrait", "JournalPortrait", { "testbase" }, "journal_portrait"),
    s081("journal_schedule", "JournalSchedule", nil, "journal_schedule"),
    s081("journal_bases", "JournalBases", nil, "journal_bases"),
    s081("journal_missions", "JournalMissions", nil, "journal_missions"),
    s081("journal_reputation", "JournalReputation", nil, "journal_reputation"),
    s081("journal_news", "JournalNews", nil, "journal_news"),
    s081("journal_resize", "JournalResize", nil, "journal_size"),
    s081("journal_relayout", "JournalRelayout"),
    s081("journal_alife_tabs", "JournalAlifeTabs"),
    s081("journal_fallback", "JournalFallback", nil, "journal_fallback"),
}) do table.insert(RC.versions["0.8.1"], step) end

-- 0.8.1: strangers keep out of bases (BaseAreas/Protection.lua). The test tries made-up NPCs against the rules at the base
-- you stand in: keep-out walks out a stranger standing by you, but not one whose talk with you just ended until the grace
-- is over, and on A-Life 1.5 a stranger's day-trip leg into the base is refused (a resident's isn't) and the server walks
-- no side-job giver up to you there (rc_base_offer). A stranger
-- led in on A-Life's follow order and then left beside you takes a person's eyes (the timing is covered offline), and so do
-- A-Life 1.5's squads going round a base: the game can't send a squad on a day trip on demand. Offline: tests/run.lua
-- "base trips:", "keep out:", "walk-up offer:".
RC.checks.base_strangers = { hint = "IGUI_ALJ_RelCheck_Check_BaseStrangers", kind = "state", timeoutMs = 20000 }
-- (no loop: this file's main chunk is near the game's 200-locals limit, and a loop's variables count)
RC.versions["0.8.1"] = RC.versions["0.8.1"] or {}
table.insert(RC.versions["0.8.1"], s081("base_strangers", "BaseStrangers", { "testbase" }, "base_strangers"))
table.insert(RC.versions["0.8.1"], s081("base_talker", "BaseTalker", { "testbase", "neutral_npc" }))
table.insert(RC.versions["0.8.1"], s081("base_squads", "BaseSquads"))

-- 0.7.2: one reputation (A-Life 1.4). Each 0.7.2 feature adds its steps in its own block like this one.
RC.versions["0.7.2"] = RC.versions["0.7.2"] or {}
for _, step in ipairs({
    { id = "onerep_parts", title = "IGUI_ALJ_RelCheck_073_OneRepParts_Title", todo = "IGUI_ALJ_RelCheck_073_OneRepParts_Todo",
        expect = "IGUI_ALJ_RelCheck_073_OneRepParts_Expect", setup = "standing", check = "onerep_parts" },
    { id = "onerep_hit", title = "IGUI_ALJ_RelCheck_073_OneRepHit_Title", todo = "IGUI_ALJ_RelCheck_073_OneRepHit_Todo",
        expect = "IGUI_ALJ_RelCheck_073_OneRepHit_Expect", setup = { "neutral_npc", "rep_snapshot" }, check = "onerep_hit" },
    { id = "onerep_hostile", title = "IGUI_ALJ_RelCheck_073_OneRepHostile_Title", todo = "IGUI_ALJ_RelCheck_073_OneRepHostile_Todo",
        expect = "IGUI_ALJ_RelCheck_073_OneRepHostile_Expect" },
    { id = "onerep_admin", title = "IGUI_ALJ_RelCheck_073_OneRepAdmin_Title", todo = "IGUI_ALJ_RelCheck_073_OneRepAdmin_Todo",
        expect = "IGUI_ALJ_RelCheck_073_OneRepAdmin_Expect", setup = "rep_snapshot" },
    { id = "onerep_kept", title = "IGUI_ALJ_RelCheck_073_OneRepKept_Title", todo = "IGUI_ALJ_RelCheck_073_OneRepKept_Todo",
        expect = "IGUI_ALJ_RelCheck_073_OneRepKept_Expect", setup = "rep_snapshot", check = "onerep_kept" },
    { id = "onerep_old_save", title = "IGUI_ALJ_RelCheck_073_OneRepOldSave_Title", todo = "IGUI_ALJ_RelCheck_073_OneRepOldSave_Todo",
        expect = "IGUI_ALJ_RelCheck_073_OneRepOldSave_Expect", check = "onerep_carried" },
    { id = "onerep_off", title = "IGUI_ALJ_RelCheck_073_OneRepOff_Title", todo = "IGUI_ALJ_RelCheck_073_OneRepOff_Todo",
        expect = "IGUI_ALJ_RelCheck_073_OneRepOff_Expect", check = "onerep_off" },
}) do table.insert(RC.versions["0.7.2"], step) end

-- 0.7.2: resident traders (Residents/TraderStay.lua, TraderShop.lua). Appended as a block of its own: other 0.7.2 work adds
-- its steps the same way.
RC.versions["0.7.2"] = RC.versions["0.7.2"] or {}
for _, step in ipairs({
    { id = "rt_stay", title = "IGUI_ALJ_RelCheck_073_RtStay_Title", todo = "IGUI_ALJ_RelCheck_073_RtStay_Todo",
        expect = "IGUI_ALJ_RelCheck_073_RtStay_Expect", setup = { "day", "traders" }, check = "rt_joined" },
    { id = "rt_refuse", title = "IGUI_ALJ_RelCheck_073_RtRefuse_Title", todo = "IGUI_ALJ_RelCheck_073_RtRefuse_Todo",
        expect = "IGUI_ALJ_RelCheck_073_RtRefuse_Expect", setup = { "day", "traders" } },
    { id = "rt_stall", title = "IGUI_ALJ_RelCheck_073_RtStall_Title", todo = "IGUI_ALJ_RelCheck_073_RtStall_Todo",
        expect = "IGUI_ALJ_RelCheck_073_RtStall_Expect", setup = { "day", "traders", "trader_stay" }, check = "rt_stall" },
    { id = "rt_shop", title = "IGUI_ALJ_RelCheck_073_RtShop_Title", todo = "IGUI_ALJ_RelCheck_073_RtShop_Todo",
        expect = "IGUI_ALJ_RelCheck_073_RtShop_Expect" },
    { id = "rt_box", title = "IGUI_ALJ_RelCheck_073_RtBox_Title", todo = "IGUI_ALJ_RelCheck_073_RtBox_Todo",
        expect = "IGUI_ALJ_RelCheck_073_RtBox_Expect", check = "rt_credit" },
    { id = "rt_surplus", title = "IGUI_ALJ_RelCheck_073_RtSurplus_Title", todo = "IGUI_ALJ_RelCheck_073_RtSurplus_Todo",
        expect = "IGUI_ALJ_RelCheck_073_RtSurplus_Expect", check = "rt_credit" },
    { id = "rt_off", title = "IGUI_ALJ_RelCheck_073_RtOff_Title", todo = "IGUI_ALJ_RelCheck_073_RtOff_Todo",
        expect = "IGUI_ALJ_RelCheck_073_RtOff_Expect", check = "rt_off" },
    { id = "rt_mp", title = "IGUI_ALJ_RelCheck_073_RtMp_Title", todo = "IGUI_ALJ_RelCheck_073_RtMp_Todo",
        expect = "IGUI_ALJ_RelCheck_073_RtMp_Expect", mp = true },
}) do table.insert(RC.versions["0.7.2"], step) end

-- 0.7.2: hold-ups on A-Life 1.4 (Q into its talk orders, Mercy for its captives; server Intimidation/Holdups14.lua).
RC.versions["0.7.2"] = RC.versions["0.7.2"] or {}
for _, step in ipairs({
    { id = "holdup_q", title = "IGUI_ALJ_RelCheck_073_HoldupQ_Title", todo = "IGUI_ALJ_RelCheck_073_HoldupQ_Todo",
        expect = "IGUI_ALJ_RelCheck_073_HoldupQ_Expect", setup = { "gun", "neutral_npc" } },
    { id = "holdup_frisk", title = "IGUI_ALJ_RelCheck_073_HoldupFrisk_Title", todo = "IGUI_ALJ_RelCheck_073_HoldupFrisk_Todo",
        expect = "IGUI_ALJ_RelCheck_073_HoldupFrisk_Expect", setup = { "gun", "neutral_npc" } },
    { id = "holdup_disarm_lasts", title = "IGUI_ALJ_RelCheck_073_HoldupDisarm_Title", todo = "IGUI_ALJ_RelCheck_073_HoldupDisarm_Todo",
        expect = "IGUI_ALJ_RelCheck_073_HoldupDisarm_Expect", check = "disarmed" },
    { id = "holdup_mercy_kind", title = "IGUI_ALJ_RelCheck_073_HoldupMercy_Title", todo = "IGUI_ALJ_RelCheck_073_HoldupMercy_Todo",
        expect = "IGUI_ALJ_RelCheck_073_HoldupMercy_Expect", setup = { "gun", "neutral_npc" } },
    { id = "holdup_mercy_robbed", title = "IGUI_ALJ_RelCheck_073_HoldupRobbed_Title", todo = "IGUI_ALJ_RelCheck_073_HoldupRobbed_Todo",
        expect = "IGUI_ALJ_RelCheck_073_HoldupRobbed_Expect", setup = { "gun", "neutral_npc" } },
    { id = "holdup_refused", title = "IGUI_ALJ_RelCheck_073_HoldupRefused_Title", todo = "IGUI_ALJ_RelCheck_073_HoldupRefused_Todo",
        expect = "IGUI_ALJ_RelCheck_073_HoldupRefused_Expect", setup = "gun" },
    { id = "holdup_killed", title = "IGUI_ALJ_RelCheck_073_HoldupKilled_Title", todo = "IGUI_ALJ_RelCheck_073_HoldupKilled_Todo",
        expect = "IGUI_ALJ_RelCheck_073_HoldupKilled_Expect", setup = { "gun", "neutral_npc" } },
    { id = "holdup_modes", title = "IGUI_ALJ_RelCheck_073_HoldupModes_Title", todo = "IGUI_ALJ_RelCheck_073_HoldupModes_Todo",
        expect = "IGUI_ALJ_RelCheck_073_HoldupModes_Expect", setup = { "gun", "neutral_npc" } },
}) do table.insert(RC.versions["0.7.2"], step) end

-- 0.7.2: medic rounds (Injuries/Medic.lua, MedicServer.lua, client CallMedic.lua). Each 0.7.2 feature adds its steps in
-- a block of its own.
RC.versions["0.7.2"] = RC.versions["0.7.2"] or {}
for _, s in ipairs({
    { id = "medic_walk", title = "IGUI_ALJ_RelCheck_073_MedicWalk_Title", todo = "IGUI_ALJ_RelCheck_073_MedicWalk_Todo",
        expect = "IGUI_ALJ_RelCheck_073_MedicWalk_Expect", setup = { "calm", "medical_store", "make_medic", "wound_resident" }, check = "medic_treated" },
    { id = "medic_out", title = "IGUI_ALJ_RelCheck_073_MedicOut_Title", todo = "IGUI_ALJ_RelCheck_073_MedicOut_Todo",
        expect = "IGUI_ALJ_RelCheck_073_MedicOut_Expect" },
    { id = "medic_call", title = "IGUI_ALJ_RelCheck_073_MedicCall_Title", todo = "IGUI_ALJ_RelCheck_073_MedicCall_Todo",
        expect = "IGUI_ALJ_RelCheck_073_MedicCall_Expect", setup = { "calm", "medical_store", "make_medic", "hurt_me", "call_medic" }, check = "medic_me" },
    { id = "medic_talk", title = "IGUI_ALJ_RelCheck_073_MedicTalk_Title", todo = "IGUI_ALJ_RelCheck_073_MedicTalk_Todo",
        expect = "IGUI_ALJ_RelCheck_073_MedicTalk_Expect", setup = { "make_medic", "hurt_me" } },
    { id = "medic_downed", title = "IGUI_ALJ_RelCheck_073_MedicDowned_Title", todo = "IGUI_ALJ_RelCheck_073_MedicDowned_Todo",
        expect = "IGUI_ALJ_RelCheck_073_MedicDowned_Expect", setup = { "medical_store", "make_medic", "wound_resident", "down_resident" } },
    { id = "medic_alarm", title = "IGUI_ALJ_RelCheck_073_MedicAlarm_Title", todo = "IGUI_ALJ_RelCheck_073_MedicAlarm_Todo",
        expect = "IGUI_ALJ_RelCheck_073_MedicAlarm_Expect", setup = { "make_medic", "wound_resident", "zombies" } },
    { id = "medic_option", title = "IGUI_ALJ_RelCheck_073_MedicOption_Title", todo = "IGUI_ALJ_RelCheck_073_MedicOption_Todo",
        expect = "IGUI_ALJ_RelCheck_073_MedicOption_Expect" },
    { id = "medic_mp", title = "IGUI_ALJ_RelCheck_073_MedicMp_Title", todo = "IGUI_ALJ_RelCheck_073_MedicMp_Todo",
        expect = "IGUI_ALJ_RelCheck_073_MedicMp_Expect", setup = { "medical_store", "make_medic", "wound_resident" }, check = "medic_treated", mp = true },
}) do table.insert(RC.versions["0.7.2"], s) end

-- 0.7.2: the relay without memory.admin (Services/Relay.lua). Each 0.7.2 change adds its steps in a block of its own.
RC.versions["0.7.2"] = RC.versions["0.7.2"] or {}
for _, step in ipairs({
    { id = "relay_census", title = "IGUI_ALJ_RelCheck_073_RelayCensus_Title", todo = "IGUI_ALJ_RelCheck_073_RelayCensus_Todo",
        expect = "IGUI_ALJ_RelCheck_073_RelayCensus_Expect", check = "relay_admin", mp = true },
    { id = "relay_orders", title = "IGUI_ALJ_RelCheck_073_RelayOrders_Title", todo = "IGUI_ALJ_RelCheck_073_RelayOrders_Todo",
        expect = "IGUI_ALJ_RelCheck_073_RelayOrders_Expect", mp = true },
    { id = "relay_admin_spawn", title = "IGUI_ALJ_RelCheck_073_RelayAdminSpawn_Title", todo = "IGUI_ALJ_RelCheck_073_RelayAdminSpawn_Todo",
        expect = "IGUI_ALJ_RelCheck_073_RelayAdminSpawn_Expect", mp = true },
}) do table.insert(RC.versions["0.7.2"], step) end

-- 0.7.2: the Trade window shows everything they carry (HandGifts/Trade.lua blocked, GiftWindow.lua). Each 0.7.2 change adds
-- its steps in a block of its own.
RC.versions["0.7.2"] = RC.versions["0.7.2"] or {}
for _, step in ipairs({
    { id = "trade_blocked", title = "IGUI_ALJ_RelCheck_073_TradeBlocked_Title", todo = "IGUI_ALJ_RelCheck_073_TradeBlocked_Todo",
        expect = "IGUI_ALJ_RelCheck_073_TradeBlocked_Expect", setup = { "neutral_npc", "to_neutral" }, check = "trade_blocked" },
}) do table.insert(RC.versions["0.7.2"], step) end

-- 0.7.2: the talk window's quick Equip / Trade button, Back to talk, your own people's Orders tab and Call back from the
-- world (HandGifts/TalkTrade.lua, Residents/TalkOrders.lua, Residents/Menu.lua). No automatic tests: a button's place and
-- label, and where a window comes back, take a person's eyes; the orders' effects are covered offline.
RC.versions["0.7.2"] = RC.versions["0.7.2"] or {}
for _, step in ipairs({
    { id = "talk_quick", title = "IGUI_ALJ_RelCheck_073_TalkQuick_Title", todo = "IGUI_ALJ_RelCheck_073_TalkQuick_Todo",
        expect = "IGUI_ALJ_RelCheck_073_TalkQuick_Expect", setup = "follow" },
    { id = "talk_back", title = "IGUI_ALJ_RelCheck_073_TalkBack_Title", todo = "IGUI_ALJ_RelCheck_073_TalkBack_Todo",
        expect = "IGUI_ALJ_RelCheck_073_TalkBack_Expect", setup = "neutral_npc" },
    { id = "res_orders", title = "IGUI_ALJ_RelCheck_073_ResOrders_Title", todo = "IGUI_ALJ_RelCheck_073_ResOrders_Todo",
        expect = "IGUI_ALJ_RelCheck_073_ResOrders_Expect", setup = "testbase" },
    { id = "escort_callback", title = "IGUI_ALJ_RelCheck_073_EscortCallBack_Title", todo = "IGUI_ALJ_RelCheck_073_EscortCallBack_Todo",
        expect = "IGUI_ALJ_RelCheck_073_EscortCallBack_Expect", setup = "follow" },
}) do table.insert(RC.versions["0.7.2"], step) end

-- 0.8.1: residents go out as A-Life 1.5's companions and come home; a companion moves in (Residents/CompanionAway.lua, Ownership,
-- TalkOrders). Its own block (other 0.8.1 work adds steps the same way). The tests read the server: their stance and post kept
-- while away (companion_away), back once home (companion_home), a companion moved in for good (companion_moved_in). What a
-- player sees (the rows, My people, the walk home) and the multiplayer rules take a person. On A-Life 1.4.6 the tests say they
-- need 1.5 and the steps ask to be skipped.
RC.versions["0.8.1"] = RC.versions["0.8.1"] or {}
RC.checks.companion_away = { hint = "IGUI_ALJ_RelCheck_Check_CompanionAway", kind = "after", timeoutMs = 10000 }
RC.checks.companion_home = { hint = "IGUI_ALJ_RelCheck_Check_CompanionHome", kind = "after", timeoutMs = 30000 }
RC.checks.companion_moved_in = { hint = "IGUI_ALJ_RelCheck_Check_CompanionMovedIn", kind = "after", timeoutMs = 10000 }
local function companionStep(id, name, setup, check, extra)
    local step = { id = id, title = "IGUI_ALJ_RelCheck_081_" .. name .. "_Title", todo = "IGUI_ALJ_RelCheck_081_" .. name .. "_Todo",
        expect = "IGUI_ALJ_RelCheck_081_" .. name .. "_Expect", setup = setup, check = check }
    for k, v in pairs(extra or {}) do step[k] = v end
    return step
end
for _, step in ipairs({
    companionStep("companion_go", "CompanionGo", { "testbase" }, "companion_away"),
    companionStep("companion_away", "CompanionAway"),
    companionStep("companion_home", "CompanionHome", nil, "companion_home"),
    companionStep("companion_dismissed", "CompanionDismissed", nil, "companion_home"),
    companionStep("companion_follower", "CompanionFollower", { "neutral_npc" }),
    companionStep("companion_reload", "CompanionReload", nil, "companion_away"),
    companionStep("companion_move_in", "CompanionMoveIn", nil, "companion_moved_in"),
    companionStep("companion_mp", "CompanionMp", nil, nil, { mp = true }),
}) do table.insert(RC.versions["0.8.1"], step) end

-- 0.8.1: quarters areas (a quarters area dragged out anywhere at a base, indoors or out: Features/BaseAreas area.drawn, the
-- Bases manager's Quarters tool) and beds a comfort (J.bedRule, Residents/RoughSleep.lua). A block of its own: other 0.8.1
-- work adds its steps the same way. Its setups, tests and verdicts are client Services/ReleaseCheckQuarters.lua (the facts:
-- server Services/ReleaseCheckQuartersServer.lua). The tests read that an area is marked, that its tent and sleeping bag
-- count, that a resident living there has their bed in it, and (the 0.8.0 "beds" test) that sleepers lie on their own beds.
-- The drag's red and its words, the lying in a tent, the picker's words and My people's line take a person's eyes. The
-- rules are covered offline (tests/run.lua "quarters area", "bed rule", "rough sleep").
RC.setups.quarters_camp = { hint = "IGUI_ALJ_RelCheck_Setup_QuartersCamp", spOnly = true, confirm = true }
RC.setups.quarters_move = { hint = "IGUI_ALJ_RelCheck_Setup_QuartersMove", spOnly = true, confirm = true }
RC.checks.quarters_area = { hint = "IGUI_ALJ_RelCheck_Check_QuartersArea", kind = "after" }
RC.checks.quarters_area_beds = { hint = "IGUI_ALJ_RelCheck_Check_QuartersAreaBeds", kind = "state", timeoutMs = 150000 }
RC.checks.quarters_area_resident = { hint = "IGUI_ALJ_RelCheck_Check_QuartersAreaResident", kind = "state", timeoutMs = 240000 }
local function s081(id, name, setup, check)
    return { id = id, title = "IGUI_ALJ_RelCheck_081_" .. name .. "_Title", todo = "IGUI_ALJ_RelCheck_081_" .. name .. "_Todo",
        expect = "IGUI_ALJ_RelCheck_081_" .. name .. "_Expect", setup = setup, check = check }
end
RC.versions["0.8.1"] = RC.versions["0.8.1"] or {}
for _, step in ipairs({
    s081("quarters_area_mark", "QuartersMark", { "testbase" }, "quarters_area"),
    s081("quarters_area_beds", "QuartersBeds", { "testbase", "quarters_camp" }, "quarters_area_beds"),
    s081("quarters_area_resident", "QuartersResident", { "testbase", "quarters_camp", "quarters_move" }, "quarters_area_resident"),
    s081("quarters_area_sleep", "QuartersSleep", { "testbase", "quarters_camp", "quarters_move", "night" }, "beds"),
    s081("beds_comfort", "BedsComfort", { "testbase" }),
    s081("beds_needed", "BedsNeeded", { "testbase" }),
    s081("talk_own_rows", "TalkOwnRows", { "testbase" }, "talk_own_rows"),   -- (the talk steps: the block below)
    s081("talk_own_job", "TalkOwnJob", { "testbase" }, "talk_own_job"),
}) do table.insert(RC.versions["0.8.1"], step) end

-- 0.8.1: talking to your own residents in A-Life 1.5's talk window (Residents/TalkHooks.lua): no joining or checkpoint rows
-- for them, even when this machine has no record of the resident, and What do you do around here? answered with their own
-- job. The tests read this machine (client Services/ReleaseCheckTalk.lua): the rows asked of A-Life's own offered rule with
-- no record, the job line built twice. The words and where the rows sit take a person's eyes.
RC.checks.talk_own_rows = { hint = "IGUI_ALJ_RelCheck_Check_TalkOwnRows", kind = "state", timeoutMs = 20000 }
RC.checks.talk_own_job = { hint = "IGUI_ALJ_RelCheck_Check_TalkOwnJob", kind = "state", timeoutMs = 20000 }

-- 0.8.1: Debug > Spawn recruits (server Residents/DebugRecruits.lua). Its setup runs the menu's command for your nearest base
-- (or an allied group with no base near); its test reads the server's outcome (client Services/ReleaseCheckRecruits.lua, facts:
-- server Services/ReleaseCheckRecruitsServer.lua): everyone came, on spots someone can stand on, ordinary saved NPCs, living at
-- the base (or allied). The menu, its words and a save and reload take a person's eyes; the rules are covered offline
-- (tests/run.lua "spawn recruits").
RC.setups.debug_recruits = { hint = "IGUI_ALJ_RelCheck_Setup_DebugRecruits", confirm = true }
RC.checks.debug_recruits = { hint = "IGUI_ALJ_RelCheck_Check_DebugRecruits", kind = "state", timeoutMs = 90000 }
RC.versions["0.8.1"] = RC.versions["0.8.1"] or {}
table.insert(RC.versions["0.8.1"], s081("debug_recruits", "DebugRecruits", { "debug_recruits" }, "debug_recruits"))
-- 0.8.1: A-Life's talk patience leaves our acting rows alone (Core J.socialGateWrap): picking a base from the invite list
-- (the invite said again) and a second order inside its repeat window. It takes a stranger, the talk window and what they
-- answer: no automatic test (offline: tests/run.lua "talk patience:").
table.insert(RC.versions["0.8.1"], s081("talk_acts", "TalkActs", { "testbase", "neutral_npc" }))
-- 0.8.1: escorts ride along (Residents/EscortRide.lua: seated in the player's stopped vehicle, out again when the player gets
-- out; Missions.escortCar holds only one the vehicle leaves behind), and A-Life 1.5's companions board as A-Life has them do.
-- The tests read this machine: an escort, or a companion, seated in the vehicle you're in. Getting out with you and waiting
-- when there's no seat take a person's eyes (offline: tests/run.lua "escort ride:").
RC.checks.escort_ride = { hint = "IGUI_ALJ_RelCheck_Check_EscortRide", kind = "state", timeoutMs = 180000 }
RC.checks.companion_ride = { hint = "IGUI_ALJ_RelCheck_Check_CompanionRide", kind = "state", timeoutMs = 180000 }
table.insert(RC.versions["0.8.1"], s081("escort_ride", "EscortRide", { "testbase" }, "escort_ride"))
table.insert(RC.versions["0.8.1"], s081("escort_left", "EscortLeft", { "testbase" }))
table.insert(RC.versions["0.8.1"], s081("companion_ride", "CompanionRide", { "testbase" }, "companion_ride"))

-- 0.8.2: bases grow with their people, and stores with no limit per kind (Features/BaseAreas: BaseAreas.sideLimit /
-- areaLimit, StoreKinds K.limit, several materials stores). base_growth reads the limits the server gives your nearest base
-- against its residents and the options (rc_base_growth); stores_many reads the store limits and both materials stores of
-- the setup (rc_stores_many). The drag tool's red line, the Bases window's counts, a shrinking crew keeping its areas and a
-- body carried from the far side of a big base take a person's eyes; the rules are covered offline (tests/run.lua "bases
-- grow:", "stores:", "scan scaling:"). (Its own function: this file's main chunk is near the game's 200-locals limit.)
;(function()
    RC.setups.materials_two = { hint = "IGUI_ALJ_RelCheck_Setup_MaterialsTwo", confirm = true }
    RC.checks.base_growth = { hint = "IGUI_ALJ_RelCheck_Check_BaseGrowth", kind = "state", timeoutMs = 90000 }
    RC.checks.stores_many = { hint = "IGUI_ALJ_RelCheck_Check_StoresMany", kind = "state", timeoutMs = 20000 }
    local function s082(id, name, setup, check)
        return { id = id, title = "IGUI_ALJ_RelCheck_082_" .. name .. "_Title", todo = "IGUI_ALJ_RelCheck_082_" .. name .. "_Todo",
            expect = "IGUI_ALJ_RelCheck_082_" .. name .. "_Expect", setup = setup, check = check }
    end
    RC.versions["0.8.2"] = RC.versions["0.8.2"] or {}
    for _, step in ipairs({
        s082("base_growth", "BaseGrowth", { "testbase" }, "base_growth"),
        s082("base_drag", "BaseDrag", { "testbase" }),
        s082("base_keep", "BaseKeep", { "testbase" }),
        s082("stores_many", "StoresMany", { "testbase", "materials_two" }, "stores_many"),
        s082("stores_window", "StoresWindow", { "testbase" }),
        s082("big_base_bodies", "BigBaseBodies"),
    }) do table.insert(RC.versions["0.8.2"], step) end
end)()
-- ---------------------------------------------------------------- wounds, as the medic reads them
-- An NPC's wounds as a plain list { { kind, bandaged, stitched, splinted, disinfected } }: A-Life 1.4's own list with our
-- flags on it (Wounds14's view) while its wounds run, else our 1.3 model (memory.jimmyBody). For the medic's tests.
function RC.woundsOf(memory, hours)
    local out = {}
    if type(memory) ~= "table" then return out end
    local W = J.Wounds14
    local list
    if W ~= nil and type(W.on) == "function" and W.on() and type(W.view) == "function" then
        local ok, view = pcall(W.view, type(memory.injuries) == "table" and memory.injuries or {}, hours, memory)
        list = ok and type(view) == "table" and view.injuries or {}
    else
        local body = J.jimmyField(memory, "jimmyBody")
        list = type(body) == "table" and type(body.injuries) == "table" and body.injuries or {}
    end
    for _, i in ipairs(list) do
        if type(i) == "table" then
            out[#out + 1] = { kind = i.kind, bandaged = i.bandaged == true, stitched = i.stitched == true, splinted = i.splinted == true,
                disinfected = i.disinfected == true }
        end
    end
    return out
end

function RC.treated(wounds)
    local n = 0
    for _, i in ipairs(type(wounds) == "table" and wounds or {}) do
        if i.bandaged or i.stitched or i.splinted or i.disinfected then n = n + 1 end
    end
    return n
end

-- ---------------------------------------------------------------- versions and steps
-- "0.7.1" -> { 0, 7, 1 }; compares part by part, a missing part as 0.
local function parts(v)
    local out = {}
    for n in string.gmatch(tostring(v), "%d+") do out[#out + 1] = tonumber(n) end
    return out
end
function RC.older(a, b)
    local pa, pb = parts(a), parts(b)
    for i = 1, math.max(#pa, #pb) do
        local x, y = pa[i] or 0, pb[i] or 0
        if x ~= y then return x < y end
    end
    return tostring(a) < tostring(b)
end

-- Every version with steps, newest first.
function RC.list()
    local out = {}
    for v, steps in pairs(RC.versions) do if type(steps) == "table" and #steps > 0 then out[#out + 1] = v end end
    table.sort(out, function(a, b) return RC.older(b, a) end)
    return out
end

-- The version the menu offers: this build's when it has steps, else the newest that has.
function RC.current()
    local steps = RC.versions[J.version]
    if type(steps) == "table" and #steps > 0 then return J.version end
    return RC.list()[1]
end

-- The versions the Self-test menu offers: the current one, then the newest other version with steps. A build uploaded
-- without its predecessor (0.8.2 shipped 0.8.1 with it) checks both from the same menu.
function RC.offered()
    local current = RC.current()
    local out = { current }
    for _, v in ipairs(RC.list()) do
        if v ~= current then out[#out + 1] = v break end
    end
    return current ~= nil and out or {}
end

function RC.steps(version)
    local steps = RC.versions[version]
    return type(steps) == "table" and steps or {}
end

-- What's wrong with the data (the tests run it on every version): each step has an id, title, todo and expect, ids are
-- unique within a version, every setup it lists is a known helper (once each), its check a known test, and every helper
-- and test has a hint (and a test a known kind).
function RC.problems(versions, setups, checks)
    versions, setups, checks = versions or RC.versions, setups or RC.setups, checks or RC.checks
    local out = {}
    for v, steps in pairs(versions) do
        local seen = {}
        if type(steps) ~= "table" or #steps == 0 then out[#out + 1] = v .. ": no steps" end
        for i, s in ipairs(type(steps) == "table" and steps or {}) do
            local where = v .. " step " .. i
            for _, field in ipairs({ "id", "title", "todo", "expect" }) do
                if type(s[field]) ~= "string" or s[field] == "" then out[#out + 1] = where .. ": no " .. field end
            end
            if type(s.id) == "string" then
                if seen[s.id] then out[#out + 1] = where .. ": id " .. s.id .. " used twice" end
                seen[s.id] = true
                if string.find(s.id, "[%s\t]") then out[#out + 1] = where .. ": id " .. s.id .. " has a space" end
            end
            if s.setup ~= nil and type(s.setup) ~= "string" and type(s.setup) ~= "table" then out[#out + 1] = where .. ": setup isn't an id or a list" end
            local listed = {}
            for _, id in ipairs(RC.setupIds(s)) do
                if setups[id] == nil then out[#out + 1] = where .. ": unknown setup " .. tostring(id) end
                if listed[id] then out[#out + 1] = where .. ": setup " .. tostring(id) .. " listed twice" end
                listed[id] = true
            end
            if s.check ~= nil and checks[s.check] == nil then out[#out + 1] = where .. ": unknown check " .. tostring(s.check) end
        end
    end
    for id, def in pairs(setups) do
        if type(def) ~= "table" or type(def.hint) ~= "string" then out[#out + 1] = "setup " .. tostring(id) .. ": no hint" end
    end
    for id, def in pairs(checks) do
        if type(def) ~= "table" or type(def.hint) ~= "string" then out[#out + 1] = "check " .. tostring(id) .. ": no hint"
        elseif not RC.kinds[def.kind] then out[#out + 1] = "check " .. tostring(id) .. ": unknown kind " .. tostring(def.kind) end
    end
    table.sort(out)
    return out
end

-- How long a step's test keeps looking (ms).
function RC.timeoutOf(checkId)
    local def = RC.checks[checkId]
    return def and tonumber(def.timeoutMs) or RC.checkTimeoutMs
end

-- What "Run all automatic tests" does with each step that has a test, in order: { { at, step, run, setups, why } }.
--   run = true: run its setups (setups: the ones it may run) and then its test;
--   run = false: leave it, why says why (a key): multiplayer only in single player, the test needs you (after / watch),
--   or its setup asks first or is single player only and the test means nothing without it (not bare).
-- singlePlayer: this game is single player. allowWorld: the setups that ask first may run too (asked once for all of them:
-- RC.worldChanges), so a step held back only by them runs with its whole setup.
-- skip(step): true leaves the step out of the plan altogether (a finished step, with finished steps hidden).
function RC.autoPlan(steps, singlePlayer, allowWorld, skip)
    local out = {}
    for at, step in ipairs(type(steps) == "table" and steps or {}) do
        local def = step.check and RC.checks[step.check] or nil
        if def ~= nil and type(skip) == "function" and skip(step) then def = nil end
        if def ~= nil then
            local row = { at = at, step = step, run = false, setups = {} }
            local blocked = false
            for _, id in ipairs(RC.setupIds(step)) do
                local setup = RC.setups[id]
                if setup == nil or (setup.confirm and allowWorld ~= true) or (setup.spOnly and not singlePlayer) then blocked = true
                else row.setups[#row.setups + 1] = id end
            end
            if step.mp and singlePlayer then row.why = "IGUI_ALJ_RelCheck_AutoWhyMp"
            elseif def.kind ~= "state" then row.why = "IGUI_ALJ_RelCheck_AutoWhyYou"
            elseif blocked and not def.bare then row.why = "IGUI_ALJ_RelCheck_AutoWhySetup"
            else
                row.run = true
                if blocked then row.setups = {} end   -- (a bare test runs on its own: half a setup stages nothing sure)
            end
            out[#out + 1] = row
        end
    end
    return out
end

-- The setups that ask first among those a plan runs, each once, in the order they come: what Run all asks about.
function RC.worldChanges(plan)
    local out, seen = {}, {}
    for _, row in ipairs(type(plan) == "table" and plan or {}) do
        if row.run then
            for _, id in ipairs(row.setups or {}) do
                local def = RC.setups[id]
                if def ~= nil and def.confirm and not seen[id] then seen[id] = true out[#out + 1] = id end
            end
        end
    end
    return out
end

-- ---------------------------------------------------------------- progress
-- A player's progress on a version: { at = the step shown (#steps + 1: the summary), marks = { [id] = { r, note } } }.
function RC.newProgress() return { marks = {} } end

-- A note as one line: tabs and line breaks to spaces, trimmed.
function RC.cleanNote(s)
    s = string.gsub(tostring(s or ""), "[\t\r\n]", " ")
    return (string.gsub(s, "^%s*(.-)%s*$", "%1"))
end

-- Mark a step. "bad" needs a note: false and the key to show when it has none. An automatic test's result
-- (autopass / autofail) carries what it saw as the note.
function RC.mark(progress, step, result, note)
    if type(progress) ~= "table" or type(step) ~= "table" or RC.resultKeys[result] == nil then return false, nil end
    note = RC.cleanNote(note)
    if result == "bad" and note == "" then return false, "IGUI_ALJ_RelCheck_NeedWhy" end
    progress.marks = progress.marks or {}
    progress.marks[step.id] = { r = result, note = note }
    return true
end

-- An automatic test's verdict as a mark: true AUTO PASS, RC.NOT_SET_UP NOT SET UP, anything else AUTO FAIL.
function RC.markAuto(progress, step, pass, evidence)
    local result = (pass == RC.NOT_SET_UP and "notsetup") or (pass == true and "autopass") or "autofail"
    return RC.mark(progress, step, result, evidence)
end

function RC.isAuto(mark) return type(mark) == "table" and (mark.r == "autopass" or mark.r == "autofail" or mark.r == "notsetup") end

-- A mark that leaves the step to do: none, or NOT SET UP (what it saw is kept as the reason).
function RC.isOpen(mark) return mark == nil or mark.r == "notsetup" end

function RC.markOf(progress, step)
    local marks = type(progress) == "table" and progress.marks or nil
    return type(marks) == "table" and type(step) == "table" and marks[step.id] or nil
end

-- { good, bad, skip, autopass, autofail, notsetup, open, total }: a NOT SET UP step counts as not done too.
function RC.counts(steps, progress)
    local c = { good = 0, bad = 0, skip = 0, autopass = 0, autofail = 0, notsetup = 0, open = 0, total = #steps }
    for _, s in ipairs(steps) do
        local m = RC.markOf(progress, s)
        if m ~= nil and c[m.r] ~= nil then c[m.r] = c[m.r] + 1 end
        if m == nil or c[m.r] == nil or m.r == "notsetup" then c.open = c.open + 1 end
    end
    return c
end

-- The first step still to do (not marked, or NOT SET UP), or nil.
function RC.firstOpen(steps, progress)
    for i, s in ipairs(steps) do if RC.isOpen(RC.markOf(progress, s)) then return i end end
    return nil
end

-- Where the window opens: the saved place, else the first open step, else the summary (#steps + 1). With finished steps
-- hidden (showDone not true), a saved place on a finished step moves to the next step shown, else the first one shown, else
-- the summary.
function RC.resumeAt(steps, progress, showDone)
    local n = #steps
    local at = type(progress) == "table" and tonumber(progress.at) or nil
    if at == nil then return RC.firstOpen(steps, progress) or (n + 1) end
    at = math.max(1, math.min(n + 1, math.floor(at)))
    if at > n or RC.isShown(steps, progress, at, showDone) then return at end
    local nextAt = RC.nextShown(steps, progress, at, showDone)
    if nextAt <= n then return nextAt end
    return RC.nextShown(steps, progress, 0, showDone)
end

-- Back, Next, and the move after a mark (Next): within 1 .. #steps + 1 (the summary).
function RC.back(at, n) return math.max(1, math.min(n + 1, (tonumber(at) or 1) - 1)) end
function RC.forward(at, n) return math.max(1, math.min(n + 1, (tonumber(at) or 0) + 1)) end
function RC.isSummary(at, n) return (tonumber(at) or 0) > n end

-- ---------------------------------------------------------------- finished steps hidden
-- With "Show finished steps" off (the default), a step marked LOOKS GOOD or AUTO PASS is finished: Back, Next, the step
-- counter, where the window opens and Run all pass it by. LOOKS BAD, AUTO FAIL, NOT SET UP, skipped and not done stay.
-- Marks are kept either way, and the summary and the report list every step.
function RC.isFinished(mark) return type(mark) == "table" and (mark.r == "good" or mark.r == "autopass") end

-- Is step i shown? keep: the step on screen, shown even once finished (until you move off it).
function RC.isShown(steps, progress, i, showDone, keep)
    if showDone == true or i == keep then return true end
    return not RC.isFinished(RC.markOf(progress, steps[i]))
end

-- Next and Back over the steps shown: the next one after at (else the summary, #steps + 1); the one before at (else at
-- stays where it is, or from the summary with every step finished, the summary).
function RC.nextShown(steps, progress, at, showDone)
    local n = #steps
    for i = math.max(1, math.floor((tonumber(at) or 0) + 1)), n do
        if RC.isShown(steps, progress, i, showDone) then return i end
    end
    return n + 1
end

function RC.prevShown(steps, progress, at, showDone)
    local n = #steps
    at = math.max(1, math.min(n + 1, math.floor(tonumber(at) or 1)))
    for i = math.min(n, at - 1), 1, -1 do
        if RC.isShown(steps, progress, i, showDone) then return i end
    end
    return at
end

-- The step counter: { at = the shown step's place among the steps shown, total = how many are shown, hidden = finished
-- steps passed by }. at is nil on the summary.
function RC.position(steps, progress, at, showDone)
    local n = #steps
    local out = { total = 0, hidden = 0 }
    local here = math.floor(tonumber(at) or 0)
    for i = 1, n do
        if RC.isShown(steps, progress, i, showDone, here) then
            out.total = out.total + 1
            if i == here then out.at = out.total end
        else
            out.hidden = out.hidden + 1
        end
    end
    return out
end

-- ---------------------------------------------------------------- the progress file
-- A line per mark ("<version>\t<player>\t<id>\t<result>\t<note>") and one for the step shown ("...\t@at\t<n>\t").
-- The player's settings, for every version, sit under the version RC.prefsKey: "*\t<player>\t@show\t<0|1>\t" (Show
-- finished steps).
RC.prefsKey = "*"

-- Lines are written in the order they were made (seq: the line's place when read, newer lines after), so the file tells
-- which mark is the latest; lines with the same seq (none given) keep player, then step shown, setting, marks by id.
local lineKind = { ["@at"] = 1, ["@show"] = 2 }

function RC.encode(all)
    local rows = {}
    for k, p in pairs(all) do
        local version, who = string.match(k, "^(%S+) (%S+)$")
        if version ~= nil and type(p) == "table" then
            if tonumber(p.at) then
                rows[#rows + 1] = { seq = tonumber(p.atSeq) or 0, k = k, id = "@at",
                    line = table.concat({ version, who, "@at", tostring(math.floor(p.at)), "" }, "\t") }
            end
            if version == RC.prefsKey and p.showDone ~= nil then
                rows[#rows + 1] = { seq = tonumber(p.showSeq) or 0, k = k, id = "@show",
                    line = table.concat({ version, who, "@show", p.showDone == true and "1" or "0", "" }, "\t") }
            end
            for id, m in pairs(type(p.marks) == "table" and p.marks or {}) do
                rows[#rows + 1] = { seq = tonumber(m.seq) or 0, k = k, id = id,
                    line = table.concat({ version, who, id, tostring(m.r), RC.cleanNote(m.note) }, "\t") }
            end
        end
    end
    table.sort(rows, function(a, b)
        if a.seq ~= b.seq then return a.seq < b.seq end
        if a.k ~= b.k then return a.k < b.k end
        local ka, kb = lineKind[a.id] or 3, lineKind[b.id] or 3
        if ka ~= kb then return ka < kb end
        return a.id < b.id
    end)
    local lines = {}
    for i, row in ipairs(rows) do lines[i] = row.line end
    return lines
end

-- Lines back to { ["<version> <player>"] = progress }. Odd lines are skipped. Each mark keeps who made it (m.who) and its
-- line's place (m.seq; p.atSeq, p.showSeq for the step shown and the setting): a later line was written later.
function RC.decode(lines)
    local all = {}
    for n, line in ipairs(lines) do
        local version, who, id, r, note = string.match(tostring(line), "^([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]*)\t?(.*)$")
        if version ~= nil then
            local k = version .. " " .. who
            local p = all[k] or RC.newProgress()
            all[k] = p
            if id == "@at" then
                p.at, p.atSeq = tonumber(r), n
            elseif id == "@show" then
                p.showDone, p.showSeq = r == "1", n
            elseif RC.resultKeys[r] ~= nil then
                p.marks[id] = { r = r, note = RC.cleanNote(note), who = who, seq = n }
            end
        end
    end
    return all
end

-- The player's key in the file: the username (spaces made "_"), else "player" (as WindowGeom's).
function RC.playerKey(p)
    local _, name = J.call(p, "getUsername")
    if type(name) ~= "string" or name == "" then name = "player" end
    return (string.gsub(name, "%s", "_"))
end

function RC.readLines(fileName)
    local out = {}
    if type(getFileReader) ~= "function" then return out end
    local ok, reader = pcall(getFileReader, fileName, false)
    if not ok or reader == nil then return out end
    pcall(function()
        local line = reader:readLine()
        while line ~= nil do
            out[#out + 1] = tostring(line)
            line = reader:readLine()
        end
    end)
    pcall(function() reader:close() end)
    return out
end

function RC.writeLines(fileName, lines)
    if type(getFileWriter) ~= "function" then return false end
    local ok, writer = pcall(getFileWriter, fileName, true, false)
    if not ok or writer == nil then return false end
    local wrote = pcall(function() for _, line in ipairs(lines) do writer:write(line .. "\n") end end)
    pcall(function() writer:close() end)
    return wrote
end

-- Marks carried from a version that was never uploaded to the one that ships its steps: a player with marks on `from` and
-- none on `to` starts `to` with them, except the steps fixed again since (`redo`), which are open again.
RC.carryOver = { { from = "0.7.1", to = "0.7.2", redo = { door_trader = true, beds = true, escort = true } } }

function RC.carry(all)
    for _, c in ipairs(RC.carryOver) do
        local adds = {}
        for k, p in pairs(all) do
            local version, who = string.match(k, "^(%S+) (%S+)$")
            if version == c.from and type(p) == "table" and all[c.to .. " " .. who] == nil then
                local q = RC.newProgress()
                for id, m in pairs(type(p.marks) == "table" and p.marks or {}) do
                    if not c.redo[id] then q.marks[id] = { r = m.r, note = m.note, who = m.who, seq = m.seq } end
                end
                adds[c.to .. " " .. who] = q
            end
        end
        for k, q in pairs(adds) do all[k] = q end
    end
    return all
end

-- Every player's progress from the file, carried over.
function RC.readAll()
    return RC.carry(RC.decode(RC.readLines(RC.progressFile)))
end

-- The marks belong to the release, not the character (the test save is rebuilt with a new one for each run): every
-- player's marks on version as one progress, each step's latest mark winning (a later Looks good / bad / skip replaces an
-- automatic mark, and a later Run test on the step replaces a mark made by hand, as in one player's progress). The step
-- shown and the Show finished steps setting are this player's, else the latest anyone saved.
function RC.merged(all, version, who)
    local out = RC.newProgress()
    local atSeq, own = nil, nil
    for k, p in pairs(all) do
        local v, w = string.match(k, "^(%S+) (%S+)$")
        if v == tostring(version) and type(p) == "table" then
            for id, m in pairs(type(p.marks) == "table" and p.marks or {}) do
                local had = out.marks[id]
                local seq, hadSeq = tonumber(m.seq) or 0, had and (tonumber(had.seq) or 0) or nil
                if had == nil or seq > hadSeq or (seq == hadSeq and w == who) then out.marks[id] = m end
            end
            if w == who then own = p
            elseif tonumber(p.at) and (atSeq == nil or (tonumber(p.atSeq) or 0) > atSeq) then
                out.at, atSeq = p.at, tonumber(p.atSeq) or 0
            end
        end
    end
    if own ~= nil and tonumber(own.at) then out.at = own.at end
    local prefs, showSeq = all[RC.prefsKey .. " " .. who], nil
    if type(prefs) == "table" and prefs.showDone ~= nil then
        out.showDone = prefs.showDone == true
    else
        out.showDone = false
        for k, p in pairs(all) do
            local v = string.match(k, "^(%S+) %S+$")
            if v == RC.prefsKey and type(p) == "table" and p.showDone ~= nil and (showSeq == nil or (tonumber(p.showSeq) or 0) > showSeq) then
                out.showDone, showSeq = p.showDone == true, tonumber(p.showSeq) or 0
            end
        end
    end
    return out
end

-- The release's progress on version as this player sees it, with Show finished steps as progress.showDone (true or false).
function RC.load(version, player)
    return RC.merged(RC.readAll(), version, RC.playerKey(player))
end

-- Keep this player's marks on version (made since loading: a mark with no who, written now, after every other line) and
-- the step shown, and their setting from progress.showDone. Other players' marks in the progress stay theirs, and a
-- mark of this player's that a newer one hides stays in the file (one taken out of the progress goes); everyone else's
-- lines are as they were.
function RC.save(version, player, progress)
    local all, who = RC.readAll(), RC.playerKey(player)
    local key = tostring(version) .. " " .. who
    local mine = all[key] or RC.newProgress()
    all[key] = mine
    local seq = 0
    for _, p in pairs(all) do
        if type(p) == "table" then
            seq = math.max(seq, tonumber(p.atSeq) or 0, tonumber(p.showSeq) or 0)
            for _, m in pairs(type(p.marks) == "table" and p.marks or {}) do seq = math.max(seq, tonumber(m.seq) or 0) end
        end
    end
    if type(progress) == "table" then
        local marks = type(progress.marks) == "table" and progress.marks or {}
        for id in pairs(mine.marks) do
            if marks[id] == nil then mine.marks[id] = nil end
        end
        local ids = {}
        for id, m in pairs(marks) do
            if type(m) == "table" and m.who == nil then ids[#ids + 1] = id end
        end
        table.sort(ids)
        for _, id in ipairs(ids) do
            local m = marks[id]
            seq = seq + 1
            m.who, m.seq = who, seq
            mine.marks[id] = { r = m.r, note = m.note, who = who, seq = seq }
        end
        if tonumber(progress.at) then
            seq = seq + 1
            mine.at, mine.atSeq = progress.at, seq
        end
        if progress.showDone ~= nil then
            seq = seq + 1
            all[RC.prefsKey .. " " .. who] = { marks = {}, showDone = progress.showDone == true, showSeq = seq }
        end
    end
    return RC.writeLines(RC.progressFile, RC.encode(all))
end

-- ---------------------------------------------------------------- the report
function RC.reportFile(version) return "alj_release_check_" .. tostring(version) .. ".txt" end

-- The A-Life version installed (its mod.info), or "?".
function RC.alifeVersion() return J.alifeVersion() or "?" end

function RC.mode()
    if J.isMultiplayerClient() then return "multiplayer client" end
    if J.isMultiplayer() then return "multiplayer server" end
    return "single player"
end

function RC.now()
    if type(os) ~= "table" or type(os.date) ~= "function" then return "?" end
    local ok, s = pcall(os.date, "%Y-%m-%d %H:%M:%S")
    return ok and tostring(s) or "?"
end

-- The report as lines. info: { version, mod, alife, mode, date, player }; text(key) words a step's keys (J.t in game).
-- English labels around the step texts: it's read by the developer, like the other test reports.
function RC.reportLines(info, steps, progress, text)
    text = text or function(k) return k end
    local c = RC.counts(steps, progress)
    local out = {
        "Release check " .. tostring(info.version),
        "Jeem Extension " .. tostring(info.mod) .. ", Project A-Life " .. tostring(info.alife) .. ", " .. tostring(info.mode),
        "Date: " .. tostring(info.date) .. ", player: " .. tostring(info.player),
        string.format("Summary: %d looks good, %d looks bad, %d skipped, %d not done (of %d)", c.good, c.bad, c.skip, c.open, c.total)
            .. ((c.autopass + c.autofail + c.notsetup > 0) and string.format("; automatic tests: %d passed, %d failed, %d not set up", c.autopass,
                c.autofail, c.notsetup) or ""),
        "",
    }
    for i, s in ipairs(steps) do
        local m = RC.markOf(progress, s)
        local word = m and RC.reportWords[m.r] or "NOT DONE"
        out[#out + 1] = string.format("%d. [%s] %s (%s)%s", i, word, RC.cleanNote(text(s.title)), s.id, s.mp and " - multiplayer only" or "")
        if m ~= nil and m.note ~= nil and m.note ~= "" then out[#out + 1] = (RC.isAuto(m) and "   Seen: " or "   Note: ") .. m.note end
    end
    return out
end

-- Write the report and print it to the console ("[ALIFE-JIMMY] release check: ..."). True when the file was written.
function RC.writeReport(version, lines)
    for _, line in ipairs(lines) do J.log("release check: " .. line) end
    return RC.writeLines(RC.reportFile(version), lines)
end

-- ---------------------------------------------------------------- text for the window
-- Text for ISRichTextPanel: it reads anything in angle brackets as a tag, so a translation's <name> would vanish. A lone
-- ">" (My people > Bases) is no tag and stays.
function RC.plain(text)
    text = string.gsub(tostring(text or ""), "<([^<>]*)>", "(%1)")
    return (string.gsub(text, "<", "("))
end

return RC
