TDDUP = TDDUP or {}
TDDUP.AdultContent = TDDUP.AdultContent or {}

function TDDUP.AdultContent.IsInstalled()
    return TDDUPAdultContent ~= nil and TDDUPAdultContent.Installed == true
end

function TDDUP_HF43_AdultContentStatus()
    local installed = TDDUP.AdultContent.IsInstalled()
    local animations = WolfBondIntimacy and WolfBondIntimacy.AnimationData or nil
    local count = type(animations) == "table" and #animations or 0
    print("[TDDUP HF43 AdultContent]"
        .. " installed=" .. tostring(installed)
        .. " registeredAnimations=" .. tostring(count)
        .. " steamPackageExplicitAssets=false")
    return installed
end

print("[TDDUP HF43] optional adult-content bridge loaded; explicit media is not part of Steam core")
