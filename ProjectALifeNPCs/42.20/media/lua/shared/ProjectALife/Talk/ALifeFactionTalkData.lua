ProjectALife = ProjectALife or {}

local Data = {}
ProjectALife.FactionTalkData = Data

Data.limits = { visible = 4, poolMax = 12, optionMax = 62, impactMax = 58, lineMax = 150, askedHours = 8, hintMax = 1 }

Data.tabs = { talk = "Personal", orders = "Orders" }

Data.groupOf = {
    civilian = "civ", family = "civ", worker = "work", rescue = "rescue", law = "law", swat = "law",
    military = "mil", elite = "mil", outlaw = "out", club = "out", crime = "out", raider = "raid", gang = "raid",
    prison = "raid",
}

Data.words = {
    { id = "medic", words = { "nurse", "doctor", "medic", "paramedic", "orderly", "carer", "pharmac", "surgeon", "emt", "veterinar" } },
    { id = "clergy", words = { "pastor", "deacon", "priest", "congregant", "chaplain" } },
    { id = "firefighter", words = { "firefighter", "fire officer", "fireman" } },
    { id = "mechanic", words = { "mechanic", "engineer", "equipment", "driver", "dispatcher", "welder", "lineman", "technician" } },
    { id = "builder", words = { "carpenter", "builder", "foreman", "crew chief", "deckhand", "skipper" } },
    { id = "farmer", words = { "grower", "farm", "picker", "trapper", "hunter", "stable", "orchard", "rancher", "hired hand", "angler" } },
}

Data.roleProfession = {
    rescue_medical = "medic", rescue_firefighter = "firefighter", rescue_clergy = "clergy",
    law_deputy = "police", law_sheriff = "police", law_officer = "police", law_sergeant = "police",
    law_trooper = "police", law_corrections = "police", swat_lead = "police", swat_operator = "police",
    soldier = "soldier", soldier_nco = "soldier", soldier_green = "soldier", elite_operator = "soldier",
    elite_delta = "soldier", militia = "soldier", mercenary = "soldier", deserter = "crook",
    outlaw = "crook", raider = "crook", raider_boss = "crook", gang_member = "crook", gang_boss = "crook",
    biker = "crook", biker_boss = "crook", crime_member = "crook", prisoner = "crook",
    worker = "laborer",
}

Data.groupFallback = { civ = "survivor", work = "laborer", rescue = "survivor", law = "police", mil = "soldier", out = "crook", raid = "crook" }

Data.canAsk = {
    civ = true, work = true, rescue = true, law = false, mil = false, out = false, raid = false,
}

Data.canAskPro = { medic = true, clergy = true, farmer = true, firefighter = true, builder = true, mechanic = true }

Data.headExtras = { "PRO_LAW", "PRO_MEDIC", "PRO_MILITARY", "PRO_TRADE", "THANKS", "SORRY", "FAREWELL", "ASK_OKAY", "OFFER_HELP", "ENCOURAGE" }
Data.headCap = 2

