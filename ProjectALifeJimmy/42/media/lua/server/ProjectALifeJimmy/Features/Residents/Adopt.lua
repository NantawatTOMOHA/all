-- Residents join your faction for real: one A-Life faction per base owner (the vanilla
-- faction, or the player), made with A-Life's own custom-faction store (the Faction &
-- NPC Creator's): civilian bloc, peaceable, never spawns, neutral to outsiders (your
-- own people are spared by Residents.lua). Each resident gets a copy of their own
-- profile under it, frozen to the look and gear A-Life gives them (A.freeze), so they
-- look the same and you can restyle them in the Creator; their factionId and profileId
-- change together (A-Life resets an actor whose profile belongs to another faction on
-- load). When they leave they get their old ones back. Copies made before 0.4.1 lost
-- their outfits (the Creator's default one instead): A.rebuild remakes the untouched ones.
-- MP: A-Life's creator authority (per save). Single player: A-Life keeps custom
-- factions in Zomboid/Lua/alife_custom_factions.ini, shared by all SP worlds.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/Residents/Residents"
require "ProjectALifeJimmy/Services/Armory"
require "ProjectALifeJimmy/Features/Residents/ResidentLists"
local J = ProjectALifeJimmy
local R = J.Residents
local Armory = J.ArmoryService
local ResidentLists = J.ResidentLists

local A = { perTick = 4, retryHours = 6, rebuildEveryMinutes = 5, metrics = { factions = 0, profiles = 0, frozen = 0, adopted = 0, restored = 0, rebuilt = 0, refused = 0,
    unweighted = 0 } }
R.adoption = A
A.checked = A.checked or {}   -- uid -> true: seen by this session's rebuild pass
A.unmarked = A.unmarked or {}   -- uid -> copy id: rebuilt, but the record was busy when we went to note it
A.made = A.made or {}   -- uid -> { id = copy id, from = profile id, frozen }: written for an adoption that hasn't gone through
                         -- yet (a busy record's retry doesn't write it again); one per resident, so never stale
A.rebuildSchedule = A.rebuildSchedule or { last = {}, cursor = 0 }
A.rebuildSchedule.last = A.rebuildSchedule.last or {}

local function copy(value, depth)
    if type(value) ~= "table" or (depth or 0) > 8 then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = copy(v, (depth or 0) + 1) end
    return out
end

local slug = J.slug

local function catalog() return ProjectALife and ProjectALife.Catalog end
local function authoritative() return type(isServer) == "function" and isServer() end

local function reload()
    local c = catalog()
    if c and type(c.reset) == "function" and type(c.load) == "function" then
        pcall(c.reset)
        pcall(c.load)
    end
end

-- The A-Life faction id and display name for a base's owner.
function A.factionOf(base)
    if base.ownerKind == "faction" then return "jimmy_pf_" .. slug(base.owner), tostring(base.owner) end
    local owner = tostring(base.owner)
    if string.sub(owner, 1, 3) == "sp:" then return "jimmy_pp_" .. slug(owner), J.t("IGUI_ALJ_Residents_YourPeople") end   -- single player's key
    return "jimmy_pp_" .. slug(owner), J.t("IGUI_ALJ_Residents_TheirPeople", owner)
end

local function saveFaction(record)
    local store = ProjectALife.CustomFactions
    if store == nil then return false end
    if authoritative() then
        local authority = ProjectALife.CustomFactionAuthority
        if authority == nil or type(authority.upsert) ~= "function" then return false end
        local ok, done = pcall(authority.upsert, record.id, store.serializeFactions({ record }))
        return ok and done ~= false
    end
    local ok, done = pcall(store.save, record)
    if ok and done then reload() end
    return ok and done == true
end

local function saveProfile(profile)
    local store = ProjectALife.CustomProfiles
    if store == nil then return false end
    if authoritative() then
        local authority = ProjectALife.CustomProfileAuthority
        if authority == nil or type(authority.upsert) ~= "function" then return false end
        local ok, done = pcall(authority.upsert, profile.id, store.serializeProfiles({ profile }))
        return ok and done ~= false
    end
    local ok, done = pcall(store.save, profile)
    if ok and done then reload() end
    return ok and done == true
end

-- Several profiles in one save: MP, one replace of the creator store (each upsert reloads the catalog and re-sends the
-- whole store to every player); single player, one save and one reload.
local function saveProfiles(list)
    local store = ProjectALife.CustomProfiles
    if store == nil or #list == 0 then return #list == 0 end
    if authoritative() then
        local authority = ProjectALife.CustomProfileAuthority
        if authority == nil or type(authority.replace) ~= "function" or type(authority.current) ~= "function"
                or type(authority.textOf) ~= "function" or type(store.validate) ~= "function" then return false end
        local okState, state = pcall(authority.current)
        if not okState or state == nil then return false end
        local okParse, profiles = pcall(store.validate, authority.textOf(state), nil, true)
        if not okParse or type(profiles) ~= "table" then return false end
        local byId = {}
        for _, profile in ipairs(list) do byId[profile.id] = profile end
        for i, profile in ipairs(profiles) do
            if byId[profile.id] then profiles[i], byId[profile.id] = byId[profile.id], false end
        end
        for _, profile in ipairs(list) do if byId[profile.id] then profiles[#profiles + 1] = profile end end
        local ok, done = pcall(authority.replace, store.serializeProfiles(profiles))
        return ok and done ~= false
    end
    if type(store.saveMany) ~= "function" then return false end
    local ok, done = pcall(store.saveMany, list)
    if ok and done then reload() end
    return ok and done == true
end

-- Make sure the owner's faction exists. Returns its id or nil.
function A.ensureFaction(base)
    local id, name = A.factionOf(base)
    local c = catalog()
    local existing = c and type(c.faction) == "function" and c.faction(id) or nil
    if existing ~= nil then
        local general = type(existing.general) == "table" and existing.general or {}
        if general.name ~= name then   -- renamed (e.g. an old "sp:0's people")
            local record = copy(existing)
            record.general = copy(general)
            record.general.name = name
            saveFaction(record)
        end
        return id
    end
    local store = ProjectALife.CustomFactions
    if store == nil or type(store.blank) ~= "function" then return nil end
    local record = store.blank(id)
    record.general = type(record.general) == "table" and record.general or {}
    record.general.name = name
    record.general.category = "civilian"
    record.general.description = J.t("IGUI_ALJ_Residents_FactionDescription")
    record.spawn = type(record.spawn) == "table" and record.spawn or {}
    record.spawn.enabled, record.spawn.natural, record.spawn.peaceable, record.spawn.odds = false, false, true, 0
    record.relations = { player = "neutral", unknown = "neutral", bloc = "civilian" }
    if not saveFaction(record) then return nil end
    A.metrics.factions = A.metrics.factions + 1
    J.log(string.format("residents: made A-Life faction %s ('%s')", id, name))
    return id
end

local SETS = { "A", "B", "C", "D", "E", "F" }

-- A-Life's plan for a record without its seasonal dress: the look to freeze. A-Life 1.3.14 dresses every plan for the
-- season as it makes it (ProfileHydrator.seasonalDress, on by default: a coat, hat, gloves and scarf added in winter and a
-- jacket in autumn; padded coats, woolly hats, scarves, jumpers and jackets over a shirt taken off in summer, woolly hats
-- and scarves in spring), and a copy frozen from that kept a summer's missing coat for good. The season is still theirs:
-- A-Life dresses the copy the same way at every spawn (by their seed and the month their record was made,
-- memory.loadoutMonth), so they look as they did. Residents' wrap of seasonalDress hands the clothes back undressed while
-- neutralDress is set (Server.lua). nil when A-Life can't plan them.
function A.neutralPlan(record, profileId)
    A.neutralDress = true
    local ok, plan = pcall(Armory.plan, record, profileId)
    A.neutralDress = false
    return ok and plan or nil
end

-- A copy that keeps the look and gear they have: A-Life's plan for them (made with the profile they have now, before
-- the id changes), in the Creator's form: one outfit with one item per slot (and its tint), their hair, weapons,
-- ammo, voice and drop odds. A-Life seeds its outfit and item picks with the profile id, so a copy with choices left
-- in would re-roll them under its new id; with none left it can't. Colours and patterns of untinted clothes are seeded
-- by who they are and the item, not the profile, so they stay too. source: the profile the plan was made with. plan:
-- A.neutralPlan's (a season's extra clothes, marked seasonal, are left out anyway: A-Life adds them again, and their
-- slots aren't the Creator's, so its save drops them).
-- A copy never holds up its own players: a source whose faction robs (A-Life 1.4.2's The Tithe authors habits.robbery on)
-- has robbery switched off in the copy, which A-Life's spawn copies into their memory (DebugService authoredModules).
function A.tame(profile)
    if type(profile) ~= "table" then return profile end
    profile.moduleOverrides = type(profile.moduleOverrides) == "table" and profile.moduleOverrides or {}
    if profile.moduleOverrides.robbery ~= nil and profile.moduleOverrides.robbery ~= "inherit" then profile.moduleOverrides.robbery = "off" end
    return profile
end

function A.freeze(source, plan, newId, factionId)
    local p = A.tame(copy(source))
    for _, set in ipairs(SETS) do p["outfit" .. set], p["tint" .. set] = nil, nil end   -- a shipped profile's raw sets
    p.id, p.shippedProgression = newId, nil   -- (A-Life's day-based loadout: already in the plan)
    p.general = type(p.general) == "table" and p.general or {}
    local g = p.general
    g.faction, g.deleted, g.odds, g.spawnWeight = factionId, nil, nil, 0   -- (the profile's odds field is spawnWeight)
    g.hairColor, g.beardColor = plan.hairColor or "", plan.beardColor or ""   -- (unset, the Creator fills in brown)
    if g.combatReady == nil then g.combatReady = plan.combatReadyMode end   -- (unset, the Creator pins "default")
    for _, key in ipairs({ "strength", "endurance", "awareness", "aiming" }) do g[key] = tonumber(plan[key]) or g[key] end
    local outfit, tints = {}, {}
    for _, e in ipairs(type(plan.clothing) == "table" and plan.clothing or {}) do
        if type(e) == "table" and type(e.slot) == "string" and type(e.itemType) == "string" and e.seasonal == nil then
            outfit[e.slot] = e.itemType
            if type(e.tint) == "string" and e.tint ~= "" then tints[e.slot] = e.tint end
        end
    end
    p.outfits = { A = outfit }
    p.outfitSets = p.outfits
    p.outfitTints = { A = tints }
    p.outfitEnabled = { A = true, B = false, C = false, D = false, E = false, F = false }
    p.outfitSeason = {}
    p.clothing = copy(outfit)
    local w = type(plan.weapons) == "table" and plan.weapons or {}
    local function weapon(t) return Armory.real(t) and t or "none" end
    -- (A gunless copy says "none": A-Life 1.3.14 reads "no guns" from that, and the Creator store has no field to say
    -- otherwise. A resident may use guns anyway: Residents' plan wrap in Residents.lua.)
    p.weapons = { primary = weapon(w.primary), secondary = weapon(w.secondary), melee = weapon(w.melee) }
    p.weaponAttachments = copy(type(plan.weaponAttachments) == "table" and plan.weaponAttachments or {})
    local ammo = type(plan.ammo) == "table" and plan.ammo or {}
    local primary, secondary = math.max(0, math.floor(tonumber(ammo.primary) or 0)), math.max(0, math.floor(tonumber(ammo.secondary) or 0))
    local mode = type(plan.ammoMode) == "table" and plan.ammoMode.primary == "magazines" and "magazines" or "rounds"
    g.ammoMode = mode
    p.ammo = { primary = primary, secondary = secondary }
    if mode == "magazines" then g.primaryMagazines, g.secondaryMagazines = primary, secondary
    else g.primaryMagazines, g.secondaryMagazines = 0, 0 end
    g.voiceProfile = type(plan.voiceProfile) == "string" and plan.voiceProfile or g.voiceProfile   -- (a blank one is re-picked by faction)
    local d = type(plan.drop) == "table" and plan.drop or {}
    g.dropAmmo, g.magazineDropMax, g.magazineDropChance = d.ammo == true, tonumber(d.magazineMax) or 0, tonumber(d.magazineChance) or 0
    g.dropArmorChance = tonumber(d.armorChance) or 0
    -- Unset, the Creator writes its own defaults where A-Life reads nothing: no drop, 55 percent, condition 0.
    if g.dropWeapon == nil then g.dropWeapon = false end
    if g.dropWeaponChance == nil then g.dropWeaponChance = 55 end
    if g.armorCondition == nil then g.armorCondition = 0 end
    -- Weapon condition: A-Life wears the profile's rating by seed (DropPolicy.wornRating, at most 1 less), and shipped
    -- progression may have lowered it: the rating that wears to what they have.
    local policy = ProjectALife.DropPolicy
    local want = tonumber(d.weaponCondition)
    if want ~= nil and policy and type(policy.wornRating) == "function" then
        local seed = tostring(plan.appearanceSeed) .. ":weapon"
        for _, rating in ipairs({ want, want + 1 }) do
            local ok, worn = pcall(policy.wornRating, rating, seed)
            if ok and worn == want then g.dropWeaponCondition = rating break end
        end
    end
    return p
end

-- Is this a copy made before 0.4.1 and never restyled: the Creator's default outfit (what a copy of a shipped profile
-- turned into: Shirt_Workman, Trousers_Denim, Shoes_Random), no tints, and the original's looks (name, body, hair)?
-- How a Creator save shows: it writes hair and beard colours back in its own three-decimal form ("0.480,0.310,0.150"),
-- which no shipped profile uses, so a copy saved in the Creator no longer matches its original's hair. Weapons, voice,
-- stats and drops aren't compared.
local WORKMAN = { Top = "Base.Shirt_Workman", Pants = "Base.Trousers_Denim", Shoes = "Base.Shoes_Random" }
local LOOK = { name = "", female = false, skin = 0, hairStyle = "", hairColor = "0.18,0.12,0.08", beardStyle = "", beardColor = "0.18,0.12,0.08" }

-- Just the outfit part: the Creator's workman outfit A, nothing in any other set, no tints.
function A.workmanOutfit(profile)
    if type(profile) ~= "table" then return false end
    local sets = type(profile.outfits) == "table" and profile.outfits or profile.outfitSets
    if type(sets) ~= "table" or type(sets.A) ~= "table" then return false end
    for id, outfit in pairs(sets) do
        if type(outfit) == "table" then
            for slot, item in pairs(outfit) do
                if item ~= (id == "A" and WORKMAN[slot] or "none") then return false end
            end
        end
    end
    for slot, item in pairs(WORKMAN) do if sets.A[slot] ~= item then return false end end
    for _, tints in pairs(type(profile.outfitTints) == "table" and profile.outfitTints or {}) do
        if type(tints) == "table" then for _, t in pairs(tints) do if t ~= "" then return false end end end
    end
    return true
end

function A.untouched(profile, original)
    if not A.workmanOutfit(profile) then return false end
    local mine = type(profile.general) == "table" and profile.general or {}
    local theirs = type(original) == "table" and type(original.general) == "table" and original.general or {}
    for key, default in pairs(LOOK) do
        local a, b = mine[key], theirs[key]
        if a == nil then a = default end
        if b == nil then b = default end
        if tostring(a) ~= tostring(b) then return false end
    end
    return true
end

-- One of our profile copies (<jimmy_pf_ or jimmy_pp_ faction>_<uid>)?
local function isCopy(id) return R.isProfileCopy(id) end
A.isCopy = isCopy

-- The profile to make a resident's copy from: their original (jimmyResident.originalProfile), except one of our copies
-- (they moved to a base with another owner) that's frozen or restyled in the Creator: that carries over. An old copy
-- still untouched in the Creator's default outfit gives way to the original even when it's marked frozen (a Creator
-- "Sync server" can put back a stale store; for an original that really wears that outfit it's the same copy); so does
-- a profile that isn't ours at all (A-Life gives someone whose copy was missing a stranger's profile).
function A.sourceOf(record)
    local current = record.profileId
    local resident = R.residentOf(record)
    local original = resident and resident.originalProfile or nil
    if original == nil or original == current then return current end
    local c = catalog()
    local theirs = c and type(c.npc) == "function" and c.npc(original) or nil
    if type(theirs) ~= "table" then return current end
    if not isCopy(current) then return original end
    local mine = c.npc(current)
    if type(mine) ~= "table" or A.untouched(mine, theirs) then return original end
    return current
end

-- A copy of profileId under factionId, frozen to what A-Life gives the resident (record) with it (A.freeze); a plain
-- copy when A-Life can't plan them. A copy they already have under that faction (they lived at a base of this owner
-- before, or were freed and came back) is this owner's, who may have restyled it in the Creator: it's kept, unless
-- profileId is another owner's copy (a move: that look comes with them) or it's an old workman copy from before 0.4.1
-- still untouched (made again). Kept too when profileId can't be read. Returns its id (nil if it couldn't be saved)
-- and whether it was frozen just now.
function A.ensureProfile(profileId, factionId, record)
    local uid = type(record) == "table" and record.uid or record
    local c = catalog()
    local newId = factionId .. "_" .. slug(uid)
    local existing = c and type(c.npc) == "function" and c.npc(newId) or nil
    if existing ~= nil and profileId == newId then return newId, false end
    local made = A.made[uid]
    if existing ~= nil and made ~= nil and made.id == newId and made.from == profileId then return newId, made.frozen end
    local original = c and type(c.npc) == "function" and c.npc(profileId) or nil
    if type(original) ~= "table" then
        if existing ~= nil then return newId, false end
        return nil
    end
    if existing ~= nil and not isCopy(profileId) and not A.untouched(existing, original) then return newId, false end
    local plan = type(record) == "table" and A.neutralPlan(record, profileId) or nil
    local profile
    if plan ~= nil then
        profile = A.freeze(original, plan, newId, factionId)
    else
        profile = A.tame(copy(original))
        profile.id = newId
        profile.general = type(profile.general) == "table" and profile.general or {}
        profile.general.faction, profile.general.spawnWeight = factionId, 0
        profile.general.odds, profile.general.deleted = nil, nil
    end
    if not saveProfile(profile) then return nil end
    A.made[uid] = { id = newId, from = profileId, frozen = plan ~= nil }
    A.metrics.profiles = A.metrics.profiles + 1
    if plan ~= nil then A.metrics.frozen = A.metrics.frozen + 1 end
    return newId, plan ~= nil
end

local function markFrozen(uid, copyId)
    local actors = ProjectALife and ProjectALife.ActorRegistry
    local record = actors and actors.read(uid)
    if record == nil or record.profileId ~= copyId then A.unmarked[uid] = nil return true end
    local done = actors.update(uid, record.revision, function(r)
        if type(r.memory) == "table" and type(r.memory.jimmyResident) == "table" then r.memory.jimmyResident.frozenCopy = copyId end
    end) ~= nil
    A.unmarked[uid] = (not done) and copyId or nil
    return done
end

-- The same outfit A and tints (a frozen copy of an original that really wears the workman outfit reads as untouched).
local function sameOutfit(a, b)
    local function setOf(p, field) local t = type(p[field]) == "table" and p[field] or {} return type(t.A) == "table" and t.A or {} end
    local sa, sb = setOf(a, "outfits"), setOf(b, "outfits")
    for k, v in pairs(sa) do if sb[k] ~= v and not (v == "none" and sb[k] == nil) then return false end end
    for k, v in pairs(sb) do if sa[k] ~= v and not (v == "none" and sa[k] == nil) then return false end end
    local ta, tb = setOf(a, "outfitTints"), setOf(b, "outfitTints")
    for k, v in pairs(ta) do if (tb[k] or "") ~= v then return false end end
    for k, v in pairs(tb) do if (ta[k] or "") ~= v then return false end end
    return true
end

-- A copy frozen from A-Life 1.3.14's dressed plan (0.4.2: a summer's coat or jumper left out for good) and never restyled:
-- its outfit is still what that plan froze to (the season's extra clothes never made it through the Creator's save). Its
-- outfit is put back from the plan without the season; the rest of the copy (any Creator edits) stays. The copy to save,
-- or nil when there's nothing to put back. original: their own profile id; theirs, mine: it and the copy (catalog).
function A.undress(record, original, theirs, mine)
    local dressed, neutral = Armory.plan(record, original), A.neutralPlan(record, original)
    if dressed == nil or neutral == nil then return nil end
    local general = type(mine.general) == "table" and mine.general or {}
    local faction = general.faction or record.factionId
    local was = A.freeze(theirs, dressed, record.profileId, faction)
    local want = A.freeze(theirs, neutral, record.profileId, faction)
    if sameOutfit(was, want) or not sameOutfit(was, mine) then return nil end
    local fixed = copy(mine)
    fixed.outfits, fixed.outfitTints, fixed.outfitEnabled, fixed.clothing = want.outfits, want.outfitTints, want.outfitEnabled, want.clothing
    fixed.outfitSets = fixed.outfits
    return fixed
