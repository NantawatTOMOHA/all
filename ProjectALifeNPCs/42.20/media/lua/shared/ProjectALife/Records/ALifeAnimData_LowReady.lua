ProjectALife = ProjectALife or {}
ProjectALife.AnimData = ProjectALife.AnimData or {}
ProjectALife.AnimData["low-ready"] = {
    family = "low-ready",
    row = "anim4_hold",
    rows = {
        { arms = "sidearm", combat = true, id = "a4_lowready_handgun", kind = "held", mask = false, root = false, specs = { 29, 30 }, timeoutMs = 3150, variants = { "ALifeHoldHandgunLowreadyIdle", "ALifeHoldHandgunLowreadyListenIdle", "ALifeHoldHandgunLowreadySettleIdle", "ALifeHoldHandgunLowreadyTuckedIdle", "ALifeHoldHandgunLowreadyWatchIdle" } },
        { arms = "longarm", combat = true, id = "a4_lowready_rifle", kind = "held", mask = false, root = false, specs = { 29, 30 }, timeoutMs = 3150, variants = { "ALifeHoldRifleLowreadyIdle", "ALifeHoldRifleLowreadyListenIdle", "ALifeHoldRifleLowreadySettleIdle", "ALifeHoldRifleLowreadyTuckedIdle", "ALifeHoldRifleLowreadyWatchIdle" } },
        { arms = "longarm", combat = true, id = "a4_lowready_rifle_seam", kind = "bump", mask = false, root = false, specs = { 29, 30 }, timeoutMs = 483, variants = { "ALifeHoldRifleLowreadySeamToCover", "ALifeHoldRifleLowreadySeamToHold" } },
    },
}
return ProjectALife.AnimData["low-ready"]