Data.pools = {
    medic = { "ASK_MEDS", "F2_MED_BLEED", "F2_MED_BITTEN", "F2_RAID_WARN", "ASK_NEWS", "ASK_DANGER", "HOW_ARE_YOU", "ASK_GROUP", "ASK_HOME", "ASK_ABOUT_ME", "ASK_FAMILY", "ASK_ADVICE" },
    police = { "F2_LAW_AREA", "F2_LAW_PAPERS", "ASK_ORDERS", "ASK_DANGER", "F2_TIP_DEN", "ASK_NEWS", "ASK_PASSAGE", "F2_RAID_WARN", "ASK_GROUP", "ASK_ABOUT_ME", "ASK_JOB_BEFORE", "ASK_RELATIONS" },
    soldier = { "F2_MIL_UNIT", "ASK_ORDERS", "F2_MIL_BRIEF", "ASK_MILITARY", "ASK_DANGER", "F2_TIP_DEN", "ASK_PASSAGE", "ASK_NEWS", "ASK_GROUP", "ASK_ABOUT_ME", "ASK_RELATIONS", "ASK_FORT_KNOX" },
    farmer = { "F2_FARM_CROP", "F2_FARM_SWAP", "ASK_FOOD", "ASK_WATER", "ASK_NEWS", "ASK_DANGER", "ASK_HOME", "ASK_FAMILY", "ASK_DESTINATION", "F2_RAID_WARN", "ASK_ABOUT_ME", "ASK_ADVICE" },
    mechanic = { "F2_MECH_CARS", "F2_MECH_TOOLS", "ASK_FOOD", "ASK_LOOT_SPOT", "ASK_NEWS", "ASK_DANGER", "ASK_JOB_BEFORE", "ASK_GROUP", "ASK_ADVICE", "F2_RAID_WARN", "ASK_ABOUT_ME", "ASK_HOME" },
    builder = { "F2_BUILD_WALLS", "ASK_WATER", "ASK_LOOT_SPOT", "ASK_ADVICE", "ASK_DANGER", "ASK_NEWS", "ASK_GROUP", "ASK_JOB_BEFORE", "F2_RAID_WARN", "ASK_HOME", "ASK_ABOUT_ME", "ASK_SHELTER" },
    firefighter = { "F2_FIRE_WRECKS", "ASK_SHELTER", "ASK_MEDS", "ASK_DANGER", "F2_TIP_DEN", "ASK_NEWS", "ASK_GROUP", "F2_RAID_WARN", "ASK_ADVICE", "ASK_ABOUT_ME", "ASK_HOME", "HOW_ARE_YOU" },
    clergy = { "F2_PRAY", "ASK_SHELTER", "ASK_NEWS", "ASK_FOOD", "ASK_WHAT_HAPPENED", "TELL_STORY", "ASK_DANGER", "F2_RAID_WARN", "ASK_ABOUT_ME", "ASK_HOME", "ASK_FAMILY", "ASK_MISS" },
    crook = { "F2_CROOK_TIME", "F2_BADGE_SHOW", "ASK_TOLL", "ASK_PASSAGE", "ASK_GROUP", "ASK_LOOT_SPOT", "ASK_NEWS", "ASK_DANGER", "ASK_ABOUT_ME", "ASK_RELATIONS", "ASK_NAME", "JOIN_REQUEST" },
    survivor = { "ASK_NEWS", "ASK_DANGER", "ASK_FOOD", "ASK_GROUP", "ASK_HOME", "ASK_ABOUT_ME", "ASK_NAME", "ASK_FAMILY", "ASK_DESTINATION", "F2_RAID_WARN", "JOIN_REQUEST", "WALK_WITH_ME" },
    laborer = { "ASK_JOB_BEFORE", "ASK_FOOD", "ASK_NEWS", "ASK_DANGER", "ASK_LOOT_SPOT", "ASK_GROUP", "ASK_HOME", "ASK_ABOUT_ME", "F2_RAID_WARN", "JOIN_REQUEST", "ASK_NAME", "ASK_ADVICE" },
}

Data.orderIds = { "F2_ORD_FOLLOW", "F2_ORD_HOLD", "F2_ORD_GUARD", "F2_ORD_AWAY", "F2_ORD_SHARE", "F2_ORD_STAND" }
Data.holdUpIds = { "ORDER_HANDS_UP", "ORDER_DROP_WEAPON", "ORDER_GET_OUT", "ORDER_ROB" }
Data.holdUpFull = { "ORDER_HANDS_UP", "ORDER_DROP_WEAPON", "ORDER_SURRENDER", "ORDER_ROB", "ORDER_GET_OUT", "ORDER_LEAVE_AREA" }
Data.holdUpSet = {}
for _, id in ipairs(Data.holdUpFull) do Data.holdUpSet[id] = true end

