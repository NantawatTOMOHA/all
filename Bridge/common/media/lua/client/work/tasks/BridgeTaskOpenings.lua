local T = BridgeTask
local U = T.U

BridgeTask.kinds.openDoors = {}

BridgeTask.kinds.openDoors.dangerRadius = BridgeTask.DOOR_DANGER_RADIUS

function BridgeTask.kinds.openDoors.available(body)
    return BridgeTask.DOORS_ENABLED == 1
end

function BridgeTask.kinds.openDoors.missing(body)
    return nil
end

function BridgeTask.kinds.openDoors.update(body)
    return U.doorUpdate(body, "open")
end

function BridgeTask.kinds.openDoors.leave(body)
    BridgeTask.doorLeave(body)
end

BridgeTask.kinds.closeDoors = {}

BridgeTask.kinds.closeDoors.dangerRadius = BridgeTask.DOOR_DANGER_RADIUS

function BridgeTask.kinds.closeDoors.available(body)
    return BridgeTask.DOORS_ENABLED == 1
end

function BridgeTask.kinds.closeDoors.missing(body)
    return nil
end

function BridgeTask.kinds.closeDoors.update(body)
    return U.doorUpdate(body, "close")
end

function BridgeTask.kinds.closeDoors.leave(body)
    BridgeTask.doorLeave(body)
end

BridgeTask.kinds.closeWindows = {}

BridgeTask.kinds.closeWindows.dangerRadius = BridgeTask.DOOR_DANGER_RADIUS

function BridgeTask.kinds.closeWindows.available(body)
    return BridgeTask.WINDOWS_ENABLED == 1
end

function BridgeTask.kinds.closeWindows.missing(body)
    return nil
end

function BridgeTask.kinds.closeWindows.update(body)
    return U.openingUpdate(body, "close", U.windowSpec)
end

function BridgeTask.kinds.closeWindows.leave(body)
    BridgeTask.openingLeave(body, "window")
end

BridgeTask.kinds.openWindows = {}

BridgeTask.kinds.openWindows.dangerRadius = BridgeTask.DOOR_DANGER_RADIUS

function BridgeTask.kinds.openWindows.available(body)
    return BridgeTask.WINDOWS_ENABLED == 1
end

function BridgeTask.kinds.openWindows.missing(body)
    return nil
end

function BridgeTask.kinds.openWindows.update(body)
    return U.openingUpdate(body, "open", U.windowSpec)
end

function BridgeTask.kinds.openWindows.leave(body)
    BridgeTask.openingLeave(body, "window")
end

BridgeTask.kinds.openCurtains = {}

BridgeTask.kinds.openCurtains.dangerRadius = BridgeTask.DOOR_DANGER_RADIUS

function BridgeTask.kinds.openCurtains.available(body) return BridgeTask.CURTAINS_ENABLED == 1 end

function BridgeTask.kinds.openCurtains.missing(body) return nil end

function BridgeTask.kinds.openCurtains.update(body) return U.curtainUpdate(body, "open") end

function BridgeTask.kinds.openCurtains.leave(body) BridgeTask.openingLeave(body, "curtain") end

BridgeTask.kinds.closeCurtains = {}

BridgeTask.kinds.closeCurtains.dangerRadius = BridgeTask.DOOR_DANGER_RADIUS

function BridgeTask.kinds.closeCurtains.available(body) return BridgeTask.CURTAINS_ENABLED == 1 end

function BridgeTask.kinds.closeCurtains.missing(body) return nil end

function BridgeTask.kinds.closeCurtains.update(body) return U.curtainUpdate(body, "close") end

function BridgeTask.kinds.closeCurtains.leave(body) BridgeTask.openingLeave(body, "curtain") end

BridgeTask.kinds.lightsOn = {}

BridgeTask.kinds.lightsOn.dangerRadius = BridgeTask.DOOR_DANGER_RADIUS

function BridgeTask.kinds.lightsOn.available(body) return BridgeTask.LIGHTS_ENABLED == 1 end

function BridgeTask.kinds.lightsOn.missing(body) return nil end

function BridgeTask.kinds.lightsOn.update(body) return U.lightUpdate(body, "open") end

function BridgeTask.kinds.lightsOn.leave(body) BridgeTask.openingLeave(body, "light") end

BridgeTask.kinds.lightsOff = {}

BridgeTask.kinds.lightsOff.dangerRadius = BridgeTask.DOOR_DANGER_RADIUS

function BridgeTask.kinds.lightsOff.available(body) return BridgeTask.LIGHTS_ENABLED == 1 end

function BridgeTask.kinds.lightsOff.missing(body) return nil end

function BridgeTask.kinds.lightsOff.update(body) return U.lightUpdate(body, "close") end

function BridgeTask.kinds.lightsOff.leave(body) BridgeTask.openingLeave(body, "light") end
