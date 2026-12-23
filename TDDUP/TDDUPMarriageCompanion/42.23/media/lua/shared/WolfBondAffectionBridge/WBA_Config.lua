WolfBondAffectionBridge = WolfBondAffectionBridge or {}

WolfBondAffectionBridge.VERSION = "v0.4-subtitle-dialogue-animation-disabled-default"

WolfBondAffectionBridge.Config = WolfBondAffectionBridge.Config or {
    ContextMenuEnabled = false, -- p5c: hidden from world context during spouse-intimacy animation validation
    PassivePromptEnabled = true,
    ScanRange = 3.2,
    PromptRange = 5.0,
    PassivePromptCooldownHours = 12.0, -- v0.4: slow passive comfort prompts
    EffectCooldownMinutes = 60,

    -- Small, intentionally gentle effects. This is affection, not a full intimacy outcome.
    Effects = {
        cheek_kiss = { affinity = 1, desire = 4, desireHours = 2.0, stress = -0.05, unhappiness = -3 },
        hold_hands = { affinity = 1, desire = 2, desireHours = 1.5, stress = -0.06, unhappiness = -2 },
        comfort_hug = { affinity = 2, desire = 3, desireHours = 2.0, stress = -0.12, unhappiness = -6 },
        reassure = { affinity = 1, desire = 1, desireHours = 1.0, stress = -0.08, unhappiness = -3 },
    },

    -- v0.4: ZomboDesire-derived affection animations are present but disabled by default
    -- until orientation/role offsets are mapped. Affection still applies effects and dialogue.
    UseAnimations = false,
    UseAnimationWhenCarryingBaby = false,

    Debug = false,
    UseChatterboxSubtitles = true,
}

return WolfBondAffectionBridge