Data.rows = {
    { id = "F2_RAID_WARN", tab = "Personal", text = "Heard of anyone planning a raid?", need = { kind = "rep", min = 2 },
        impact = "A friend may warn you of a real raid", risk = "Needs a bond with them", effect = "raid_info",
        stances = { friendly = true, neutral = true } },
    { id = "F2_TIP_DEN", tab = "Personal", text = "Know where the bad crews sleep?", pro = { "police", "soldier", "firefighter" },
        need = { kind = "rep", min = 1 }, impact = "Marks a real crew den on your map", risk = "They only tell people they trust",
        effect = "tip_den", stances = { friendly = true, neutral = true } },
    { id = "F2_MED_BLEED", tab = "Personal", text = "How do I stop a bad bleed?", pro = { "medic" },
        impact = "Free advice, they warm to you", effect = "advice", delta = 1 },
    { id = "F2_MED_BITTEN", tab = "Personal", text = "What do you do with the bitten?", pro = { "medic" },
        impact = "Shows how they treat the bitten", effect = "flavor" },
    { id = "F2_LAW_AREA", tab = "Personal", text = "Anyone dangerous working this area?", pro = { "police" },
        impact = "Marks a real den if they trust you", effect = "tip_den_trust", need = { kind = "rep", min = 1, soft = true } },
    { id = "F2_LAW_PAPERS", tab = "Personal", text = "Do I need papers to move around?", pro = { "police" },
        impact = "Tells you what they check for", effect = "flavor" },
    { id = "F2_MIL_UNIT", tab = "Personal", text = "What unit are you with?", pro = { "soldier" },
        impact = "A veteran earns quick respect", effect = "unit", delta = 1 },
    { id = "F2_MIL_BRIEF", tab = "Personal", text = "Any word on what's out there?", pro = { "soldier" },
        need = { kind = "rep", min = 2 }, impact = "A trusted contact gives a real briefing", risk = "Needs their trust",
        effect = "raid_info", stances = { friendly = true, neutral = true } },
    { id = "F2_FARM_CROP", tab = "Personal", text = "How are the crops holding up?", pro = { "farmer" },
        impact = "Easy talk, small gain in standing", effect = "advice", delta = 1 },
    { id = "F2_FARM_SWAP", tab = "Personal", text = "Got food to swap for something?", pro = { "farmer" },
        impact = "They may hand over food", effect = "alias", alias = "ASK_FOOD" },
    { id = "F2_MECH_CARS", tab = "Personal", text = "Know anything about cars and fuel?", pro = { "mechanic" },
        impact = "Easy talk, small gain in standing", effect = "advice", delta = 1 },
    { id = "F2_MECH_TOOLS", tab = "Personal", text = "Any spare tools you can part with?", pro = { "mechanic" },
        impact = "They size up what you carry", effect = "flavor" },
    { id = "F2_BUILD_WALLS", tab = "Personal", text = "How would you hold a house against a crew?", pro = { "builder" },
        impact = "Free advice, they warm to you", effect = "advice", delta = 1 },
    { id = "F2_FIRE_WRECKS", tab = "Personal", text = "Any wrecks or fires I should stay clear of?", pro = { "firefighter" },
        impact = "They warn you about the roads", effect = "flavor" },
    { id = "F2_PRAY", tab = "Personal", text = "Say a word for the ones we lost?", pro = { "clergy" },
        impact = "They soften, standing goes up", effect = "advice", delta = 2 },
    { id = "F2_CROOK_TIME", tab = "Personal", text = "I did time myself", pro = { "crook" },
        impact = "Earns respect from hard cases", risk = "1 in 4 hear a liar and turn on you", effect = "kos_didtime",
        stances = { friendly = true, neutral = true, careful = true } },
    { id = "F2_BADGE_SHOW", tab = "Personal", text = "I'm police, look at this badge", pro = { "crook", "police", "soldier" },
        impact = "A badge can end the standoff", risk = "Half of them see through it and turn", hint = "Needs a badge in your pack", effect = "kos_badge",
        need = { kind = "badge" }, stances = { friendly = true, neutral = true, careful = true } },

    { id = "F2_ORD_FOLLOW", tab = "Orders", text = "Fall in with me", need = { kind = "rep", min = 2 }, effect = "follow",
        impact = "They follow you for two minutes", risk = "They need to trust you", crewOnly = true, cmpTwin = true },
    { id = "F2_ORD_HOLD", tab = "Orders", text = "Hold here and keep your eyes open", need = { kind = "rep", min = 1 }, effect = "hold",
        impact = "They stand their ground for five minutes", risk = "They need to know you", crewOnly = true, cmpTwin = true },
    { id = "F2_ORD_GUARD", tab = "Orders", text = "Watch this building for me", need = { kind = "rep", min = 2 }, effect = "guard",
        impact = "They man a window for three hours", risk = "They need to trust you", crewOnly = true, cmpTwin = true },
    { id = "F2_ORD_AWAY", tab = "Orders", text = "Move along, we're done here", effect = "away",
        impact = "They leave the area", risk = "Strangers may take it badly", crewOnly = true, cmpTwin = true },
    { id = "F2_ORD_SHARE", tab = "Orders", text = "Can you spare some supplies?", effect = "share",
        impact = "A friend may hand over supplies", risk = "Asking too often costs standing", crewOnly = true, cmpTwin = true },
    { id = "F2_ORD_STAND", tab = "Orders", text = "Stand down, I've got it from here", effect = "stand",
        impact = "Ends their current order", crewOnly = true, cmpTwin = true },
    { id = "F2_ASK_SPARE", tab = "Personal", text = "Got anything you could spare?", effect = "share", stranger = true, flag = "dialogue4_crew_gate",
        pro = { "police", "soldier", "crook" },
        impact = "They might hand over a little food or meds", risk = "Ask too often and they get sick of you",
        stances = { friendly = true, neutral = true } },
}

