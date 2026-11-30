ProjectALife = ProjectALife or {}
ProjectALife.AnimData = ProjectALife.AnimData or {}
ProjectALife.AnimData["running-hit"] = {
    family = "running-hit",
    row = "anim4_hold",
    rows = {
        { arms = "sidearm", combat = true, id = "a4_running_hit_handgun_preview", kind = "bump", mask = false, root = false, specs = { 63 }, timeoutMs = 1150, variants = { "ALifeReactHitRunningHandgunChecked", "ALifeReactHitRunningHandgunHeavy", "ALifeReactHitRunningHandgunLowCatch", "ALifeReactHitRunningHandgunLurch", "ALifeReactHitRunningHandgunWideCatch" } },
        { arms = "longarm", combat = true, id = "a4_running_hit_rifle_preview", kind = "bump", mask = false, root = false, specs = { 63 }, timeoutMs = 1150, variants = { "ALifeReactHitRunningRifleChecked", "ALifeReactHitRunningRifleHeavy", "ALifeReactHitRunningRifleLowCatch", "ALifeReactHitRunningRifleLurch", "ALifeReactHitRunningRifleWideCatch" } },
    },
}
return ProjectALife.AnimData["running-hit"]
