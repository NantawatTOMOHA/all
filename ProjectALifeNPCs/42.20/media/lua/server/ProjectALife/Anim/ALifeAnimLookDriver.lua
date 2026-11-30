require "ProjectALife/Anim/ALifeAnimDrivers"
require "ProjectALife/Anim/ALifeLookAnim"

ProjectALife = ProjectALife or {}

ProjectALife.AnimDrivers.register("look", { row = "anim4_look", step = ProjectALife.LookAnim.step })

return ProjectALife.LookAnim
