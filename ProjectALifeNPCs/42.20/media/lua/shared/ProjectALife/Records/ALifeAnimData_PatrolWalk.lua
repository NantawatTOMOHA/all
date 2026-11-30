ProjectALife = ProjectALife or {}
ProjectALife.AnimData = ProjectALife.AnimData or {}
ProjectALife.AnimData["patrol-walk"] = {
    family = "patrol-walk",
    row = "anim4_gait",
    rows = {
        { arms = "longarm", combat = true, id = "a4_patrol_rifle", kind = "held", mask = false, root = false, specs = {  }, timeoutMs = 1217, variants = { "ALifeLocoRifleLowreadyWalk", "ALifeLocoRifleLowreadyListenWalk", "ALifeLocoRifleLowreadySettleWalk", "ALifeLocoRifleLowreadyTuckedWalk", "ALifeLocoRifleLowreadyWatchWalk" } },
    },
}
return ProjectALife.AnimData["patrol-walk"]
