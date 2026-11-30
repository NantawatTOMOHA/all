require "ProjectALife/Anim/ALifeAnimDrivers"
require "ProjectALife/Anim/ALifeCoverAnim"

ProjectALife = ProjectALife or {}

ProjectALife.AnimDrivers.register("cover", { row = "anim4_cover", step = ProjectALife.CoverAnim.step })

return ProjectALife.CoverAnim