Data.impacts = {
    ASK_FOOD = { impact = "A friend may hand over food", risk = "Strangers say no" },
    ASK_WATER = { impact = "A friend may hand over water", risk = "Strangers say no" },
    ASK_MEDS = { impact = "A friend may hand over medical supplies", risk = "Strangers say no" },
    JOIN_REQUEST = { impact = "They may take you in", risk = "Low standing means a no" },
    WALK_WITH_ME = { impact = "They walk with you for a while" },
    ASK_HOME = { impact = "Marks their home on your map", risk = "Only if they trust you" },
    ASK_ABOUT_ME = { impact = "Tells you what they heard about you" },
    ASK_TOLL = { impact = "Learn the price to pass" },
    ASK_PASSAGE = { impact = "Learn how to get past a checkpoint" },
    ASK_RELATIONS = { impact = "Learn how to earn their trust" },
    ASK_NEWS = { impact = "They share what they heard" },
    ASK_DANGER = { impact = "They warn you about local trouble" },
    ASK_LOOT_SPOT = { impact = "They hint where supplies might be" },
    ASK_NAME = { impact = "Learn their name" },
    ASK_GROUP = { impact = "Learn who they run with" },
    ASK_ORDERS = { impact = "Learn what they are guarding" },
    ASK_SHELTER = { impact = "Learn where people take shelter" },
    ASK_MILITARY = { impact = "Learn what they know about the army" },
    ASK_FORT_KNOX = { impact = "Learn what they know about the fort" },
    ASK_JOB_BEFORE = { impact = "Small talk, they relax a little" },
    ASK_FAMILY = { impact = "Small talk, they relax a little" },
    ASK_MISS = { impact = "Small talk, they relax a little" },
    TELL_STORY = { impact = "Small talk, they relax a little" },
    ASK_ADVICE = { impact = "Free advice from someone who survived" },
    ASK_WHAT_HAPPENED = { impact = "Learn what they lived through" },
    ASK_DESTINATION = { impact = "Learn where they are heading" },
    HOW_ARE_YOU = { impact = "Small talk lifts their mood" },
    PRO_LAW = { impact = "Your badge buys you a hearing" },
    PRO_MEDIC = { impact = "Your training buys you a hearing" },
    PRO_MILITARY = { impact = "Your service buys you a hearing" },
    PRO_TRADE = { impact = "Your skills buy you a hearing" },
    ORDER_HANDS_UP = { impact = "Makes them raise their hands", risk = "Armed people may fight back" },
    ORDER_DROP_WEAPON = { impact = "Makes them drop the weapon", risk = "Armed people may fight back" },
    ORDER_GET_OUT = { impact = "Makes them leave at once", risk = "Armed people may fight back" },
    ORDER_ROB = { impact = "Makes them hand over their things", risk = "Costs standing, may start a fight" },
}

