ProjectALife = ProjectALife or {}
ProjectALife.AnimData = ProjectALife.AnimData or {}
ProjectALife.AnimData["point-enemy"] = {
    family = "point-enemy",
    row = "anim4_hold",
    rows = {
        { arms = "sidearm", combat = true, id = "a4_point_enemy_handgun_arm", kind = "bump", mask = true, root = false, specs = { 136 }, timeoutMs = 1750, variants = { "ALifePointEnemyHandgunBraced", "ALifePointEnemyHandgunControlled", "ALifePointEnemyHandgunLow", "ALifePointEnemyHandgunSharp", "ALifePointEnemyHandgunUrgent" } },
        { arms = "sidearm", combat = true, id = "a4_point_enemy_handgun_full", kind = "bump", mask = false, root = false, specs = { 136 }, timeoutMs = 1750, variants = { "ALifePointEnemyHandgunBracedFb", "ALifePointEnemyHandgunControlledFb", "ALifePointEnemyHandgunLowFb", "ALifePointEnemyHandgunSharpFb", "ALifePointEnemyHandgunUrgentFb" } },
        { arms = "longarm", combat = true, id = "a4_point_enemy_rifle_arm", kind = "bump", mask = true, root = false, specs = { 136 }, timeoutMs = 1750, variants = { "ALifePointEnemyRifleBraced", "ALifePointEnemyRifleControlled", "ALifePointEnemyRifleLow", "ALifePointEnemyRifleSharp", "ALifePointEnemyRifleUrgent" } },
        { arms = "longarm", combat = true, id = "a4_point_enemy_rifle_full", kind = "bump", mask = false, root = false, specs = { 136 }, timeoutMs = 1750, variants = { "ALifePointEnemyRifleBracedFb", "ALifePointEnemyRifleControlledFb", "ALifePointEnemyRifleLowFb", "ALifePointEnemyRifleSharpFb", "ALifePointEnemyRifleUrgentFb" } },
        { arms = "unarmed", combat = false, id = "a4_point_enemy_unarmed_arm", kind = "bump", mask = true, root = false, specs = { 136 }, timeoutMs = 1750, variants = { "ALifePointEnemyUnarmedBraced", "ALifePointEnemyUnarmedControlled", "ALifePointEnemyUnarmedLow", "ALifePointEnemyUnarmedSharp", "ALifePointEnemyUnarmedUrgent" } },
        { arms = "unarmed", combat = false, id = "a4_point_enemy_unarmed_full", kind = "bump", mask = false, root = false, specs = { 136 }, timeoutMs = 1750, variants = { "ALifePointEnemyUnarmedBracedFb", "ALifePointEnemyUnarmedControlledFb", "ALifePointEnemyUnarmedLowFb", "ALifePointEnemyUnarmedSharpFb", "ALifePointEnemyUnarmedUrgentFb" } },
    },
}
return ProjectALife.AnimData["point-enemy"]
