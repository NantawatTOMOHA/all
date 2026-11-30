ProjectALife = ProjectALife or {}
ProjectALife.AnimData = ProjectALife.AnimData or {}
ProjectALife.AnimData["law-rifle-patrol"] = {
    family = "law-rifle-patrol",
    row = "anim4_gait",
    rows = {
        { arms = "longarm", combat = false, cp = 113, gait = "law", id = "a4_idle_lawriflepatrol_ypealifegait_e8f9", kind = "idle", mask = false, pace = "none", root = false, specs = { 112 }, states = { "idle" }, variants = { "ALifeGaitLawRifleIdleBeat", "ALifeGaitLawRifleIdleCorner", "ALifeGaitLawRifleIdleFence", "ALifeGaitLawRifleIdleTraffic", "ALifeGaitLawRifleIdleWatch" } },
        { arms = "longarm", combat = false, cp = 113, gait = "law", id = "a4_loco_lawriflepatrol_ypealifegait_f962", kind = "loco", mask = false, pace = "run", root = false, specs = { 112 }, states = { "pathfind", "walktoward", "walktoward-network" }, variants = { "ALifeGaitLawRifleRunBeat", "ALifeGaitLawRifleRunCorner", "ALifeGaitLawRifleRunFence", "ALifeGaitLawRifleRunTraffic", "ALifeGaitLawRifleRunWatch" } },
        { arms = "longarm", combat = false, cp = 113, gait = "law", id = "a4_loco_lawriflepatrol_ypealifegait_26cf", kind = "loco", mask = false, pace = "walk", root = false, specs = { 112 }, states = { "pathfind", "walktoward", "walktoward-network" }, variants = { "ALifeGaitLawRifleWalkBeat", "ALifeGaitLawRifleWalkCorner", "ALifeGaitLawRifleWalkFence", "ALifeGaitLawRifleWalkTraffic", "ALifeGaitLawRifleWalkWatch" } },
    },
}
return ProjectALife.AnimData["law-rifle-patrol"]
