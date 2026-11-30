-- Trade window: right-click someone who isn't hostile > "Trade with <name>...". Your things on the left (bags you
-- wear too; not the clothes you have on, keyrings or favourites), theirs on the right (what they really carry:
-- what they won't trade, their weapons, clothes, bag and what you gave them, greyed below with the reason on hover),
-- and under each what's changing hands. Above them, the deal: what your side
-- is worth to them (more for what they need: food when hungry, medicine when hurt, ammo when low) against what
-- they ask for theirs (more the less they like you), and whether they'll take it. Give more than they ask and
-- the rest counts as a gift; take nothing and it's all a gift (standing, under today's cap). The server does the
-- swap (HandGifts.lua giftQuote / giftGive, Trade.lua tradeDo); the worth table is shared (Services/GiftWorth).
-- A visiting trader (Features/Traders) shows their goods the same way; the server marks the quote (q.trader) and
-- says what they pay, what they won't take and when they leave. The window asks again every few seconds while
-- it's open (their goods change as others buy, and the ask keeps them standing still). A resident trader (Residents/
-- TraderShop.lua) is one too, with no leaving time, and for the people who run their base the base's credit with them
-- (q.trader.credit) makes up a shortfall, as the server counts it.
-- It looks like A-Life's own windows (the shared palette, Services/Style.lua; docs/ui-rework.md "Style"): their live
-- portrait, name and stance at the top with the deal box beside them, the game's buttons tinted. It moves and resizes
-- (down to the smallest size its layout fits), laying itself out again as it goes, and opens where each player last left
-- it (Services/WindowGeom.lua, window "trade"). The controls are built by G.build into the window, or, in A-Life 1.4's
-- Cinematic talk window, into a panel over its right column (G.openIn; HandGifts/TalkTrade.lua docks it there).
-- Equip mode (G.mode "equip": right-click one of your people or a follower > Equip <name>..., or "Gear up for this." in
-- conversation; server/.../HandGifts/Equip.lua) is the same window for lending kit for a trip: no prices and no deal,
-- your things on the left, their kit on the right (what you lent, which you may take back, then what's theirs, dimmed),
-- Lend and Take back baskets, Equip to hand over and take back in one go, and Return kit for everything you lent.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/GiftWorth"
require "ProjectALifeJimmy/Services/Menu"
require "ProjectALifeJimmy/Services/Style"
require "ProjectALifeJimmy/Services/WindowGeom"
require "ProjectALifeJimmy/Features/HandGifts/EquipKit"
require "ProjectALifeJimmy/Services/Chrome15"
local J = ProjectALifeJimmy
local UIFont = J.Chrome15.fonts   -- (A-Life 1.5: its text scale; the game's fonts on 1.4.6)
local Worth = J.GiftWorth
local Geo = J.WindowGeom
local St = J.Style
local SC = St.colors
local C15 = J.Chrome15

-- Colours only name the shared palette's entries (Services/Style.lua): a thing's kind (its square in the lists), the
-- stance, a why-line's tone and the verdict.
local G = { window = nil, quote = nil, mode = "trade", stacks = {}, theirs = {}, basket = {}, wanted = {}, radius = 3, refreshMs = 0, requoteMs = 8000, nextQuoteMs = 0,
    maxGive = 50,   -- the server takes at most this many of your things at once (HandGifts.maxItems)
    colors = { food = SC.good, medical = SC.bad, ammo = SC.accent, gun = SC.warn, melee = SC.trip, vice = SC.train, other = SC.muted, valuables = SC.info },
    stance = { hostile = SC.bad, careful = SC.warn, neutral = SC.muted, friendly = SC.good, allied = SC.info },
    tones = { good = SC.good, warn = SC.warn, bad = SC.bad, info = SC.muted },
    badges = { accept = SC.good, gift = SC.good, refuse = SC.warn, closed = SC.bad, empty = SC.muted, asking = SC.muted } }
J.GiftWindow = G

-- ---------------------------------------------------------------- what you could give
local function listOf(container)
    local out = {}
    local _, items = J.call(container, "getItems")
    local _, size = J.call(items, "size")
    for i = 0, (tonumber(size) or 0) - 1 do out[#out + 1] = items:get(i) end
    return out
end

local function isa(object, class)
    if object == nil or type(instanceof) ~= "function" then return false end
    local ok, yes = pcall(instanceof, object, class)
    return ok and yes == true
end

-- The player's things that may be given: their inventory, and what's in bags they wear or hold.
function G.inventoryItems(player)
    local out = {}
    local _, inventory = J.call(player, "getInventory")
    local function consider(item, inBag)
        local _, fullType = J.call(item, "getFullType")
        if item == nil or fullType == nil or string.find(tostring(fullType), "KeyRing", 1, true) then return end
        local _, worn = J.call(player, "isEquippedClothing", item)
        local _, favourite = J.call(item, "isFavorite")
        if isa(item, "InventoryContainer") and not inBag then
            local _, equipped = J.call(player, "isEquipped", item)
            if worn == true or equipped == true then
                local _, bag = J.call(item, "getInventory")
                for _, inner in ipairs(listOf(bag)) do consider(inner, true) end
                return
            end
        end
        if worn == true or favourite == true then return end
        out[#out + 1] = item
    end
    for _, item in ipairs(listOf(inventory)) do consider(item, false) end
    return out
end

local function sortStacks(out)
    table.sort(out, function(a, b) if a.each ~= b.each then return a.each > b.each end return a.name < b.name end)
    return out
end

-- Group identical things: { key, name, fullType, kind, each (worth), ids = { item id, ... }, tex }, most welcome first.
function G.group(items)
    local byKey, out = {}, {}
    for _, item in ipairs(items) do
        local _, fullType = J.call(item, "getFullType")
        local _, name = J.call(item, "getDisplayName")
        local _, id = J.call(item, "getID")
        local _, rotten = J.call(item, "isRotten")
        local key = tostring(fullType) .. "|" .. tostring(name) .. (rotten == true and "|rotten" or "")
        if rotten ~= true then   -- a half-empty bottle or a half-used box of pills isn't worth a full one
            local share = Worth.share(item, Worth.kind(item))
            if share < 1 then key = key .. "|" .. math.floor(share * 10 + 0.5) end
        end
        local stack = byKey[key]
        if stack == nil then
            local kind, _, standing = Worth.worth(item)
            local _, tex = J.call(item, "getTex")
            stack = { key = key, name = tostring(name or fullType), fullType = fullType, kind = kind, each = standing, ids = {}, tex = tex }
            byKey[key] = stack
            out[#out + 1] = stack
        end
        if id ~= nil then stack.ids[#stack.ids + 1] = id end
    end
    return sortStacks(out)
end

-- What they won't trade, by the server's reason (Trade.blockedWhy): the hover text's key. Anything else is "other".
G.blockedKeys = { given = "IGUI_ALJ_Trade_Blocked_given", weapon = "IGUI_ALJ_Trade_Blocked_weapon", bag = "IGUI_ALJ_Trade_Blocked_bag",
    idcard = "IGUI_ALJ_Trade_Blocked_idcard", worn = "IGUI_ALJ_Trade_Blocked_worn", held = "IGUI_ALJ_Trade_Blocked_held",
    trader = "IGUI_ALJ_Trade_Blocked_trader", reissued = "IGUI_ALJ_Trade_Blocked_reissued", other = "IGUI_ALJ_Trade_Blocked_other" }

-- The greyed rows from the quote's blocked list ({ fullType, name, kind, why, n }): one stack per type, name and reason,
-- locked (never moved into a basket: G.add), with stand-in ids for the count, by name.
function G.groupBlocked(list)
    local byKey, out = {}, {}
    for i, t in ipairs(type(list) == "table" and list or {}) do
        local why = G.blockedKeys[t.why] and t.why or "other"
        local key = "blocked|" .. why .. "|" .. tostring(t.fullType) .. "|" .. tostring(t.name)
        local stack = byKey[key]
        if stack == nil then
            stack = { key = key, name = tostring(t.name or t.fullType), fullType = t.fullType, kind = t.kind or "other", each = 0, ids = {},
                locked = true, blocked = why }
            byKey[key] = stack
            out[#out + 1] = stack
        end
        for k = 1, math.max(1, math.floor(tonumber(t.n) or 1)) do stack.ids[#stack.ids + 1] = "x" .. i .. "_" .. k end
    end
    table.sort(out, function(a, b) if a.name ~= b.name then return a.name < b.name end return a.key < b.key end)
    return out
end

-- Their things from the server's quote ({ id, fullType, name, kind, value }), stacked the same way; then what they won't
-- trade (the quote's blocked list), greyed.
function G.groupTheirs(list, blocked)
    local byKey, out = {}, {}
    for _, t in ipairs(type(list) == "table" and list or {}) do
        local key = tostring(t.fullType) .. "|" .. tostring(t.name)
        local stack = byKey[key]
        if stack == nil then
            stack = { key = key, name = tostring(t.name), fullType = t.fullType, kind = t.kind or "other", each = tonumber(t.value) or 0, ids = {} }
            byKey[key] = stack
            out[#out + 1] = stack
        end
        stack.ids[#stack.ids + 1] = t.id
    end
    sortStacks(out)
    for _, stack in ipairs(G.groupBlocked(blocked)) do out[#out + 1] = stack end
    return out
end

-- An item type's name in this player's language (the script's display name), else the server's.
function G.itemName(fullType, fallback)
    local okScript, script = false, nil
    if type(ScriptManager) == "table" and ScriptManager.instance ~= nil and type(fullType) == "string" then
        okScript, script = pcall(function() return ScriptManager.instance:getItem(fullType) end)
    end
    local _, name = J.call(okScript and script or nil, "getDisplayName")
    return tostring(name or fallback or fullType or "?")
end

G.partOrder = { weapon = 1, clothes = 2, worn = 2, carried = 3, rounds = 4 }

-- Their kit from an equip quote ({ id, fullType, name, kind, part, lent, n }): what you lent, stacked by type and part,
-- takeable (ids: the lends); then what's theirs, one row each, locked (never moved into a basket: G.add), with stand-in
-- ids so the list shows them. Lent first.
function G.groupKit(list)
    local byKey, lent, own = {}, {}, {}
    for i, t in ipairs(type(list) == "table" and list or {}) do
        local part = tostring(t.part or "carried")
        local name = part == "rounds" and J.t("IGUI_ALJ_Equip_Rounds", tostring(tonumber(t.n) or 0)) or G.itemName(t.fullType, t.name)
        if t.lent and t.id ~= nil then
            local key = "lent|" .. part .. "|" .. tostring(t.fullType)
            local stack = byKey[key]
            if stack == nil then
                stack = { key = key, name = name, fullType = t.fullType, kind = t.kind or "other", each = 0, ids = {}, lent = true, part = part }
                byKey[key] = stack
                lent[#lent + 1] = stack
            end
            stack.ids[#stack.ids + 1] = t.id
        else
            own[#own + 1] = { key = "own|" .. i, name = name, fullType = part ~= "rounds" and t.fullType or nil, kind = t.kind or "other", each = 0,
                ids = { "own" .. i }, locked = true, part = part }
        end
    end
    local order = G.partOrder
    table.sort(lent, function(a, b)
        local pa, pb = order[a.part] or 9, order[b.part] or 9
        if pa ~= pb then return pa < pb end
        if a.name ~= b.name then return a.name < b.name end
        return a.key < b.key
    end)
    for _, stack in ipairs(own) do lent[#lent + 1] = stack end
    return lent
end

-- A basket (yours: G.basket, theirs: G.wanted): key -> { stack, ids }. Moving one or all of a stack either way.
local function basketOf(side) return side == "theirs" and G.wanted or G.basket end

-- Units in a basket altogether.
local function unitsIn(basket)
    local n = 0
    for _, entry in pairs(basket) do n = n + #entry.ids end
    return n
end

-- How many more may go in: your side at most what the server takes at once; a trader's at most their per-trade limit.
function G.room(side)
    local q = type(G.quote) == "table" and G.quote or {}
    if side == "theirs" then
        local cap = type(q.trader) == "table" and tonumber(q.trader.maxUnits) or nil
        return cap and math.max(0, cap - unitsIn(G.wanted)) or math.huge
    end
    local cap = type(q.trader) == "table" and tonumber(q.trader.maxGive) or G.maxGive
    return math.max(0, cap - unitsIn(G.basket))
end

function G.add(stack, all, side)
    G.touched = true
    if stack == nil or stack.locked then return 0 end   -- (their own kit in Equip mode, or what they won't trade: not yours to take)
    local room = G.room(side)
    if room <= 0 then return 0 end
    local basket = basketOf(side)
    local entry = basket[stack.key] or { stack = stack, ids = {} }
    basket[stack.key] = entry
    local taken = {}
    for _, id in ipairs(entry.ids) do taken[id] = true end
    local n = 0
    for _, id in ipairs(stack.ids) do
        if not taken[id] then
            entry.ids[#entry.ids + 1] = id
            n = n + 1
            if not all or n >= room then break end
        end
    end
    return n
end

function G.remove(key, all, side)
    G.touched = true
    local basket = basketOf(side)
    local entry = basket[key]
    if entry == nil then return 0 end
    local n = all and #entry.ids or math.min(1, #entry.ids)
    for _ = 1, n do table.remove(entry.ids) end
    if #entry.ids == 0 then basket[key] = nil end
    return n
end

-- What one of your stacks is worth to them (what they need counts for more).
function G.worthToThem(stack)
    local wants = type(G.quote) == "table" and type(G.quote.wants) == "table" and G.quote.wants or {}
    return stack.each * (tonumber(wants[stack.kind]) or 1)
end

-- A basket's rows (in stack order), its total (yours: worth to them; theirs: what they ask before markup), ids.
function G.basketSummary(side)
    local basket, stacks = basketOf(side), side == "theirs" and G.theirs or G.stacks
    local rows, total, ids = {}, 0, {}
    for _, stack in ipairs(stacks) do
        local entry = basket[stack.key]
        if entry and #entry.ids > 0 then
            rows[#rows + 1] = { stack = stack, count = #entry.ids }
            total = total + (side == "theirs" and stack.each or G.worthToThem(stack)) * #entry.ids
            for _, id in ipairs(entry.ids) do ids[#ids + 1] = id end
        end
    end
    return rows, total, ids
end

-- Keep the baskets to what's still there (after a trade, or things moved about).
-- Rebuilt under each thing's current stack (food that went off, or a bottle drunk from, moves to another stack).
local function pruneBasket(basket, stacks)
    local have = {}
    for _, stack in ipairs(stacks) do for _, id in ipairs(stack.ids) do have[id] = stack end end
    local rebuilt = {}
    for _, entry in pairs(basket) do
        for _, id in ipairs(entry.ids) do
            local stack = have[id]
            if stack then
                rebuilt[stack.key] = rebuilt[stack.key] or { stack = stack, ids = {} }
                table.insert(rebuilt[stack.key].ids, id)
            end
        end
    end
    for key in pairs(basket) do basket[key] = nil end
    for key, entry in pairs(rebuilt) do basket[key] = entry end
end

function G.prune()
    pruneBasket(G.basket, G.stacks)
    pruneBasket(G.wanted, G.theirs)
end

-- What `points` would do with this quote: points earned (today's cap), the label after.
function G.preview(q, points)
    if type(q) ~= "table" then return 0, nil end
    local gain = math.max(0, math.min(tonumber(points) or 0, tonumber(q.left) or 0))
    if q.own then return gain, "allied" end
    if type(q.ladder) ~= "table" or type(q.thresholds) ~= "table" or q.base == nil then return gain, q.label end
    local after = (tonumber(q.points) or 0) + gain
    local steps = 0
    for _, t in ipairs(q.thresholds) do if math.abs(after) >= t then steps = steps + 1 end end
    if after < 0 then steps = -steps end
    return gain, q.ladder[math.max(1, math.min(#q.ladder, q.base + steps))]
end

-- Equip mode's "deal": how many things go each way; fair when anything does.
function G.equipDeal()
    local give, take = 0, 0
    for _, row in ipairs((G.basketSummary("mine"))) do give = give + row.count end
    for _, row in ipairs((G.basketSummary("theirs"))) do take = take + row.count end
    return { mode = "equip", give = give, take = take, offer = give, ask = take, fair = give + take > 0, extra = 0, gain = 0 }
end

-- The deal as it stands: { mode = "gift" | "trade", offer, ask (after their markup), fair, extra (a gift), gain, after }.
function G.deal()
    if G.mode == "equip" then return G.equipDeal() end
    local q = type(G.quote) == "table" and G.quote or {}
    local mineRows, offer = G.basketSummary("mine")
    local takeRows, askBase = G.basketSummary("theirs")
    if #takeRows == 0 then   -- a gift counts at its full worth (a trader's buy rate is for trades)
        local worth = 0
        for _, row in ipairs(mineRows) do worth = worth + row.stack.each * row.count end
        local gain, after = G.preview(q, worth)
        return { mode = "gift", offer = worth, ask = 0, fair = worth > 0, extra = worth, gain = gain, after = after }
    end
    if q.tradeRefused or q.markup == nil then   -- the server says their standing rules trading out (gifts still help)
        return { mode = "trade", offer = offer, ask = 0, fair = false, refused = q.tradeRefused or "hostile_standing", extra = 0, gain = 0 }
    end
    local fair, extra, need = Worth.deal(offer, askBase, q.markup)
    -- a resident trader: the base's credit with them makes up a shortfall (never a gift), as the server does (TraderTrade)
    local credit = type(q.trader) == "table" and tonumber(q.trader.credit) or 0
    local used = 0
    if not fair and credit > 0 then
        used = math.min(credit, need - offer)
        fair = offer + used + 1e-9 >= need
    end
    local gain, after = G.preview(q, (fair and used <= 0) and extra or 0)
    return { mode = "trade", offer = offer, ask = need, fair = fair, extra = used > 0 and 0 or extra, gain = used > 0 and 0 or gain, after = after,
        credit = used > 0 and used or nil, creditLeft = credit > 0 and credit or nil }
end

-- Will they take it, and why: { state = accept | refuse | gift | closed | empty, headline = { key, args },
-- reasons = { { key, args, tone } } }. Pure (tests read it); the header draws it.
G.needKeys = { food = "IGUI_ALJ_Trade_Need_food", medical = "IGUI_ALJ_Trade_Need_medical", ammo = "IGUI_ALJ_Trade_Need_ammo", vice = "IGUI_ALJ_Trade_Need_vice" }
local function levelWord(label) return J.t("IGUI_ALJ_Standing_Level_" .. tostring(label or "neutral")) end

-- What they need that's in your basket ("food x1.6 (they're hungry or thirsty)"), and the most-wanted kind you're not giving.
function G.needs()
    local q = type(G.quote) == "table" and G.quote or {}
    local wants = type(q.wants) == "table" and q.wants or {}
    local giving, parts, best, bestWant = {}, {}, nil, 1
    for _, row in ipairs((G.basketSummary("mine"))) do giving[row.stack.kind] = true end
    for kind, want in pairs(wants) do
        want = tonumber(want) or 1
        if want > 1 and G.needKeys[kind] then
            if giving[kind] then
                parts[#parts + 1] = J.t("IGUI_ALJ_Trade_Kind_" .. kind) .. " x" .. string.format("%.1f", want) .. " (" .. J.t(G.needKeys[kind]) .. ")"
            elseif want > bestWant then
                best, bestWant = kind, want
            end
        end
    end
    table.sort(parts)
    return parts, best
end

-- What would cover a shortfall: the stack of yours (not all in the basket yet, worth something to them) that needs
-- the fewest units and overpays least. Returns { stack, n, short } (short: even all of it isn't enough) or nil.
function G.cover(deficit)
    deficit = tonumber(deficit) or 0
    if deficit <= 0 then return nil end
    local best, fallback
    local room = G.room("mine")
    for _, stack in ipairs(G.stacks) do
        local each = G.worthToThem(stack)
        local entry = G.basket[stack.key]
        local left = math.min(#stack.ids - (entry and #entry.ids or 0), room)
        if each > 0 and left > 0 then
            local n = math.ceil(deficit / each - 1e-9)
            if n <= left then
                local over = n * each
                if best == nil or over < best.over - 1e-9 or (math.abs(over - best.over) <= 1e-9 and n < best.n) then
                    best = { stack = stack, n = n, over = over }
                end
            elseif fallback == nil or left * each > fallback.total then
                fallback = { stack = stack, n = left, total = left * each, short = true }
            end
        end
    end
    return best or fallback
end

-- The trader half of the reasons: their price, what they pay, what they won't take, when they're off.
local function kindList(kinds)
    local out = {}
    for _, kind in ipairs(type(kinds) == "table" and kinds or {}) do out[#out + 1] = J.t("IGUI_ALJ_Trade_Kind_" .. tostring(kind)) end
    return table.concat(out, ", ")
end

function G.traderReasons(q, d, add)
    local t = q.trader
    local pct = math.floor(((tonumber(q.markup) or 1) - 1) * 100 + 0.5)
    add("IGUI_ALJ_Trade_Why_TraderPrice", { levelWord(q.label), tostring(pct) })
    local worthless = {}
    for _, row in ipairs((G.basketSummary("mine"))) do
        if G.worthToThem(row.stack) <= 0 then worthless[#worthless + 1] = row.stack.kind end
    end
    if #worthless > 0 then add("IGUI_ALJ_Trade_Why_WontTake", { kindList(worthless) }, "warn")
    elseif type(t.short) == "table" and #t.short > 0 then
        add("IGUI_ALJ_Trade_Why_TraderBuys", { tostring(math.floor((tonumber(t.buyRate) or 0.6) * 100 + 0.5)), kindList(t.short) }, "info")
    end
    if d.credit ~= nil then add("IGUI_ALJ_Trade_Why_CreditUsed", { string.format("%.1f", d.credit), string.format("%.1f", d.creditLeft or d.credit) }, "good")
    elseif d.creditLeft ~= nil then add("IGUI_ALJ_Trade_Why_Credit", { string.format("%.1f", d.creditLeft) }, "info") end
    if not d.fair then
        local c = G.cover(d.ask - d.offer - (d.creditLeft or 0))
        if c and c.short then add("IGUI_ALJ_Trade_Why_CoverMore", { tostring(c.n), c.stack.name }, "warn")
        elseif c then add("IGUI_ALJ_Trade_Why_Cover", { tostring(c.n), c.stack.name }, "warn")
        else add("IGUI_ALJ_Trade_Why_TakeLess", {}, "warn") end
    end
    local leaves = tonumber(t.leavesInHours)
    if leaves ~= nil and leaves < 1 then add("IGUI_ALJ_Trade_Why_Leaving", {}, "warn") end
end

-- Equip mode's box: ready (n to lend, n to take back) or pick something, then whether the kit comes back by itself.
function G.equipVerdict(q)
    local d = G.deal()
    local v = { deal = d, reasons = {} }
    local function add(key, args, tone) v.reasons[#v.reasons + 1] = { key, args or {}, tone or "info" } end
    if d.fair then v.state, v.headline = "accept", { "IGUI_ALJ_Equip_Verdict_Ready", { tostring(d.give), tostring(d.take) } }
    else v.state, v.headline = "empty", { "IGUI_ALJ_Equip_Verdict_Empty" } end
    local weapons = 0
    for _, row in ipairs((G.basketSummary("mine"))) do
        if row.stack.kind == "gun" or row.stack.kind == "melee" then weapons = weapons + row.count end
    end
    if weapons > 1 then add("IGUI_ALJ_Equip_Why_OneWeapon", {}, "warn") end
    if q.escort and q.auto then add("IGUI_ALJ_Equip_Why_AutoBack", {}, "good")
    elseif q.escort then add("IGUI_ALJ_Equip_Why_NoAuto", {}, "warn")
    else add("IGUI_ALJ_Equip_Why_Home") end
    add(q.resident and "IGUI_ALJ_Equip_Why_LoanWear" or "IGUI_ALJ_Equip_Why_Loan")
    return v
end

function G.verdict()
    local q = type(G.quote) == "table" and G.quote or nil
    if q == nil then return { state = "closed", headline = { "IGUI_ALJ_Gift_Asking" }, reasons = {} } end
    if q.ok ~= true then
        return { state = "closed", headline = { G.mode == "equip" and "IGUI_ALJ_Equip_Verdict_Closed" or "IGUI_ALJ_Trade_Verdict_Closed" },
            reasons = { { "IGUI_ALJ_Gift_Why_" .. tostring(q.why or "unknown"), {}, "bad" } } }
    end
    if G.mode == "equip" then return G.equipVerdict(q) end
    local d = G.deal()
    local v = { deal = d, reasons = {} }
    local function add(key, args, tone) v.reasons[#v.reasons + 1] = { key, args or {}, tone or "info" } end
    local left = tonumber(q.left) or 0
    if d.mode == "gift" then
        if d.offer <= 0 then
            v.state, v.headline = "empty", { "IGUI_ALJ_Trade_Verdict_Empty" }
            add(q.theirsUnloaded and "IGUI_ALJ_Trade_PickGiftOnly" or "IGUI_ALJ_Trade_Pick")
            return v
        end
        v.state, v.headline = "gift", { "IGUI_ALJ_Trade_Verdict_Gift" }
        if left <= 0 then add("IGUI_ALJ_Trade_Why_CapUsed", {}, "warn")
        else
            add("IGUI_ALJ_Gift_Worth", { string.format("%.0f", d.gain) }, "good")
            if d.offer > left then add("IGUI_ALJ_Gift_OverCap", {}, "warn") end
        end
    elseif d.refused then
        v.state, v.headline = "closed", { "IGUI_ALJ_Trade_Verdict_NoTrade" }
        if d.refused == "wary" then add("IGUI_ALJ_Trade_Why_Wary", { levelWord(q.label) }, "bad")
        else add("IGUI_ALJ_Trade_Why_NoTrade", {}, "bad") end
    elseif type(q.trader) == "table" then
        if d.fair then v.state, v.headline = "accept", { "IGUI_ALJ_Trade_Verdict_Accept" }
        else v.state, v.headline = "refuse", { "IGUI_ALJ_Trade_Verdict_Refuse", { string.format("%.1f", d.ask - d.offer - (d.creditLeft or 0)) } } end
        G.traderReasons(q, d, add)
        if d.fair and d.extra >= 0.5 then
            if d.gain >= 0.5 then add("IGUI_ALJ_Trade_FairGift", { string.format("%.0f", d.gain) }, "good")
            else add("IGUI_ALJ_Trade_Why_ExtraKind", {}, "info") end
        end
    else
        local pct = math.floor(((tonumber(q.markup) or 1) - 1) * 100 + 0.5)
        local price = pct > 0 and { "IGUI_ALJ_Trade_Why_Price", { levelWord(q.label), tostring(pct) } }
            or { "IGUI_ALJ_Trade_Why_PriceFair", { levelWord(q.label) } }
        local parts, suggest = G.needs()
        if d.fair then
            v.state, v.headline = "accept", { "IGUI_ALJ_Trade_Verdict_Accept" }
            add(price[1], price[2])
            if #parts > 0 then add("IGUI_ALJ_Trade_Why_Needs", { table.concat(parts, ", ") }, "good") end
            if d.extra >= 0.5 then
                if d.gain >= 0.5 then add("IGUI_ALJ_Trade_FairGift", { string.format("%.0f", d.gain) }, "good")
                else add("IGUI_ALJ_Trade_Why_ExtraKind", {}, "info") end
            end
        else
            v.state, v.headline = "refuse", { "IGUI_ALJ_Trade_Verdict_Refuse", { string.format("%.1f", d.ask - d.offer) } }
            add(price[1], price[2])
            if #parts > 0 then add("IGUI_ALJ_Trade_Why_Needs", { table.concat(parts, ", ") }, "good") end
            if suggest then add("IGUI_ALJ_Trade_Why_Suggest", { J.t("IGUI_ALJ_Trade_Kind_" .. suggest), J.t(G.needKeys[suggest]) }, "warn")
            else add("IGUI_ALJ_Trade_Why_TakeLess", {}, "warn") end
        end
    end
    if d.gain > 0 and d.after ~= nil and d.after ~= q.label then add("IGUI_ALJ_Trade_Why_Becomes", { levelWord(d.after) }, "good") end
    return v
end

-- ---------------------------------------------------------------- talking to the server
local function request(command, args)
    local player = getSpecificPlayer and getSpecificPlayer(0)
    if player == nil then return end
    J.Menu.run(player, command, args)
end

-- A cheap fingerprint of what the scan would read: the inventory's item count, then for every item (and for each bag in
-- it, its items) the item's id, summed two ways so a swap of one thing for another shows, and what the scan filters on: worn,
-- favourite, a bag worn or held. A thing worn, favourited or traded one for one changes no count, but it changes this.
function G.inventorySignature(player)
    local _, inventory = J.call(player, "getInventory")
    local _, items = J.call(inventory, "getItems")
    local _, size = J.call(items, "size")
    size = tonumber(size) or 0
    local count, sum, square, flags = size, 0, 0, 0
    local function take(item, top)
        local _, id = J.call(item, "getID")
        id = tonumber(id) or 0
        sum = sum + id
        square = (square + (id % 99991) * (id % 99991)) % 1000000007
        local _, favourite = J.call(item, "isFavorite")
        if favourite == true then flags = flags + id * 3 end
        if top then
            local _, worn = J.call(player, "isEquippedClothing", item)
            if worn == true then flags = flags + id * 5 end
        end
        return id
    end
    for i = 0, size - 1 do
        local item = items:get(i)
        local id = take(item, true)
        if isa(item, "InventoryContainer") then
            local _, equipped = J.call(player, "isEquipped", item)
            if equipped == true then flags = flags + id * 7 end
            local _, bag = J.call(item, "getInventory")
            local _, inner = J.call(bag, "getItems")
            local _, n = J.call(inner, "size")
            n = tonumber(n) or 0
            count = count + n
            for k = 0, n - 1 do take(inner:get(k), false) end
        end
    end
    return string.format("%d:%.0f:%.0f:%.0f", count, sum, square, flags)
end

-- Your things are scanned (G.inventoryItems, G.group: several Java calls an item, bags included) when the window opens,
-- after a trade or gift (G.mineDirty), when the fingerprint above differs (looked at most every G.scanCheckMs), and every
-- G.rescanMs for what changes with no id changing (food rotting, a bottle drunk); every other refresh (a click moving
-- a thing into a basket, a requote's answer) keeps the stacks it has. For G.watchMs after a trade or gift the fingerprint
-- is looked at on every refresh and every G.watchEveryMs on its own (the OnTick below): in MP the server's changes reach
-- the inventory a moment late, and the rescan that follows the late sync shows what was traded.
G.scanCheckMs, G.rescanMs, G.watchMs, G.watchEveryMs = 1000, 30000, 6000, 500

function G.rebuild()
    local player = G.player or (getSpecificPlayer and getSpecificPlayer(0))
    local now = J.nowMs()
    local scan = G.scan
    if scan == nil or G.mineDirty == true or now >= scan.checkMs or now < (G.watchUntilMs or 0) then
        local sig = G.inventorySignature(player)
        if scan == nil or G.mineDirty == true or sig ~= scan.sig or now >= scan.rescanMs then
            G.stacks = G.group(G.inventoryItems(player))
            G.scan = { sig = sig, rescanMs = now + G.rescanMs }
            scan = G.scan
        end
        scan.checkMs = now + G.scanCheckMs
        G.mineDirty = nil
    end
    local q = type(G.quote) == "table" and G.quote or {}
    if G.mode == "equip" then G.theirs = G.groupKit(q.kit) else G.theirs = G.groupTheirs(q.theirs, q.blocked) end
end

-- The quote this window asks for: the trade's, or Equip mode's.
function G.quoteCommand() return G.mode == "equip" and "equipQuote" or "giftQuote" end

-- Was this quote made for the window's mode? (An old trade quote arriving after Equip opened on the same person.)
function G.forMode(quote)
    return type(quote) ~= "table" or (quote.mode == "equip") == (G.mode == "equip")
end

function G.receive(command, data)
    if command == "tradeOpen" or command == "equipOpen" then   -- "Let's trade." / "Gear up for this." in conversation: in A-Life's talk window (J.TradeTalk), else on its own
        local X = J.TradeTalk
        local mode = command == "equipOpen" and "equip" or "trade"
        if type(data) ~= "table" or data.uid == nil or G.open == nil then return end
        if G.window and G.target and G.target.uid == data.uid and G.mode == mode and not (X and X.wantsMove and X.wantsMove(data.uid)) then return end
        local player = getSpecificPlayer and getSpecificPlayer(0)
        if player == nil then return end
        local target = G.named({ uid = data.uid, name = data.name or "?", mode = mode ~= "trade" and mode or nil }, player)
        if X and type(X.open) == "function" then X.open(player, target) else G.open(player, target) end
        return
    end
    if type(data) ~= "table" or G.target == nil or data.uid ~= G.target.uid then return end
    local quote = (command == "giftQuote" or command == "equipQuote") and data or data.quote
    if not G.forMode(quote) then return end
    if type(quote) == "table" then quote.name = J.noticeArg(quote.name) end   -- (the server sends a stranger as J.STRANGER)
    if command == "giftQuote" or command == "equipQuote" then
        G.quote = data
    elseif command == "giftDone" or command == "tradeDone" or command == "equipDone" then
        G.quote = type(data.quote) == "table" and data.quote or G.quote
        G.last = data
        G.last.kind = command
        if (command == "tradeDone" or command == "equipDone") and data.ok then G.wanted = {} end   -- (a trader's goods keep their ids: don't buy twice)
        G.refreshMs = J.nowMs() + 800   -- in MP the server's changes reach our inventory a moment later
        G.mineDirty, G.watchUntilMs = true, J.nowMs() + G.watchMs
    end
    if G.window then pcall(G.refresh) end
end

G.commands = { giftQuote = true, giftDone = true, tradeDone = true, tradeOpen = true, equipOpen = true, equipQuote = true, equipDone = true }
if Events ~= nil and Events.OnServerCommand then
    Events.OnServerCommand.Add(function(module, command, args)
        if module == J.MODULE and G.commands[command] then pcall(G.receive, command, args) end
    end)
end

-- ---------------------------------------------------------------- how it looks (A-Life's look: docs/ui-rework.md "Style")
-- The layout, the rows, the deal box and the header are worked out here from data and the font, so the offline tests
-- can read them (and check the window fits a 1280 x 720 screen at a doubled font); the window below only places the
-- game's widgets where the layout says and draws with these.
G.maxW, G.maxH, G.margin = 1080, 700, 40   -- the window at most, and the screen it leaves around it
G.dealMaxW = 560                           -- the deal box at most
G.dealLines = 3                            -- the deal box's small lines under the verdict
G.portraitMinW, G.portraitMinH = 82, 84

local function textW(text, font) return getTextManager():MeasureStringX(font or UIFont.Small, tostring(text)) end
local function fontH(font) return getTextManager():getFontHeight(font or UIFont.Small) end

-- text cut with "..." to maxW.
function G.clip(text, font, maxW)
    text = tostring(text or "")
    if textW(text, font) <= maxW then return text end
    local n = #text
    while n > 0 and textW(string.sub(text, 1, n) .. "...", font) > maxW do n = n - 1 end
    return string.sub(text, 1, n) .. "..."
end

-- text broken at spaces into lines maxW wide, at most `most` of them (the last cut with "...").
function G.wrap(text, font, maxW, most)
    local lines, line = {}, ""
    for word in string.gmatch(tostring(text or ""), "%S+") do
        local try = line == "" and word or (line .. " " .. word)
        if line ~= "" and textW(try, font) > maxW then
            lines[#lines + 1] = line
            line = word
        else
            line = try
        end
    end
    if line ~= "" then lines[#lines + 1] = line end
    if most ~= nil and #lines > most then
        local keep = {}
        for i = 1, most do keep[i] = lines[i] end
        keep[most] = G.clip(keep[most] .. " " .. lines[most + 1], font, maxW)
        lines = keep
    end
    for i, l in ipairs(lines) do lines[i] = G.clip(l, font, maxW) end
    return lines
end

-- A worth as the window shows it: whole numbers from 10 up, one decimal under it ("2.5", "2").
function G.num(v)
    v = tonumber(v) or 0
    if math.abs(v) >= 10 then return string.format("%.0f", v) end
    local s = string.format("%.1f", v)
    return (string.gsub(s, "%.0$", ""))
end

-- Every height the window uses, from the font heights (the game's font size option scales them).
function G.metrics()
    local s, md = fontH(UIFont.Small), fontH(UIFont.Medium)
    local m = { small = s, medium = md, pad = 16, gap = 12, gapS = 6 }
    m.title = math.max(16, s + 1)          -- (ISCollapsableWindow:titleBarHeight)
    m.btn = math.max(24, s + 8)            -- the move buttons
    m.bigBtn = math.max(30, s + 14)        -- Close and Trade
    m.row = math.max(26, s + 10)           -- a row of the lists
    m.line = s + 4                         -- a small line of text
    return m
end

-- The smallest window with nothing wrong at these metrics (G.problems empty), kept per font and mode. opts: the layout's
-- (G.layoutOpts: Equip mode's footer has a third button).
function G.minSize(m, opts)
    local key = tostring(m.small) .. "/" .. tostring(m.medium) .. "/" .. tostring(m.title) .. "/" .. tostring(textW("Mm"))
        .. "/" .. tostring(opts and opts.mode or "trade") .. "/" .. tostring(opts and opts.closeKey or "")
    G.minCache = type(G.minCache) == "table" and G.minCache or {}
    local c = G.minCache[key]
    if c ~= nil then return c.w, c.h end
    local function ok(w, h) return #G.problems(G.layout(m, w, h, nil, opts)) == 0 end
    local w, h = Geo.minSize(ok, 300, 4000, 200, 4000)
    G.minCache[key] = { w = w, h = h }
    return w, h
end

-- The window for a screen: { w, h } to open at (the design's 1080 x 700 where it fits, else the screen less a margin; never
-- under the minimum) and { minW, minH } (the minimum, or the screen less the margin when even that doesn't fit).
function G.plan(screenW, screenH, m, opts)
    m = m or G.metrics()
    local roomW, roomH = screenW - G.margin, screenH - G.margin
    local minW, minH = G.minSize(m, opts)
    minW, minH = math.min(minW, roomW), math.min(minH, roomH)
    return { w = math.max(minW, math.min(G.maxW, roomW)), h = math.max(minH, math.min(G.maxH, roomH)), minW = minW, minH = minH }
end

-- The four headings' keys by mode: your things, theirs (Equip: their kit), and the baskets under them.
G.headKeys = {
    trade = { yours = "IGUI_ALJ_Trade_HeadYours", theirs = "IGUI_ALJ_Trade_HeadTheirs", give = "IGUI_ALJ_Trade_HeadGive", get = "IGUI_ALJ_Trade_HeadGet" },
    equip = { yours = "IGUI_ALJ_Trade_HeadYours", theirs = "IGUI_ALJ_Equip_HeadKit", give = "IGUI_ALJ_Equip_HeadLend", get = "IGUI_ALJ_Equip_HeadBack" },
}
function G.heads(mode) return G.headKeys[mode or G.mode] or G.headKeys.trade end

-- The layout's options for a mode (G.build, G.plan): Equip mode has Return kit in the footer.
function G.layoutOpts(mode, opts)
    local out = {}
    for k, v in pairs(opts or {}) do out[k] = v end
    out.mode = mode or G.mode
    if out.mode == "equip" then out.extraKey = "IGUI_ALJ_Equip_ReturnAll" end
    return out
end

-- The move buttons of one heading row: { one, all } widths (their texts plus room), and whether they sit beside the
-- heading in a column colW wide (else in a row of their own under the list, half the column each).
local function moveRow(heading, oneKey, allKey, colW, m)
    local one = textW(J.t(oneKey)) + 16
    local all = textW(J.t(allKey)) + 16
    local beside = textW(heading) + m.gap + one + m.gapS + all <= colW
    return { one = one, all = all, beside = beside }
end

-- Everything in a window w x h: { header (and in it portrait, text, deal: header-relative), columns (left, right:
-- heading, list, buttons, basket heading, basket, buttons), footer (hint, close, go), m }. headings: the texts the two
-- heading rows carry at most (the basket's with its total), for whether the buttons fit beside them. opts (the grid
-- inside A-Life's talk window): portrait = false leaves the portrait out (the talk window shows one), closeKey the
-- footer's left button (Back there); mode (the headings' keys, G.heads); extraKey a third footer button left of Close
-- (Equip mode's Return kit).
function G.layout(m, w, h, headings, opts)
    headings, opts = headings or {}, opts or {}
    local pad, gap = m.pad, m.gap
    local innerW = w - 2 * pad
    local lay = { m = m, w = w, h = h, opts = opts }
    local top = m.title + 14
    -- the header: the portrait, the name column, the deal box (verdict, then G.dealLines small lines)
    local dealH = 2 * 10 + m.medium + 4 + G.dealLines * m.line
    local textH = m.medium + 4 + 3 * m.line   -- name, faction, stance, the last trade
    local headerH = math.max(G.portraitMinH, dealH, textH)
    local pw = opts.portrait == false and 0 or math.max(G.portraitMinW, math.floor(headerH * 0.85))
    local textX = pw > 0 and pw + 14 or 0
    local rest = innerW - textX
    local dealW = math.min(G.dealMaxW, math.floor((rest - 20) * 0.62))
    lay.header = { x = pad, y = top, w = innerW, h = headerH }
    lay.portrait = { x = 0, y = 0, w = pw, h = headerH }
    lay.deal = { x = innerW - dealW, y = math.floor((headerH - dealH) / 2), w = dealW, h = dealH }
    lay.text = { x = textX, y = math.floor((headerH - textH) / 2), w = lay.deal.x - 20 - textX, h = textH }
    -- the footer: the hint and today's gifts at the left, Close and Trade at the right
    local footY = h - pad - m.bigBtn
    local goW = math.max(textW(J.t("IGUI_ALJ_Trade_Trade")), textW(J.t("IGUI_ALJ_Gift_Give")), textW(J.t("IGUI_ALJ_Equip_Go"))) + 32
    local closeW = textW(J.t(opts.closeKey or "IGUI_ALJ_Gift_Close")) + 28
    lay.go = { x = w - pad - goW, y = footY, w = goW, h = m.bigBtn }
    lay.close = { x = lay.go.x - 8 - closeW, y = footY, w = closeW, h = m.bigBtn }
    local leftmost = lay.close
    if opts.extraKey then
        local extraW = textW(J.t(opts.extraKey)) + 28
        lay.extra = { x = lay.close.x - 8 - extraW, y = footY, w = extraW, h = m.bigBtn }
        leftmost = lay.extra
    end
    lay.hint = { x = pad, y = footY + math.floor((m.bigBtn - m.small) / 2), w = leftmost.x - 12 - pad }
    -- the two columns: heading (buttons beside it when they fit), the list, the basket's heading, the basket
    local colW = math.floor((innerW - 16) / 2)
    local y0 = top + headerH + gap
    local heads = G.heads(opts.mode or "trade")
    local upper = moveRow(headings.upper or J.t(heads.theirs), "IGUI_ALJ_Gift_AddOne", "IGUI_ALJ_Gift_AddAll", colW, m)
    local lower = moveRow(headings.lower or (J.t(heads.give) .. "  9999"), "IGUI_ALJ_Gift_RemoveOne", "IGUI_ALJ_Gift_RemoveAll", colW, m)
    local headH = m.btn
    local fixed = 2 * headH + 3 * m.gapS
    if not upper.beside then fixed = fixed + m.btn + m.gapS end
    if not lower.beside then fixed = fixed + m.btn + m.gapS end
    local listsH = footY - gap - y0 - fixed
    local basketH = math.max(2 * m.row + 2, math.min(4 * m.row + 2, math.floor(listsH * 0.4)))
    local listH = listsH - basketH
    lay.columns, lay.upper, lay.lower = {}, upper, lower
    for i, side in ipairs({ "mine", "theirs" }) do
        local x = pad + (i - 1) * (colW + 16)
        local c = { side = side, x = x, w = colW }
        local y = y0
        c.head = { x = x, y = y, w = colW, h = headH }
        y = y + headH + m.gapS
        c.list = { x = x, y = y, w = colW, h = listH }
        y = y + listH + m.gapS
        local function buttons(row, by)
            if row.beside then return { { x = x + colW - row.all - m.gapS - row.one, y = by, w = row.one, h = m.btn }, { x = x + colW - row.all, y = by, w = row.all, h = m.btn } } end
            local half = math.floor((colW - m.gapS) / 2)
            return { { x = x, y = by, w = half, h = m.btn }, { x = x + half + m.gapS, y = by, w = colW - half - m.gapS, h = m.btn } }
        end
        if upper.beside then c.add = buttons(upper, c.head.y)
        else
            c.add = buttons(upper, y)
            y = y + m.btn + m.gapS
        end
        c.basketHead = { x = x, y = y, w = colW, h = headH }
        y = y + headH + m.gapS
        c.basket = { x = x, y = y, w = colW, h = basketH }
        y = y + basketH
        if lower.beside then c.remove = buttons(lower, c.basketHead.y)
        else
            y = y + m.gapS
            c.remove = buttons(lower, y)
            y = y + m.btn
        end
        c.bottom = y
        lay.columns[i] = c
    end
    lay.listRows = math.floor(listH / m.row)
    lay.basketRows = math.floor(basketH / m.row)
    return lay
end

-- What's wrong with a layout: empty when everything lies inside the window, nothing is over anything else and every
-- list shows two rows or more.
function G.problems(lay)
    local out = {}
    local m = lay.m
    local function inside(b, name)
        if b.x < 0 or b.y < m.title or b.x + b.w > lay.w + 0.5 or b.y + b.h > lay.h + 0.5 then out[#out + 1] = name .. " outside the window" end
    end
    inside(lay.header, "header")
    inside(lay.go, "Trade")
    inside(lay.close, "Close")
    if lay.extra then inside(lay.extra, "Return kit") end
    if lay.text.w < 120 then out[#out + 1] = "name column too narrow" end
    if lay.deal.w < 220 then out[#out + 1] = "deal box too narrow" end
    if lay.hint.w < 120 then out[#out + 1] = "footer hint too narrow" end
    if lay.listRows < 2 then out[#out + 1] = "the things lists show under 2 rows" end
    if lay.basketRows < 2 then out[#out + 1] = "the baskets show under 2 rows" end
    for _, c in ipairs(lay.columns) do
        inside(c.list, c.side .. " list")
        inside(c.basket, c.side .. " basket")
        if c.bottom > lay.go.y - m.gapS + 0.5 then out[#out + 1] = c.side .. " column runs into the footer" end
        if c.head.y < lay.header.y + lay.header.h then out[#out + 1] = c.side .. " column over the header" end
        for _, b in ipairs(c.add) do inside(b, "add button") if b.w < 40 then out[#out + 1] = "add button too narrow" end end
        for _, b in ipairs(c.remove) do inside(b, "remove button") if b.w < 40 then out[#out + 1] = "remove button too narrow" end end
        local heads = G.heads(lay.opts and lay.opts.mode or "trade")
        if lay.upper.beside and c.add[1].x < c.head.x + textW(J.t(c.side == "mine" and heads.yours or heads.theirs)) then
            out[#out + 1] = "add buttons over the heading"
        end
    end
    if (lay.extra or lay.close).x < lay.hint.x + 120 then out[#out + 1] = "footer crowded" end
    return out
end

-- Would the window fit that screen at the current font? { w, h, problems, listRows, basketRows, lay, minW, minH,
-- minProblems (at the minimum) }. For the offline fit tests and the full test; G.open lays the real window out with the
-- same functions.
function G.fit(screenW, screenH, mode)
    local m = G.metrics()
    local opts = mode and G.layoutOpts(mode) or nil
    local plan = G.plan(screenW, screenH, m, opts)
    local lay = G.layout(m, plan.w, plan.h, nil, opts)
    return { w = plan.w, h = plan.h, problems = G.problems(lay), listRows = lay.listRows, basketRows = lay.basketRows, lay = lay,
        minW = plan.minW, minH = plan.minH, minProblems = G.problems(G.layout(m, plan.minW, plan.minH, nil, opts)) }
end

-- A row of the lists as drawn: { color (the kind's square), name, nameColor, tag, tagColor, value, valueColor }.
-- Your things: their worth to them ("60 each" for a stack), "(needed)" in good when they need it, "(won't take)" and
-- the row dim when a trader won't; theirs: what they ask, or "(not for trade)" and the row dim (G.blockedTip says why).
-- A basket's row: the total for what's in it.
function G.rowModel(row)
    local stack, count = row.stack, row.count or 1
    local out = { color = G.colors[stack.kind] or G.colors.other, name = stack.name .. (count > 1 and ("  x" .. count) or ""),
        nameColor = SC.text, valueColor = SC.muted }
    if G.mode == "equip" then   -- (no prices: what you lent, and what's theirs dimmed)
        if row.side == "theirs" and stack.lent then out.tag, out.tagColor = J.t("IGUI_ALJ_Equip_Tag_Lent"), SC.good
        elseif row.side == "theirs" then out.tag, out.tagColor, out.nameColor = J.t("IGUI_ALJ_Equip_Tag_" .. tostring(stack.part or "carried")), SC.dim, SC.dim end
        return out
    end
    if row.side == "theirs" and stack.blocked then
        out.color, out.tag, out.tagColor, out.nameColor = SC.dim, J.t("IGUI_ALJ_Trade_Blocked_Tag"), SC.dim, SC.dim
        return out
    end
    local each = row.side == "theirs" and stack.each or G.worthToThem(stack)
    if row.side ~= "theirs" and each <= 0 and type(G.quote) == "table" and type(G.quote.trader) == "table" and not J.isEmpty(G.wanted) then
        out.tag, out.tagColor, out.nameColor = J.t("IGUI_ALJ_Trade_WontTake"), SC.dim, SC.dim
        return out
    end
    if row.basket then out.value = G.num(each * count)
    elseif count > 1 then out.value = J.t("IGUI_ALJ_Trade_Each", G.num(each))
    else out.value = G.num(each) end
    if row.side ~= "theirs" and each > stack.each + 1e-9 then out.tag, out.tagColor = J.t("IGUI_ALJ_Trade_Needed"), SC.good end
    return out
end

-- The hover text of a greyed row of theirs: why they won't trade it. nil for anything else.
function G.blockedTip(stack)
    if type(stack) ~= "table" or not stack.blocked then return nil end
    return J.t(G.blockedKeys[stack.blocked] or G.blockedKeys.other)
end

-- The deal box: { state, color (the verdict's), headline, balance ("your side X · they ask Y", trades only), lines =
-- { { text, color } } (the main why, then the rest joined), fill, edge }.
G.boxes = { accept = { SC.nowTile, SC.nowEdge }, gift = { SC.nowTile, SC.nowEdge }, refuse = { SC.attnBg, SC.attnEdge },
    closed = { SC.chipBad, SC.chipBadEdge }, empty = { SC.panel, SC.panelEdge }, asking = { SC.panel, SC.panelEdge } }
function G.dealModel()
    local v = G.verdict()
    local state = type(G.quote) == "table" and v.state or "asking"
    local box = G.boxes[state] or G.boxes.empty
    local out = { state = state, color = G.badges[state] or SC.muted, headline = J.t(v.headline[1], unpack(v.headline[2] or {})),
        lines = {}, fill = box[1], edge = box[2], reasons = v.reasons }
    local d = v.deal
    if d and d.mode == "trade" and not d.refused then out.balance = J.t("IGUI_ALJ_Trade_BalanceShort", G.num(d.offer), G.num(d.ask)) end
    local first = v.reasons[1]
    if first then out.lines[1] = { text = J.t(first[1], unpack(first[2] or {})), color = G.tones[first[3]] or G.tones.info } end
    local rest = {}
    for i = 2, #v.reasons do rest[#rest + 1] = J.t(v.reasons[i][1], unpack(v.reasons[i][2] or {})) end
    if #rest > 0 then out.lines[2] = { text = table.concat(rest, J.t("IGUI_ALJ_Home_Sep")), color = SC.muted } end
    return out
end

-- What the last give or trade did: text and its colour, or nil.
function G.lastLine()
    local last = G.last
    if not last then return nil end
    if (tonumber(last.keptWeapons) or 0) > 0 then return J.t("IGUI_ALJ_Trade_KeptWeapons", tostring(last.keptWeapons)), SC.warn end
    if last.kind == "equipDone" then
        if last.ok ~= true then return J.t("IGUI_ALJ_Gift_Why_" .. tostring(last.why or "unknown")), SC.warn end
        if (tonumber(last.refused) or 0) > 0 then return J.t("IGUI_ALJ_Equip_Kept_" .. tostring(last.why or "full"), tostring(last.refused)), SC.warn end
        if (tonumber(last.gone) or 0) > 0 then return J.t("IGUI_ALJ_Equip_Gone", tostring(last.back or 0), tostring(last.gone)), SC.warn end
        if (tonumber(last.lent) or 0) + (tonumber(last.back) or 0) == 0 then return nil end
        return J.t("IGUI_ALJ_Equip_Done", tostring(last.lent or 0), tostring(last.back or 0)), SC.good
    end
    if last.kind == "tradeDone" and last.ok and (tonumber(last.keptWorthless) or 0) > 0 then return J.t("IGUI_ALJ_Trade_KeptWorthless", tostring(last.keptWorthless)), SC.warn end
    if last.kind == "tradeDone" and last.ok then return J.t("IGUI_ALJ_Trade_Swapped", tostring(last.gave or 0), tostring(last.got or 0)), SC.good end
    if last.kind == "tradeDone" then return J.t("IGUI_ALJ_Trade_Refused_" .. tostring(last.why or "unknown")), SC.warn end
    if (last.given or 0) > 0 then return J.t("IGUI_ALJ_Gift_Done", tostring(last.given), string.format("%.0f", tonumber(last.points) or 0)), SC.good end
    return nil
end

-- Who they are to this player: target.name as they may see it, target.stranger (A-Life 1.4: no name) and target.masked
-- (in mystery mode, no faction either; J.shownName). The server's name stays when this machine has no record of them;
-- a stranger's comes as J.STRANGER, worded here.
function G.named(target, player)
    if type(target.name) == "table" then
        local stranger = target.name.stranger == true
        target.name = stranger and J.strangerText() or "?"
        target.stranger, target.masked = stranger or nil, stranger and J.mysteryMode() or nil
    end
    local record = target.record
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if record == nil and actors and type(actors.read) == "function" then
        local ok, r = pcall(actors.read, target.uid)
        record = ok and type(r) == "table" and r or nil
    end
    if record ~= nil then target.name, target.stranger, target.masked = J.shownName(record, player, target.name) end
    return target
end

-- The header's name column: { name, faction, stance = { text, color }, last = { text, color } }; the footer's line.
function G.headerModel()
    local q = type(G.quote) == "table" and G.quote or nil
    local out = { name = tostring(G.target and G.target.name or (q and q.name) or "?") }
    if q == nil then
        out.stance = { text = J.t("IGUI_ALJ_Gift_Asking"), color = SC.muted }
    elseif G.mode == "equip" then
        out.faction = q.faction and not (G.target and G.target.masked) and tostring(q.faction) or nil
        out.stance = { text = J.t(q.resident and "IGUI_ALJ_Equip_Stance_Resident" or "IGUI_ALJ_Equip_Stance_Follower"), color = SC.good }
    else
        local label = q.own and "allied" or tostring(q.label or "neutral")
        out.faction = q.faction and not (G.target and G.target.masked) and tostring(q.faction) or nil
        out.stance = { text = J.t("IGUI_ALJ_Trade_Stance_" .. label), color = G.stance[label] or SC.muted }
    end
    local text, color = G.lastLine()
    if text then out.last = { text = text, color = color } end
    if q ~= nil and G.mode == "equip" then
        out.footer = { text = J.t(q.escort and q.auto and "IGUI_ALJ_Equip_FooterAuto" or "IGUI_ALJ_Equip_Footer"), color = SC.muted }
    elseif q ~= nil and q.cap ~= nil then
        local left = tonumber(q.left) or 0
        out.footer = { text = J.t("IGUI_ALJ_Trade_Footer", string.format("%.0f", left), tostring(q.cap)), color = left <= 0 and SC.warn or SC.muted }
    else
        out.footer = { text = J.t("IGUI_ALJ_Trade_Hint"), color = SC.muted }
    end
    return out
end

-- The totals by the baskets' headings: what your side is worth to them (a gift: its full worth), what they ask.
function G.totals()
    local d = G.deal()
    if d.mode == "equip" then return d.give, d.take end
    local _, give = G.basketSummary("mine")
    local _, get = G.basketSummary("theirs")
    if d.mode == "gift" then give = d.offer end
    if d.mode == "trade" and not d.refused and (d.ask or 0) > 0 then get = d.ask end
    return give, get
end

local function rect(el, b, c, a) el:drawRect(b.x, b.y, b.w, b.h, a or 1, c[1], c[2], c[3]) end
local function edge(el, b, c, a) el:drawRectBorder(b.x, b.y, b.w, b.h, a or 1, c[1], c[2], c[3]) end
local function write(el, text, x, y, c, font) el:drawText(tostring(text), x, y, c[1], c[2], c[3], 1, font or UIFont.Small) end
local function writeRight(el, text, x, y, c, font) el:drawTextRight(tostring(text), x, y, c[1], c[2], c[3], 1, font or UIFont.Small) end

-- A drawn figure where the portrait would be (their body isn't loaded on this machine).
function G.silhouette(el, box)
    local c = SC.figure
    local u = math.max(2, math.floor(math.min(box.w / 6, box.h / 11.5)))
    local cx = box.x + math.floor(box.w / 2)
    local top = box.y + box.h - u - 11 * u
    el:drawRect(cx - u, top, 2 * u, 2 * u, 1, c[1], c[2], c[3])
    el:drawRect(cx - math.floor(1.5 * u), top + 2 * u + 1, 3 * u, 4 * u, 1, c[1], c[2], c[3])
    el:drawRect(cx - 2 * u, top + 2 * u + 1, math.floor(u / 2) + 1, 4 * u, 1, c[1], c[2], c[3])
    el:drawRect(cx + 2 * u - math.floor(u / 2) - 1, top + 2 * u + 1, math.floor(u / 2) + 1, 4 * u, 1, c[1], c[2], c[3])
    el:drawRect(cx - math.floor(1.5 * u), top + 6 * u + 1, u, 5 * u - 1, 1, c[1], c[2], c[3])
    el:drawRect(cx + math.floor(0.5 * u), top + 6 * u + 1, u, 5 * u - 1, 1, c[1], c[2], c[3])
end

-- The header row (in the header panel's own coordinates): the portrait's frame (the live model is a child over it,
-- else the silhouette), the name column and the deal box.
function G.drawHeader(el, lay)
    local m = lay.m
    local pb = lay.portrait
    if pb.w > 0 then
        if not St.frame(el, pb.x, pb.y, pb.w, pb.h, SC.portrait, SC.panelEdge) then   -- (A-Life 1.5: its well)
            rect(el, pb, SC.portrait, 1)
            edge(el, pb, SC.panelEdge, 1)
        end
        if not G.portraitLive() then G.silhouette(el, pb) end
    end
    local hm = G.headerModel()
    local t = lay.text
    local y = t.y
    write(el, G.clip(hm.name, UIFont.Medium, t.w), t.x, y, SC.name, UIFont.Medium)
    y = y + m.medium + 4
    if hm.faction then write(el, G.clip(hm.faction, UIFont.Small, t.w), t.x, y, SC.muted) end
    y = y + m.line
    write(el, G.clip(hm.stance.text, UIFont.Small, t.w), t.x, y, hm.stance.color)
    y = y + m.line
    if hm.last then write(el, G.clip(hm.last.text, UIFont.Small, t.w), t.x, y, hm.last.color) end
    G.drawDeal(el, lay)
end

-- The deal box: the verdict big in its colour with the balance at its right (under it when there's no room), the
-- main why, then the other reasons on the lines left.
function G.drawDeal(el, lay)
    local m, b = lay.m, lay.deal
    local dm = G.dealModel()
    if not St.frame(el, b.x, b.y, b.w, b.h, dm.fill, dm.edge) then
        rect(el, b, dm.fill, 0.9)
        edge(el, b, dm.edge, 1)
    end
    local x, w = b.x + 14, b.w - 28
    local y = b.y + 10
    local lines = {}
    local headW = textW(dm.headline, UIFont.Medium)
    if dm.balance and headW + 16 + textW(dm.balance) <= w then
        writeRight(el, dm.balance, x + w, y + math.max(0, m.medium - m.small), SC.muted)
        headW = w - textW(dm.balance) - 16
    elseif dm.balance then
        lines[#lines + 1] = { text = dm.balance, color = SC.muted }
        headW = w
    else
        headW = w
    end
    write(el, G.clip(dm.headline, UIFont.Medium, headW), x, y, dm.color, UIFont.Medium)
    if dm.lines[1] then lines[#lines + 1] = { text = G.clip(dm.lines[1].text, UIFont.Small, w), color = dm.lines[1].color } end
    local room = G.dealLines - #lines
    if dm.lines[2] and room > 0 then
        for _, l in ipairs(G.wrap(dm.lines[2].text, UIFont.Small, w, room)) do lines[#lines + 1] = { text = l, color = dm.lines[2].color } end
    end
    y = y + m.medium + 4
    for i = 1, math.min(G.dealLines, #lines) do
        write(el, lines[i].text, x, y, lines[i].color)
        y = y + m.line
    end
    dm.drawn = lines
    G.lastDeal = dm
end

-- A heading in caps, muted, with a total at its right (the baskets) or nothing. A-Life 1.5: its section rule, the total
-- at the box's right end.
function G.drawHeading(el, box, text, total, m)
    local y = box.y + math.floor((box.h - m.small) / 2)
    if C15.on() then
        local tw = total ~= nil and textW(total) + 12 or 0
        C15.section(el, box.x, y, box.w - tw, text)
        if total ~= nil then writeRight(el, total, box.x + box.w, y, SC.text) end
        return
    end
    write(el, text, box.x, y, SC.muted)
    if total ~= nil then write(el, total, box.x + textW(text) + 12, y, SC.text) end
end

-- What the window itself draws around the widgets: the four headings and the footer's line.
function G.drawFrame(el, lay)
    local give, get = G.totals()
    local L, R = lay.columns[1], lay.columns[2]
    local heads = G.heads()
    G.drawHeading(el, L.head, J.t(heads.yours), nil, lay.m)
    G.drawHeading(el, R.head, J.t(heads.theirs), nil, lay.m)
    G.drawHeading(el, L.basketHead, J.t(heads.give), G.num(give), lay.m)
    G.drawHeading(el, R.basketHead, J.t(heads.get), G.num(get), lay.m)
    local f = G.headerModel().footer
    write(el, G.clip(f.text, UIFont.Small, lay.hint.w), lay.hint.x, lay.hint.y, f.color)
    if C15.on() then   -- A-Life 1.5: dividers under the header and over the footer
        local h, x, w = lay.header, L.head.x, R.head.x + R.head.w - L.head.x
        C15.divider(el, x, h.y + h.h + math.floor(lay.m.gapS / 2), w)
        C15.divider(el, x, math.min(lay.close.y, lay.hint.y) - math.floor(lay.m.gapS / 2) - 1, w)
    end
end

-- One list row: the rule above it, the selection (green with the tan edge), the kind's square, the icon, the name,
-- the tag and the value at the right.
function G.drawRow(el, top, row, w, selected, m, tex)
    local h = m.row
    if selected and C15.rowSoft(el, 0, top, w, h, 2) then   -- (A-Life 1.5: its picked row)
    elseif selected then
        el:drawRect(0, top, w, h, 1, SC.selected[1], SC.selected[2], SC.selected[3])
        el:drawRect(0, top, 3, h, 1, SC.accent[1], SC.accent[2], SC.accent[3])
    end
    el:drawRect(0, top, w, 1, 1, SC.rule[1], SC.rule[2], SC.rule[3])
    local rm = G.rowModel(row)
    local c = rm.color
    local mid = top + math.floor(h / 2)
    el:drawRect(10, mid - 4, 8, 8, 1, c[1], c[2], c[3])
    local x = 26
    if tex then
        el:drawTextureScaledAspect(tex, x, top + 3, h - 6, h - 6, 1, 1, 1, 1)
        x = x + h - 2
    end
    local ty = top + math.floor((h - m.small) / 2)
    local right = w - 8
    if rm.value then
        writeRight(el, rm.value, right, ty, rm.valueColor)
        right = right - textW(rm.value) - 10
    end
    if rm.tag then
        writeRight(el, rm.tag, right, ty, rm.tagColor)
        right = right - textW(rm.tag) - 10
    end
    write(el, G.clip(rm.name, UIFont.Small, math.max(20, right - x)), x, ty, rm.nameColor)
    return rm
end

-- ---------------------------------------------------------------- the portrait (ISUI3DModel, as A-Life's talk window)
-- Only while the NPC's body is loaded on this machine (J.shellOf). The model is made once per window, handed the shell,
-- and handed nothing (setCharacter(nil), hidden) when the body goes or the window closes: a zombie body the game
-- reuses must never be drawn as someone else. Each frame checks the body is still theirs.
G.portraitRetryMs = 1000

function G.portraitLive()
    local cur = G.portrait
    return cur ~= nil and cur.shell ~= nil
end

function G.portraitFor(parent, box, uid, shell)
    shell = shell or (uid ~= nil and J.shellOf(uid)) or nil
    if shell == nil or J.shellUid(shell) ~= uid or type(ISUI3DModel) ~= "table" or parent == nil then
        G.releasePortrait()
        return false
    end
    local cur = G.portrait
    if cur ~= nil and cur.shell == shell then return true end
    local model = cur and cur.model or nil
    if model == nil then
        local ok, made = pcall(function()
            local mdl = ISUI3DModel:new(box.x + 1, box.y + 1, box.w - 2, box.h - 2)
            mdl:initialise()
            parent:addChild(mdl)
            mdl:setIsometric(false)
            mdl:setDirection(IsoDirections.S)
            mdl:setDoRandomExtAnimations(false)
            mdl:setState("idle")
            mdl.prerender = function(self) J.call(self.javaObject, "setAnimate", false) end
            return mdl
        end)
        if not ok or made == nil then return false end
        model = made
    end
    if not pcall(function() model:setCharacter(shell) end) then
        G.portrait = { model = model }
        G.releasePortrait()
        return false
    end
    J.call(model, "setVisible", true)
    G.portrait = { model = model, shell = shell, uid = uid }
    return true
end

-- Hand the model nothing and hide it (it stays made, for when they come back near).
function G.releasePortrait()
    local cur = G.portrait
    if cur == nil then return end
    if cur.model ~= nil then
        pcall(function() cur.model:setCharacter(nil) end)
        J.call(cur.model, "setVisible", false)
    end
    G.portrait = cur.model ~= nil and { model = cur.model } or nil
end

-- Forget the model with the window it was a child of.
function G.dropPortrait()
    G.releasePortrait()
    G.portrait = nil
end

-- Each frame: the body shown is still theirs (the game reuses zombie bodies once one is unloaded).
function G.checkPortrait()
    local cur = G.portrait
    if cur == nil or cur.shell == nil then return true end
    local _, square = J.call(cur.shell, "getCurrentSquare")
    local _, dead = J.call(cur.shell, "isDead")
    if J.shellUid(cur.shell) ~= cur.uid or square == nil or dead == true then
        G.releasePortrait()
        return false
    end
    return true
end

-- A row's icon: its own, else its item type's (looked up once, kept in cache); none for a row with no item type (the
-- rounds an escort carries), which must never reach getItem (a nil name throws in Java, even inside pcall).
function G.texOf(stack, cache, lookup)
    if stack.tex ~= nil then return stack.tex end
    local fullType = stack.fullType
    if type(fullType) ~= "string" or fullType == "" then return nil end
    if cache[fullType] == nil then cache[fullType] = lookup(fullType) or false end
    return cache[fullType] or nil
end

-- ---------------------------------------------------------------- the window
if ISCollapsableWindow == nil then return G end   -- no UI (offline tests)
require "ISUI/ISCollapsableWindow"
require "ISUI/ISScrollingListBox"
require "ISUI/ISPanel"
require "ISUI/ISButton"
require "ISUI/ISUI3DModel"

local textures = {}
local function scriptTexture(fullType)
    local okScript, script = pcall(function() return ScriptManager.instance:getItem(fullType) end)
    local _, tex = J.call(okScript and script or nil, "getNormalTexture")
    return tex
end
local function texOf(stack) return G.texOf(stack, textures, scriptTexture) end

local function newList(box, onDouble)
    local list = ISScrollingListBox:new(box.x, box.y, box.w, box.h)
    list:initialise()
    list:instantiate()
    list.itemheight = G.lay.m.row
    list.font = UIFont.Small
    St.panel(list)
    list.drawBorder = true
    list.doDrawItem = function(self, top, item)
        local w = self:getWidth() - (self.vscroll and self.vscroll:getWidth() or 0)
        if item.item then pcall(G.drawRow, self, top, item.item, w, self.selected == item.index, G.lay.m, texOf(item.item.stack)) end
        return top + G.lay.m.row
    end
    list:setOnMouseDoubleClick(G, function(_, row) if row then onDouble(row) end end)
    return list
end

local function selectedRow(list)
    local item = list.items and list.items[list.selected]
    return item and item.item or nil
end

local function fill(list, stacks, basket, side)
    local keep = list.selected
    list:clear()
    for _, stack in ipairs(stacks) do
        local entry = basket[stack.key]
        local left = #stack.ids - (entry and #entry.ids or 0)
        if left > 0 then list:addItem(stack.name, { stack = stack, count = left, side = side }, side == "theirs" and G.blockedTip(stack) or nil) end
    end
    list.selected = math.max(1, math.min(keep or 1, #list.items))
end

local function fillBasket(list, side)
    local keep = list.selected
    list:clear()
    for _, row in ipairs((G.basketSummary(side))) do
        row.side, row.basket = side, true
        list:addItem(row.stack.name, row)
    end
    list.selected = math.max(1, math.min(keep or 1, #list.items))
end

function G.refresh()
    if G.window == nil then return end
    G.rebuild()
    G.prune()
    fill(G.mine, G.stacks, G.basket, "mine")
    fill(G.their, G.theirs, G.wanted, "theirs")
    fillBasket(G.give, "mine")
    fillBasket(G.get, "theirs")
    local q, d = G.quote, G.deal()
    G.goButton:setTitle(J.t(d.mode == "equip" and "IGUI_ALJ_Equip_Go" or d.mode == "trade" and "IGUI_ALJ_Trade_Trade" or "IGUI_ALJ_Gift_Give"))
    G.goButton:setEnable(type(q) == "table" and q.ok == true and d.fair == true)
    local extra = G.ctl and G.ctl.extra or nil
    if extra ~= nil then extra:setEnable(type(q) == "table" and q.ok == true and G.hasLent()) end
end

-- Anything lent to them (Equip mode: Return kit has something to bring back).
function G.hasLent()
    for _, stack in ipairs(G.theirs or {}) do if stack.lent then return true end end
    return false
end

-- ---------------------------------------------------------------- place and size
G.geomId = "trade"   -- its line in the saved places' file

local function player() return type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil end

-- Keep where the window is for the player (not while G.noSave: the full test's sizes; nor inside or beside a talk
-- window, which place it themselves). True when it wrote.
function G.saveGeom(window)
    local g = Geo.geometry(window or G.window)
    if g == nil or G.noSave or G.embedded or G.besideOf ~= nil then return false end
    local sig = Geo.sig(g)
    if sig == G.geomSaved then return false end
    G.geomSaved = sig
    return Geo.save(G.geomId, player(), g)
end

local function place(el, b)
    if el == nil or b == nil then return end
    J.call(el, "setX", b.x)
    J.call(el, "setY", b.y)
    J.call(el, "setWidth", b.w)
    J.call(el, "setHeight", math.max(1, b.h))
    if type(el.vscroll) == "table" then J.call(el.vscroll, "setHeight", math.max(1, b.h)) end
end

-- Lay the window out again for a new size: every control to its box (the header, the four lists, their move buttons,
-- Close and Trade).
function G.relayout(w, h)
    local m = G.lay and G.lay.m or G.metrics()
    local lay = G.layout(m, w, h, nil, G.lay and G.lay.opts or nil)
    G.lay = lay
    local c = G.ctl or {}
    place(c.header, lay.header)
    local L, R = lay.columns[1], lay.columns[2]
    place(G.mine, L.list)
    place(G.their, R.list)
    place(G.give, L.basket)
    place(G.get, R.basket)
    for i, b in ipairs(c.addMine or {}) do place(b, L.add[i]) end
    for i, b in ipairs(c.addTheirs or {}) do place(b, R.add[i]) end
    for i, b in ipairs(c.removeMine or {}) do place(b, L.remove[i]) end
    for i, b in ipairs(c.removeTheirs or {}) do place(b, R.remove[i]) end
    place(c.close, lay.close)
    place(c.extra, lay.extra)
    place(G.goButton, lay.go)
    return lay
end

-- Once a frame: a new size lays the window out again at once (it only moves the controls); a new place or size is saved
-- once the drag is over.
function G.watch(window)
    if window == nil or window ~= G.window then return nil end
    local g = Geo.geometry(window)
    if g == nil then return nil end
    local out
    if G.lay ~= nil and (g.w ~= G.lay.w or g.h ~= G.lay.h) then
        G.relayout(g.w, g.h)
        out = "laid out"
    end
    if not Geo.dragging(window) and G.saveGeom(window) then out = out or "saved" end
    return out
end

-- Resize the window (the full test's and the offline tests' way; a player drags an edge or the corner): never under the
-- minimum. Returns { problems } at the new size.
function G.resize(w, h)
    local win = G.window
    if win == nil then return nil end
    w, h = math.max(win.minimumWidth or 0, math.floor(w)), math.max(win.minimumHeight or 0, math.floor(h))
    J.call(win, "setWidth", w)
    J.call(win, "setHeight", h)
    G.watch(win)
    local lay = G.relayout(w, h)
    return { problems = G.problems(lay), lay = lay }
end

-- A-Life 1.5's text scale changed: the window (not the grid inside a talk window, which that window lays out) takes the
-- new sizes in place, the baskets kept: the title bar and its chips, the metrics, the minimum, then every control.
function G.onTextScale()
    local win = G.window
    if win == nil or G.embedded or G.lay == nil then return false end
    C15.reskin(win)
    local m = G.metrics()
    m.title = win:titleBarHeight()
    local screenW, screenH = getCore():getScreenWidth(), getCore():getScreenHeight()
    local plan = G.plan(screenW, screenH, m, G.lay.opts)
    win.minimumWidth, win.minimumHeight = plan.minW, plan.minH
    local w, h = math.max(win.width or 0, plan.minW), math.max(win.height or 0, plan.minH)
    J.call(win, "setWidth", w)
    J.call(win, "setHeight", h)
    G.lay.m = m
    G.relayout(w, h)
    return true
end
C15.onScale("trade", function() return (J.GiftWindow or G).onTextScale() end)

-- Close the window and let the portrait go; where it was is kept for the player. The grid inside a talk window is taken
-- out of it by its own remover (window.jimmyRemove, J.TradeTalk), which hands the conversation back.
function G.close(window)
    window = window or G.window
    G.dropPortrait()
    local tip = window == G.window and G.their and G.their.tooltipUI or nil   -- (the list's hover text is a window of its own)
    if tip ~= nil then pcall(function() tip:setVisible(false) tip:removeFromUIManager() end) end
    if window and window == G.window then pcall(G.saveGeom, window) end
    local remove = type(window) == "table" and rawget(window, "jimmyRemove") or nil
    if type(remove) == "function" then pcall(remove, window)
    elseif window then pcall(function() window:removeFromUIManager() end) end
    if G.window == window then G.window, G.embedded, G.besideOf = nil, nil, nil end
end

-- A new trade with target: what was open closes, the baskets start empty.
function G.start(player, target)
    if G.window then G.close(G.window) end
    St.refresh()   -- (A-Life 1.4: the theme picked in its menu)
    G.player, G.target, G.quote, G.basket, G.wanted, G.last, G.theirs = player, target, nil, {}, {}, nil, {}
    G.scan, G.mineDirty, G.watchUntilMs = nil, true, nil
    G.mode = type(target) == "table" and target.mode == "equip" and "equip" or "trade"
    G.nextQuoteMs, G.touched = J.nowMs() + G.requoteMs, nil
end

-- The grid's controls in parent (the Trade window, or a panel inside A-Life's talk window), w x h: the header, the four
-- lists and their move buttons, Close (or Back) and Trade, with parent.prerender drawing the headings and the footer
-- over opts.background. opts: title (the room the layout leaves at the top: the window's title bar, 0 in a panel),
-- portrait (false: none in the header), closeKey, onClose(parent) (else Close closes it), background(parent).
function G.build(parent, w, h, opts)
    opts = opts or {}
    local m = G.metrics()
    m.title = opts.title or 0
    local lay = G.layout(m, w, h, nil, G.layoutOpts(G.mode, { portrait = opts.portrait, closeKey = opts.closeKey }))
    G.lay = lay
    G.ctl = { addMine = {}, addTheirs = {}, removeMine = {}, removeTheirs = {} }

    local header = ISPanel:new(lay.header.x, lay.header.y, lay.header.w, lay.header.h)
    header:initialise()
    header.background = false
    header.prerender = function(self)
        G.checkPortrait()
        if G.lay.portrait.w > 0 and not G.portraitLive() and J.nowMs() >= (G.portraitTryMs or 0) and G.target then
            G.portraitTryMs = J.nowMs() + G.portraitRetryMs
            G.portraitFor(self, G.lay.portrait, G.target.uid, G.target.shell)
            G.target.shell = nil   -- (the shell the menu found is for the first try only; later ones look it up)
        end
        pcall(G.drawHeader, self, G.lay)
    end
    parent:addChild(header)
    G.header, G.portrait, G.portraitTryMs = header, nil, 0
    G.ctl.header = header

    local function button(b, text, fn, primary)
        local btn = ISButton:new(b.x, b.y, b.w, b.h, text, G, fn)
        btn:initialise()
        St.button(btn, primary)
        parent:addChild(btn)
        return btn
    end
    local function moveButtons(c, list, side, toBasket)
        local boxes = toBasket and c.add or c.remove
        local into = G.ctl[(toBasket and "add" or "remove") .. (side == "mine" and "Mine" or "Theirs")]
        if toBasket then
            into[1] = button(boxes[1], J.t("IGUI_ALJ_Gift_AddOne"), function() local r = selectedRow(list) if r then G.add(r.stack, false, side) G.refresh() end end)
            into[2] = button(boxes[2], J.t("IGUI_ALJ_Gift_AddAll"), function() local r = selectedRow(list) if r then G.add(r.stack, true, side) G.refresh() end end)
        else
            into[1] = button(boxes[1], J.t("IGUI_ALJ_Gift_RemoveOne"), function() local r = selectedRow(list) if r then G.remove(r.stack.key, false, side) G.refresh() end end)
            into[2] = button(boxes[2], J.t("IGUI_ALJ_Gift_RemoveAll"), function() local r = selectedRow(list) if r then G.remove(r.stack.key, true, side) G.refresh() end end)
        end
    end

    -- the headings (caps, muted; the baskets' totals at their right) and the footer's line, on the parent under its children
    parent.prerender = function(self)
        if opts.background then opts.background(self) end
        pcall(G.drawFrame, self, G.lay)
    end

    local L, R = lay.columns[1], lay.columns[2]
    G.mine = newList(L.list, function(row) G.add(row.stack, false, "mine") G.refresh() end)
    G.their = newList(R.list, function(row) G.add(row.stack, false, "theirs") G.refresh() end)
    parent:addChild(G.mine)
    parent:addChild(G.their)
    moveButtons(L, G.mine, "mine", true)
    moveButtons(R, G.their, "theirs", true)
    G.give = newList(L.basket, function(row) G.remove(row.stack.key, false, "mine") G.refresh() end)
    G.get = newList(R.basket, function(row) G.remove(row.stack.key, false, "theirs") G.refresh() end)
    parent:addChild(G.give)
    parent:addChild(G.get)
    moveButtons(L, G.give, "mine", false)
    moveButtons(R, G.get, "theirs", false)

    G.ctl.close = button(lay.close, J.t(opts.closeKey or "IGUI_ALJ_Gift_Close"), function()
        if opts.onClose then opts.onClose(parent) else G.close(parent) end
    end)
    if lay.extra then   -- Equip mode: everything you lent back to you
        G.ctl.extra = button(lay.extra, J.t(lay.opts.extraKey), function() request("equipReturn", { uid = G.target.uid }) end)
    end
    G.goButton = button(lay.go, J.t("IGUI_ALJ_Gift_Give"), function()
        local d = G.deal()
        local _, _, give = G.basketSummary("mine")
        local _, _, take = G.basketSummary("theirs")
        if d.mode == "equip" then request("equipDo", { uid = G.target.uid, give = give, take = take })
        elseif d.mode == "trade" then request("tradeDo", { uid = G.target.uid, give = give, take = take })
        elseif #give > 0 then request("giftGive", { uid = G.target.uid, ids = give }) end
    end, true)
    return lay
end

-- The Trade window. opts.place(g, plan, screenW, screenH) -> { x, y, w, h } puts it somewhere of its own (beside A-Life's
-- talk window: J.TradeTalk) with opts.besideOf that window; then where it is isn't saved. opts.closeKey / opts.onClose: the
-- footer's left button (Back to talk: J.TradeTalk). No opts: J.TradeTalk's for a window on its own (Back to talk when a
-- conversation with them can be opened), else Close.
function G.open(player, target, opts)
    local X = J.TradeTalk
    if opts == nil and X ~= nil and type(X.standaloneOpts) == "function" then
        local ok, got = pcall(X.standaloneOpts, player, target)
        opts = ok and got or nil
    end
    opts = opts or {}
    G.start(player, target)
    local screenW, screenH = getCore():getScreenWidth(), getCore():getScreenHeight()
    local plan = G.plan(screenW, screenH, nil, G.layoutOpts(G.mode, { closeKey = opts.closeKey }))
    local g = Geo.restore(Geo.read(G.geomId, player), plan.minW, plan.minH, screenW, screenH)
        or { w = plan.w, h = plan.h, x = math.floor(math.max(0, (screenW - plan.w) / 2)), y = math.floor(math.max(0, (screenH - plan.h) / 2)) }
    if type(opts.place) == "function" then g = opts.place(g, plan, screenW, screenH) or g end
    G.geomSaved = Geo.sig(g)
    local w, h = g.w, g.h
    local window = ISCollapsableWindow:new(g.x, g.y, w, h)
    window:initialise()
    window:setResizable(true)
    window.minimumWidth, window.minimumHeight = plan.minW, plan.minH
    window:setTitle(J.t(G.mode == "equip" and "IGUI_ALJ_Equip_Title" or "IGUI_ALJ_Trade_Title", string.upper(tostring(target.name))))
    St.window(window)
    window.close = function(self) G.close(self) end   -- (the X only hid it)
    G.build(window, w, h, { title = window:titleBarHeight(), closeKey = opts.closeKey, onClose = opts.onClose, background = function(self)
        C15.windowPre(self)   -- (the game's frame, or A-Life 1.5's plate and title)
        pcall(G.watch, self)
    end })
    window:addToUIManager()
    G.window, G.besideOf = window, opts.besideOf
    G.refresh()
    request(G.quoteCommand(), { uid = target.uid, ask = true })
    return window
end

-- The grid inside host (a panel J.TradeTalk put over A-Life's Cinematic talk window), w x h: no title, no portrait,
-- Back instead of Close. host.jimmyRemove takes it out again.
function G.openIn(host, w, h, player, target, opts)
    G.start(player, target)
    G.build(host, w, h, opts)
    G.window, G.embedded = host, true
    G.refresh()
    request(G.quoteCommand(), { uid = target.uid, ask = true })
    return host
end

-- The timed ask again. It counts as talk (ask: the server keeps the conversation going) only when the player moved
-- something in or out of a basket since the last one: a grid left open is no talk, and A-Life's idle end still comes.
function G.requote()
    local ask = G.touched == true or nil
    G.touched = nil
    request(G.quoteCommand(), { uid = G.target.uid, ask = ask })
end

-- Late inventory updates (MP) and things moved about while it's open.
if Events ~= nil and Events.OnTick then
    Events.OnTick.Add(function()
        if G.window == nil then return end
        local now = J.nowMs()
        if G.target ~= nil and now >= G.nextQuoteMs then   -- ask again: stock others bought, walking off, and they keep still
            G.nextQuoteMs = now + G.requoteMs
            if G.window:isVisible() then G.requote() end
        end
        if now < (G.watchUntilMs or 0) and now >= (G.watchNextMs or 0) then   -- (after a trade: has the late sync landed?)
            G.watchNextMs = now + G.watchEveryMs
            local scan = G.scan
            local player = G.player or (getSpecificPlayer and getSpecificPlayer(0))
            local okSig, sig = pcall(G.inventorySignature, player)
            if scan ~= nil and okSig and sig ~= scan.sig then G.mineDirty = true pcall(G.refresh) end
        end
        if G.refreshMs == 0 or now < G.refreshMs then return end
        G.refreshMs = 0
        G.mineDirty = true
        pcall(G.refresh)
    end)
end

-- ---------------------------------------------------------------- the menu
-- (player, while Viewpoint builds its menu: nobody near the click falls back to the people around them, Menu.shellsNear)
local function npcsNear(square, player)
    local found = {}
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if actors == nil then return found end
    for _, near in ipairs(J.Menu.shellsNear(square, G.radius, player)) do
        local record = actors.read(near.uid)
        if record and record.lifecycle == "active" then
            found[#found + 1] = { uid = near.uid, name = J.nameOf(record, J.t("IGUI_ALJ_Common_Someone")), record = record, shell = near.shell }
        end
    end
    return found
end

-- A visiting trader, as far as this machine's copy of the record says (only the menu wording: the server decides).
function G.isTrader(record)
    return J.HandGiftsChoice.visitingTrader(record) ~= nil
end

-- Right-click someone: Trade with <name>... (not hostile), and Equip <name>... for your own people and followers
-- (EquipKit.eligible on this machine's copy; the server checks again).
function G.fill(playerNum, context, worldObjects)
    local trade, equip = J.enabled("hand_gifts"), J.enabled("equip")
    if not trade and not equip then return end
    local player = getSpecificPlayer(playerNum)
    local object = type(worldObjects) == "table" and worldObjects[1] or nil
    local _, square = J.call(object, "getSquare")
    if player == nil or square == nil then return end
    local relations = ProjectALife and ProjectALife.Relations
    local EK = J.EquipKit
    for _, npc in ipairs(npcsNear(square, player)) do
        local ok, stance = true, nil
        if relations and type(relations.playerStance) == "function" then ok, stance = pcall(relations.playerStance, npc.record, player) end
        if trade and not (ok and stance == "hostile") then
            local key = G.isTrader(npc.record) and "ContextMenu_ALJ_Trade_OpenTrader" or "ContextMenu_ALJ_Trade_Open"
            G.named(npc, player)
            J.Menu.tie(J.Menu.addPersonOption(context, J.t(key, npc.name), player, function(p) G.open(p, npc) end), npc.shell)
        end
        -- a refugee party waiting at a base you run: take them in or send them away (the server answers, RefugeeJoin.lua)
        if not (ok and stance == "hostile") and J.enabled("refugee_join") and J.RefugeeStay.askingHere(npc.record, player) then
            J.Menu.tie(J.Menu.addPersonOption(context, J.t("ContextMenu_ALJ_Refugees_TakeIn"), player,
                function() request("refugeeAnswer", { uid = npc.uid, yes = true }) end), npc.shell)
            J.Menu.tie(J.Menu.addPersonOption(context, J.t("ContextMenu_ALJ_Refugees_SendAway"), player,
                function() request("refugeeAnswer", { uid = npc.uid, yes = false }) end), npc.shell)
        end
        if equip and EK ~= nil and EK.eligible(npc.record, player) then
            local target = G.named({ uid = npc.uid, name = npc.name, record = npc.record, shell = npc.shell, mode = "equip" }, player)
            J.Menu.tie(J.Menu.addPersonOption(context, J.t("ContextMenu_ALJ_Equip_Open", target.name), player, function(p) G.open(p, target) end), npc.shell)
        end
    end
end

if Events ~= nil and Events.OnFillWorldObjectContextMenu then
    Events.OnFillWorldObjectContextMenu.Add(function(playerNum, context, worldObjects, test)
        if test then return end
        pcall(G.fill, playerNum, context, worldObjects)
    end)
end

return G
