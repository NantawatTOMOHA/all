require "OptionScreens/CharacterCreationMain"
require "OptionScreens/CharacterCreationProfession"
require "OptionScreens/MainScreen"

-- polished: load banner removed

WolfCompanion = WolfCompanion or {}

WolfCompanion.ROSTER_KEY = "WolfCompanion_Roster"

function WolfCompanion.getSaveDir()
    return Core.getMyDocumentFolder()
        .. getFileSeparator()
        .. "Saves"
        .. getFileSeparator()
        .. tostring(getWorld():getGameMode())
        .. getFileSeparator()
        .. getWorld():getWorld()
        .. getFileSeparator()
end

function WolfCompanion.getMemberSavePath(id)
    if id == nil or tostring(id) == "" then return nil end
    return WolfCompanion.getSaveDir() .. tostring(id)
end

function WolfCompanion.getRosterData()
    local data = ModData.getOrCreate(WolfCompanion.ROSTER_KEY)
    data.members = data.members or {}
    data.nextId = data.nextId or 1
    data.selectedId = data.selectedId or nil
    return data
end

function WolfCompanion.makeMemberId()
    local data = WolfCompanion.getRosterData()
    local id = "wolfcompanion_member_" .. tostring(data.nextId)
    data.nextId = data.nextId + 1
    return id
end

function WolfCompanion.findRosterRecord(id)
    if not id then return nil, nil end

    local data = WolfCompanion.getRosterData()
    for i = 1, #data.members do
        if data.members[i].id == id then
            return data.members[i], i
        end
    end

    return nil, nil
end

function WolfCompanion.hasLiveMemberWithId(id)
    if not id then return false end

    for i = 1, #WolfCompanion.members do
        local member = WolfCompanion.members[i]
        if member then
            local md = member:getModData()
            if md and md.wolfCompanionId == id then return true end
        end
    end

    return false
end

function WolfCompanion.getMemberById(id)
    if not id then return nil, nil end

    for i = 1, #WolfCompanion.members do
        local member = WolfCompanion.members[i]
        if member then
            local md = member:getModData()
            if md and md.wolfCompanionId == id then
                return member, i
            end
        end
    end

    return nil, nil
end

function WolfCompanion.saveMemberToDisk(character)
    if not character then return end

    local md = character:getModData()
    if not md or not md.wolfCompanionId then return end
    if md.wolfCompanionOriginalPlayer == true then return end

    local record = WolfCompanion.findRosterRecord(md.wolfCompanionId)
    if not record then
        WolfCompanion.log("save skipped; no roster record for " .. tostring(md.wolfCompanionId))
        return
    end

    -- IsoPlayer:save(String) is a real B42 API, but it can throw (for example
    -- when the save path is unavailable). Never publish new roster coordinates
    -- unless the character payload was written successfully.
    local savePath = WolfCompanion.getMemberSavePath(md.wolfCompanionId)
    if not savePath then
        WolfCompanion.log("ERROR - member save skipped; invalid companion id")
        return false
    end
    local ok, err = pcall(function()
        character:save(savePath)
    end)
    if not ok then
        WolfCompanion.log("ERROR - member save failed for " .. tostring(md.wolfCompanionId)
            .. " at " .. tostring(savePath) .. ": " .. tostring(err))
        return false
    end

    record.x = character:getX()
    record.y = character:getY()
    record.z = character:getZ()

    local desc = character:getDescriptor()
    if desc then
        if desc.getForename then record.forename = desc:getForename() end
        if desc.getSurname then record.surname = desc:getSurname() end
    end

    WolfCompanion.log("saved member: " .. tostring(md.wolfCompanionId))
    return true
end

function WolfCompanion.saveRoster()
    local data = WolfCompanion.getRosterData()

    local active = getSpecificPlayer(0)
    data.selectedId = nil

    if active then
        local activeMd = active:getModData()
        if activeMd and activeMd.wolfCompanionId and activeMd.wolfCompanionOriginalPlayer ~= true then
            data.selectedId = activeMd.wolfCompanionId
        end
    end

    for i = 1, #WolfCompanion.members do
        WolfCompanion.saveMemberToDisk(WolfCompanion.members[i])
    end

    ModData.transmit(WolfCompanion.ROSTER_KEY)
    WolfCompanion.log("roster saved")
