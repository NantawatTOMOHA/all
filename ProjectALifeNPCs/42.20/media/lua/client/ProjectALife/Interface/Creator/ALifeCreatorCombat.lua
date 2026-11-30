require "ProjectALife/Interface/Creator/ALifeCreatorCore"

local Creator = ProjectALife.CreatorScreen

function Creator.buildCombatPage(window, formW, compact)
    local px = Creator.px
    local combat = window.profilePages.combat
    local combatColumns = formW >= px(520) and 2 or 1
    local combatGap = px(18)
    local combatColumnW = math.floor((formW - px(40) - combatGap * (combatColumns - 1)) / combatColumns)
    local fh = Creator.fontHeight(UIFont.Small)
    local top = math.max(px(34), px(7) + fh + px(14))
    local labelDrop = math.max(px(20), fh + px(4))
    local controlH = Creator.rowHeight(23)
    local pitch = labelDrop + controlH + px(8)
    local linePitch = controlH + px(8)
    local bottom = px(10)
    local function cellX(index) return px(12) + ((index - 1) % combatColumns) * (combatColumnW + combatGap) end
    local function cellY(index, step) return top + math.floor((index - 1) / combatColumns) * step end
    local function cardHeight(count, step) return top + math.ceil(count / combatColumns) * step + bottom end

    local stats = {
        { "Health (HP)", "healthHP", "" }, { "Strength", "strength", "" },
        { "Endurance", "endurance", "" }, { "Awareness", "awareness", "" },
        { "Aiming", "aiming", "" },
        { "Accuracy vs players", "aimPlayerPercent", "%" },
        { "Accuracy vs zombies", "aimZombiePercent", "%" },
    }
    local statsH = cardHeight(#stats, pitch)
    local statsCard = Creator.addSectionCard(combat, px(4), 0, formW - px(8), statsH, "VITALITY & SKILLS", "")
    window.statEntries = {}
    for index, spec in ipairs(stats) do
        window.statEntries[spec[2]] = Creator.addRatingSlider(statsCard, cellX(index), cellY(index, pitch),
            combatColumnW, Creator.statValue({}, spec[2]), Creator.statRanges[spec[2]][2], Creator.statRanges[spec[2]][1],
            { label = spec[1], unit = spec[3] })
    end
    Creator.addTooltip(window.statEntries.healthHP, "Base HP, 0-200. Zero uses the standard NPC HP. The NPC health option and the world health multiplier scale it on spawn, like stock NPCs; the summary shows the result. Default: "
        .. tostring(Creator.healthHP({})) .. " HP. Other skills use 1-10 ratings.")

    local dropOptions = { { "None", 0 }, { "Very Low", 5 }, { "Low", 20 },
        { "Moderate", 50 }, { "High", 75 }, { "Very High", 90 }, { "Always", 100 } }

    local conditionOptions = ProjectALife.DropPolicy.conditions
    local function combatChoices(card, index, title, options, suffix)
        local x, y = cellX(index), cellY(index, pitch)
        Creator.addLabel(card, x, y, title, Creator.palette.MUTED)
        return Creator.addNumberChoices(card, x, y + labelDrop, combatColumnW, options, suffix)
    end
    local damageY, damageH = statsH + px(10), cardHeight(2, linePitch)
    local damageCard = Creator.addSectionCard(combat, px(4), damageY, formW - px(8), damageH, "DAMAGE", "")
    local entryW = px(64)
    for index, spec in ipairs({ { "Weapon damage dealt", "damageOutput", 100 },
            { "Incoming damage blocked", "damageReduction", 0 } }) do
        local x, y = cellX(index), cellY(index, linePitch)
        local entryX = x + combatColumnW - entryW - px(20)
        Creator.addLabel(damageCard, x, y + math.floor((controlH - fh) / 2) - px(1), spec[1], Creator.palette.MUTED,
            UIFont.Small, entryX - x - px(8))
        window[spec[2]] = Creator.addEntry(damageCard, entryX, y, entryW, spec[3], true)
        Creator.addLabel(damageCard, entryX + entryW + px(5), y + math.floor((controlH - fh) / 2) - px(1), "%",
            Creator.palette.MUTED)
    end
    Creator.addTooltip(window.damageOutput, "Multiplies the weapon's damage: 25% = one quarter, 100% = normal, 200% = double.")
    Creator.addTooltip(window.damageReduction, "Reduces incoming damage. At 25%, the NPC takes 75% of the hit. Maximum reduction: 90%.")

    local lootY, lootH = damageY + damageH + px(10), cardHeight(4, pitch)
    local loot = Creator.addSectionCard(combat, px(4), lootY, formW - px(8), lootH, "LOOT", "")
    Creator.addLabel(loot, cellX(1), cellY(1, pitch), "Weapon drop chance", Creator.palette.MUTED)
    window.dropWeaponChance = Creator.addCombo(loot, cellX(1), cellY(1, pitch) + labelDrop, combatColumnW,
        ProjectALife.DropPolicy.presets)
    window.dropArmorChance = combatChoices(loot, 2, "Armor drop chance", dropOptions, "%")
    window.dropWeaponCondition = combatChoices(loot, 3, "Weapon condition", conditionOptions, "/10")
    window.armorCondition = combatChoices(loot, 4, "Armor condition", conditionOptions, "/10")
    Creator.addTooltip(window.dropWeaponChance,
        "Loot after death, not the chance to spawn armed. Choose weapons in Loadout. Each NPC gets a stable chance within the range. Always (100%) keeps issued weapons; Off removes them. Does not create missing weapons or control magazine drops.")
    for _, combo in ipairs({ window.dropArmorChance }) do
        Creator.addTooltip(combo, "None 0% / Very Low 5% / Low 20% / Moderate 50% / High 75% / Very High 90% / Always 100%. Existing custom percentages are preserved.")
    end

    local supportY = lootY + lootH + px(10)
    local supportH = cardHeight(3, pitch) + fh + px(6)
    local support = Creator.addSectionCard(combat, px(4), supportY, formW - px(8), supportH, "COMBAT SUPPORT", "")
    local function supportCombo(index, title, options)
        local x, y = cellX(index), cellY(index, pitch)
        Creator.addLabel(support, x, y, title, Creator.palette.MUTED)
        return Creator.addCombo(support, x, y + labelDrop, combatColumnW, options)
    end
    window.supportPolicy = supportCombo(1, "Calling permission", {
        { "Use faction setting", "inherit" }, { "Everyone / allow this NPC", "any" },
        { "Radio operator", "radio" }, { "Disabled", "disabled" },
    })
    window.supportType = supportCombo(2, "Delivery", {
        { "Use faction delivery", "inherit" }, { "Ground vehicle", "ground" },
        { "Helicopter", "heli" }, { "Ground / helicopter", "both" },
    })
    window.supportHeli = supportCombo(3, "Helicopter role", {
        { "Use faction role", "inherit" }, { "No helicopter", "none" },
        { "Squad insertion", "support" }, { "Spotlight", "spotlight" },
    })
    Creator.addTooltip(window.supportPolicy, "Use faction + assigned role preserves the faction policy. Yes gives this member radio-calling ability without replacing its combat specialist. Admin spawn overrides still take precedence.")
    Creator.addTooltip(window.supportHeli, "Spotlight needs Helicopter or Ground / helicopter delivery. The combined setting brings a ground squad and the light; Helicopter alone brings only the light. With Squad insertion, the combined setting chooses either delivery per call.")
    local supportHint = Creator.addLabel(support, px(12), supportH - bottom - fh - px(2), "", Creator.palette.MUTED)
    window.syncProfileSupport = function()
        local policy = Creator.selectedData(window.supportPolicy)
        window.supportType:setEnabled(true); window.supportHeli:setEnabled(true)
        supportHint:setName(Creator.fitText(policy == "inherit" and "Defaults: Faction settings > Support"
            or policy == "disabled" and "This NPC cannot request backup."
            or "Squad size and backup faction use faction settings.", UIFont.Small, formW - px(40)))
    end
    window.supportPolicy.onChange = window.syncProfileSupport
    window.syncProfileSupport()

    Creator.scrollPage(combat, supportY + supportH + px(12))
end

return Creator