Data.kos = {
    badge = { detectPercent = 50, realJobPercent = 0, item = "Base.Badge", opinion = { ok = 4, fail = -12 } },
    didtime = { madPercent = 25, burglarPercent = 10, opinion = { ok = 4, fail = -10 } },
    claim = { detectPercent = 80, realJobPercent = 0, opinion = { ok = 4, fail = -12 } },
    groups = {
        civ = { badge = "relax", didtime = "wary" },
        work = { badge = "relax", didtime = "wary" },
        rescue = { badge = "relax", didtime = "wary" },
        law = { badge = "check", didtime = "wary" },
        mil = { badge = "check", didtime = "wary" },
        out = { badge = "back_off", didtime = "respect" },
        raid = { badge = "back_off", didtime = "respect" },
    },
}

Data.kos.askTags = {
    badge = { ENC_OPEN = true, ENC_ASK_WHO = true, ENC_DEMAND_TOLL = true, ENC_DEMAND_DROP = true },
    didtime = { ENC_ASK_WHO = true, ENC_ASK_CARRY = true, ENC_DEMAND_TOLL = true },
    claim = { ENC_ASK_WHO = true, ENC_DEMAND_TOLL = true, ENC_DEMAND_DROP = true },
}

Data.encounterAnswers = {
    ENC_OPEN = { "ENC_ANS_ALONE", "ENC_ANS_GROUP", "ENC_ANS_PASSING", "ENC_ANS_REFUSE" },
    ENC_ASK_WHO = { "ENC_ANS_PASSING", "ENC_ANS_ALONE", "ENC_ANS_GROUP", "ENC_ANS_LEAVING", "ENC_ANS_REFUSE" },
    ENC_ASK_INTENT = { "ENC_ANS_PASSING", "ENC_ANS_LEAVING", "ENC_ANS_JOIN", "ENC_ANS_REFUSE" },
    ENC_ASK_HOWMANY = { "ENC_ANS_ALONE", "ENC_ANS_GROUP", "ENC_ANS_LEAVING", "ENC_ANS_REFUSE" },
    ENC_ASK_CARRY = { "ENC_ANS_LITTLE", "ENC_ANS_PAY", "ENC_ANS_LEAVING", "ENC_ANS_REFUSE" },
    ENC_DEMAND_DROP = { "ENC_ANS_COMPLY", "ENC_ANS_REFUSE" },
    ENC_DEMAND_LEAVE = { "ENC_ANS_LEAVING", "ENC_ANS_REFUSE" },
    ENC_DEMAND_TOLL = { "ENC_ANS_PAY", "ENC_ANS_LITTLE", "ENC_ANS_LEAVING", "ENC_ANS_REFUSE" },
    ENC_ASK_HELP = { "ENC_ANS_HELP", "ENC_ANS_SPARE", "ENC_ANS_LEAVING", "ENC_ANS_REFUSE" },
}

