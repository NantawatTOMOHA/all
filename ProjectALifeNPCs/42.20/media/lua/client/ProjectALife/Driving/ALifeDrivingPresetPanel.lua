local Presets=require "ProjectALife/Driving/ALifeDrivingPresets"
local Server=require "ProjectALife/Driving/ALifeDrivingServerPresets"

ProjectALife.installDrivingPresetPanel = function()
local P=ProjectALife.DrivingPanel
local C=ProjectALife.DrivingDemoClient

function P.presetLoadIssue(id)
    local car=id and getVehicleById(id)
    if not car or P.vehicleId~=id then return "Select a loaded car to load this route." end
    local mp=ProjectALife.DrivingMultiplayer
    if mp and mp.foreign(id) then return mp.notice(id) end
    local s=C.sessions[id]
    if C.pending[id] or C.departures and C.departures[id] or s and (s.phase~="seated" or s.braking
            or s.drivePending or s.parkPending or s.exitAt or s.exitRequested or s.joining or s.joinPending or s.detaching) then
        return "Stop this car and finish its current command before loading a route."
    end
    return ProjectALife.DrivingMotion.stopIssue(car)
end

function P.loadPreset(name,id,library)
    local issue=P.presetLoadIssue(id)
    if issue then return nil,issue end
    local route,err=(library or Presets).route(name)
    if not route then return nil,err end
    P.route,P.selected,P.destinationMode=route,1,false
    P.vehicles[id]=P.vehicles[id] or {}
    P.vehicles[id].clearRequested=nil
    P.modeButton:setTitle("Mode: checkpoints")
    P.setEditing(false)
    P.refreshList()
    if P.canvas then
        P.canvas.pan=nil
        P.centerX,P.centerY=route[1].x,route[1].y
        P.canvas.mapAPI:centerOn(P.centerX,P.centerY)
    end
    return true
end

