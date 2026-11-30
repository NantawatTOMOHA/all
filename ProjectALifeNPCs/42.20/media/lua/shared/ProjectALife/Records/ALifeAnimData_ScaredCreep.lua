ProjectALife = ProjectALife or {}
ProjectALife.AnimData = ProjectALife.AnimData or {}
ProjectALife.AnimData["scared-creep"] = {
    family = "scared-creep",
    row = "anim4_gait",
    rows = {
        { arms = "none", combat = false, cp = 112, gait = "scared", id = "a4_loco_scaredcreep_ypealifegaitsca_2248", kind = "loco", mask = false, pace = "none", root = false, specs = { 120 }, states = { "pathfind", "walktoward", "walktoward-network" }, variants = { "ALifeGaitScaredCreepFlinch", "ALifeGaitScaredCreepFreeze", "ALifeGaitScaredCreepQuickDart", "ALifeGaitScaredCreepShieldHigh", "ALifeGaitScaredCreepTuckedGuard" } },
        { arms = "none", combat = false, cp = 112, gait = "scared", id = "a4_loco_scaredcreep_ypealifegaitsca_4bc8", kind = "loco", mask = false, pace = "none", root = false, specs = { 120 }, states = { "pathfind", "walktoward", "walktoward-network" }, variants = { "ALifeGaitScaredCreepFlinchFemale", "ALifeGaitScaredCreepFreezeFemale", "ALifeGaitScaredCreepQuickDartFemale", "ALifeGaitScaredCreepShieldHighFemale", "ALifeGaitScaredCreepTuckedGuardFemale" } },
    },
}
return ProjectALife.AnimData["scared-creep"]
