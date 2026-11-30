ProjectALife = ProjectALife or {}
ProjectALife.AnimData = ProjectALife.AnimData or {}
ProjectALife.AnimData["mil-rifle-patrol"] = {
    family = "mil-rifle-patrol",
    row = "anim4_gait",
    rows = {
        { arms = "longarm", combat = false, cp = 115, gait = "mil", id = "a4_idle_milriflepatrol_ypealifegait_59d6", kind = "idle", mask = false, pace = "none", root = false, specs = { 113 }, states = { "idle" }, variants = { "ALifeGaitMilRifleIdleAlert", "ALifeGaitMilRifleIdleLeftSector", "ALifeGaitMilRifleIdlePatient", "ALifeGaitMilRifleIdleRightSector", "ALifeGaitMilRifleIdleTight" } },
        { arms = "longarm", combat = false, cp = 115, gait = "mil", id = "a4_loco_milriflepatrol_ypealifegait_31e3", kind = "loco", mask = false, pace = "run", root = false, specs = { 113 }, states = { "pathfind", "walktoward", "walktoward-network" }, variants = { "ALifeGaitMilRifleRunAlert", "ALifeGaitMilRifleRunLeftSector", "ALifeGaitMilRifleRunPatient", "ALifeGaitMilRifleRunRightSector", "ALifeGaitMilRifleRunTight" } },
        { arms = "longarm", combat = false, cp = 115, gait = "mil", id = "a4_loco_milriflepatrol_ypealifegait_5ff8", kind = "loco", mask = false, pace = "walk", root = false, specs = { 113 }, states = { "pathfind", "walktoward", "walktoward-network" }, variants = { "ALifeGaitMilRifleWalkAlert", "ALifeGaitMilRifleWalkLeftSector", "ALifeGaitMilRifleWalkPatient", "ALifeGaitMilRifleWalkRightSector", "ALifeGaitMilRifleWalkTight" } },
    },
}
return ProjectALife.AnimData["mil-rifle-patrol"]
