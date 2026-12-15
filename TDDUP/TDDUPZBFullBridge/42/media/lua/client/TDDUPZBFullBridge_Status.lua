local tag="[TDDUP ZB Full Lua v0.5] "
print(tag.."client script loaded")
local ok,val=pcall(function()
    if type(TDDUPZBFullHostStatus)=="function" then return TDDUPZBFullHostStatus() end
    if TDDUPZBHost and TDDUPZBHost.getStatus then return TDDUPZBHost.getStatus() end
    return "status_unavailable"
end)
print(tag.."host status="..tostring(ok and val or ("ERROR: "..tostring(val))))
for _,name in ipairs({"TDDUPCompanionJavaBridgeReady","TDDUPCompanionCombatTick",
                    "TDDUPRenderMorphAvailable","TDDUPRenderHeightAvailable","TDDUPChildInputAvailable"}) do
    print(tag..name.." type="..tostring(type(_G[name])))
end
