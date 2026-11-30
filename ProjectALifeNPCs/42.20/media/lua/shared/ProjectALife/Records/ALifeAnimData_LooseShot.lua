ProjectALife = ProjectALife or {}
ProjectALife.AnimData = ProjectALife.AnimData or {}
ProjectALife.AnimData["loose-shot"] = {
    family = "loose-shot",
    row = "anim4_weapon",
    rows = {
        { arms = "sidearm", combat = true, id = "a4_loose_shot_hip", kind = "bump", mask = false, root = false, specs = { 52, 53 }, timeoutMs = 417, variants = { "ALifePistol1hHipShotHandgunBase", "ALifePistol1hHipShotHandgunDrifter", "ALifePistol1hHipShotHandgunListening", "ALifePistol1hHipShotHandgunRestless", "ALifePistol1hHipShotHandgunWatchful" } },
        { arms = "sidearm", combat = true, id = "a4_loose_shot_runa", kind = "bump", mask = false, root = false, specs = { 52, 53 }, timeoutMs = 417, variants = { "ALifePistol1hShotRunningHandgunABase", "ALifePistol1hShotRunningHandgunADrifter", "ALifePistol1hShotRunningHandgunAListening", "ALifePistol1hShotRunningHandgunARestless", "ALifePistol1hShotRunningHandgunAWatchful" } },
        { arms = "sidearm", combat = true, id = "a4_loose_shot_runb", kind = "bump", mask = false, root = false, specs = { 52, 53 }, timeoutMs = 417, variants = { "ALifePistol1hShotRunningHandgunBBase", "ALifePistol1hShotRunningHandgunBDrifter", "ALifePistol1hShotRunningHandgunBListening", "ALifePistol1hShotRunningHandgunBRestless", "ALifePistol1hShotRunningHandgunBWatchful" } },
    },
}
return ProjectALife.AnimData["loose-shot"]
