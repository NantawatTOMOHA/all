ProjectALife = ProjectALife or {}

local Data = {}
ProjectALife.AnimMilPolData = Data

Data.row = "anim4_milpol"
Data.name = "milpol"
Data.forced = { anim4_core = true, anim4_styles = true, anim4_gait = true, anim4_hold = true, anim4_weapon = true }
Data.blocs = { law = "police", military = "military", elite = "military" }
Data.gaitBases = { law = "police", mil = "military" }
Data.hold = { ready = true, shot = true, reload = true }
Data.noReloadTags = { ["reload:cover"] = true }

return Data
