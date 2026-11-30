require "ProjectALife/Anim/ALifeAnimDrivers"
require "ProjectALife/Anim/ALifeHurtAnim"

ProjectALife = ProjectALife or {}

ProjectALife.AnimDrivers.register("hurt", { row = "anim4_hurt", step = ProjectALife.HurtAnim.step })

return ProjectALife.HurtAnim
