require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Records/ALifeDifficultyPreset"
require "ProjectALife/Records/ALifePresetValues"

ProjectALife = ProjectALife or {}

local Data = { order = { "difficulty", "population" }, defaults = { difficulty = ProjectALife.DifficultyPreset.defaultTier or 2, population = 3 }, tiers = 4 }
ProjectALife.UI2StartPickData = Data

Data.keys = { difficulty = "Preset_Difficulty", population = "Preset_Population" }
Data.images = { difficulty = "media/ui/ProjectALife/StartPick/start_diff_", population = "media/ui/ProjectALife/StartPick/start_pop_" }

function Data.texturePath(step, tier)
    return Data.images[step] .. tostring(tier) .. ".png"
end

function Data.difficultyValue(key, tier)
    local row = ProjectALife.DifficultyPreset.byKey[key]
    return row ~= nil and row.tiers[tier] or nil
end

function Data.worldValue(key, tier)
    local values = ProjectALife.PresetValues
    local row = values.byKey[key]
    return row ~= nil and row.tiers[values.worldTierFor(tier)] or nil
end

function Data.whole(value)
    if type(value) ~= "number" then return "?" end
    return tostring(math.floor(value + 0.5))
end

function Data.difficultyBullets(tier)
    local Text = ProjectALife.Text
    return {
        Text.ui("NPC damage {value}%", { value = Data.whole(Data.difficultyValue("Combat_DamagePercent", tier)) }),
        Text.ui("NPC health {value}%", { value = Data.whole(Data.difficultyValue("NpcHealth_Percent", tier)) }),
        Text.ui("First raids from day {value}", { value = Data.whole(Data.difficultyValue("Raid_MinDay", tier)) }),
    }
end

function Data.populationBullets(tier)
    local Text = ProjectALife.Text
    return {
        Text.ui("Up to {value} hostile NPCs", { value = Data.whole(Data.worldValue("Population_HostileCeiling", tier)) }),
        Text.ui("Survivor pool of {value}", { value = Data.whole(Data.worldValue("Census_Size", tier)) }),
        Text.ui("Up to {value} outposts", { value = Data.whole(Data.worldValue("Outposts_MaxSites", tier)) }),
    }
end

function Data.raidLine(tier)
    local x = ProjectALife.Experiments
    if x == nil or x.enabled("startmenu_selector") ~= true then return nil end
    return ProjectALife.Text.ui("First raids from day {value}", { value = Data.whole(Data.difficultyValue("Raid_MinDay", tier)) })
end

function Data.clean()
    local x = ProjectALife.Experiments
    return x ~= nil and type(x.enabled) == "function" and x.enabled("uicards_text") == true
end

function Data.cleanDifficultyCards()
    local Text = ProjectALife.Text
    return {
        { name = Text.ui("Easy"), desc = Text.ui("A peaceful playthrough"),
          quote = Text.ui("We suffer more often in imagination than in reality"), by = Text.ui("Seneca") },
        { name = Text.ui("Normal"), desc = Text.ui("The standard A-Life experience, where mistakes can get you killed"),
          quote = Text.ui("I am rising to the work of a human being"), by = Text.ui("Marcus Aurelius") },
        { name = Text.ui("Hard"), desc = Text.ui("Stay aware of your surroundings or you will get killed"),
          quote = Text.ui("What does not kill me makes me stronger"), by = Text.ui("Nietzsche") },
        { name = Text.ui("Hardcore"), desc = Text.ui("In a world full of hatred, you stand tall and never falter. The hardcore A-Life experience"),
          quote = Text.ui("Death hangs over thee. While thou livest, while it is in thy power, be good"), by = Text.ui("Marcus Aurelius") },
    }
end

function Data.difficultyCards()
    local Text = ProjectALife.Text
    if Data.clean() then return Data.cleanDifficultyCards() end
    return {
        { name = Text.ui("Easy"), tag = Text.ui("Bright days, slow trouble"),
          desc = Text.ui("NPCs are forgiving and raids come late. Room to learn the world.") },
        { name = Text.ui("Normal"), tag = Text.ui("The intended balance"),
          desc = Text.ui("The default A-Life experience. Fair fights and steady pressure.") },
        { name = Text.ui("Hard"), tag = Text.ui("Dusk is coming"),
          desc = Text.ui("Tougher NPCs, earlier raids and fewer warnings before a fight.") },
        { name = Text.ui("Hardcore"), tag = Text.ui("Night, and no mercy"),
          desc = Text.ui("NPCs hit hard and raids come early and often. Expect to lose people.") },
    }
end

function Data.populationCards()
    local Text = ProjectALife.Text
    return {
        { name = Text.ui("Low"), tag = Text.ui("Empty roads"),
          desc = Text.ui("Few survivors. Long quiet stretches and rare encounters.") },
        { name = Text.ui("Medium"), tag = Text.ui("A few neighbours"),
          desc = Text.ui("Some groups and outposts. Encounters now and then.") },
        { name = Text.ui("High"), tag = Text.ui("A living county"),
          desc = Text.ui("Groups, outposts and encounters all around. The default.") },
        { name = Text.ui("Very high"), tag = Text.ui("Crowded"),
          desc = Text.ui("Heavy crowds and many outposts. May lag on weaker PCs.") },
    }
end

function Data.step(name)
    local Text = ProjectALife.Text
    local step
    if name == "difficulty" then
        step = { name = name, eyebrow = Text.ui("Step 1 of 2"), title = Text.ui("Choose your difficulty"),
            sub = Text.ui("How hard NPCs fight and how soon raids come"), cards = Data.difficultyCards() }
    else
        step = { name = name, eyebrow = Text.ui("Step 2 of 2"), title = Text.ui("Choose the population"),
            sub = Text.ui("How many survivors, groups and outposts the world holds"), cards = Data.populationCards() }
    end
    step.key = Data.keys[name]
    for tier, card in ipairs(step.cards) do
        card.tier = tier
        card.default = Data.defaults[name] == tier
        card.image = Data.texturePath(name, tier)
        card.centered = name == "difficulty" and card.quote ~= nil
        if card.centered then
            card.bullets = {}
            if Data.raidLine ~= nil then card.raid = Data.raidLine(tier) end
        else card.bullets = name == "difficulty" and Data.difficultyBullets(tier) or Data.populationBullets(tier) end
        card.danger = name == "difficulty" and (tier - 1) / 3 or 0
    end
    step.defaultLabel = Text.ui("Default")
    return step
end

return Data
