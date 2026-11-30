ProjectALife = ProjectALife or {}

if ProjectALife.EndingStory ~= nil then return ProjectALife.EndingStory end

local Story = { sceneMs = 6000, fadeMs = 1000, imageDir = "media/ui/ProjectALife/Ending/ending_" }
ProjectALife.EndingStory = Story

Story.stories = {
    leader = {
        title = "YOU LED THEM HOME",
        lines = {
            "The first shelters went up in a quiet valley. You helped make a place to stay.",
            "More roofs followed. Then a wall. What began as a camp became a settlement.",
            "Years later, lights still burned behind those walls. The place you helped build had grown.",
        },
    },
    soldier = {
        title = "THE ARMY WANTED YOU",
        lines = {
            "At the base, a uniform and a rifle waited on a desk. You signed on.",
            "You marched out with the next patrol. Survival had become a duty.",
            "The dead kept coming. From your watchpost, you kept them in sight.",
        },
    },
    low_profile = {
        title = "YOU LEFT QUIETLY",
        lines = {
            "You walked off the landing strip alone. There was no reason to stay.",
            "Beyond the airstrip, the road was quiet. You kept walking.",
            "You found a cabin far from the road. The radio stayed on. For now, that was enough.",
        },
    },
    mixed = {
        title = "THE ROAD WENT ON",
        lines = {
            "The flight was over. What happened in Knox stayed part of your story.",
            "You left the airstrip behind. There was still a road ahead.",
            "In a cabin beyond the road, you listened to the radio. What came next was still unwritten.",
        },
    },
    execution = {
        title = "THEY KNEW WHAT YOU WERE",
        lines = {
            "The army took you through the base under guard. Your killings had reached them first.",
            "Eight soldiers waited in the courtyard. You were taken to the wall.",
            "You were executed. By morning, the courtyard was empty again.",
        },
    },
    detention = {
        title = "THEY KEPT YOU UNDER GUARD",
        lines = {
            "At the base, you were held while the guards checked who had arrived.",
            "Reports came in slowly. Nobody would say when the checks would end.",
            "The holding-cell door stayed locked. You were still waiting for their decision.",
        },
    },
}

Story.heliTitle = "YOU GOT OUT BY HELICOPTER"

function Story.heliCard()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("heliend_extract_card") == true
end

function Story.get(ending)
    if type(ending) ~= "table" then return nil end
    local id, key = ending.id, ending.id
    local heli = id == "ghost" and Story.heliCard()
    if id == "monster" then
        key = "detention"
        if ending.variant == "execution" then key = "execution" end
    elseif id == "ghost" then
        key = "mixed"
        if ending.variant == "low_profile" and not heli then key = "low_profile" end
    elseif id ~= "leader" and id ~= "soldier" then return nil end
    local source = Story.stories[key]
    local out = { title = heli and Story.heliTitle or source.title, variant = key, scenes = {} }
    for index, line in ipairs(source.lines) do
        local image = Story.imageDir .. id .. "_0" .. index .. ".png"
        if key == "detention" and index > 1 then image = Story.imageDir .. "monster_detention_0" .. index .. ".png" end
        out.scenes[index] = { image = image, lines = { line } }
    end
    return out
end

return Story
