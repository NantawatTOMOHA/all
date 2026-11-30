ProjectALife = ProjectALife or {}
ProjectALife.AnimData = ProjectALife.AnimData or {}
ProjectALife.AnimData["high-ready"] = {
    family = "high-ready",
    row = "anim4_hold",
    rows = {
        { arms = "sidearm", combat = true, id = "a4_highready_handgun", kind = "held", mask = false, root = false, specs = { 36, 37 }, timeoutMs = 3150, variants = { "ALifeHoldHandgunHighreadyDoorwayIdle", "ALifeHoldHandgunHighreadyHeavyIdle", "ALifeHoldHandgunHighreadyScanIdle", "ALifeHoldHandgunHighreadySteadyIdle", "ALifeHoldHandgunHighreadyTuckedIdle" } },
        { arms = "longarm", combat = true, id = "a4_highready_rifle", kind = "held", mask = false, root = false, specs = { 36, 37 }, timeoutMs = 3150, variants = { "ALifeHoldRifleHighreadyDoorwayIdle", "ALifeHoldRifleHighreadyHeavyIdle", "ALifeHoldRifleHighreadyScanIdle", "ALifeHoldRifleHighreadySteadyIdle", "ALifeHoldRifleHighreadyTuckedIdle" } },
    },
}
return ProjectALife.AnimData["high-ready"]
