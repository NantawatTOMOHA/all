ProjectALife = ProjectALife or {}
ProjectALife.AnimData = ProjectALife.AnimData or {}
ProjectALife.AnimData["loose-pistol"] = {
    family = "loose-pistol",
    row = "anim4_hold",
    rows = {
        { arms = "sidearm", combat = true, id = "a4_loose_pistol", kind = "held", mask = false, root = false, specs = { 33 }, timeoutMs = 4150, variants = { "ALifeHoldHandgunOnehandLooseIdle", "ALifeHoldHandgunOnehandLooseDrifterIdle", "ALifeHoldHandgunOnehandLooseListeningIdle", "ALifeHoldHandgunOnehandLooseRestlessIdle", "ALifeHoldHandgunOnehandLooseWatchfulIdle" } },
    },
}
return ProjectALife.AnimData["loose-pistol"]
