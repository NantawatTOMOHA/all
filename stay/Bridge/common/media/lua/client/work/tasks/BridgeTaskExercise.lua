local T = BridgeTask
local K = T.K
local U = T.U

BridgeTask.EXERCISE_ANIM = "NA_Squat"

BridgeTask.EXERCISE_ENABLED = 1

local function exerciseConst(name, default)
    local v = nil
    if BridgeExercise ~= nil then v = BridgeExercise[name] end
    if type(v) == "number" then return v end
    return default
end

local function exerciseFatigue()
    local f = 0
    pcall(function() f = tonumber(BridgeFight and BridgeFight.fatigue) or 0 end)
    return f
end

BridgeTask.exerciseFatigue = exerciseFatigue

local function exerciseBank()
    local v = 0
    if BridgeExercise ~= nil and BridgeExercise.bankOf ~= nil then
        pcall(function() v = BridgeExercise.bankOf() end)
    end
    return tonumber(v) or 0
end

BridgeTask.exerciseBank = exerciseBank

local function exercisePick(body, current)
    if BridgeTask.exerciseMirror == true then
        local ex = nil
        pcall(function()
            local red = BridgeData.owner()
            if red ~= nil then
                local fit = nil
                pcall(function() fit = red:getFitness() end)
                if fit ~= nil then pcall(function() ex = fit:getCurrentExe() end) end
            end
        end)
        local mapped = nil
        if BridgeExercise ~= nil and BridgeExercise.animFor ~= nil then
            pcall(function() mapped = BridgeExercise.animFor(ex) end)
        end
        if mapped ~= nil then return mapped end
    end
    if BridgeExercise ~= nil and BridgeExercise.pickAnim ~= nil then
        local picked = nil
        pcall(function() picked = BridgeExercise.pickAnim(current) end)
        if picked ~= nil then return picked end
    end
    return BridgeTask.EXERCISE_ANIM
end

local function exerciseClear(body)
    if body == nil then return end
    local bump = ""
    pcall(function() bump = tostring(body:getBumpType()) end)
    local isExercise = bump == BridgeTask.EXERCISE_ANIM
    if BridgeExercise ~= nil and BridgeExercise.isAnim ~= nil then
        pcall(function() isExercise = isExercise or BridgeExercise.isAnim(bump) end)
    end
    if isExercise then pcall(function() body:setBumpType("") end) end
    pcall(function() body:setVariable("BumpAnimFinished", true) end)
end

BridgeTask.kinds.exercise = {}

BridgeTask.kinds.exercise.noTargets = true

BridgeTask.kinds.exercise.restoreMode = true

function BridgeTask.kinds.exercise.available(body)
    if BridgeTask.EXERCISE_ENABLED ~= 1 then return false end
    if body == nil then return false end
    if BridgeExercise == nil or BridgeExercise.blockReason == nil then return false end
    local ok = true
    pcall(function() ok = BridgeExercise.blockReason() == nil end)
    return ok
end

function BridgeTask.kinds.exercise.missing(body)
    return nil
end

function BridgeTask.exerciseProgress()
    local stopAt = exerciseConst("STAMINA_STOP", 0.90)
    if stopAt <= 0 then stopAt = 0.90 end
    local frac = exerciseBank() / stopAt
    if frac < 0 then frac = 0 elseif frac > 1 then frac = 1 end
    if BridgeProgress ~= nil and BridgeProgress.show ~= nil then pcall(function() BridgeProgress.show(frac) end) end
    if frac >= 0.5 and not BridgeTask.exerciseHalfSaid then
        BridgeTask.exerciseHalfSaid = true
        Bridge.speak("ExerciseHalf")
    end
end

local function exerciseDrain()
    local d = exerciseConst("FATIGUE_PER_REP", 0.035)
    if BridgeExercise ~= nil and BridgeExercise.drainPerRep ~= nil then
        local v = nil
        pcall(function() v = BridgeExercise.drainPerRep() end)
        if type(v) == "number" and v > 0 then d = v end
    end
    if d <= 0 then d = 0.035 end
    return d
end

BridgeTask.exerciseDrain = exerciseDrain

