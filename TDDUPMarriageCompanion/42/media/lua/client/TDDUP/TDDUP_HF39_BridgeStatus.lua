function TDDUP_HF39_BridgeStatus()
    local readyFn = type(TDDUPCompanionJavaBridgeReady) == "function"
    local ready, version, status = false, nil, nil

    if readyFn then
        local ok, result = pcall(TDDUPCompanionJavaBridgeReady)
        if ok then ready = result == true else status = "ready_check_error:" .. tostring(result) end
    end

    if type(TDDUPCompanionJavaBridgeVersion) == "function" then
        local ok, v = pcall(TDDUPCompanionJavaBridgeVersion)
        if ok then version = v end
    end
    if type(TDDUPCompanionJavaBridgeStatus) == "function" then
        local ok, v = pcall(TDDUPCompanionJavaBridgeStatus)
        if ok then status = v end
    end

    print("[TDDUP HF39 Bridge]"
        .. " readyFunction=" .. tostring(readyFn)
        .. " ready=" .. tostring(ready)
        .. " version=" .. tostring(version)
        .. " status=" .. tostring(status)
        .. " spouseRenderRequiresBridge=true")
    return ready
end

print("[TDDUP HF39] bridge preflight installed; spouse creator is blocked when Java render bridge is absent")
