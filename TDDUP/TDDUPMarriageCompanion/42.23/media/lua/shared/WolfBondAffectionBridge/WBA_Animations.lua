require "WolfBondAffectionBridge/WBA_Config"

-- Registers a tiny curated affection subset from ZomboDesire. These are clothed,
-- non-adult, spouse-safe actions. They intentionally do not use undress, censor,
-- hygiene, pregnancy, or anatomy prop bridges.
local function register()
    if not WolfBondIntimacy or not WolfBondIntimacy.RegisterAnimation then
        return false
    end

    if WolfBondAffectionBridge._animationsRegistered then return true end
    WolfBondAffectionBridge._animationsRegistered = true

    local tags = {"WolfBondAffection", "AffectionSafe", "Paired", "Clothed", "NoAdultContent", "OrientationNeedsReview"}

    WolfBondIntimacy.RegisterAnimation({
        id = "WBA_CheekKiss_Front_FemaleLead",
        sourceId = "ZomboDesire_ZF0_Front_Cheek_Kiss01",
        affectionType = "cheek_kiss",
        tags = tags,
        actors = {
            { gender = "Female", stages = { { perform = "Kate_ZomboDesire_ZF0_Front_Cheek_Kiss01", duration = 420 } } },
            { gender = "Male",   stages = { { perform = "Bob_ZomboDesire_ZF0_Front_Cheek_Kiss01",  duration = 420 } } },
        },
    })

    WolfBondIntimacy.RegisterAnimation({
        id = "WBA_CheekKiss_Front_MaleLead",
        sourceId = "ZomboDesire_ZM0_Front_Cheek_Kiss01",
        affectionType = "cheek_kiss",
        tags = tags,
        actors = {
            { gender = "Female", stages = { { perform = "Kate_ZomboDesire_ZM0_Front_Cheek_Kiss01", duration = 420 } } },
            { gender = "Male",   stages = { { perform = "Bob_ZomboDesire_ZM0_Front_Cheek_Kiss01",  duration = 420 } } },
        },
    })

    WolfBondIntimacy.RegisterAnimation({
        id = "WBA_HoldHands_Front_FemaleLead",
        sourceId = "ZomboDesire_ZF0_Front_Shake_Hands01",
        affectionType = "hold_hands",
        tags = tags,
        actors = {
            { gender = "Female", stages = { { perform = "Kate_ZomboDesire_ZF0_Front_Shake_Hands01", duration = 420 } } },
            { gender = "Male",   stages = { { perform = "Bob_ZomboDesire_ZF0_Front_Shake_Hands01",  duration = 420 } } },
        },
    })

    WolfBondIntimacy.RegisterAnimation({
        id = "WBA_HoldHands_Front_MaleLead",
        sourceId = "ZomboDesire_ZM0_Front_Shake_Hands01",
        affectionType = "hold_hands",
        tags = tags,
        actors = {
            { gender = "Female", stages = { { perform = "Kate_ZomboDesire_ZM0_Front_Shake_Hands01", duration = 420 } } },
            { gender = "Male",   stages = { { perform = "Bob_ZomboDesire_ZM0_Front_Shake_Hands01",  duration = 420 } } },
        },
    })

    print("[WolfBondAffection] registered safe affection animations=4 orientationNeedsReview=true")
    return true
end

-- Try immediately; if WBI loads later, context playback retries too.
pcall(register)

WolfBondAffectionBridge.RegisterAnimations = register
return register
