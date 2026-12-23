if not isServer() then return end

local function register()
local function applyGender(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.gender ~= nil then
        local g = BridgeData.cleanGender(args.gender)
        if BridgeData.genderOf(rec) ~= g then
            local now = os.time()
            local last = tonumber(rec.genderAt) or 0
            local wait = 0
            if last > 0 then wait = BridgeServer.GENDER_SWAP_COOLDOWN - (now - last) end
            if wait > 0 then
                ctx.genderDenied = math.ceil(wait)
            else
                rec.gender = g
                rec.genderAt = now
                changed = true
            end
        end
    end
    return changed
end

local function applyItems(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    local items = BridgeItems.text(args.items)
    if type(items) == "string" and #items <= BridgeItems.MAX_LENGTH then
        if BridgeItems.text(rec.items) ~= items then
            BridgeItems.set(rec, items)
            rec.saved = 1
            changed = true
        end
    end
    return changed
end

local function applyGun(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.gunType ~= nil then
        local gt = args.gunType
        if gt == "" then
            if rec.gunType ~= nil or rec.gunId ~= nil then
                rec.gunType, rec.gunId = nil, nil
                rec.gunRounds = 0
                if BridgeServer.gunDesc ~= nil then BridgeServer.gunDesc[player:getUsername()] = nil end
                if BridgeServer.magRef ~= nil then BridgeServer.magRef[player:getUsername()] = nil end
                rec.gunReloadStage, rec.gunReloadUntil, rec.gunReloadMagId, rec.gunReloadFamily = nil, nil, nil, nil
                rec.gunReloadRounds = nil
                rec.gunReloadVirtual = nil
                rec.gunReloadSavedRounds = nil
                rec.gunReloadBaseRounds = nil
                rec.gunEjectId, rec.gunEjectFamily, rec.gunEjectType = nil, nil, nil
                rec.gunEjectRound = nil
                rec.gunEjectRoundsLeft = nil
                changed = true
            end
        elseif type(gt) == "string" and #gt <= 64 and BridgeGunRules ~= nil and BridgeGunRules.validType(gt) then
            local gid = tonumber(args.gunId)
            if rec.gunType ~= gt or rec.gunId ~= gid then
                rec.gunType, rec.gunId = gt, gid
                changed = true
            end
            local synced = BridgeServer.syncGunState(player:getUsername(), rec)
            if args.gunRounds ~= nil and synced == nil then
                rec.gunRounds = math.max(0, math.floor(tonumber(args.gunRounds) or 0))
            end
        else
            BridgeServer.log("state: rejected primary gun type " .. tostring(gt))
        end
        if rec.gunType ~= nil then
            if rec.gunReloadStage ~= nil and rec.gunReloadUntil ~= nil
                and getTimestampMs() > rec.gunReloadUntil + 10000 then
                rec.gunReloadStage, rec.gunReloadUntil, rec.gunReloadMagId = nil, nil, nil
                rec.gunReloadFamily, rec.gunReloadRounds = nil, nil
                rec.gunReloadVirtual = nil
                rec.gunReloadSavedRounds, rec.gunReloadBaseRounds = nil, nil
                rec.gunEjectId, rec.gunEjectFamily, rec.gunEjectType = nil, nil, nil
                rec.gunEjectRound = nil
                rec.gunEjectRoundsLeft = nil
            end
            if rec.gunReloadStage == nil then
                local body = BridgeServer.currentBody(player:getUsername(), rec)
                local item = BridgeServer.gunItemFor(body, rec)
                if item ~= nil then rec.gunRounds = BridgeGunRules.roundsOf(item) end
            end
        end
    end
    return changed
end

local function applyName(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.name ~= nil then
        local nm = BridgeData.cleanName(args.name)
        if BridgeData.isMale(rec) then rec.maleName = nm else rec.name = nm end
        changed = true
    end


    return changed
end

local function applyOptions(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    for key, def in pairs(BridgeData.OPTIONS) do
        if type(def) == "boolean" and args[key] ~= nil and rec[key] ~= (args[key] == true) then
            rec[key] = args[key] == true
            changed = true
        end
    end



    return changed
end

local function applyTorch(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.torch ~= nil then
        local mode = BridgeData.cleanTorchMode(args.torch)
        if mode ~= nil and rec.torch ~= mode then
            rec.torch = mode
            changed = true
        end
    end
    return changed
end

local function applySettings(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.gunUse ~= nil then
        local mode = BridgeData.cleanGunUse(args.gunUse)
        if mode ~= nil and rec.gunUse ~= mode then
            rec.gunUse = mode
            changed = true
        end
    end
    if args.ammoReserve ~= nil then
        local mode = BridgeData.cleanAmmoReserve(args.ammoReserve)
        if mode ~= nil and rec.ammoReserve ~= mode then
            rec.ammoReserve = mode
            changed = true
        end
    end
    if args.equipScale ~= nil then
        local scale = BridgeData.cleanEquipScale(args.equipScale)
        if scale ~= nil and rec.equipScale ~= scale then
            rec.equipScale = scale
            changed = true
        end
    end
    if args.aimSense ~= nil then
        local sense = BridgeData.cleanAimSense(args.aimSense)
        if sense ~= nil and rec.aimSense ~= sense then
            rec.aimSense = sense
            changed = true
        end
    end
    if args.followDoorMode ~= nil then
        local mode = BridgeData.cleanDoorMode(args.followDoorMode)
        if mode ~= nil then
            if rec.followDoorMode ~= mode then
                rec.followDoorMode = mode
                changed = true
            end
            if rec.followCloseDoors ~= nil then
                rec.followCloseDoors = nil
                changed = true
            end
        end
    end
    if args.workDoorMode ~= nil then
        local mode = BridgeData.cleanDoorMode(args.workDoorMode)
        if mode ~= nil and rec.workDoorMode ~= mode then
            rec.workDoorMode = mode
            changed = true
        end
    end
    if args.menuOrder ~= nil then
        local order = BridgeData.cleanMenuOrder(args.menuOrder)
        if order ~= nil then
            local old = BridgeData.cleanMenuOrder(rec.menuOrder)
            local same = old ~= nil and #old == #order
            if same then
                for i = 1, #order do
                    if old[i] ~= order[i] then same = false break end
                end
            end
            if not same then
                rec.menuOrder = order
                changed = true
            end
        end
    end
    if args.menuHidden ~= nil then
        local hidden = BridgeData.cleanMenuHidden(args.menuHidden)
        if hidden ~= nil then
            local old = BridgeData.cleanMenuHidden(rec.menuHidden) or {}
            local same = #old == #hidden
            if same then
                for i = 1, #hidden do
                    if old[i] ~= hidden[i] then same = false break end
                end
            end
            if not same then
                rec.menuHidden = hidden
                changed = true
            end
        end
    end
    if args.workOrder ~= nil then
        local order = BridgeData.cleanWorkOrder(args.workOrder)
        if order ~= nil then
            local old = BridgeData.cleanWorkOrder(rec.workOrder)
            local same = old ~= nil and #old == #order
            if same then
                for i = 1, #order do
                    if old[i] ~= order[i] then same = false break end
                end
            end
            if not same then
                rec.workOrder = order
                changed = true
            end
        end
    end
    if args.workHidden ~= nil then
        local hidden = BridgeData.cleanWorkHidden(args.workHidden)
        if hidden ~= nil then
            local old = BridgeData.cleanWorkHidden(rec.workHidden) or {}
            local same = #old == #hidden
            if same then
                for i = 1, #hidden do
                    if old[i] ~= hidden[i] then same = false break end
                end
            end
            if not same then
                rec.workHidden = hidden
                changed = true
            end
        end
    end
    if args.hutchFertCap ~= nil then
        local cap = BridgeData.cleanHutchFertCap(args.hutchFertCap)
        if cap ~= nil and rec.hutchFertCap ~= cap then
            rec.hutchFertCap = cap
            changed = true
        end
    end

    return changed
end

local function applyLists(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.lootCats ~= nil then
        local cats = BridgeData.cleanLootCats(args.lootCats)
        if cats ~= nil then
            local old = BridgeData.cleanLootCats(rec.lootCats) or {}
            local same = true
            for k, v in pairs(old) do if cats[k] ~= v then same = false break end end
            for k, v in pairs(cats) do if old[k] ~= v then same = false break end end
            if not same then
                rec.lootCats = cats
                changed = true
            end
        end
    end
    if args.lightHours ~= nil then
        local hours = BridgeData.cleanLightHours(args.lightHours)
        if hours ~= nil then
            local old = BridgeData.cleanLightHours(rec.lightHours) or {}
            local same = true
            for _, id in ipairs({ "lightsOn", "lightsOff" }) do
                local a, b = old[id], hours[id]
                if (a == nil) ~= (b == nil) then same = false break end
                if a ~= nil and b ~= nil and (a.from ~= b.from or a.to ~= b.to) then same = false break end
            end
            if not same then
                rec.lightHours = hours
                changed = true
            end
        end
    end
    if args.chores ~= nil then
        local chores = BridgeData.cleanChores(args.chores)
        if chores ~= nil then
            local old = BridgeData.cleanChores(rec.chores) or {}
            local same = true
            for k, v in pairs(old) do if chores[k] ~= v then same = false break end end
            for k, v in pairs(chores) do if old[k] ~= v then same = false break end end
            if not same then
                rec.chores = chores
                changed = true
            end
        end
    end
    if args.doorIgnore ~= nil then
        local list = BridgeData.cleanDoorIgnore(args.doorIgnore)
        if list ~= nil then
            local old = BridgeData.cleanDoorIgnore(rec.doorIgnore) or {}
            local same = true
            for k, v in pairs(old) do if list[k] ~= v then same = false break end end
            for k, v in pairs(list) do if old[k] ~= v then same = false break end end
            if not same then
                rec.doorIgnore = list
                changed = true
            end
        end
    end
    if args.storeCats ~= nil then
        local cats = BridgeData.cleanLootCats(args.storeCats)
        if cats ~= nil then
            local old = BridgeData.cleanLootCats(rec.storeCats) or {}
            local same = true
            for k, v in pairs(old) do if cats[k] ~= v then same = false break end end
            for k, v in pairs(cats) do if old[k] ~= v then same = false break end end
            if not same then
                rec.storeCats = cats
                changed = true
            end
        end
    end
    return changed
end

local function applyStore(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.storeRefs ~= nil then
        local refs = BridgeData.cleanStoreRefs(args.storeRefs)
        if refs ~= nil then
            local all = BridgeData.optionOf(rec, "homeAllFloors")
            local h = BridgeData.homeOf(rec)
            if type(h) ~= "table" then
                if #refs == 0 and type(rec.storeRefs) == "table" and #rec.storeRefs > 0 then
                    rec.storeRefs = {}
                    changed = true
                    BridgeServer.log("store refs cleared by " .. tostring(player:getUsername()))
                else
                    BridgeServer.log("store refs ignored: no home")
                end
            else
                local kept = {}
                for i = 1, #refs do
                    local r = refs[i]
                    local inside = false
                    pcall(function() inside = BridgeData.homeHas(h, r.x, r.y, r.z, 0, all) == true end)
                    if inside then kept[#kept + 1] = r end
                end
                local old = BridgeData.cleanStoreRefs(rec.storeRefs) or {}
                local same = #old == #kept
                if same then
                    for i = 1, #old do
                        if BridgeData.storeRefKey(old[i]) ~= BridgeData.storeRefKey(kept[i]) then same = false break end
                    end
                end
                if not same then
                    rec.storeRefs = kept
                    changed = true
                    BridgeServer.log(string.format("store refs %d by %s", #kept, tostring(player:getUsername())))
                end
            end
        end
    end
    if args.lootCorpses ~= nil and rec.lootCorpses ~= (args.lootCorpses == true) then
        rec.lootCorpses = args.lootCorpses == true
        changed = true
    end
    if args.lootVehicles ~= nil and rec.lootVehicles ~= (args.lootVehicles == true) then
        rec.lootVehicles = args.lootVehicles == true
        changed = true
    end
    if args.lootMaxWeight ~= nil then
        local w = BridgeData.cleanLootMaxWeight(args.lootMaxWeight)
        if rec.lootMaxWeight ~= w then
            rec.lootMaxWeight = w
            changed = true
        end
    end

    return changed
end

local function applyAppearance(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.hair ~= nil or args.skin ~= nil or args.hairColor ~= nil or args.face ~= nil or args.details ~= nil
        or args.muscle ~= nil or args.makeup ~= nil or args.beard ~= nil or args.beardColor ~= nil
        or args.vsmBody ~= nil or args.rbsWeight ~= nil or args.rbsHeight ~= nil or args.animSet ~= nil then
        pcall(function() BridgeServer.lookAt[player:getUsername()] = getTimestampMs() end)
    end
    if args.hair ~= nil or args.skin ~= nil or args.hairColor ~= nil or args.face ~= nil
        or args.details ~= nil or args.muscle ~= nil or args.makeup ~= nil or args.beard ~= nil
        or args.beardColor ~= nil or args.voice ~= nil or args.vsmBody ~= nil
        or args.rbsWeight ~= nil or args.rbsHeight ~= nil or args.animSet ~= nil then
        local app = BridgeData.appearanceOf(rec)
        if args.hair ~= nil then
            local hair = BridgeData.cleanHair(args.hair)
            if hair ~= nil and app.hair ~= hair then
                app.hair = hair
                changed = true
            end
        end
        if args.skin ~= nil then
            local skin = BridgeData.cleanSkin(args.skin)
            if skin ~= nil and app.skin ~= skin then
                app.skin = skin
                changed = true
            end
        end
        if args.hairColor ~= nil then
            local color = BridgeData.cleanHairColor(args.hairColor)
            if color ~= nil then
                local old = app.hairColor
                local same = type(old) == "table"
                    and math.abs((old.r or 0) - color.r) < 0.01
                    and math.abs((old.g or 0) - color.g) < 0.01
                    and math.abs((old.b or 0) - color.b) < 0.01
                if not same then
                    app.hairColor = color
                    changed = true
                end
            end
        end
        if args.face ~= nil then
            local face = BridgeData.cleanFace(args.face, BridgeData.genderOf(rec))
            if (app.face or nil) ~= face then
                app.face = face
                changed = true
            end
        end
        if args.details ~= nil then
            local details = BridgeData.cleanDetails(args.details, BridgeData.genderOf(rec))
            if details ~= nil then
                local old = app.details or {}
                local same = (#old == #details)
                if same then
                    for i = 1, #old do
                        if old[i] ~= details[i] then same = false break end
                    end
                end
                if not same then
                    app.details = details
                    changed = true
                end
            end
        end
        if args.muscle ~= nil then
            local m = tonumber(args.muscle)
            if m ~= nil and m == m and m >= 0 and m <= BridgeData.MUSCLE_MAX then
                m = math.floor(m)
                if m ~= BridgeData.muscleOf(rec) then
                    app.muscle = m
                    changed = true
                end
            end
        end
        if args.makeup ~= nil then
            local makeup = BridgeData.cleanMakeup(args.makeup)
            if makeup ~= nil then
                local old = app.makeup or {}
                local same = (#old == #makeup)
                if same then
                    for i = 1, #old do
                        if old[i] ~= makeup[i] then same = false break end
                    end
                end
                if not same then
                    app.makeup = makeup
                    changed = true
                end
            end
        end
        if args.beard ~= nil then
            local beard = BridgeData.cleanBeard(args.beard)
            if beard ~= nil and app.beard ~= beard then
                app.beard = beard
                changed = true
            end
        end
        if args.beardColor ~= nil then
            local color = BridgeData.cleanHairColor(args.beardColor)
            if color ~= nil then
                local old = app.beardColor
                local same = type(old) == "table"
                    and math.abs((old.r or 0) - color.r) < 0.01
                    and math.abs((old.g or 0) - color.g) < 0.01
                    and math.abs((old.b or 0) - color.b) < 0.01
                if not same then
                    app.beardColor = color
                    changed = true
                end
            end
        end
        if args.voice ~= nil then
            local voice = BridgeData.cleanVoice(args.voice, BridgeData.genderOf(rec))
            if voice ~= nil then
                local old = app.voice
                local same = type(old) == "table"
                    and tostring(old.name) == tostring(voice.name)
                    and tostring(old.prefix) == tostring(voice.prefix)
                    and (tonumber(old.type) or 0) == voice.type
                    and (tonumber(old.pitch) or 0) == voice.pitch
                if not same then
                    app.voice = voice
                    changed = true
                end
            end
        end
        if args.animSet ~= nil then
            local animSet = BridgeData.cleanAnimSet(args.animSet) or "default"
            if (app.animSet or "default") ~= animSet then
                app.animSet = animSet
                changed = true
            end
        end
        if args.vsmBody ~= nil and BridgeSizeMatterCompat ~= nil
            and type(BridgeSizeMatterCompat.cleanProfile) == "function" then
            local clean = BridgeSizeMatterCompat.cleanProfile(args.vsmBody)
            if clean ~= nil and not BridgeSizeMatterCompat.sameProfile(app.vsmBody, clean) then
                app.vsmBody = clean
                changed = true
            end
        end
        if BridgeRealBodyShapeCompat ~= nil then
            if args.rbsWeight ~= nil and type(BridgeRealBodyShapeCompat.cleanWeight) == "function" then
                local weight = BridgeRealBodyShapeCompat.cleanWeight(args.rbsWeight)
                if weight ~= app.rbsWeight then
                    app.rbsWeight = weight
                    changed = true
                end
            end
            if args.rbsHeight ~= nil and type(BridgeRealBodyShapeCompat.cleanHeight) == "function" then
                local height = BridgeRealBodyShapeCompat.cleanHeight(args.rbsHeight)
                if height ~= app.rbsHeight then
                    app.rbsHeight = height
                    changed = true
                end
            end
        end
    end


    return changed
end

local function applyKeep(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.keep ~= nil and BridgeData.keepAllowed(args.keep) and rec.keep ~= args.keep then
        rec.keep = args.keep
        changed = true
    end
    if args.far ~= nil and rec.far ~= (args.far == true) then
        rec.far = args.far == true
        changed = true
    end
    if args.followCloseDist ~= nil then
        local v = BridgeData.cleanFollowDist(args.followCloseDist,
            BridgeData.FOLLOW_CLOSE_MIN, BridgeData.FOLLOW_CLOSE_MAX, nil)
        if v ~= nil and rec.followCloseDist ~= v then
            rec.followCloseDist = v
            changed = true
        end
    end
    if args.followFarDist ~= nil then
        local v = BridgeData.cleanFollowDist(args.followFarDist,
            BridgeData.FOLLOW_FAR_MIN, BridgeData.FOLLOW_FAR_MAX, nil)
        if v ~= nil and rec.followFarDist ~= v then
            rec.followFarDist = v
            changed = true
        end
    end

    return changed
end

local function applyCombat(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.combat ~= nil and BridgeData.COMBAT_MODES[args.combat] and rec.combat ~= args.combat then
        rec.combat = args.combat
        changed = true
    end

    return changed
end

local function applyPose(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.left ~= nil then
        local left = args.left == true or nil
        if rec.left ~= left then
            rec.left = left
            changed = true
        end
    end

    if args.sit ~= nil then
        local sit = (args.sit == "chair" or args.sit == "floor"
            or args.sit == "bedawake" or args.sit == "bedasleep"
            or args.sit == "chairsleep") and args.sit or nil
        if rec.sit ~= sit then
            rec.sit = sit
            changed = true
        end
    end
    if args.ladder ~= nil then
        local ladder = (args.ladder == "mountBottom" or args.ladder == "mountTop"
            or args.ladder == "up" or args.ladder == "down"
            or args.ladder == "leaveTop" or args.ladder == "leaveBottom") and args.ladder or nil
        if rec.ladder ~= ladder then
            rec.ladder = ladder
            changed = true
        end
    end
    return changed
end

local function applyOutfitGiven(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.outfitGiven and not rec.outfitGiven then
        rec.outfitGiven = true
        changed = true
    end


    return changed
end

local function applyResetOutfit(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.resetOutfit == true and args.gender ~= nil and BridgeData.genderOf(rec) ~= ctx.genderBefore
        and BridgeData.itemsUntouched(rec, ctx.genderBefore) then
        rec.items, rec.saved, rec.outfitGiven = nil, nil, nil
        changed = true
    end

    return changed
end

local function applyFlags(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    for _, flag in ipairs({ "beltGiven", "armsSet" }) do
        if args[flag] and not rec[flag] then
            rec[flag] = true
            changed = true
        end
    end
    return changed
end

local function applyRel(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.rel ~= nil then
        local rel = BridgeData.cleanRel(args.rel)
        if rel ~= nil then

            local tier = BridgeData.relTier(rel)
            local bonus = (tier == "Close" and 3) or (tier == "Friend" and 2) or (tier == "Pal" and 1) or 0
    rel.gainF = math.min(rel.gainF, BridgeData.sandboxNumber("DailyFriendCap", 10, 0, 50) + bonus)
    rel.gainR = math.min(rel.gainR, BridgeData.sandboxNumber("DailyRomanceCap", 6, 0, 50) + bonus)
            rel.giftF = math.min(rel.giftF, BridgeData.sandboxNumber("DailyGiftCapFriend", 3, 0, 50) + bonus)
            rel.giftR = math.min(rel.giftR, BridgeData.sandboxNumber("DailyGiftCapRomance", 1, 0, 50) + bonus)

            local old = BridgeData.relOf(rec)
            rel.giftAt = math.max(rel.giftAt or 0, old.giftAt or 0)
            rec.rel = rel


        end
    end
    return changed
end

local function applyVisited(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.visited ~= nil then
        local visited = BridgeData.cleanVisited(args.visited)
        if visited ~= nil then rec.visited = visited end
    end
    if args.cities ~= nil then
        local cities = BridgeData.cleanCities(args.cities)
        if cities ~= nil then rec.cities = cities end
    end
    return changed
end

local function applyLastFight(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.lastFight ~= nil then
        local lastFight = BridgeData.cleanLastFight(args.lastFight)
        if lastFight ~= nil then
            rec.lastFight = lastFight
            changed = true
        end
    end
    return changed
end

local function applyMemory(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.days ~= nil then
        local days = BridgeData.cleanDays(args.days)
        if days ~= nil then
            rec.days = days
            changed = true
        end
    end
    if args.jobs ~= nil then
        local jobs = BridgeData.cleanJobs(args.jobs)
        if jobs ~= nil then
            rec.jobs = jobs
            changed = true
        end
    end
    if args.firsts ~= nil then
        local firsts = BridgeData.cleanFirsts(args.firsts)
        if firsts ~= nil then
            rec.firsts = firsts
            changed = true
        end
    end
    return changed
end

local function applySkills(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.skills ~= nil then
        local skills = BridgeData.cleanSkills(args.skills)
        if skills ~= nil then
            local old = BridgeData.skillsOf(rec)
            local same = true
            for i = 1, #BridgeData.SKILL_KEYS do
                local k = BridgeData.SKILL_KEYS[i]
                if math.abs((old[k] or 0) - (skills[k] or 0)) > 0.0001 then same = false break end
            end


            if not same then
                rec.skills = skills
                local who = player:getUsername()
                local b = BridgeServer.bodies[who]
                if b == nil then b = BridgeServer.currentBody(who, rec) end
                if b ~= nil then BridgeServer.applyCarry(b, rec) end
            end
        end
    end
    return changed
end

local function applyKills(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.kills ~= nil then
        local k = BridgeData.cleanCount(args.kills)
        if k > (rec.kills or 0) then
            rec.kills = k
            changed = true
        end
    end
    return changed
end

local function applyBookXp(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.bookXp ~= nil then
        local bx = BridgeData.cleanBookXp(args.bookXp)
        if bx ~= nil then
            local old = BridgeData.bookXpOf(rec)
            local same = true
            for i = 1, #BridgeData.SKILL_KEYS do
                local k = BridgeData.SKILL_KEYS[i]
                local a, b = old[k], bx[k]
                local am = a ~= nil and tonumber(a.m) or nil
                local bm = b ~= nil and tonumber(b.m) or nil
                local ax = a ~= nil and tonumber(a.max) or nil
                local bxx = b ~= nil and tonumber(b.max) or nil
                if am ~= bm or ax ~= bxx then same = false break end
            end
            if not same then
                rec.bookXp = bx
                changed = true
            end
        end
    end
    return changed
end

local function applyBooksRead(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.booksRead ~= nil then
        local br = BridgeData.cleanBooksRead(args.booksRead)
        if br ~= nil then
            rec.booksRead = br
            changed = true
        end
    end
    return changed
end

local function applyFavBook(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.favBook ~= nil then
        local fb = BridgeData.cleanFavBook(args.favBook)
        if fb ~= nil and rec.favBook ~= fb then
            rec.favBook = fb
            changed = true
        end
    end
    return changed
end

local function applyTimers(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.exerciseUntil ~= nil then
        local v = tonumber(args.exerciseUntil)
        if v ~= nil and v >= 0 and (rec.exerciseUntil == nil or math.abs(rec.exerciseUntil - v) > 0.001) then
            if v > 0 then rec.exerciseUntil = v else rec.exerciseUntil = nil end
            changed = true
        end
    end
    if args.showerUntil ~= nil then
        local v = tonumber(args.showerUntil)
        if v ~= nil and v >= 0 and (rec.showerUntil == nil or math.abs(rec.showerUntil - v) > 0.001) then
            if v > 0 then rec.showerUntil = v else rec.showerUntil = nil end
            changed = true
        end
    end
    if args.brushUntil ~= nil then
        local v = tonumber(args.brushUntil)
        if v ~= nil and v >= 0 and (rec.brushUntil == nil or math.abs(rec.brushUntil - v) > 0.001) then
            if v > 0 then rec.brushUntil = v else rec.brushUntil = nil end
            changed = true
        end
    end
    if args.smokeUntil ~= nil then
        local v = tonumber(args.smokeUntil)
        if v ~= nil and v >= 0 and (rec.smokeUntil == nil or math.abs(rec.smokeUntil - v) > 0.001) then
            if v > 0 then rec.smokeUntil = v else rec.smokeUntil = nil end
            changed = true
        end
    end
    if args.eatUntil ~= nil then
        local v = tonumber(args.eatUntil)
        if v ~= nil and v >= 0 and (rec.eatUntil == nil or math.abs(rec.eatUntil - v) > 0.001) then
            if v > 0 then rec.eatUntil = v else rec.eatUntil = nil end
            changed = true
        end
    end
    return changed
end

local function applyShowerProgress(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.showerProgress ~= nil then
        local v = tonumber(args.showerProgress)
        if v ~= nil and v >= 0 then
            if v > 1 then v = 1 end
            if rec.showerProgress == nil or math.abs(rec.showerProgress - v) > 0.001 then
                if v > 0 then rec.showerProgress = v else rec.showerProgress = nil end
                changed = true
            end
        end
    end
    return changed
end

local function applyBath(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.bathUntil ~= nil then
        local v = tonumber(args.bathUntil)
        if v ~= nil and v >= 0 and (rec.bathUntil == nil or math.abs(rec.bathUntil - v) > 0.001) then
            if v > 0 then rec.bathUntil = v else rec.bathUntil = nil end
            changed = true
        end
    end
    if args.bathProgress ~= nil then
        local v = tonumber(args.bathProgress)
        if v ~= nil and v >= 0 then
            if v > 1 then v = 1 end
            if rec.bathProgress == nil or math.abs(rec.bathProgress - v) > 0.001 then
                if v > 0 then rec.bathProgress = v else rec.bathProgress = nil end
                changed = true
            end
        end
    end
    return changed
end

local function applyExerciseBank(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.exerciseBank ~= nil then
        local v = tonumber(args.exerciseBank)
        if v ~= nil and v >= 0 then
            if v > 1 then v = 1 end
            if rec.exerciseBank == nil or math.abs((tonumber(rec.exerciseBank) or 0) - v) > 0.001 then
                rec.exerciseBank = v
                changed = true
            end
        end
    end
    if args.exerciseBankDay ~= nil then
        local v = tonumber(args.exerciseBankDay)
        if v ~= nil then
            v = math.floor(v)
            if (tonumber(rec.exerciseBankDay) or -1) ~= v then
                rec.exerciseBankDay = v
                changed = true
            end
        end
    end
    return changed
end

local function applyExerciseTold(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.exerciseTold ~= nil then
        local v = args.exerciseTold == true
        if (rec.exerciseTold == true) ~= v then
            rec.exerciseTold = v or nil
            changed = true
        end
    end
    return changed
end

local function applyExerciseCount(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.exerciseCount ~= nil then
        local v = tonumber(args.exerciseCount)
        if v ~= nil and v >= 0 then
            v = math.floor(v)
            if v > (tonumber(rec.exerciseCount) or 0) then
                rec.exerciseCount = v
                changed = true
            end
        end
    end
    if args.exerciseLast ~= nil then
        local v = tonumber(args.exerciseLast)
        if v ~= nil and v > (tonumber(rec.exerciseLast) or 0) then
            rec.exerciseLast = v
            changed = true
        end
    end
    return changed
end

local function applyFatigue(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.fatigue ~= nil then
        local v = tonumber(args.fatigue)
        if v ~= nil then
            v = math.max(0, math.min(1, v))
            if rec.fatigue == nil or math.abs(rec.fatigue - v) > 0.001 then
                rec.fatigue = v
                changed = true
            end
        end
    end
    if args.fatigueAt ~= nil then
        local v = tonumber(args.fatigueAt)
        if v ~= nil and v >= 0 and v > (tonumber(rec.fatigueAt) or 0) then
            rec.fatigueAt = v
            changed = true
        end
    end
    return changed
end

local function applyHome(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.home ~= nil then
        local h = BridgeData.cleanHome(args.home)
        if h == nil then
            BridgeServer.log("home rejected: bad home from " .. tostring(player:getUsername()))
        else
            local minSide, maxSide = BridgeData.homeLimits()
            if h.w < minSide or h.h < minSide or h.w > maxSide or h.h > maxSide then
                BridgeServer.log(string.format("home rejected: size %dx%d outside %d-%d from %s",
                    h.w, h.h, minSide, maxSide, tostring(player:getUsername())))
            else
                rec.home = BridgeServer.serverHome(h) or h
                changed = true
            end
        end
    elseif args.clearHome then
        rec.home = nil
        rec.corpseSpot = nil
        BridgeServer.log("home cleared for " .. tostring(player:getUsername()))
        changed = true
    end
    return changed
end

local function applyCorpseSpot(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.corpseSpot ~= nil then
        local spot = BridgeData.cleanCorpseSpot(args.corpseSpot)
        local near = false
        if spot ~= nil then
            local px, py = player:getX(), player:getY()
            local nx = math.max(spot.x, math.min(px, spot.x + (tonumber(spot.w) or 1) - 1))
            local ny = math.max(spot.y, math.min(py, spot.y + (tonumber(spot.h) or 1) - 1))
            near = BridgeServer.dist(player, nx, ny) <= 20
        end
        if spot ~= nil and near then
            rec.corpseSpot = spot
            changed = true
        else
            BridgeServer.log("corpse spot rejected from " .. tostring(player:getUsername()))
        end
    elseif args.clearCorpseSpot then
        rec.corpseSpot = nil
        changed = true
    end
    return changed
end

local function applyBed(ctx)
    local player, args, rec = ctx.player, ctx.args, ctx.rec
    local changed = false
    if args.bed ~= nil then
        local bed = BridgeData.cleanBed(args.bed)
        local near = false
        if bed ~= nil then
            near = BridgeServer.dist(player, bed.x, bed.y) <= 20
        end
        if bed ~= nil and near then
            rec.bed = bed
            changed = true
        else
            BridgeServer.log("bed rejected from " .. tostring(player:getUsername()))
        end
    elseif args.clearBed then
        rec.bed = nil
        changed = true
    end
    return changed
end

BridgeServer.Commands.state = function(player, args)
    local rec = BridgeServer.record(player:getUsername())
    local ctx = { player = player, args = args, rec = rec,
        genderBefore = BridgeData.genderOf(rec), changed = false, genderDenied = nil }
    if args.mode ~= nil and BridgeData.MODES[args.mode] and rec.mode ~= args.mode then
        rec.mode = args.mode
        if args.mode ~= "follow" and rec.horse ~= nil then rec.horse = nil end
        ctx.changed = true
    end
    if args.waitX ~= nil then
        rec.waitX, rec.waitY, rec.waitZ = tonumber(args.waitX), tonumber(args.waitY), tonumber(args.waitZ) or 0
        ctx.changed = true
    elseif args.clearWait then
        rec.waitX, rec.waitY, rec.waitZ = nil, nil, nil
        ctx.changed = true
    end
    if args.want ~= nil and rec.want ~= (args.want == true) then
        rec.want = args.want == true
        ctx.changed = true
    end
    if applyGender(ctx) then ctx.changed = true end
    if applyItems(ctx) then ctx.changed = true end
    if applyGun(ctx) then ctx.changed = true end
    if applyName(ctx) then ctx.changed = true end
    if applyOptions(ctx) then ctx.changed = true end
    if applyTorch(ctx) then ctx.changed = true end
    if applySettings(ctx) then ctx.changed = true end
    if applyLists(ctx) then ctx.changed = true end
    if applyStore(ctx) then ctx.changed = true end
    if applyAppearance(ctx) then ctx.changed = true end
    if applyKeep(ctx) then ctx.changed = true end
    if applyCombat(ctx) then ctx.changed = true end
    if applyPose(ctx) then ctx.changed = true end
    if applyOutfitGiven(ctx) then ctx.changed = true end
    if applyResetOutfit(ctx) then ctx.changed = true end
    if applyFlags(ctx) then ctx.changed = true end
    if applyRel(ctx) then ctx.changed = true end
    if applyVisited(ctx) then ctx.changed = true end
    if applyLastFight(ctx) then ctx.changed = true end
    if applyMemory(ctx) then ctx.changed = true end
    if applySkills(ctx) then ctx.changed = true end
    if applyKills(ctx) then ctx.changed = true end
    if applyBookXp(ctx) then ctx.changed = true end
    if applyBooksRead(ctx) then ctx.changed = true end
    if applyFavBook(ctx) then ctx.changed = true end
    if applyTimers(ctx) then ctx.changed = true end
    if applyShowerProgress(ctx) then ctx.changed = true end
    if applyBath(ctx) then ctx.changed = true end
    if applyExerciseBank(ctx) then ctx.changed = true end
    if applyExerciseTold(ctx) then ctx.changed = true end
    if applyExerciseCount(ctx) then ctx.changed = true end
    if applyFatigue(ctx) then ctx.changed = true end
    if applyHome(ctx) then ctx.changed = true end
    if applyCorpseSpot(ctx) then ctx.changed = true end
    if applyBed(ctx) then ctx.changed = true end
    if ctx.genderDenied ~= nil then
        pcall(function()
            sendServerCommand(player, "Bridge", "genderDenied",
                { wait = ctx.genderDenied, gender = BridgeData.genderOf(rec) })
        end)
        BridgeServer.transmit()
    elseif ctx.changed then
        BridgeServer.transmit()
    end
end





BridgeServer.Commands.sync = function(player, args)
    BridgeServer.transmit()
end






end

Events.OnGameStart.Add(register)
Events.OnServerStarted.Add(register)
