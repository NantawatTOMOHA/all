require "ProjectALife/Behaviours/ALifeModuleRegistry"
require "ProjectALife/Driving/ALifeCarAction"

ProjectALife = ProjectALife or {}

local Registry = ProjectALife.ModuleRegistry

local CarCrew = { id = "carcrew", metrics = { asks = 0 } }
ProjectALife.ModuleCarCrew = CarCrew

function CarCrew.evaluate(actor, shell, context)
    CarCrew.metrics.asks = CarCrew.metrics.asks + 1
    return nil
end

function CarCrew.reset()
    CarCrew.metrics = { asks = 0 }
end

Registry.register({
    id = "carcrew",
    kind = "orders",
    label = "Car crew",
    summary = "A crew that owns a car: a pass with the windows down, a pull-up with the car as cover, a radio call for a second car, and getting out of there.",
    defaultEnabled = true,
    evaluate = CarCrew.evaluate,
})

return CarCrew