Data.encounterGroups = {
    law = "law", mil = "mil", out = "brigand", raid = "brigand", civ = "settler", work = "settler", rescue = "settler",
}

Data.variants = {
    law = {
        { id = "law_checkpoint", weight = 4, patch = { callout = 0.7, toll = false, join = 0.05, questions = { "ENC_ASK_WHO", "ENC_ASK_HOWMANY", "ENC_DEMAND_LEAVE" } },
            gate = {} },
        { id = "law_curfew", weight = 3, patch = { callout = 0.9, toll = false, join = 0.02, questions = { "ENC_ASK_WHO", "ENC_DEMAND_LEAVE" } },
            gate = { hours = { 20, 5 } } },
        { id = "law_help", weight = 3, patch = { callout = 0.5, toll = false, join = 0.6, questions = { "ENC_ASK_HELP" }, afterCallout = "left" },
            gate = { repMin = 2 } },
        { id = "law_clear", weight = 4, patch = { callout = 0.8, toll = false, join = 0.05, questions = { "ENC_DEMAND_DROP", "ENC_ASK_WHO" } },
            gate = { weaponVisible = true } },
    },
    mil = {
        { id = "mil_perimeter", weight = 4, patch = { callout = 0.6, toll = false, join = 0.03, questions = { "ENC_ASK_WHO", "ENC_ASK_HOWMANY", "ENC_DEMAND_LEAVE" } },
            gate = {} },
        { id = "mil_clear", weight = 4, patch = { callout = 0.8, toll = false, join = 0.03, questions = { "ENC_DEMAND_DROP", "ENC_ASK_WHO" } },
            gate = { weaponVisible = true } },
        { id = "mil_recruit", weight = 3, patch = { callout = 0.5, toll = false, join = 0.55, questions = { "ENC_ASK_HELP" }, afterCallout = "left" },
            gate = { repMin = 2 } },
        { id = "mil_night", weight = 3, patch = { callout = 0.9, toll = false, join = 0.01, questions = { "ENC_DEMAND_DROP", "ENC_DEMAND_LEAVE" } },
            gate = { hours = { 21, 5 } } },
    },
    brigand = {
        { id = "brigand_toll", weight = 4, patch = { callout = 0.45, toll = true, questions = { "ENC_ASK_WHO", "ENC_ASK_CARRY", "ENC_DEMAND_TOLL" } },
            gate = {} },
        { id = "brigand_ambush", weight = 3, patch = { callout = 0.2, toll = true, surpriseAttack = 0.45, shakedown = 0.7, questions = { "ENC_ASK_CARRY", "ENC_DEMAND_TOLL" } },
            gate = { hours = { 20, 5 }, soloPlayer = true } },
        { id = "brigand_beg", weight = 3, patch = { callout = 0.5, toll = false, betray = 0.1, surpriseAttack = 0, join = 0.2, questions = { "ENC_ASK_HELP" } },
            gate = { crewMax = 2 } },
        { id = "brigand_respect", weight = 3, patch = { callout = 0.4, toll = false, join = 0.5, betray = 0.05, questions = { "ENC_ASK_WHO", "ENC_ASK_HELP" } },
            gate = { infamous = true } },
    },
    settler = {
        { id = "settler_warn", weight = 4, patch = { callout = 0.5, join = 0.1, questions = { "ENC_ASK_WHO", "ENC_DEMAND_LEAVE" } },
            gate = {} },
        { id = "settler_help", weight = 4, patch = { callout = 0.6, join = 0.5, questions = { "ENC_ASK_HELP" } },
            gate = { repMin = 1 } },
        { id = "settler_wary", weight = 3, patch = { callout = 0.35, join = 0.05, questions = { "ENC_ASK_WHO", "ENC_ASK_INTENT", "ENC_DEMAND_LEAVE" } },
            gate = { weaponVisible = true } },
    },
}

Data.helpAnswers = { "ENC_ANS_HELP", "ENC_ANS_SPARE" }

return Data
