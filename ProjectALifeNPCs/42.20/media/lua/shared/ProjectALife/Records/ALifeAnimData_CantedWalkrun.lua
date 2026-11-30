ProjectALife = ProjectALife or {}
ProjectALife.AnimData = ProjectALife.AnimData or {}
ProjectALife.AnimData["canted-walkrun"] = {
    family = "canted-walkrun",
    row = "anim4_gait",
    rows = {
        { arms = "longarm", combat = true, id = "a4_rifle_canted_gait_run", kind = "held", mask = false, root = false, specs = {  }, timeoutMs = 950, variants = { "ALifeLocoRifleCantedRun", "ALifeLocoRifleCantedBracedRun", "ALifeLocoRifleCantedQuickRun", "ALifeLocoRifleCantedTuckedRun", "ALifeLocoRifleCantedWatchRun" } },
        { arms = "longarm", combat = true, id = "a4_rifle_canted_gait_walk", kind = "held", mask = false, root = false, specs = {  }, timeoutMs = 1217, variants = { "ALifeLocoRifleCantedWalk", "ALifeLocoRifleCantedBracedWalk", "ALifeLocoRifleCantedQuickWalk", "ALifeLocoRifleCantedTuckedWalk", "ALifeLocoRifleCantedWatchWalk" } },
    },
}
return ProjectALife.AnimData["canted-walkrun"]
