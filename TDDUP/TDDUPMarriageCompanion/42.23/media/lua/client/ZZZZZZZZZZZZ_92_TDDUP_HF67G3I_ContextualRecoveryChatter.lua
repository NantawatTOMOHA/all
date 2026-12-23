-- HF67G3I contextual postpartum recovery chatter.
-- Existing ChatterTriggers owns WHEN this fires. This file only supplies
-- role-safe scene variations for pregnancy_support/postpartum_recovery_context.

WolfBond = WolfBond or {}
local CF = WolfBond.ChatterFramework
if not CF or type(CF.registerScene) ~= "function" then
    print("[TDDUP HF67G3I RecoveryChatter] not registered: ChatterFramework missing")
    return
end

local pairs = {
    {
        carrier = "I overdid it. I need a minute.",
        partner = "Then stop here. I'll handle things while you recover."
    },
    {
        carrier = "The soreness is flaring again. I need to sit down.",
        partner = "Sit. I've got the next bit. You don't need to push through it."
    },
    {
        carrier = "I'm still hurting more than I expected.",
        partner = "You're still recovering. Take the weight off and let me cover you."
    },
    {
        carrier = "I need a break. My body is telling me to stop.",
        partner = "Then we listen to it. Rest now; the rest can wait."
    },
    {
        carrier = "I'm exhausted and sore. Give me a little time.",
        partner = "You've got it. I'll handle the house and keep things quiet."
    },
    {
        carrier = "Recovery's catching up with me today.",
        partner = "Small steps. I'll take the heavier work until you're ready."
    },
    {
        carrier = "I feel better than yesterday, but I'm not ready to push it.",
        partner = "Good. We don't measure recovery by how much pain you can ignore."
    },
    {
        carrier = "I need water, food, and a chance to sit down.",
        partner = "I'll get what you need. You stay put and recover."
    },
}

local count = 0
for index, pair in ipairs(pairs) do
    for _, firstRole in ipairs({ "spouseA", "spouseB" }) do
        local secondRole = firstRole == "spouseA" and "spouseB" or "spouseA"
        local id = "hf67g3i_postpartum_recovery_" .. tostring(index)
            .. "_" .. (firstRole == "spouseA" and "ab" or "ba")
        local ok = CF.registerScene(id, {
            source = "HF67G3I_ContextualRecoveryChatter",
            category = "pregnancy_support",
            subcategory = "postpartum_recovery_context",
            severity = 3,
            adultPartnerOnly = true,
            familyCareAllowed = true,
            minRelationshipStage = "lover",
            cooldownMinutes = 180,
            ideaCooldownMinutes = 240,
            lineSpacingTicks = 185,
            startDelayTicks = 45,
            lines = {
                {
                    speaker = firstRole,
                    lineId = id .. "_carrier",
                    idea = "postpartum_recovery_carrier_" .. tostring(index),
                    text = pair.carrier,
                },
                {
                    speaker = secondRole,
                    lineId = id .. "_partner",
                    idea = "postpartum_recovery_partner_" .. tostring(index),
                    text = pair.partner,
                },
            },
        })
        if ok then count = count + 1 end
    end
end

print("[TDDUP HF67G3I RecoveryChatter] registered scenes=" .. tostring(count)
    .. " postpartumVariants=" .. tostring(#pairs)
    .. " genericInjuryDiversion=true")
