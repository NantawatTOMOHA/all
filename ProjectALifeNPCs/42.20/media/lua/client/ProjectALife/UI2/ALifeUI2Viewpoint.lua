ProjectALife = ProjectALife or {}

local View = { mode = "iso", checkedAt = -1, everyMs = 250, listeners = {}, switches = 0 }
ProjectALife.UI2Viewpoint = View

View.fromNext = { first = "iso", isometric = "third", third = "first" }

function View.read(num)
    if num ~= nil and num ~= 0 then return "iso" end
    if type(getNumActivePlayers) == "function" and getNumActivePlayers() > 1 then return "iso" end
    if Viewpoint == nil or Viewpoint.View == nil or type(Viewpoint.View.next) ~= "function" then return "iso" end
    local ok, destination = pcall(Viewpoint.View.next)
    if not ok then return "iso" end
    return View.fromNext[tostring(destination)] or "iso"
end

function View.current(num)
    local now = type(getTimestampMs) == "function" and getTimestampMs() or 0
    if now - View.checkedAt >= View.everyMs or now < View.checkedAt then
        View.checkedAt = now
        local mode = View.read(num or 0)
        if mode ~= View.mode then
            local previous = View.mode
            View.mode = mode
            View.switches = View.switches + 1
            for _, listener in ipairs(View.listeners) do pcall(listener, mode, previous) end
        end
    end
    return View.mode
end

function View.threeD(num)
    return View.current(num) ~= "iso"
end

function View.onChange(listener)
    View.listeners[#View.listeners + 1] = listener
end

function View.installed()
    return Viewpoint ~= nil and Viewpoint.View ~= nil
end

return View
