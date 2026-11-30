ProjectALife = ProjectALife or {}
ProjectALife.AnimData = ProjectALife.AnimData or {}
ProjectALife.AnimData["pending"] = {
    family = "pending",
    row = "anim4_probe",
    rows = {
        { arms = "longarm", combat = true, id = "a4_twin_transition_rifle_to_handgun", kind = "twin", mask = false, root = false, specs = { 67 }, timeoutMs = 650, twin = true, variants = { "ALifeTransitionRifleToHandgunDrop" } },
        { arms = "longarm", combat = true, id = "a4_twin_draw_rifle_sling_walk", kind = "twin", mask = false, root = false, specs = { 72 }, timeoutMs = 650, twin = true, variants = { "ALifeDrawRifleSlingWalk" } },
    },
}
return ProjectALife.AnimData["pending"]
