require "ProjectALife/Anim/ALifeAnimDrivers"
require "ProjectALife/Anim/ALifeHoldAnim"

ProjectALife = ProjectALife or {}

ProjectALife.AnimDrivers.register("hold", { row = "anim4_hold", step = ProjectALife.HoldAnim.step })

return ProjectALife.HoldAnim