function P.openPresets()
    if P.modal then return end
    if P.closeSpeedChoices then P.closeSpeedChoices() end
    if P.canvas then P.canvas.pan=nil P.canvas.dragging=nil end
    local window=P.window
    local shade=ISPanel:new(window:getAbsoluteX(),window:getAbsoluteY(),window.width,window.height)
    shade:initialise() shade:instantiate() shade.backgroundColor={r=0,g=0,b=0,a=0.75}
    shade.onMouseDown=function() return true end shade.onMouseUp=shade.onMouseDown
    shade.onRightMouseDown=shade.onMouseDown shade.onRightMouseUp=shade.onMouseDown
    shade.onMouseMove=shade.onMouseDown shade.onMouseWheel=shade.onMouseDown
    shade.onMouseDoubleClick=shade.onMouseDown
    shade:setCapture(true) shade:addToUIManager()
    local width,height=math.min(920,window.width-48),math.min(820,window.height-48)
    local dialog=ISPanel:new((shade.width-width)/2,(shade.height-height)/2,width,height)
    dialog:initialise() dialog:instantiate() dialog.backgroundColor={r=0.06,g=0.08,b=0.1,a=1}
    shade:addChild(dialog)
    local m={kind="presets",vehicleId=P.vehicleId,shade=shade,dialog=dialog,scope=Server.available() and "server" or "personal"}
    local function library() return m.scope=="server" and Server or Presets end
    local function writable()
        return m.scope=="personal" and not Presets.error or m.scope=="server" and Server.ready and Server.canEdit and not Server.pending and not Server.dirty
    end
    P.modal=m
    local font=UIFont.Small
    local fontH=getTextManager():getFontHeight(font)
    local controlH=math.max(30,fontH+12)
    local pad,gap=20,12
    local innerW=width-pad*2
    local function label(y,text)
        local item=ISLabel:new(pad,y,fontH,text,0.9,0.94,1,1,font,true)
        item:initialise() dialog:addChild(item) return item
    end
    local function rich(y,h,text)
        local item=ISRichTextPanel:new(pad,y,innerW,h)
        item:initialise() item.autosetheight=false item.clip=true item.defaultFont=font
        item.marginLeft,item.marginRight,item.marginTop,item.marginBottom=0,20,0,0
        item:addScrollBars() item.text=text item:paginate() dialog:addChild(item) return item
    end
    label(pad,"Route presets"..(m.vehicleId and " | Car "..m.vehicleId or " | Library"))
    local tabsY=pad+fontH+gap
    local help=rich(tabsY+controlH+gap,fontH*3+12,
        "<TEXT> Save the current waypoint queue and reuse it on any car. Saved points stay at the same map coordinates, including dismount points. Presets remain after restart; crew and tuning are not included.")
    local actionsY=height-pad-controlH*2-gap
    local infoH=fontH*3+12
    local infoY=actionsY-gap-infoH
    local nameY=infoY-gap-controlH
    label(nameY-fontH-6,"Name for a new preset")
    local entry=ISTextEntryBox:new("",pad,nameY,innerW,controlH)
    entry.font=font entry:initialise() entry:instantiate() dialog:addChild(entry) m.name=entry
    local listTop=help.y+help.height+gap
    local list=ISScrollingListBox:new(pad,listTop,innerW,nameY-fontH-gap*2-listTop)
    list:initialise() list:instantiate() list:setFont(font,8)
    P.styleList(list)
    list.doRepaintStencil=true dialog:addChild(list) m.list=list
    m.info=rich(infoY,infoH,"<TEXT> Select a saved route, or name and save the selected car's current queue.")
    local column=math.floor((innerW-gap*2)/3)
    local function button(col,row,title,fn)
        local b=ISButton:new(pad+(column+gap)*col,actionsY+(controlH+gap)*row,column,controlH,title,P,fn)
        b:initialise() dialog:addChild(b) return b
    end
    local function message(text)
        m.info.text="<TEXT> "..P.plainText(text) m.info:paginate()
    end
    local function refresh(selected)
        list:clear()
        local lib=library()
        local items,err=lib.load()
        m.selected=nil
        for i,item in ipairs(items) do
            local count=0
            for _,point in ipairs(item.points) do if point.kind=="dismount" then count=count+1 end end
            list:addItem(item.name.." | "..#item.points.." points"..(count>0 and " | "..count.." dismount" or ""),item.name)
            if item.name==selected then list.selected=i m.selected=item.name end
        end
        if err then message(err)
        elseif lib.notice then message(lib.notice)
        elseif #items==0 then message("No saved routes yet. Plan a route on the map, then enter a name and Save as new.") end
    end
    local function scope(value)
        m.scope=value m.confirm=nil entry:setText("")
        help.text="<TEXT> "..(value=="server" and "Server routes are shared in this saved world. Only admins can change them. Load copies the route onto this car; existing car queues stay independent."
            or "Personal routes are saved on this computer. Copy to server shares the selected route. Crew and tuning are not included; waypoint coordinates and types are kept.")
        help:paginate() refresh()
    end
    local tabW=math.floor((innerW-gap*2)/3)
    local function tab(col,title,fn)
        local b=ISButton:new(pad+(tabW+gap)*col,tabsY,tabW,controlH,title,P,fn)
        b:initialise() dialog:addChild(b) return b
    end
    m.serverTab=tab(0,"Server routes",function() scope("server") end)
    m.personalTab=tab(1,"Personal routes",function() scope("personal") end)
    m.refresh=tab(2,"Refresh",function()
        if m.scope=="server" then local ok,err=Server.request("list") if not ok then message(err) end
        else Presets.items=nil refresh(m.selected) end
    end)
    local function confirm(action,name)
        local key=action..":"..tostring(name)
        local now=getTimestampMs()
        if m.confirm==key and now<(m.confirmUntil or 0) then m.confirm=nil return true end
        m.confirm,m.confirmUntil=key,now+10000
        message((action=="delete" and "Delete saved preset " or "Replace saved preset ")..name.."? Click the same button again within 10 seconds to confirm.")
        return false
    end
    local function canSave()
        return m.vehicleId and P.vehicleId==m.vehicleId and #P.route>0 and writable()
    end
    m.save=button(0,0,"Save as new",function()
        if not canSave() then message("Select a car with at least one waypoint first.") return end
        local name,err=Presets.name(entry:getText())
        if not name then message(err) return end
        local ok
        ok,err=library().save(name,P.route,false)
        if not ok then message(err) return end
        if m.scope=="server" then message(Server.notice) return end
        refresh(name) message("Saved "..name..". This copy stays unchanged as cars finish their waypoints.")
    end)
    m.save.tooltip="Save the currently displayed queue as a new named route. Reached waypoints are no longer in this queue."
    P.saveButtonStyle(m.save)
    m.replace=button(1,0,"Update saved preset",function()
        if not canSave() or not m.selected then return end
        if not confirm("update",m.selected) then return end
        local name=m.selected
        local ok,err=library().save(name,P.route,true)
        if not ok then message(err) return end
        if m.scope=="server" then message(Server.notice) return end
        refresh(name) message("Updated "..name.." from this car's current queue.")
    end)
    P.saveButtonStyle(m.replace)
    m.delete=button(2,0,"Delete preset",function()
        if not writable() or not m.selected or not confirm("delete",m.selected) then return end
        local ok,err=library().remove(m.selected)
        if not ok then message(err) return end
        if m.scope=="server" then message(Server.notice) return end
        refresh() message("Preset deleted. Routes already loaded onto cars are kept.")
    end)
    m.load=button(0,1,"Load onto car",function()
        if not m.selected then return end
        if #P.route>0 and not confirm("load",m.selected) then
            message("Replace car "..tostring(m.vehicleId).."'s current queue with "..m.selected.."? Click Load onto car again within 10 seconds.") return
        end
        local ok,err=P.loadPreset(m.selected,m.vehicleId,library())
        if not ok then message(err) return end
        local name=m.selected
        P.closeCrew() P.switchTab("map")
        C.message("Loaded "..name.." onto car "..m.vehicleId..". Review the route, then press Drive.")
    end)
    m.copy=button(1,1,"Copy to personal",function()
        if not m.selected then return end
        local points,err=library().route(m.selected)
        if not points then message(err) return end
        local name=entry:getText():match("^%s*(.-)%s*$")
        if name=="" then name=m.selected end
        local destination=m.scope=="server" and Presets or Server
        local ok
        ok,err=destination.save(name,points,false)
        if not ok then message(err) return end
        message(destination==Server and Server.notice or "Copied to personal routes. The server copy is unchanged.")
    end)
    P.saveButtonStyle(m.copy)
    button(2,1,"Close",P.closeCrew)
    list.onMouseDown=function(self,x,y)
        ISScrollingListBox.onMouseDown(self,x,y)
        local row=self.items[self.selected]
        m.selected=row and row.item or nil m.confirm=nil
        local item=m.selected and library().find(m.selected)
        if item then
            local first,last=item.points[1],item.points[#item.points]
            message(string.format("%s | %d points. First: %.1f, %.1f. Last: %.1f, %.1f. Loading replaces the selected car's queue; it does not start driving.",item.name,#item.points,first.x,first.y,last.x,last.y))
        end
        return true
    end
    dialog.update=function(self)
        ISPanel.update(self)
        if P.modal~=m then return end
        Server.poll()
        if m.serverChanged~=Server.changed then
            m.serverChanged=Server.changed
            m.confirm=nil
            if m.scope=="server" then refresh(Server.selected or m.selected)
            elseif Server.pending or Server.notice then message(Server.error or Server.notice) end
        end
        local ready=m.scope=="personal" or Server.ready and not Server.pending and not Server.dirty
        P.tabStyle(m.serverTab,m.scope=="server")
        P.tabStyle(m.personalTab,m.scope=="personal")
        m.serverTab:setEnable(Server.available())
        m.refresh:setEnable(m.scope=="personal" or not Server.pending)
        m.copy:setTitle(m.scope=="server" and "Copy to personal" or "Copy to server")
        m.copy:setEnable(m.selected~=nil and ready and (m.scope=="server" or Server.ready and Server.canEdit and not Server.pending and not Server.dirty))
        m.copy.tooltip="Copy the selected saved route. Enter a name to save the copy under a different name. Existing names are never overwritten."
        local issue=P.presetLoadIssue(m.vehicleId)
        m.load:setEnable(m.selected~=nil and ready and issue==nil)
        m.load.tooltip=issue or "Replace this car's planned route with an independent copy of the selected preset."
        m.save:setEnable(canSave() or false)
        m.replace:setEnable(canSave() and m.selected~=nil or false)
        m.delete:setEnable(m.selected~=nil and writable() or false)
        m.save.tooltip=m.scope=="server" and not Server.canEdit and "Only admins can change server routes." or "Save this car's current queue to the selected library."
    end
    if Server.available() then Server.request("list") end
    scope(m.scope) dialog:update() P.updateButtons()
end

end
