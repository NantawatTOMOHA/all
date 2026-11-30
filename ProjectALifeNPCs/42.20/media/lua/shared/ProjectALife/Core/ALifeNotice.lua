ProjectALife = ProjectALife or {}

local Notice = { metrics = { posted = 0, legacy = 0 } }
ProjectALife.Notice = Notice

function Notice.post(spec)
    local sink = ProjectALife.UI2Notify
    if type(spec) ~= "table" or sink == nil or type(sink.ready) ~= "function" or sink.ready() ~= true then
        Notice.metrics.legacy = Notice.metrics.legacy + 1
        return false
    end
    Notice.metrics.posted = Notice.metrics.posted + 1
    sink.push(spec)
    return true
end

function Notice.line(cat, text, tone, key, extra)
    local spec = { cat = cat, title = text, tone = tone, key = key }
    if type(extra) == "table" then
        for name, value in pairs(extra) do spec[name] = value end
    end
    return Notice.post(spec)
end

function Notice.drop(key)
    local sink = ProjectALife.UI2Notify
    if sink ~= nil and type(sink.drop) == "function" then sink.drop(key) end
end

function Notice.speechOn()
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" then return true end
    return lab.enabled("toast_speech_to_subtitles") == true
end

function Notice.speech(cat, name, text, tone, key, opts)
    if type(text) ~= "string" then return false end
    if Notice.speechOn() then
        local subs = ProjectALife.UI2Subtitles
        if subs ~= nil and type(subs.voice) == "function" and subs.voice(name, text, opts) == true then
            Notice.metrics.speech = (Notice.metrics.speech or 0) + 1
            return true
        end
    end
    return Notice.line(cat, text, tone, key)
end

function Notice.detail(cat, title, text, tone, key)
    return Notice.post({ cat = cat, title = title, text = text, tone = tone, key = key })
end

return Notice
