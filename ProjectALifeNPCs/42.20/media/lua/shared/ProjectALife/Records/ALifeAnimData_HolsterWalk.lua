ProjectALife = ProjectALife or {}
ProjectALife.AnimData = ProjectALife.AnimData or {}
ProjectALife.AnimData["holster-walk"] = {
    family = "holster-walk",
    row = "anim4_gait",
    rows = {
        { arms = "sidearm", combat = true, id = "a4_holster_walk_upper", kind = "bump", mask = true, root = false, specs = { 73 }, timeoutMs = 683, variants = { "ALifeHolsterHandgunWalk", "ALifeHolsterHandgunWalkListen", "ALifeHolsterHandgunWalkSettle", "ALifeHolsterHandgunWalkTucked", "ALifeHolsterHandgunWalkWatch" } },
        { arms = "sidearm", combat = true, id = "a4_holster_walk_walka", kind = "bump", mask = false, root = false, specs = { 73 }, timeoutMs = 683, variants = { "ALifeHolsterHandgunWalkWalkA", "ALifeHolsterHandgunWalkListenWalkA", "ALifeHolsterHandgunWalkSettleWalkA", "ALifeHolsterHandgunWalkTuckedWalkA", "ALifeHolsterHandgunWalkWatchWalkA" } },
        { arms = "sidearm", combat = true, id = "a4_holster_walk_walkb", kind = "bump", mask = false, root = false, specs = { 73 }, timeoutMs = 683, variants = { "ALifeHolsterHandgunWalkWalkB", "ALifeHolsterHandgunWalkListenWalkB", "ALifeHolsterHandgunWalkSettleWalkB", "ALifeHolsterHandgunWalkTuckedWalkB", "ALifeHolsterHandgunWalkWatchWalkB" } },
    },
}
return ProjectALife.AnimData["holster-walk"]
