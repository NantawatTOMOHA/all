require "ProjectALife/Anim/ALifeAnimDrivers"
require "ProjectALife/Anim/ALifeTactAnim"
require "ProjectALife/Anim/ALifeTactPlay"

ProjectALife = ProjectALife or {}

ProjectALife.AnimDrivers.register("tact", { row = "anim4_tact", step = ProjectALife.TactAnim.step })
ProjectALife.AnimDrivers.register("tactplay", { row = "anim4_tact", step = ProjectALife.TactPlay.step })

return ProjectALife.TactAnim