function BridgeTask.kinds.exercise.update(body)
    if BridgeTask.EXERCISE_ENABLED ~= 1 then return BridgeTask.finish() end
    local anim = BridgeTask.exerciseAnim or BridgeTask.EXERCISE_ANIM
    local stopAt = exerciseConst("STAMINA_STOP", 0.90)


    if BridgeTask.exercisePhase == nil then
        BridgeTask.exercisePhase = "active"
        BridgeTask.exerciseRepMark = Bridge.time
        BridgeTask.exerciseBudget = 0
        BridgeTask.exerciseReps = 0
        BridgeTask.exerciseHalfSaid = false
        BridgeTask.exerciseRearmAt = nil
        pcall(function() if BridgeMove ~= nil then BridgeMove.stopPath(body) end end)
        if BridgeMove ~= nil then BridgeMove.moving = false end
        anim = exercisePick(body, nil)
        BridgeTask.exerciseAnim = anim
        BridgeTask.exerciseSwitchReps = 0
        pcall(function() body:setVariable("BumpAnimFinished", false) end)
        pcall(function() body:setBumpType(anim) end)
        if BridgeTask.exerciseMirror == true then
            pcall(function()
                local red = BridgeData.owner()
                if red ~= nil then body:faceLocationF(red:getX(), red:getY()) end
            end)
        end
        if BridgeWeapon ~= nil and BridgeWeapon.isOut ~= nil then
            local out = false
            pcall(function() out = BridgeWeapon.isOut(body) end)
            if out then
                local main, sec = nil, nil
                pcall(function() main = body:getPrimaryHandItem() end)
                pcall(function() sec = body:getSecondaryHandItem() end)
                pcall(function() BridgeWeapon.putAway(body) end)
                BridgeTask.exerciseHandMain, BridgeTask.exerciseHandSec = main, sec
                BridgeTask.exerciseStowed = true
            end
        end
        if BridgeTask.chore ~= true then Bridge.speakAck("ExerciseStart") end
        BridgeTask.exerciseProgress()
        BridgeTask.info = "exercise: start"
        U.log(string.format("exercise start mirror=%s anim=%s stamina=%.2f", tostring(BridgeTask.exerciseMirror), tostring(anim), 1 - exerciseFatigue()))
        return true
    end


    local asn = "?"
    pcall(function() asn = tostring(body:getActionStateName()) end)
    if string.sub(asn, 1, 8) == "onground" or string.sub(asn, 1, 8) == "falldown" then
        pcall(function() body:setVariable("BumpAnimFinished", false) end)
        pcall(function() body:changeState(ZombieGetUpState.instance()) end)
        BridgeTask.exerciseRepMark = Bridge.time
        return true
    end


    local bump = ""
    pcall(function() bump = tostring(body:getBumpType()) end)
    if bump ~= anim then
        pcall(function()
            body:setVariable("BumpAnimFinished", false)
            body:setBumpType(anim)
        end)
    elseif asn == "idle" then
        BridgeTask.exerciseRearmAt = BridgeTask.exerciseRearmAt or 0
        if BridgeTask.exerciseRearmAt < Bridge.time then
            BridgeTask.exerciseRearmAt = Bridge.time + 0.25 * K.SECOND
            pcall(function()
                body:setVariable("BumpAnimFinished", false)
                body:setBumpType("")
                body:setBumpType(anim)
            end)
        end
    end


    if BridgeTask.exerciseMirror == true then
        local stop = false
        pcall(function()
            local red = BridgeData.owner()
            local ex = nil
            if red ~= nil then
                local fit = nil
                pcall(function() fit = red:getFitness() end)
                if fit ~= nil then pcall(function() ex = fit:getCurrentExe() end) end
            end
            if red == nil or ex == nil then stop = true return end
        end)
        if stop then return BridgeTask.finish() end
    end


    local now = Bridge.time
    local mark = BridgeTask.exerciseRepMark or now
    BridgeTask.exerciseRepMark = now
    BridgeTask.exerciseBudget = (BridgeTask.exerciseBudget or 0) + (now - mark) * U.ffMult()
    local repSpan = exerciseConst("REP_TICKS", 3 * K.SECOND)
    if repSpan <= 0 then repSpan = 3 * K.SECOND end
    local reps = BridgeTask.exerciseReps or 0
    local before = reps
    local burst = 0
    while BridgeTask.exerciseBudget >= repSpan and burst < 30 do
        BridgeTask.exerciseBudget = BridgeTask.exerciseBudget - repSpan
        burst = burst + 1
        reps = reps + 1
        local d = exerciseDrain()
        pcall(function() BridgeFight.fatigue = math.min(1, (tonumber(BridgeFight and BridgeFight.fatigue) or 0) + d) end)
        if BridgeExercise ~= nil and BridgeExercise.addBank ~= nil then
            pcall(function() BridgeExercise.addBank(Bridge.store, d) end)
        end
        if ZombRand(1000) < exerciseConst("XP_CHANCE", 100) then
            if BridgeSkills ~= nil and BridgeSkills.add ~= nil then
                local m = 1
                if BridgeExercise ~= nil and BridgeExercise.mult ~= nil then
                    pcall(function() m = BridgeExercise.mult(Bridge.store) end)
                end
                local cfFit, cfStr = 1, 1
                if BridgeExercise ~= nil and BridgeExercise.catchup ~= nil then
                    pcall(function() cfFit = BridgeExercise.catchup("Fitness") end)
                    pcall(function() cfStr = BridgeExercise.catchup("Strength") end)
                end
                BridgeSkills.add("Fitness", m * cfFit, "exercise")
                BridgeSkills.add("Strength", m * cfStr, "exercise")
            end
        end
    end
    if reps ~= before then
        BridgeTask.exerciseReps = reps
        U.log(string.format("exercise reps %d->%d drain=%.3f fatigue=%.2f ff=%.1f", before, reps, exerciseDrain(), exerciseFatigue(), U.ffMult()))
        local switchEvery = 10
        if BridgeExercise ~= nil and type(BridgeExercise.SWITCH_REPS) == "number" then
            switchEvery = BridgeExercise.SWITCH_REPS
        end
        if switchEvery > 0 and reps - (BridgeTask.exerciseSwitchReps or 0) >= switchEvery then
            local nextAnim = exercisePick(body, BridgeTask.exerciseAnim)
            if nextAnim ~= nil and nextAnim ~= BridgeTask.exerciseAnim then
                BridgeTask.exerciseAnim = nextAnim
                pcall(function()
                    body:setVariable("BumpAnimFinished", false)
                    body:setBumpType(nextAnim)
                end)
                U.log(string.format("exercise switch anim=%s reps=%d", tostring(nextAnim), reps))
            end
            BridgeTask.exerciseSwitchReps = reps
        end
        if math.floor(reps / 4) > math.floor(before / 4) then
            Bridge.speak("ExerciseEffort" .. (1 + ZombRand(3)))
        end
    end


    if exerciseBank() >= stopAt then
        return BridgeTask.kinds.exercise.stop(body)
    end

    BridgeTask.exerciseProgress()
    BridgeTask.info = "exercise: active"
    return true
