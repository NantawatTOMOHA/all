TDDUPModelBridge = TDDUPModelBridge or {}
local B = TDDUPModelBridge

B.VERSION = "0.2.0-m2-finalscale-adapter"

local function fn(name)
    local f = rawget(_G, name)
    return type(f) == "function" and f or nil
end

function B.Available()
    local f = fn("TDDUPRenderHeightAvailable")
    if not f then return false, "HF67B TDDUPRenderHeight globals missing" end
    local ok, available, status = pcall(f)
    if not ok then return false, tostring(available) end
    return available == true, tostring(status or "")
end

function B.SetScale(actor, scale)
    local f = fn("TDDUPRenderHeightSet")
    if not f then return false, nil, "height set global missing" end
    local ok, applied, desired, status = pcall(f, actor, tonumber(scale) or 1.0)
    if not ok then return false, nil, tostring(applied) end
    return applied == true, tonumber(desired), tostring(status or "")
end

function B.Reapply(actor)
    local f = fn("TDDUPRenderHeightHasScale")
    if not f then return false, nil, "height registry global missing" end
    local ok, has = pcall(f, actor)
    if not ok then return false, nil, tostring(has) end
    return has == true, B.GetDesiredScale(actor), has == true and "java_render_hook_persistent" or "actor_not_registered"
end

function B.ClearScale(actor)
    local f = fn("TDDUPRenderHeightClear")
    if not f then return false, nil, "height clear global missing" end
    local ok, cleared, status = pcall(f, actor)
    if not ok then return false, nil, tostring(cleared) end
    return cleared == true, nil, tostring(status or "")
end

function B.GetDesiredScale(actor)
    local f = fn("TDDUPRenderHeightDesiredScale")
    if not f then return nil end
    local ok, value = pcall(f, actor)
    return ok and tonumber(value) or nil
end

function B.GetScale(actor)
    -- The Java hook owns transient per-render finalScale. Desired scale is the
    -- stable actor value exposed to Lua; live write counters are in Status().
    return B.GetDesiredScale(actor)
end

function B.Status(actor)
    local f = fn("TDDUPRenderHeightStatus")
    if not f then return "HF67B height globals missing" end
    local ok, value = pcall(f, actor)
    return ok and tostring(value or "") or tostring(value)
end

return B