end

-- Copies made before 0.4.1 lost the outfits of A-Life's own profiles (the Creator's default outfit from their next
-- spawn on). Copies frozen by 0.4.2 lost what A-Life's season took off (A.undress: put back in the same pass). Remake the
-- ones still untouched from each resident's original profile, frozen, in one save; copies restyled in the Creator stay
-- as they are. A copy marked frozen is looked at too (a Creator "Sync server" can put a
-- stale store back), unless the frozen copy would wear the same (an original that really wears the workman outfit).
-- Each resident is looked at once a session (a mission's people keep their uid: not again on coming home). A refused
-- save is tried again after retryHours of game time, not every minute. hours: the game clock (J.worldHours); lists:
-- residents by base id (A.tick's, read once). Returns how many were remade.
function A.rebuild(hours, lists, onlyBase)
    hours = tonumber(hours) or J.worldHours()
    if A.retryAt ~= nil and hours < A.retryAt then return 0 end
    local c = catalog()
    if c == nil or type(c.npc) ~= "function" then return 0 end
    local list, who = {}, {}
    local bases = onlyBase ~= nil and { onlyBase } or J.BaseAreas.data().bases
    for _, base in pairs(bases) do
        if base.siteId ~= nil then
            for _, record in ipairs(lists and lists[base.id] or R.residents(base.id)) do
                local mine = not A.checked[record.uid] and c.npc(record.profileId) or nil
                if mine ~= nil then   -- (a copy the catalog doesn't have yet: next minute)
                    A.checked[record.uid] = true
                    local resident = R.residentOf(record)
                    local original = resident and resident.originalProfile or nil
                    if original ~= nil and original ~= record.profileId then
                        local theirs = c.npc(original)
                        local untouched = type(theirs) == "table" and A.untouched(mine, theirs)
                        local plan = untouched and A.neutralPlan(record, original) or nil
                        if plan then
                            local general = type(mine.general) == "table" and mine.general or {}
                            local frozen = A.freeze(theirs, plan, record.profileId, general.faction or record.factionId)
                            if not (resident.frozenCopy == record.profileId and sameOutfit(frozen, mine)) then
                                list[#list + 1] = frozen
                                who[#who + 1] = record
                            end
                        elseif not untouched and type(theirs) == "table" and resident.frozenCopy == record.profileId then
                            local fixed = A.undress(record, original, theirs, mine)
                            if fixed then
                                list[#list + 1] = fixed
                                who[#who + 1] = record
                            end
                        end
                    end
                end
            end
        end
    end
    if #list == 0 then return 0 end
    if not saveProfiles(list) then
        for _, record in ipairs(who) do A.checked[record.uid] = nil end   -- (again after retryHours)
        A.retryAt = hours + A.retryHours
        A.metrics.refused = A.metrics.refused + 1
        J.log(string.format("residents: couldn't save %d rebuilt profile copies; trying again in %d game hours", #list, A.retryHours))
        return 0
    end
    A.retryAt = nil
    for _, record in ipairs(who) do markFrozen(record.uid, record.profileId) end
    A.metrics.rebuilt = A.metrics.rebuilt + #list
    J.log(string.format("residents: rebuilt %d profile copies that had lost their outfits (or clothes to A-Life's seasons)", #list))
    return #list
end

-- Copies saved before 0.4.1 kept their original's spawn weight (0.4.0 zeroed an "odds" field A-Life doesn't read, and a
-- copy saved without one gets the Creator's 1), so A-Life's any-faction spawns (DebugService.hostileProfileIds, which
-- skips only a weight of 0: its admin spawner, and the Full test's crews and raiders) drew people from your residents'
-- faction wearing old residents' copies - a crew already in your faction that the adoption never took from anyone (the
-- fifth Full test: the base's crew, a lone recruit and a raid party came from jimmy_pp_sp_0). Once a session every copy of ours
-- that A-Life could still pick gets spawnWeight 0, in one save; a refused save is tried again after retryHours. Returns
-- how many. hours: the game clock (J.worldHours).
function A.unweight(hours)
    if A.unweighted then return 0 end
    hours = tonumber(hours) or J.worldHours()
    if A.unweightAt ~= nil and hours < A.unweightAt then return 0 end
    local c = catalog()
    local current = c and type(c.current) == "table" and c.current or nil
    if current == nil or type(current.npcs) ~= "table" then return 0 end
    local list = {}
    for id, profile in pairs(current.npcs) do
        local general = type(profile) == "table" and type(profile.general) == "table" and profile.general or nil
        if general ~= nil and isCopy(id) and general.deleted ~= true and (tonumber(general.spawnWeight) or 1) > 0 then
            local fixed = copy(profile)
            fixed.general.spawnWeight = 0
            list[#list + 1] = fixed
        end
    end
    table.sort(list, function(a, b) return tostring(a.id) < tostring(b.id) end)   -- (ids are unique: order is stable)
    if #list > 0 and not saveProfiles(list) then
        A.unweightAt = hours + A.retryHours
        J.log(string.format("residents: couldn't take %d old profile copies out of A-Life's spawns; trying again in %d game hours", #list, A.retryHours))
        return 0
    end
    A.unweighted, A.unweightAt = true, nil
    A.metrics.unweighted = A.metrics.unweighted + #list
    if #list > 0 then J.log(string.format("residents: %d old profile copies taken out of A-Life's spawns (spawn weight 0)", #list)) end
    return #list
end

-- Move one resident into their base owner's faction. Returns true when done.
function A.adopt(record, base)
    local factionId = A.ensureFaction(base)
    if factionId == nil or record.factionId == factionId then return record.factionId == factionId end
    local profileId, frozen = A.ensureProfile(A.sourceOf(record), factionId, record)
    if profileId == nil then return false end
    local done = ProjectALife.ActorRegistry.update(record.uid, record.revision, function(r)
        local resident = type(r.memory.jimmyResident) == "table" and r.memory.jimmyResident or {}
        if resident.originalFaction == nil then
            resident.originalFaction, resident.originalProfile = r.factionId, r.profileId
        end
        if frozen then resident.frozenCopy = profileId end
        r.memory.jimmyResident = resident
        J.emit("residentAdopting", r, base)   -- (still as they came: resident talk pins their dialogue role from it)
        r.factionId, r.profileId = factionId, profileId
        J.syncName(r.memory, r.profileId)   -- (A-Life 1.4: one name, theirs and ours; their preset's first)
    end) ~= nil
    if done then
        A.made[record.uid] = nil
        A.metrics.adopted = A.metrics.adopted + 1
    end
    return done
end

-- Their old faction and profile back (when they leave). memory is the record's memory.
function A.restore(r)
    local resident = type(r.memory) == "table" and type(r.memory.jimmyResident) == "table" and r.memory.jimmyResident or nil
    if resident == nil or resident.originalFaction == nil then return false end
    local c = catalog()
    local profile = c and type(c.npc) == "function" and c.npc(resident.originalProfile) or nil
    if type(profile) ~= "table" or (c.faction and c.faction(resident.originalFaction) == nil) then return false end
    r.factionId, r.profileId = resident.originalFaction, resident.originalProfile
    A.metrics.restored = A.metrics.restored + 1
    return true
end

-- Tick: old copies out of A-Life's spawns (A.unweight) and rebuilt (A.rebuild); residents not yet in their base owner's
-- faction join it (a few at a time).
-- Each base's residents are listed once for both; one to adopt is read again first (the rebuild may have noted a
-- frozen copy on them since, and A-Life's update makes a new record: the listed one's revision is stale).
function A.tick()
    local hours = J.worldHours()
    local minute = math.floor((tonumber(hours) or 0) * 60 + 0.0001)
    local bases = J.BaseAreas.data().bases
    -- R.residents(baseId) scans the complete ActorRegistry. Build every base list
    -- with one shared traversal instead of repeating that full scan for each base.
    -- Keep this snapshot at the same point where the old per-base readers ran.
    local registryForLists = ProjectALife and ProjectALife.ActorRegistry
    local listBuildStarted = J.nowMs()
    local lists, listStats = ResidentLists.byBase(bases, registryForLists, R.residentOf, R.residents, false)
    listStats.elapsedMs = math.max(0, J.nowMs() - listBuildStarted)
    listStats.measuredAtMs = J.nowMs()
    -- Read-only diagnostics for a real-save measurement; no per-tick log spam.
    A.lastResidentListStats = listStats
    ResidentLists.lastStats = listStats
    local okUnweight, errUnweight = pcall(A.unweight, hours)
    if not okUnweight then J.log("residents: taking old copies out of A-Life's spawns failed: " .. tostring(errUnweight)) end
    -- Reconcile deferred frozen-copy marks once per minute, not once for every base slice.
    for uid, copyId in pairs(A.unmarked) do markFrozen(uid, copyId) end
    -- Rebuild is a legacy-profile repair pass. Spread it by base so one minute does not scan
    -- every resident in every base; each base is revisited on a five-game-minute cadence.
    local rebuildBases = {}
    for _, base in pairs(bases) do
        if base.siteId ~= nil then rebuildBases[#rebuildBases + 1] = base end
    end
    table.sort(rebuildBases, function(a, b) return tostring(a.id) < tostring(b.id) end)
    local rebuildCount = #rebuildBases
    if rebuildCount > 0 then
        local schedule = A.rebuildSchedule
        local budget = math.max(1, math.ceil(rebuildCount / A.rebuildEveryMinutes))
        local start = (schedule.cursor % rebuildCount) + 1
        local done = 0
        for offset = 0, rebuildCount - 1 do
            local index = (start + offset - 1) % rebuildCount + 1
            local base = rebuildBases[index]
            local last = schedule.last[base.id]
            if last == nil or minute - last >= A.rebuildEveryMinutes then
                local oneList = { [base.id] = lists[base.id] or {} }
                local okRebuild, err = pcall(A.rebuild, hours, oneList, base)
                if okRebuild then schedule.last[base.id] = minute
                else J.log("residents: rebuilding profile copies failed at " .. tostring(base.id) .. ": " .. tostring(err)) end
                schedule.cursor = index
                done = done + 1
                if done >= budget then break end
            end
        end
    end
    if J.opt("Residents_JoinFaction", true) ~= true then return 0 end
    -- The old code fetched ActorRegistry here, after unweight/rebuild. Preserve
    -- that timing in case either operation replaces the registry reference.
    local actors = ProjectALife and ProjectALife.ActorRegistry
    local n = 0
    for _, base in pairs(bases) do
        if base.siteId ~= nil then
            local factionId = A.factionOf(base)
            for _, listed in ipairs(lists[base.id] or {}) do
                if n >= A.perTick then return n end
                local record = listed.factionId ~= factionId and actors and actors.read(listed.uid) or nil
                if record and record.factionId ~= factionId and A.adopt(record, base) then n = n + 1 end
            end
        end
    end
    return n
end


-- Read-only A/B benchmark for the exact list-building work replaced by this patch.
-- It compares the production legacy R.residents(baseId) loop with the shared builder
-- against the same live registry, alternating order to reduce warm-up/order bias.
-- Run manually from the Lua console; it does not adopt, update, or persist any record.
function A.benchmarkResidentListBuild(rounds)
    local bases = J.BaseAreas.data().bases
    local registry = ProjectALife and ProjectALife.ActorRegistry
    if type(registry) ~= "table" or type(registry.each) ~= "function" then
        return nil, "ActorRegistry.each unavailable"
    end

    local activeBases = 0
    for _, base in pairs(bases) do
        if type(base) == "table" and base.siteId ~= nil then activeBases = activeBases + 1 end
    end

    local registryRecords = 0
    local countOk, countErr = pcall(registry.each, function() registryRecords = registryRecords + 1 end)
    if not countOk then return nil, "ActorRegistry.each failed: " .. tostring(countErr) end

    rounds = math.max(1, math.min(100, math.floor(tonumber(rounds) or 20)))
    local legacyTotalMs, onePassTotalMs = 0, 0
    local measuredRounds, parity, mismatch = 0, true, nil
    local usedFallback = false
    local sharedPassVisitsTotal, fallbackCallsTotal = 0, 0

    local function legacyBuild()
        local lists = {}
        for _, base in pairs(bases) do
            if type(base) == "table" and base.siteId ~= nil then
                lists[base.id] = R.residents(base.id)
            end
        end
        return lists
    end

    local function onePassBuild()
        return ResidentLists.byBase(bases, registry, R.residentOf, R.residents, false)
    end

    local function sameLists(legacy, optimized)
        for _, base in pairs(bases) do
            if type(base) == "table" and base.siteId ~= nil then
                local oldList, newList = legacy[base.id] or {}, optimized[base.id] or {}
                if #oldList ~= #newList then
                    return false, "count differs for base " .. tostring(base.id)
                end
                for index, oldRecord in ipairs(oldList) do
                    if oldRecord ~= newList[index] then
                        return false, "membership/order differs for base " .. tostring(base.id)
                            .. " at index " .. tostring(index)
                    end
                end
            end
        end
        return true, nil
    end

    -- Check exact parity outside the timed section. Timing each individual build with
    -- getTimestampMs() quantizes short runs to whole milliseconds, so time batches instead.
    local legacyReference = legacyBuild()
    local optimizedReference, referenceStats = onePassBuild()
    parity, mismatch = sameLists(legacyReference, optimizedReference)
    usedFallback = referenceStats.usedFallback == true

    local completedRounds = 0
    local batchSize = 10
    local batchNumber = 0
    while parity and completedRounds < rounds do
        local thisBatch = math.min(batchSize, rounds - completedRounds)
        local function runLegacyBatch()
            for _ = 1, thisBatch do legacyBuild() end
        end
        local function runOnePassBatch()
            for _ = 1, thisBatch do
                local _, stats = onePassBuild()
                usedFallback = usedFallback or stats.usedFallback == true
                if not stats.usedFallback then sharedPassVisitsTotal = sharedPassVisitsTotal + registryRecords end
                fallbackCallsTotal = fallbackCallsTotal + (tonumber(stats.fallbackCalls) or 0)
            end
        end

        -- Alternate batch order to reduce systematic warm-up/order bias.
        local started
        if batchNumber % 2 == 0 then
            started = J.nowMs()
            runLegacyBatch()
            legacyTotalMs = legacyTotalMs + math.max(0, J.nowMs() - started)
            started = J.nowMs()
            runOnePassBatch()
            onePassTotalMs = onePassTotalMs + math.max(0, J.nowMs() - started)
        else
            started = J.nowMs()
            runOnePassBatch()
            onePassTotalMs = onePassTotalMs + math.max(0, J.nowMs() - started)
            started = J.nowMs()
            runLegacyBatch()
            legacyTotalMs = legacyTotalMs + math.max(0, J.nowMs() - started)
        end
        completedRounds = completedRounds + thisBatch
        batchNumber = batchNumber + 1
    end
    measuredRounds = completedRounds

    local result = {
        activeBases = activeBases,
        registryRecords = registryRecords,
        roundsRequested = rounds,
        roundsMeasured = measuredRounds,
        legacyTotalMs = legacyTotalMs,
        onePassTotalMs = onePassTotalMs,
        legacyAverageMs = measuredRounds > 0 and legacyTotalMs / measuredRounds or 0,
        onePassAverageMs = measuredRounds > 0 and onePassTotalMs / measuredRounds or 0,
        legacyEquivalentRecordVisits = activeBases * registryRecords,
        onePassSharedPassRecordVisits = measuredRounds > 0 and sharedPassVisitsTotal / measuredRounds or 0,
        onePassSharedPassRecordVisitsTotal = sharedPassVisitsTotal,
        fallbackCallsTotal = fallbackCallsTotal,
        usedFallback = usedFallback,
        parity = parity,
        mismatch = mismatch,
    }
    if not usedFallback and parity and activeBases > 0 then
        result.onePassRecordVisits = result.onePassSharedPassRecordVisits
        result.recordVisitsSaved = result.legacyEquivalentRecordVisits - result.onePassRecordVisits
        result.recordVisitReductionPercent = result.legacyEquivalentRecordVisits > 0
            and (100 * result.recordVisitsSaved / result.legacyEquivalentRecordVisits) or 0
        if onePassTotalMs > 0 then result.elapsedSpeedup = legacyTotalMs / onePassTotalMs end
    end
    J.log(string.format(
        "residents list benchmark: bases=%d records=%d rounds=%d parity=%s fallback=%s legacy=%.3fms onePass=%.3fms legacyVisits/build=%d sharedPassVisits/build=%.1f saved/build=%s fallbackCalls=%d",
        result.activeBases, result.registryRecords, result.roundsMeasured, tostring(result.parity),
        tostring(result.usedFallback), result.legacyTotalMs, result.onePassTotalMs,
        result.legacyEquivalentRecordVisits, result.onePassSharedPassRecordVisits,
        tostring(result.recordVisitsSaved), result.fallbackCallsTotal))
    if not parity then J.log("residents list benchmark parity failure: " .. tostring(mismatch)) end
    return result
end

if Events ~= nil and Events.EveryOneMinute then
    Events.EveryOneMinute.Add(function()
        if not J.enabled("residents") or not J.isAuthority() then return end
        local ok, err = pcall(A.tick)
        if not ok then J.log("residents adopt failed: " .. tostring(err)) end
    end)
end

return A