end

Events.OnSave.Add(WolfCompanion.saveRoster)

function WolfCompanion.restoreMemberFromRecord(record)
    if not record or not record.id then return nil end

    if WolfCompanion.hasLiveMemberWithId(record.id) then
        WolfCompanion.log("duplicate restore prevented: " .. tostring(record.id))
        return nil
    end

    local player = getSpecificPlayer(0)
    if not player then return nil end

    local x = math.floor(record.x or player:getX() + 1)
    local y = math.floor(record.y or player:getY())
    local z = math.floor(record.z or player:getZ())

    local desc = SurvivorDesc.new()

    local member = IsoPlayer.new(
        getWorld():getCell(),
        desc,
        x,
        y,
        z
    )

    if not member then
        WolfCompanion.log("ERROR - restore shell failed for " .. tostring(record.id))
        return nil
    end

    -- Load the complete IsoPlayer payload before exposing the actor to any
    -- companion/framework hooks. A failed load must not register a blank shell:
    -- doing so would replace a valid roster entry with empty inventory/health/
    -- traits/appearance on the next save.
    local savePath = WolfCompanion.getMemberSavePath(record.id)
    if not savePath then
        WolfCompanion.log("ERROR - member restore aborted; invalid companion id")
        pcall(function() member:removeFromWorld() end)
        pcall(function() member:removeFromSquare() end)
        return nil
    end
    local loaded, loadErr = pcall(function()
        member:load(savePath)
    end)
    if not loaded then
        WolfCompanion.log("ERROR - member load failed; restore aborted for "
            .. tostring(record.id) .. " at " .. tostring(savePath) .. ": " .. tostring(loadErr))
        pcall(function() member:removeFromWorld() end)
        pcall(function() member:removeFromSquare() end)
        return nil
    end

    -- The saved payload owns appearance and character state. Do not call
    -- initVisual() after load: it can overwrite the restored visual descriptor.
    -- Keep the saved position; the constructor was seeded from the roster.
    local md = member:getModData()
    md.wolfCompanionId = record.id
    md.wolfCompanionOriginalPlayer = false

    if member.setBlockMovement then
        member:setBlockMovement(true)
    end

    WolfCompanion.registerMember(member)
    WolfCompanion.log("restored member: " .. tostring(record.id))

    return member
end

