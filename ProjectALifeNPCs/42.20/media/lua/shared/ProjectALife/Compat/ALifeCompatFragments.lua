require "ProjectALife/Compat/ALifeModCompat"

ProjectALife = ProjectALife or {}
if ProjectALife.CompatFragments ~= nil then return ProjectALife.CompatFragments end

local Compat = ProjectALife.ModCompat
local Fragments = { metrics = { matched = 0 } }
ProjectALife.CompatFragments = Fragments

Fragments.rows = {
    { exact = { "guns93" }, words = { "gunsof93", "guns_of_93", "gunsof_93" }, name = "Guns of 93", verdict = "partial",
        note = "a pack that hides or replaces vanilla firearms: a missing or hidden profile gun is swapped for a classified gun of the same class, 1 in 5 shipped spawns also carry a pack gun, creator profiles keep their authored guns; the pack was never run with A-Life here" },
    { exact = { "modernfirearmssystem" }, words = { "modernfirearms", "modern_firearms", "modernfirearmssystem" }, name = "Modern Firearms System", verdict = "partial",
        note = "NPC shots from a script with no swing sound or no muzzle flash key get a class shot cue and a flash; the mod's own shot event, models and audio banks are not hooked and damage stays A-Life's hit model; not seen in game" },
    { words = { "zombiecollision", "zombie_collision" }, name = "Zombie Collision", verdict = "partial",
        note = "it patches IsoZombie physics, which A-Life NPC bodies are; its author published a patch for A-Life on 2026-09-23 per the report; A-Life has no hook in it and the error flood belongs to that mod; the current upstream version was not read" },
    { exact = { "bridge" }, words = { "staywithme", "stay_with_me" }, name = "Stay With Me", verdict = "adapted",
        note = "its companions run on zombie bodies flagged NotAloneBody or SurvivorNPC; A-Life leaves flagged bodies out of zombie scans, horde orders and orphan cleanup, never strikes them unless the NPC is hostile to the owner, and never runs its own attacks from them; markers are from the author's notes, not read from the mod" },
    { words = { "zombiedismember", "dismember" }, name = "Zombie Dismemberment", verdict = "partial",
        note = "upstream reported A-Life support on 2026-10-08; A-Life has no limb-loss rule for NPCs, so an NPC that loses an arm may keep firing from it; not seen in game" },
    { words = { "bettercontainers", "better_containers" }, name = "Better Containers", verdict = "unproven",
        note = "a player lost the container UI with Realistic Outbreak or Populate on Start on (2026-09-19); A-Life overrides no inventory page function; not reproduced and the mod was not read" },
    { words = { "proximityinventory", "proximity_inventory" }, name = "Proximity Inventory", verdict = "compatible",
        note = "A-Life overrides no inventory page or pane function and the 42.19 port shares no hook with it; the UI report was for an older build; not run together here" },
    { words = { "projectviewpoint", "viewpoint" }, name = "Project Viewpoint", verdict = "partial",
        note = "in the 3D view the talk partner's lines become subtitles and other NPCs' speech floats above their heads (A-Life boxes with the Viewpoint x A-Life camera bridge, the engine overhead text without it); the talk prompt sits on the screen bottom; under a first or third person camera the prompt and the right click Talk entry reach 9 tiles instead of 6; a locked mouse cannot press the on-screen prompt" },
    { exact = { "projectalifeaftermath", "projectalifeaftermathg93", "projectalifeaftermathmfs" }, words = {},
        name = "Aftermath (A-Life add-on)", verdict = "partial",
        note = "author listed ids; an add-on that swaps faction guns for a gun ecosystem, so its guns come through profile data; it was not read, and its folder names are not treated as a foreign copy of A-Life" },
    { words = { "proctown" }, name = "ProcTown", verdict = "unproven",
        note = "a generated world has no town zones, which the map layer covers with building clusters; chunks that exist only at run time were not tested" },
}

function Fragments.row()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("compat_fragments") == true
end

function Fragments.exactRow()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("compat_exact_ids") == true
end

function Fragments.match(low)
    if Fragments.exactRow() then
        for _, entry in ipairs(Fragments.rows) do
            for _, id in ipairs(entry.exact or {}) do
                if low == id then return entry end
            end
        end
    end
    for _, entry in ipairs(Fragments.rows) do
        for _, word in ipairs(entry.words) do
            if string.find(low, word, 1, true) ~= nil then return entry end
        end
    end
    return nil
end

function Fragments.lines(active)
    local lines = {}
    if not Fragments.row() or type(active) ~= "table" then return lines end
    local seen = {}
    for id in pairs(Compat.known) do seen[string.lower(tostring(id))] = true end
    for id in pairs(active) do
        local low = string.lower(tostring(id))
        if not Compat.isOwn(id) and seen[low] == nil then
            local entry = Fragments.match(low)
            if entry ~= nil then
                seen[low] = true
                Fragments.metrics.matched = Fragments.metrics.matched + 1
                lines[#lines + 1] = string.format("%s (%s) -> %s: %s", entry.name, id, entry.verdict, entry.note)
            end
        end
    end
    table.sort(lines)
    return lines
end

return Fragments
