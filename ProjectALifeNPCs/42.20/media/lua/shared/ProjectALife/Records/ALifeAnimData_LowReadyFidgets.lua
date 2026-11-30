ProjectALife = ProjectALife or {}
ProjectALife.AnimData = ProjectALife.AnimData or {}
ProjectALife.AnimData["low-ready-fidgets"] = {
    family = "low-ready-fidgets",
    row = "anim4_hold",
    rows = {
        { arms = "longarm", combat = true, id = "a4_lowready_fidget_regrip", kind = "bump", mask = false, root = false, specs = { 38 }, timeoutMs = 5150, variants = { "ALifeHoldRifleLowreadyIdleRegripAlert", "ALifeHoldRifleLowreadyIdleRegripBase", "ALifeHoldRifleLowreadyIdleRegripDeliberate", "ALifeHoldRifleLowreadyIdleRegripSquare", "ALifeHoldRifleLowreadyIdleRegripTired" } },
        { arms = "longarm", combat = true, id = "a4_lowready_fidget_roll", kind = "bump", mask = false, root = false, specs = { 38 }, timeoutMs = 4150, variants = { "ALifeHoldRifleLowreadyIdleRollAlert", "ALifeHoldRifleLowreadyIdleRollBase", "ALifeHoldRifleLowreadyIdleRollDeliberate", "ALifeHoldRifleLowreadyIdleRollSquare", "ALifeHoldRifleLowreadyIdleRollTired" } },
        { arms = "longarm", combat = true, id = "a4_lowready_fidget_shift", kind = "bump", mask = false, root = false, specs = { 38 }, timeoutMs = 3150, variants = { "ALifeHoldRifleLowreadyIdleShiftAlert", "ALifeHoldRifleLowreadyIdleShiftBase", "ALifeHoldRifleLowreadyIdleShiftDeliberate", "ALifeHoldRifleLowreadyIdleShiftSquare", "ALifeHoldRifleLowreadyIdleShiftTired" } },
    },
}
return ProjectALife.AnimData["low-ready-fidgets"]