function WolfCompanion.restoreRoster()
    local data = WolfCompanion.getRosterData()

    for i = 1, #data.members do
        WolfCompanion.restoreMemberFromRecord(data.members[i])
    end

    if data.selectedId then
        local member, index = WolfCompanion.getMemberById(data.selectedId)
        if member and index then
            -- Framework-ready build: remember legacy selected id only; never transfer local-player control.
            WolfCompanion.selected = index
            WolfCompanion.log("restored legacy selected member without control transfer: " .. tostring(data.selectedId))
        end
    end

    WolfCompanion.log("restore complete; member count = " .. tostring(#WolfCompanion.members))
end

--------------------------------------------------
-- VANILLA CHARACTER CREATOR WRAPPER
--------------------------------------------------

WolfCompanionCharacterCreationMain = CharacterCreationMain:derive("WolfCompanionCharacterCreationMain")

function WolfCompanionCharacterCreationMain:onOptionMouseDown(button, x, y)
    if button.internal == "BACK" then
        self:setVisible(false)
        WolfCompanionCharacterCreationProfession.instance:setVisible(true, self.joyfocus)
    elseif button.internal == "NEXT" then
        self:setVisible(false)
        WolfCompanionCharacterCreation.instance:accept()
    elseif button.internal == "RANDOM" then
        self:onRandomCharacter()
    elseif button.internal == "PLAYDEMOVOICE" then
        CharacterCreationMain.onOptionMouseDown(self, button, x, y)
    end
end

function WolfCompanionCharacterCreationMain:new(x, y, width, height)
    local o = CharacterCreationMain.new(self, x, y, width, height)
    o:setUIName("WolfCompanionCharacterCreationMain")
    WolfCompanionCharacterCreationMain.instance = o
    return o
end

WolfCompanionCharacterCreationProfession = CharacterCreationProfession:derive("WolfCompanionCharacterCreationProfession")

local WolfCompanion_originalProfessionMouseDown = CharacterCreationProfession.onOptionMouseDown

function WolfCompanionCharacterCreationProfession:onOptionMouseDown(button, x, y)
    if button.internal == "BACK" then
        WolfCompanionCharacterCreation.instance:cancel()
    elseif button.internal == "NEXT" then
        self:setVisible(false)
        WolfCompanionCharacterCreationMain.instance:setVisible(true, self.joyfocus)
    else
        WolfCompanion_originalProfessionMouseDown(self, button, x, y)
    end
end

function WolfCompanionCharacterCreationProfession:new(x, y, width, height)
    local o = CharacterCreationProfession.new(self, x, y, width, height)
    o:setUIName("WolfCompanionCharacterCreationProfession")
    WolfCompanionCharacterCreationProfession.instance = o
    return o
end

WolfCompanionCharacterCreation = ISPanelJoypad:derive("WolfCompanionCharacterCreation")

function WolfCompanionCharacterCreation:initPlayerDesc()
    MainScreen.instance.desc:setForename(self.charCreationMain.forenameEntry:getText())
    MainScreen.instance.desc:setSurname(self.charCreationMain.surnameEntry:getText())
    MainScreen.instance.desc:setVoicePrefix(self.charCreationMain.instance:getVoicePrefix())
    MainScreen.instance.desc:setVoiceType(self.charCreationMain.instance:getVoiceType())
    MainScreen.instance.desc:setVoicePitch(self.charCreationMain.instance:getVoicePitch())
end

function WolfCompanionCharacterCreation:prepareAcceptedDescriptor()
    local player = getSpecificPlayer(0)
    if not player then return false end

    self.spawnX = math.floor(player:getX() + 1)
    self.spawnY = math.floor(player:getY())
    self.spawnZ = math.floor(player:getZ())

    getWorld():setLuaPlayerDesc(MainScreen.instance.desc)
    getWorld():getLuaTraits():clear()

    for i, v in pairs(self.charCreationProfession.listboxTraitSelected.items) do
        getWorld():addLuaTrait(v.item:getType())
    end

    MainScreen.instance.avatar = nil
    return true
end

function WolfCompanionCharacterCreation:accept()
    if self.tddupPregame then return WolfCompanion.Pregame.accept(self) end
    if WolfCompanion.countCreatedCompanions() >= (WolfCompanion.Config.maxCreatedCompanions or 1) then
        WolfCompanion.log("creator blocked; already have one created companion")
        self:cancel()
        return
    end

    local gate=TDDUP and TDDUP.MoodArc and TDDUP.MoodArc.StartRadioGate
    if gate and gate.pending and gate.pending.kind=="radio" and gate.pending.awaiting==true then
        local ok,reason=gate.StageRadioProfile(self)
        if not ok then WolfCompanion.log("radio draft not accepted: "..tostring(reason)); return end
        MainScreen.instance.avatar=nil
        self:removeFromUIManager()
        WolfCompanionCharacterCreation.instance=nil
        if UIManager.getSpeedControls() and not IsoPlayer.allPlayersDead() then
            setShowPausedMessage(true)
            UIManager.getSpeedControls():SetCurrentGameSpeed(1)
        end
        return true
    end

    if not self:prepareAcceptedDescriptor() then
        WolfCompanion.log("creator accept failed")
        return
    end

    self:initPlayerDesc()
    self:removeFromUIManager()

    if UIManager.getSpeedControls() and not IsoPlayer.allPlayersDead() then
        setShowPausedMessage(true)
        UIManager.getSpeedControls():SetCurrentGameSpeed(1)
    end

    WolfCompanionCharacterCreation.instance = nil
    return WolfCompanion.spawnRecruitDescriptor(MainScreen.instance.desc,
        self.spawnX, self.spawnY, self.spawnZ, "creator_accept")
end

-- Shared creation endpoint: both in-world and pre-world profiles use the same
-- existing registration, persistence, trait application and relationship hooks.
function WolfCompanion.spawnRecruitDescriptor(descriptor, x, y, z, source)
    if not descriptor or not getSpecificPlayer(0) then return nil end
    if WolfCompanion.countCreatedCompanions() >= (WolfCompanion.Config.maxCreatedCompanions or 1) then return nil end
    local id = WolfCompanion.makeMemberId()
    local member = IsoPlayer.new(getWorld():getCell(), descriptor, x, y, z)

    if not member then
        WolfCompanion.log("ERROR - creator produced nil member")
        return
    end

    member:setDir(IsoDirections.SE)

    local skipApplyTraitsForRadioOnboarding = (
        WolfBond
        and WolfBond.RadioOnboarding
        and WolfBond.RadioOnboarding.pendingRadioCreator == true
    )

    if skipApplyTraitsForRadioOnboarding then
        WolfCompanion.log("applyTraits skipped for radio onboarding spouse; avoiding B42 LuaTraits ReturnValues error")
    elseif member.applyTraits then
        local ok = WolfCompanion.safe("applyTraits", function()
            local traits = getWorld() and getWorld():getLuaTraits() or nil
            if traits then
                member:applyTraits(traits)
            end
        end)
        if not ok then
            WolfCompanion.log("applyTraits failed; member was still created")
        end
    end

    local md = member:getModData()
    md.wolfCompanionId = id
    md.wolfCompanionOriginalPlayer = false

    WolfCompanion.initVisual(member)

    if member.setBlockMovement then
        member:setBlockMovement(true)
    end

    local desc = member:getDescriptor()
    local forename = "Wolf"
    local surname = "Companion"

    if desc then
        if desc.getForename then forename = desc:getForename() end
        if desc.getSurname then surname = desc:getSurname() end
    end

    local data = WolfCompanion.getRosterData()

    -- Write the full IsoPlayer payload before registering the actor or committing
    -- its roster record. On failure, remove the unpersisted shell so no companion
    -- or family hooks can adopt a character that cannot survive a reload.
    local savePath = WolfCompanion.getMemberSavePath(id)
    if not savePath then
        WolfCompanion.log("ERROR - new companion was not persisted; invalid generated id: " .. tostring(id))
        pcall(function() member:removeFromWorld() end)
        pcall(function() member:removeFromSquare() end)
        return nil
    end
    local saved, saveErr = pcall(function()
        member:save(savePath)
    end)
    if not saved then
        WolfCompanion.log("ERROR - new companion creation rolled back; save failed for "
            .. tostring(id) .. " at " .. tostring(savePath) .. ": " .. tostring(saveErr))
        pcall(function() member:removeFromWorld() end)
        pcall(function() member:removeFromSquare() end)
        return nil
    end

    -- Register only after the full character payload has been persisted. This
    -- prevents an unsaved shell from becoming visible to companion/family hooks.
    WolfCompanion.registerMember(member)

    table.insert(data.members, {
        id = id,
        x = x,
        y = y,
        z = z,
        forename = forename,
        surname = surname
    })
    ModData.transmit(WolfCompanion.ROSTER_KEY)

    WolfCompanion.log("created and saved companion: " .. tostring(id))

    -- v25c1: optional post-create hook used by WolfBond new-save spouse onboarding.
    -- This is intentionally passive unless a module has registered a handler.
    if WolfCompanion.onCompanionCreated then
        local ok, err = pcall(function()
            WolfCompanion.onCompanionCreated(member, id, source or "creator_accept")
        end)
        if not ok then
            WolfCompanion.log("onCompanionCreated hook failed: " .. tostring(err))
        end
    end
    return member
end

function WolfCompanionCharacterCreation:cancel()
    if self.tddupPregame then return WolfCompanion.Pregame.cancel(self) end
    self:removeFromUIManager()
    WolfCompanionCharacterCreation.instance = nil

    if UIManager.getSpeedControls() and not IsoPlayer.allPlayersDead() then
        setShowPausedMessage(true)
        UIManager.getSpeedControls():SetCurrentGameSpeed(1)
    end

    WolfCompanion.log("creator cancelled")

    if WolfCompanion.onCompanionCreatorCancelled then
        local ok, err = pcall(function()
            WolfCompanion.onCompanionCreatorCancelled("creator_cancel")
        end)
        if not ok then
            WolfCompanion.log("onCompanionCreatorCancelled hook failed: " .. tostring(err))
        end
    end
end

function WolfCompanionCharacterCreation:createChildren()
    local w = self:getWidth()
    local h = self:getHeight()

    self.charCreationMain = WolfCompanionCharacterCreationMain:new(0, 0, w, h)
    self.charCreationMain:initialise()
    self.charCreationMain:setAnchorRight(true)
    self.charCreationMain:setAnchorLeft(true)
    self.charCreationMain:setAnchorBottom(true)
    self.charCreationMain:setAnchorTop(true)
    self.charCreationMain.backgroundColor = { r = 0, g = 0, b = 0, a = 0.8 }
    self.charCreationMain.borderColor = { r = 1, g = 1, b = 1, a = 0.5 }

    self.charCreationProfession = WolfCompanionCharacterCreationProfession:new(0, 0, w, h)
    self.charCreationProfession:initialise()
    self.charCreationProfession:setAnchorRight(true)
    self.charCreationProfession:setAnchorLeft(true)
    self.charCreationProfession:setAnchorBottom(true)
    self.charCreationProfession:setAnchorTop(true)
    self.charCreationProfession.backgroundColor = { r = 0, g = 0, b = 0, a = 0.8 }
    self.charCreationProfession.borderColor = { r = 1, g = 1, b = 1, a = 0.5 }

    self:addChild(self.charCreationMain)
    self:addChild(self.charCreationProfession)

    MainScreen.instance.desc = SurvivorFactory.CreateSurvivor()
    MainScreen.instance.avatar = nil
    MainScreen.instance.charCreationProfession = self.charCreationProfession

    self.charCreationMain:create()
    self.charCreationProfession:create()

    self.charCreationMain:setVisible(false)
    self.charCreationProfession:setVisible(false)
end

function WolfCompanionCharacterCreation:new(joypadIndex, joypadData, playerIndex)
    local o = ISPanelJoypad:new(
        0,
        0,
        getCore():getScreenWidth(),
        getCore():getScreenHeight()
    )

    setmetatable(o, self)
    self.__index = self

    o.borderColor.a = 0
    o.joypadIndex = joypadIndex
    o.joypadData = joypadData
    o.playerIndex = playerIndex
    o:setUIName("WolfCompanionCharacterCreation")

    WolfCompanionCharacterCreation.instance = o
    return o
end

function WolfCompanion.openRecruitCreator()
    if WolfCompanion.countCreatedCompanions() >= (WolfCompanion.Config.maxCreatedCompanions or 1) then
        WolfCompanion.log("creator blocked; already have one created companion")
        return false
    end

    if WolfCompanionCharacterCreation.instance then return false end
    if WolfCompanion.Pregame and WolfCompanion.Pregame.trySpawn() then return true end

    if UIManager.getSpeedControls() and not IsoPlayer.allPlayersDead() then
        setShowPausedMessage(false)
        UIManager.getSpeedControls():SetCurrentGameSpeed(0)
    end

    local ui = WolfCompanionCharacterCreation:new(nil, nil, 0)
    ui:initialise()
    ui:addToUIManager()
    ui.charCreationProfession:setVisible(true)

    WolfCompanion.log("opened full companion creator")
    return true
end

require "WolfCompanion/WolfCompanion_Pregame"
