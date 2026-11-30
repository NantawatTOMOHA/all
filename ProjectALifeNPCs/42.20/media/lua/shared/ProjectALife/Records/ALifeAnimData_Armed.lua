ProjectALife = ProjectALife or {}
ProjectALife.AnimData = ProjectALife.AnimData or {}
ProjectALife.AnimData["armed"] = {
    family = "armed",
    row = "anim4_hold",
    rows = {
        { arms = "sidearm", combat = true, id = "a4_handgun", kind = "bump", mask = false, root = false, specs = { 55, 56 }, timeoutMs = 650, variants = { "ALifeReactHitDirHandgunBack", "ALifeReactHitDirHandgunBackArch", "ALifeReactHitDirHandgunBackReach", "ALifeReactHitDirHandgunFront", "ALifeReactHitDirHandgunFrontBrace", "ALifeReactHitDirHandgunFrontFold", "ALifeReactHitDirHandgunLeft", "ALifeReactHitDirHandgunLeftGuard", "ALifeReactHitDirHandgunRight", "ALifeReactHitDirHandgunRightGuard" } },
        { arms = "longarm", combat = true, id = "a4_rifle", kind = "bump", mask = false, root = false, specs = { 55, 56 }, timeoutMs = 650, variants = { "ALifeReactHitDirRifleBack", "ALifeReactHitDirRifleBackArch", "ALifeReactHitDirRifleBackReach", "ALifeReactHitDirRifleFront", "ALifeReactHitDirRifleFrontBrace", "ALifeReactHitDirRifleFrontFold", "ALifeReactHitDirRifleLeft", "ALifeReactHitDirRifleLeftGuard", "ALifeReactHitDirRifleRight", "ALifeReactHitDirRifleRightGuard" } },
    },
}
return ProjectALife.AnimData["armed"]
