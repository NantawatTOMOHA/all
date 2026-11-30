require "ProjectALife/Anim/ALifeAnimDrivers"
require "ProjectALife/Anim/ALifeGaitStyle"

ProjectALife = ProjectALife or {}

ProjectALife.AnimDrivers.register("gait", { row = "anim4_gait", step = ProjectALife.GaitStyle.step })

return ProjectALife.GaitStyle
