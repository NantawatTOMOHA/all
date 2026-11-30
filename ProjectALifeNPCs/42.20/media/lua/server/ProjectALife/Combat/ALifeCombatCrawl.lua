require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Shells/ALifeAnimations"
require "ProjectALife/Anim/ALifeCombatPack"

ProjectALife = ProjectALife or {}

local Crawl = {
    states = setmetatable({}, { __mode = "k" }),
    settings = { legHpPercent = 25, crawlHoldMs = 900, restMs = 5000, flinchMs = 500 },
    metrics = { crawl = 0, rest = 0, flinch = 0, legTried = 0, legDown = 0 },
}
ProjectALife.CombatCrawl = Crawl

function Crawl.on()
    local pack = ProjectALife.CombatPack
    return pack ~= nil and pack.assets() and pack.on("animlean_crawl")
end

function Crawl.ready()
    local animations = ProjectALife.Animations
    return Crawl.on() and animations.supports("wounded_crawl") and animations.supports("wounded_rest")
        and animations.supports("wounded_flinch")
end

function Crawl.poseFor(shell, data, now, want)
    if shell == nil or type(data) ~= "table" or data.ProjectALifeInjured ~= "down" or not Crawl.ready() then return want end
    now = tonumber(now) or 0
    local st = Crawl.states[shell]
    if st == nil then
        st = {}
        Crawl.states[shell] = st
    end
    local settings = Crawl.settings
    local hitAt = tonumber(data.ProjectALifeLastHitAtMs)
    if hitAt ~= nil and now >= hitAt and now - hitAt < settings.flinchMs then
        if st.flinchAt ~= hitAt then
            st.flinchAt = hitAt
            Crawl.metrics.flinch = Crawl.metrics.flinch + 1
        end
        st.restUntil = now + settings.restMs
        return "wounded_flinch"
    end
    local injury = ProjectALife.Injury
    local moving = injury ~= nil and type(injury.motion) == "table" and injury.motion[shell] ~= nil
    if moving then
        if st.crawlUntil == nil then Crawl.metrics.crawl = Crawl.metrics.crawl + 1 end
        st.crawlUntil = now + settings.crawlHoldMs
        return "wounded_crawl"
    end
    if st.crawlUntil ~= nil then
        if now < st.crawlUntil then return "wounded_crawl" end
        st.crawlUntil = nil
        st.restUntil = now + settings.restMs
        Crawl.metrics.rest = Crawl.metrics.rest + 1
    end
    if st.restUntil ~= nil then
        if now < st.restUntil then return "wounded_rest" end
        st.restUntil = nil
    end
    return want
end

function Crawl.legDown(target, data, remaining, maximum, now)
    if target == nil or type(data) ~= "table" or not Crawl.on() then return false end
    if data.ProjectALifeWoundLeg ~= true or data.ProjectALifeInjured ~= nil then return false end
    remaining, maximum = tonumber(remaining), tonumber(maximum)
    if remaining == nil or maximum == nil or maximum <= 0 or remaining <= 0 then return false end
    if remaining > maximum * Crawl.settings.legHpPercent / 100 then return false end
    local injury = ProjectALife.Injury
    if injury == nil or type(injury.interceptBleed) ~= "function" then return false end
    Crawl.metrics.legTried = Crawl.metrics.legTried + 1
    local ok, taken = pcall(injury.interceptBleed, target, data, tonumber(now) or 0)
    if ok and taken == true then
        Crawl.metrics.legDown = Crawl.metrics.legDown + 1
        return true
    end
    return false
end

function Crawl.forget(shell)
    if shell ~= nil then Crawl.states[shell] = nil end
end

function Crawl.reset()
    Crawl.states = setmetatable({}, { __mode = "k" })
    Crawl.metrics = { crawl = 0, rest = 0, flinch = 0, legTried = 0, legDown = 0 }
end

function Crawl.qaLine()
    local m = Crawl.metrics
    return "[ALIFE-QA] CombatCrawl: crawl=" .. m.crawl .. " rest=" .. m.rest .. " flinch=" .. m.flinch
        .. " legTried=" .. m.legTried .. " legDown=" .. m.legDown
end

return Crawl
