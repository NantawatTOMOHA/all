ProjectALife = ProjectALife or {}
ProjectALife.AnimData = ProjectALife.AnimData or {}
ProjectALife.AnimData["rifle-gait"] = {
    family = "rifle-gait",
    row = "anim4_gait",
    rows = {
        { arms = "longarm", combat = true, id = "a4_rifle_gait_back", kind = "held", mask = false, root = false, specs = {  }, timeoutMs = 1217, variants = { "ALifeLocoRifleLowreadyBack", "ALifeLocoRifleLowreadyListenBack", "ALifeLocoRifleLowreadySettleBack", "ALifeLocoRifleLowreadyTuckedBack", "ALifeLocoRifleLowreadyWatchBack" } },
        { arms = "longarm", combat = true, id = "a4_rifle_gait_run", kind = "held", mask = false, root = false, specs = {  }, timeoutMs = 950, variants = { "ALifeLocoRifleLowreadyRun", "ALifeLocoRifleLowreadyListenRun", "ALifeLocoRifleLowreadySettleRun", "ALifeLocoRifleLowreadyTuckedRun", "ALifeLocoRifleLowreadyWatchRun" } },
        { arms = "longarm", combat = true, id = "a4_rifle_gait_start", kind = "bump", mask = false, root = false, specs = {  }, timeoutMs = 617, variants = { "ALifeLocoRifleLowreadyStart", "ALifeLocoRifleLowreadyListenStart", "ALifeLocoRifleLowreadySettleStart", "ALifeLocoRifleLowreadyTuckedStart", "ALifeLocoRifleLowreadyWatchStart" } },
        { arms = "longarm", combat = true, id = "a4_rifle_gait_stop", kind = "bump", mask = false, root = false, specs = {  }, timeoutMs = 617, variants = { "ALifeLocoRifleLowreadyStop", "ALifeLocoRifleLowreadyListenStop", "ALifeLocoRifleLowreadySettleStop", "ALifeLocoRifleLowreadyTuckedStop", "ALifeLocoRifleLowreadyWatchStop" } },
        { arms = "longarm", combat = true, id = "a4_rifle_gait_strafel", kind = "held", mask = false, root = false, specs = {  }, timeoutMs = 1217, variants = { "ALifeLocoRifleLowreadyStrafeL", "ALifeLocoRifleLowreadyListenStrafeL", "ALifeLocoRifleLowreadySettleStrafeL", "ALifeLocoRifleLowreadyTuckedStrafeL", "ALifeLocoRifleLowreadyWatchStrafeL" } },
        { arms = "longarm", combat = true, id = "a4_rifle_gait_strafer", kind = "held", mask = false, root = false, specs = {  }, timeoutMs = 1217, variants = { "ALifeLocoRifleLowreadyStrafeR", "ALifeLocoRifleLowreadyListenStrafeR", "ALifeLocoRifleLowreadySettleStrafeR", "ALifeLocoRifleLowreadyTuckedStrafeR", "ALifeLocoRifleLowreadyWatchStrafeR" } },
    },
}
return ProjectALife.AnimData["rifle-gait"]