end

function BridgeTask.kinds.exercise.stop(body)
    exerciseClear(body)
    local mult = 1
    if BridgeExercise ~= nil and BridgeExercise.mult ~= nil then
        pcall(function() mult = BridgeExercise.mult(Bridge.store) end)
    end
    local cfFit, cfStr = 1, 1
    if BridgeExercise ~= nil and BridgeExercise.catchup ~= nil then
        pcall(function() cfFit = BridgeExercise.catchup("Fitness") end)
        pcall(function() cfStr = BridgeExercise.catchup("Strength") end)
    end
    if BridgeSkills ~= nil and BridgeSkills.add ~= nil then
        BridgeSkills.add("Fitness", exerciseConst("LUMP_FITNESS", 40) * mult * cfFit, "exercise")
        BridgeSkills.add("Strength", exerciseConst("LUMP_STRENGTH", 40) * mult * cfStr, "exercise")
    end
    if BridgeExercise ~= nil and BridgeExercise.setCooldown ~= nil then
        pcall(function() BridgeExercise.setCooldown(Bridge.store) end)
    end
    if BridgeExercise ~= nil and BridgeExercise.recordSession ~= nil then
        pcall(function() BridgeExercise.recordSession(Bridge.store) end)
    end
    if BridgeExercise ~= nil and BridgeExercise.setBank ~= nil then
        pcall(function() BridgeExercise.setBank(Bridge.store, 0) end)
    end
    if BridgeTask.chore ~= true then Bridge.speak("ExerciseDone") end
    return BridgeTask.finish()
end

function BridgeTask.kinds.exercise.leave(body)
    exerciseClear(body)
    BridgeTask.exerciseRearmAt = nil
    if BridgeTask.exerciseStowed then
        local b = body or (Bridge ~= nil and Bridge.body) or nil
        local main, sec = BridgeTask.exerciseHandMain, BridgeTask.exerciseHandSec
        BridgeTask.exerciseStowed, BridgeTask.exerciseHandMain, BridgeTask.exerciseHandSec = nil, nil, nil
        if b ~= nil then
            if main ~= nil then pcall(function() b:setPrimaryHandItem(main) end) end
            if sec ~= nil then pcall(function() b:setSecondaryHandItem(sec) end) end
        end
    end
    BridgeTask.exercisePhase = nil
    BridgeTask.exerciseRepAt = nil
    BridgeTask.exerciseRepMark = nil
    BridgeTask.exerciseBudget = nil
    BridgeTask.exerciseMirror = nil
    BridgeTask.exerciseAnim = nil
    BridgeTask.exerciseSwitchReps = nil
    BridgeTask.exerciseStopReason = nil
    BridgeTask.exerciseReps = nil
    BridgeTask.exerciseHalfSaid = nil
end
