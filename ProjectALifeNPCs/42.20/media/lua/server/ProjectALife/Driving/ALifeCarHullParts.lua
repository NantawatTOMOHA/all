require "Vehicles/Vehicles"
require "ProjectALife/Driving/ALifeCarHullGuard"

ProjectALife = ProjectALife or {}
if ProjectALife.CarHullParts then return ProjectALife.CarHullParts end
local P = {}
ProjectALife.CarHullParts = P

function P.install()
    if not Vehicles or not Vehicles.Update or type(Vehicles.Update.Tire) ~= "function" then return false end
    if Vehicles.Update.Tire == P.wrapper then return true end
    local previous = Vehicles.Update.Tire
    P.wrapper = function(car, part, elapsedMinutes)
        local hull, guard = ProjectALife.CarHullHealth, ProjectALife.CarHullGuard
        if not isClient() and hull and hull.eligible(car) then
            local pool = hull.read(car) or hull.ensure(car)
            if pool and pool.current > 0 then
                if guard then guard.prepare(car) end
                return
            end
        end
        return previous(car, part, elapsedMinutes)
    end
    Vehicles.Update.Tire = P.wrapper
    return true
end

P.install()
return P
