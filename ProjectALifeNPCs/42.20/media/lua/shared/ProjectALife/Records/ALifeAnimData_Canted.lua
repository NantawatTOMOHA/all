ProjectALife = ProjectALife or {}
ProjectALife.AnimData = ProjectALife.AnimData or {}
ProjectALife.AnimData["canted"] = {
    family = "canted",
    row = "anim4_hold",
    rows = {
        { arms = "longarm", combat = true, id = "a4_canted_hold", kind = "held", mask = false, root = false, specs = { 31, 32 }, timeoutMs = 1483, variants = { "ALifeHoldRifleCantedAimHold", "ALifeHoldRifleCantedBracedAimHold", "ALifeHoldRifleCantedQuickAimHold", "ALifeHoldRifleCantedTuckedAimHold", "ALifeHoldRifleCantedWatchAimHold" } },
        { arms = "longarm", combat = true, id = "a4_canted_idle", kind = "held", mask = false, root = false, specs = { 31, 32 }, timeoutMs = 3150, variants = { "ALifeHoldRifleCantedIdle", "ALifeHoldRifleCantedBracedIdle", "ALifeHoldRifleCantedQuickIdle", "ALifeHoldRifleCantedTuckedIdle", "ALifeHoldRifleCantedWatchIdle" } },
        { arms = "longarm", combat = true, id = "a4_canted_lower", kind = "bump", mask = false, root = false, specs = { 31, 32 }, timeoutMs = 550, variants = { "ALifeHoldRifleCantedAimLower", "ALifeHoldRifleCantedBracedAimLower", "ALifeHoldRifleCantedQuickAimLower", "ALifeHoldRifleCantedTuckedAimLower", "ALifeHoldRifleCantedWatchAimLower" } },
        { arms = "longarm", combat = true, id = "a4_canted_raise", kind = "bump", mask = false, root = false, specs = { 31, 32 }, timeoutMs = 483, variants = { "ALifeHoldRifleCantedAimRaise", "ALifeHoldRifleCantedBracedAimRaise", "ALifeHoldRifleCantedQuickAimRaise", "ALifeHoldRifleCantedTuckedAimRaise", "ALifeHoldRifleCantedWatchAimRaise" } },
        { arms = "longarm", combat = true, id = "a4_canted_shot", kind = "bump", mask = false, root = false, specs = { 31, 32 }, timeoutMs = 350, variants = { "ALifeHoldRifleCantedAimShot", "ALifeHoldRifleCantedBracedAimShot", "ALifeHoldRifleCantedQuickAimShot", "ALifeHoldRifleCantedTuckedAimShot", "ALifeHoldRifleCantedWatchAimShot" } },
    },
}
return ProjectALife.AnimData["canted"]
