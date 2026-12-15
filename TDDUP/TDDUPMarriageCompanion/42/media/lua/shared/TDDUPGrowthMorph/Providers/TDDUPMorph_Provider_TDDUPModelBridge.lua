local Provider = {
    id="TDDUPModelBridge",
    priority=200,
}

local BoneShaper =
    require("TDDUPGrowthMorph/TDDUPMorph_BoneShaper_HF67")

local function bridge()
    if TDDUPModelBridge then
        return TDDUPModelBridge
    end

    local ok,B=
        pcall(require,"TDDUPModelBridge/TDDUPModelBridge_API")

    if ok then return B end
    return nil
end

function Provider.Available()
    local B=bridge()

    if not B then
        return false,"Lua adapter not enabled"
    end

    local ok,status=B.Available()
    return ok==true,status
end

function Provider.Apply(character,profile)
    local B=bridge()

    if not B then
        return false,"bridge adapter missing"
    end

    local backendReady,backendWhy=B.Available()

    if backendReady~=true then
        return false,{
            provider=Provider.id,
            why="height_backend_not_ready:"..tostring(backendWhy)
        }
    end

    -- AGE-DRIVEN HEIGHT
    local height=
        tonumber(profile and profile.heightMeters) or 1.7000

    local requestedScale=
        height/1.7000

    local heightOk,observed,heightWhy=
        B.SetScale(character,requestedScale)

    if not heightOk then
        return false,{
            provider=Provider.id,
            heightMeters=height,
            requestedScale=requestedScale,
            observedScale=observed,
            why=heightWhy,
            proportionsApplied=false
        }
    end

    local age=
        tonumber(profile and profile.approxAgeYears) or 18

    local boneOk,boneDetail=true,"adult_clear"

    if age>=18 then
        BoneShaper.Clear(character,"age18")
    else
        boneOk,boneDetail=
            BoneShaper.Apply(
                character,
                profile,
                "profile_"..tostring(profile.id))
    end

    print("[TDDUPGrowthMorph Provider M2.3] applied"
        .. " actor=" .. tostring(character)
        .. " age=" .. tostring(age)
        .. " heightMeters=" .. tostring(height)
        .. " requestedHeightScale=" .. tostring(requestedScale)
        .. " observedHeightScale=" .. tostring(observed)
        .. " heightOk=" .. tostring(heightOk)
        .. " proportionsOk=" .. tostring(boneOk))

    return heightOk and boneOk,{
        provider=Provider.id,
        ageYears=age,
        heightMeters=height,
        requestedScale=requestedScale,
        observedScale=observed,
        proportionsApplied=(age<18 and boneOk==true),
        boneDetail=boneDetail
    }
end

function Provider.Reapply(character)
    local B=bridge()

    if not B then
        return false,"bridge adapter missing"
    end

    return B.Reapply(character)
end

function Provider.Clear(character)
    local B=bridge()

    if not B then
        return false,"bridge adapter missing"
    end

    BoneShaper.Clear(character,"provider_clear")
    return B.ClearScale(character)
end

function Provider.SetProportions(character,profile,enabled)
    if enabled==false then
        return BoneShaper.Clear(character,"manual_off")
    end

    return BoneShaper.Apply(character,profile,"manual_on")
end

function Provider.Status(character)
    local B=bridge()

    local heightStatus=
        B and B.Status(character) or "bridge adapter missing"

    local boneStatus=
        BoneShaper.Status(character)

    return tostring(heightStatus)
        .. " boneVersion=" .. tostring(boneStatus.version)
        .. " boneReady=" .. tostring(boneStatus.ready)
        .. " desiredBones=" .. tostring(boneStatus.desiredBones)
        .. " appliedBones=" .. tostring(boneStatus.appliedBones)
end

return Provider
