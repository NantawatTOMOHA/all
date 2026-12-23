require "WolfBondNails/WBNails_Core"

WolfBondNails.MoodleBridge = WolfBondNails.MoodleBridge or {}
WolfBondNails.MoodleBridge.MOODLE_NAME = "WolfBondOvergrownNails"

function WolfBondNails.MoodleBridge.configure(playerNum)
    if not MF or not MF.getMoodle then return end

    local moodle = MF.getMoodle(WolfBondNails.MoodleBridge.MOODLE_NAME, playerNum or 0)
    if not moodle then return end

    if moodle.setThresholds and not moodle.WBNailsConfigured then
        -- Value is 1 - fingernail growth. Bad moodle appears from 85% growth upward.
        moodle:setThresholds(0.01, 0.05, 0.10, 0.15, nil, nil, nil, nil)
        moodle:setChevronCount(0)
        if moodle.setTitle then
            moodle:setTitle(2, 1, getText("Moodles_WolfBondOvergrownNails_Bad_lvl1"))
            moodle:setTitle(2, 2, getText("Moodles_WolfBondOvergrownNails_Bad_lvl2"))
            moodle:setTitle(2, 3, getText("Moodles_WolfBondOvergrownNails_Bad_lvl3"))
            moodle:setTitle(2, 4, getText("Moodles_WolfBondOvergrownNails_Bad_lvl4"))
        end
        if moodle.setDescription then
            moodle:setDescription(2, 1, getText("Moodles_WolfBondOvergrownNails_Bad_desc1"))
            moodle:setDescription(2, 2, getText("Moodles_WolfBondOvergrownNails_Bad_desc2"))
            moodle:setDescription(2, 3, getText("Moodles_WolfBondOvergrownNails_Bad_desc3"))
            moodle:setDescription(2, 4, getText("Moodles_WolfBondOvergrownNails_Bad_desc4"))
        end
        moodle.WBNailsConfigured = true
    end
end

function WolfBondNails.MoodleBridge.onCreatePlayer(playerNum, playerObj)
    if MF and MF.createMoodle and not WolfBondNails.MoodleBridge.created then
        MF.createMoodle(WolfBondNails.MoodleBridge.MOODLE_NAME)
        WolfBondNails.MoodleBridge.created = true
    end
    WolfBondNails.MoodleBridge.configure(playerNum)
end

function WolfBondNails.MoodleBridge.update()
    if not MF or not MF.getMoodle then return end

    WolfBondNails.forEachLocalPlayer(function(playerObj, playerNum)
        WolfBondNails.MoodleBridge.configure(playerNum)
        local moodle = MF.getMoodle(WolfBondNails.MoodleBridge.MOODLE_NAME, playerNum)
        if moodle and moodle.setValue then
            local data = WolfBondNails.updateGrowth(playerObj)
            local value = 1.0
            if data then value = WolfBondNails.clamp(1.0 - ((data.finger or 0) / 100.0), 0.0, 1.0) end
            moodle:setValue(value)
        end
    end)
end

Events.OnCreatePlayer.Add(WolfBondNails.MoodleBridge.onCreatePlayer)
Events.EveryTenMinutes.Add(WolfBondNails.MoodleBridge.update)
