ProjectALife = ProjectALife or {}
ProjectALife.AnimData = ProjectALife.AnimData or {}
ProjectALife.AnimData["prone-rifle"] = {
    family = "prone-rifle",
    row = "anim4_hold",
    rows = {
        { arms = "longarm", combat = false, cp = 112, gait = "none", id = "a4_loco_pronerifle_weaponheldtrue_a_2b6d", kind = "loco", mask = false, pace = "none", root = false, specs = { 123 }, states = { "pathfind", "walktoward", "walktoward-network" }, variants = { "ALifeCrawlProneRifleHeavyPack", "ALifeCrawlProneRifleLowLook", "ALifeCrawlProneRifleMeasured", "ALifeCrawlProneRifleSlowReach", "ALifeCrawlProneRifleWideElbow" } },
    },
}
return ProjectALife.AnimData["prone-rifle"]
