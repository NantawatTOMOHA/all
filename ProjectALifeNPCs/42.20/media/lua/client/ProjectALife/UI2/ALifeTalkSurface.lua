ProjectALife = ProjectALife or {}

local S = {
    owners = {},
    adapters = {},
    metrics = { claims = 0, embedded = 0, deferred = 0, promoted = 0, taken = 0, classicBy = {}, closedOther = 0 },
}
ProjectALife.TalkSurface = S

function S.reset()
    S.owners = {}
    S.metrics = { claims = 0, embedded = 0, deferred = 0, promoted = 0, taken = 0, classicBy = {}, closedOther = 0 }
end

function S.windowOf(playerNum)
    if type(S.adapters.window) == "function" then return S.adapters.window(playerNum) end
    local menu = ProjectALife.TalkMenu
    local win = menu ~= nil and menu.instance or nil
    if win == nil or type(win.isVisible) ~= "function" or not win:isVisible() then return nil, nil end
    if win.failed ~= nil then return nil, nil end
    if win.ux ~= nil and win.ux.closing ~= nil then return nil, nil end
    if playerNum ~= nil and win.playerNum ~= nil and win.playerNum ~= playerNum then return nil, nil end
    if win.isUI2 == true then return win, "ui2" end
    if win.isCinema == true then return win, "cinema" end
    return win, "classic"
end

function S.stripAsk()
    local answer = ProjectALife.UI2Answer
    if answer == nil then return nil end
    return answer.ask
end

function S.owner(playerNum)
    local win, kind = S.windowOf(playerNum)
    if win ~= nil then return "window", kind end
    if S.stripAsk() ~= nil then return "strip", "strip" end
    return nil, nil
end

function S.route(playerNum)
    local win, kind = S.windowOf(playerNum)
    if win == nil then return "strip", nil end
    if kind == "ui2" and type(ProjectALife.UI2TalkAsk) == "table" then return "embed", win end
    return "defer", win
end

function S.claim(playerNum, kind, uid)
    S.metrics.claims = S.metrics.claims + 1
    S.owners[playerNum or 0] = { kind = kind, uid = uid }
    local answer = ProjectALife.UI2Answer
    if answer ~= nil and answer.ask ~= nil and type(answer.take) == "function" then
        S.metrics.taken = S.metrics.taken + 1
        return answer.take()
    end
    return nil
end

function S.adopt(win, ask)
    if ask == nil then return false end
    local embed = ProjectALife.UI2TalkAsk
    if win ~= nil and win.isUI2 == true and type(embed) == "table" and type(embed.attach) == "function" then
        S.metrics.embedded = S.metrics.embedded + 1
        return embed.attach(win, ask) == true
    end
    local answer = ProjectALife.UI2Answer
    if answer ~= nil then
        S.metrics.deferred = S.metrics.deferred + 1
        answer.deferred = ask
        return true
    end
    return false
end

function S.release(playerNum)
    S.owners[playerNum or 0] = nil
end

function S.noteClassic(reason)
    local by = S.metrics.classicBy
    by[reason] = (by[reason] or 0) + 1
end

function S.closeOthers(keep, playerNum)
    local menu = ProjectALife.TalkMenu
    local win = menu ~= nil and menu.instance or nil
    if win ~= nil and win ~= keep and type(win.close) == "function" then
        S.metrics.closedOther = S.metrics.closedOther + 1
        pcall(win.close, win)
        if type(win.removeFromUIManager) == "function" then pcall(win.removeFromUIManager, win) end
        if menu.instance == win then menu.instance = nil end
    end
end

function S.live(playerNum)
    local list = {}
    local win, kind = S.windowOf(playerNum)
    if win ~= nil then list[#list + 1] = kind end
    if S.stripAsk() ~= nil then list[#list + 1] = "strip" end
    return list
end

function S.qaLine()
    local m = S.metrics
    local parts = {}
    for reason, count in pairs(m.classicBy) do parts[#parts + 1] = reason .. ":" .. tostring(count) end
    table.sort(parts)
    return "[ALIFE-QA] TalkSurface: claims=" .. m.claims .. " embedded=" .. m.embedded .. " deferred=" .. m.deferred
        .. " promoted=" .. m.promoted .. " taken=" .. m.taken .. " closedOther=" .. m.closedOther
        .. " classicBy={" .. table.concat(parts, ";") .. "}"
end

return S
