CamRecorderEscape={}

function CamRecorderEscape.cancelDialog(panel)
    if panel.no then panel:onClick(panel.no)
    else panel:destroy() end
end

function CamRecorderEscape.attach(panel,close,freeCursor)
    -- Read only while this window is visible and registered with UIManager.
    -- HUDs opt out so aiming/placement keep Viewpoint's mouse look.
    panel.camRecorderCursor=freeCursor~=false
    local previousConsumed=panel.isKeyConsumed
    local previousRelease=panel.onKeyRelease
    function panel:isKeyConsumed(key)
        if key==Keyboard.KEY_ESCAPE and self:getIsVisible() then return true end
        return previousConsumed and previousConsumed(self,key) or false
    end
    function panel:onKeyRelease(key)
        if key==Keyboard.KEY_ESCAPE and self:getIsVisible() then close(self)
        elseif previousRelease then previousRelease(self,key) end
    end
    if panel.setWantKeyEvents then panel:setWantKeyEvents(true) end
end
