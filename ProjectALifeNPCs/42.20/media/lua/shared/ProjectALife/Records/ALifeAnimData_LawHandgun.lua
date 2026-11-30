ProjectALife = ProjectALife or {}
ProjectALife.AnimData = ProjectALife.AnimData or {}
ProjectALife.AnimData["law-handgun"] = {
    family = "law-handgun",
    row = "anim4_hold",
    rows = {
        { arms = "sidearm", combat = false, cp = 113, gait = "law", id = "a4_idle_lawhandgun_ypealifegaitlawh_e722", kind = "idle", mask = false, pace = "none", root = false, specs = { 111 }, states = { "idle" }, variants = { "ALifeGaitLawHandgunIdleCorner", "ALifeGaitLawHandgunIdleDoorFirst", "ALifeGaitLawHandgunIdleMeasured", "ALifeGaitLawHandgunIdleStreet", "ALifeGaitLawHandgunIdleWatchful" } },
        { arms = "sidearm", combat = false, cp = 113, gait = "law", id = "a4_loco_lawhandgun_ypealifegaitlawh_b157", kind = "loco", mask = false, pace = "run", root = false, specs = { 111 }, states = { "pathfind", "walktoward", "walktoward-network" }, variants = { "ALifeGaitLawHandgunRunCorner", "ALifeGaitLawHandgunRunDoorFirst", "ALifeGaitLawHandgunRunMeasured", "ALifeGaitLawHandgunRunStreet", "ALifeGaitLawHandgunRunWatchful" } },
        { arms = "sidearm", combat = false, cp = 113, gait = "law", id = "a4_loco_lawhandgun_ypealifegaitlawh_c2bd", kind = "loco", mask = false, pace = "walk", root = false, specs = { 111 }, states = { "pathfind", "walktoward", "walktoward-network" }, variants = { "ALifeGaitLawHandgunWalkCorner", "ALifeGaitLawHandgunWalkDoorFirst", "ALifeGaitLawHandgunWalkMeasured", "ALifeGaitLawHandgunWalkStreet", "ALifeGaitLawHandgunWalkWatchful" } },
    },
}
return ProjectALife.AnimData["law-handgun"]
