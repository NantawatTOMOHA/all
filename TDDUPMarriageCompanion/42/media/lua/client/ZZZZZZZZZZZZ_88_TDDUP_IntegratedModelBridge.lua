-- HF67G3G migration guard: integrated into TDDUPMarriageCompanion.
local function _TDDUPIntegratedModActive(id)
    if not getActivatedMods then return false end
    local ok, mods = pcall(getActivatedMods)
    if not ok or not mods or not mods.contains then return false end
    local okHas, has = pcall(function() return mods:contains(id) end)
    return okHas and has == true
end
if _TDDUPIntegratedModActive("TDDUPModelBridge") then
    print("[TDDUP HF67G3G] standalone TDDUPModelBridge is still enabled; "
        .. "integrated ModelBridge client owner will defer to standalone for this run. "
        .. "Disable/delete the standalone module before release use.")
    return
end

pcall(require, "TDDUPModelBridge/TDDUPModelBridge_API")

function TDDUP_ModelBridge_Status(actor)
    local B = TDDUPModelBridge
    if not B then
        print("[TDDUPModelBridge] STATUS adapter missing")
        return nil
    end
    local available, status = B.Available()
    print("[TDDUPModelBridge] STATUS version=" .. tostring(B.VERSION)
        .. " available=" .. tostring(available)
        .. " detail=" .. tostring(actor and B.Status(actor) or status))
    return B.Status(actor)
end

if Events and Events.OnGameStart then
    Events.OnGameStart.Add(function()
        local B = TDDUPModelBridge
        local available, status = B and B.Available() or false, "adapter missing"
        print("[TDDUPModelBridge] loaded 0.2.0-m2-finalscale-adapter"
            .. " backendAvailable=" .. tostring(available)
            .. " status=" .. tostring(status))
    end)
end
