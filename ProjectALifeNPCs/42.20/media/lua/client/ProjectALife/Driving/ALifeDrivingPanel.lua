require "ProjectALife/Core/ALifeVersion"
require "ProjectALife/Admin/ALifeAdminConsole"
require "ISUI/ISCollapsableWindow"
require "ISUI/ISPanel"
require "ISUI/ISButton"
require "ISUI/ISLabel"
require "ISUI/ISTextEntryBox"
require "ISUI/ISComboBox"
require "ISUI/ISScrollingListBox"
require "ISUI/ISRichTextPanel"
require "ISUI/Maps/ISMapDefinitions"

require "ProjectALife/Driving/ALifeDrivingDemoClient"
require "ProjectALife/Driving/ALifeDrivingCarMode"
require "ProjectALife/Driving/ALifeCarHullHealth"
require "ProjectALife/Driving/ALifeDrivingRoute"
local Seats=require "ProjectALife/Driving/ALifeDrivingSeats"
local Panel = { route={}, vehicles={}, selected=0, destinationMode=false }
ProjectALife.DrivingPanel = Panel
local Client = ProjectALife.DrivingDemoClient
local Route = ProjectALife.DrivingRoute
local Canvas = ISPanel:derive("ALifeDrivingCanvas")
local ScrollPanel = ISPanel:derive("ALifeDrivingScrollPanel")
Panel.ScrollPanel=ScrollPanel

function ScrollPanel:prerender()
    ISPanel.prerender(self)
    self:setStencilRect(0,0,self.width,self.height)
end

function ScrollPanel:render()
    self:clearStencilRect()
    self:repaintStencilRect(0,0,self.width,self.height)
end

function Panel.setEditing(value)
    Panel.routeEditing=value==true
    if Panel.editButton then Panel.editButton:setTitle(Panel.routeEditing and "Done editing" or "Edit route") end
    if Panel.list then
        Panel.list.borderColor=Panel.routeEditing and {r=1,g=0.2,b=0.16,a=1} or {r=0.3,g=0.36,b=0.42,a=1}
    end
    if Panel.canvas then Panel.canvas.dragging=nil end
end

function Panel.npcOccupants(car)
    local count=0
    local mp=ProjectALife.DrivingMultiplayer
    local remote=mp and mp.remote[car:getId()]
    local F=ProjectALife.DrivingFleet
    if remote then
        for _,spec in ipairs(remote.crew) do
            local member=remote.members and remote.members[spec.uid]
            local npc=car:getCharacter(spec.seat) or member and member.npc
            if F.occupant(car,spec,npc) then count=count+1 end
        end
        return count
    end
    for seat=0,car:getMaxPassengers()-1 do
        local npc=car:getCharacter(seat)
        local data=npc and npc:getModData()
        if data and F.occupant(car,{uid=data.ProjectALifeUID,generation=data.ProjectALifeGeneration,seat=seat},npc) then count=count+1 end
    end
    return count
end

function Panel.active()
    return Panel.vehicleId and Client.sessions[Panel.vehicleId] or nil
end

function Panel.observeRoute(remote)
    if not remote.route then return end
    local id=remote.vehicleId
    local state=Panel.vehicles[id] or {selected=0,destinationMode=false}
    local route={}
    for i,p in ipairs(remote.route) do route[i]=Route.point(p) end
    state.route,state.selected=route,math.min(state.selected or 0,#route)
    Panel.vehicles[id]=state
    if Panel.vehicleId==id then
        Panel.route,Panel.selected=route,state.selected
        Panel.setEditing(false)
        Panel.refreshList()
    end
end

function Panel.linkedCount(car)
    local id=car:getId()
    local mp=ProjectALife.DrivingMultiplayer
    local binding=Client.bindings[id] or mp and mp.remote[id]
    return binding and #(binding.crew or {}) or 0
end

function Panel.carStyle(car,occupants)
    local id=car:getId()
    local mp=ProjectALife.DrivingMultiplayer
    local remote=mp and mp.remote[id]
    if remote and remote.phase=="unloaded" or Client.sleeping and Client.sleeping[id] then
        return 1,0.55,0.15,"Reconnecting"
    end
    if remote and remote.recoverable then return 1,0.3,0.3,"Crew needs attention" end
    if ProjectALife.DrivingCarMode.player(id) then return 0.3,0.8,1,"Player drives" end
    if remote then return 0.7,0.5,1,"Owner: "..remote.controllerName end
    if Client.sessions[id] then return 0.25,0.95,0.65,"Owner: you" end
    if Panel.linkedCount(car)>0 then return 0.25,0.95,0.65,"NPC crew linked" end
    if occupants>0 then return 0.25,0.95,0.65,"NPC crew aboard" end
    return 0.65,0.7,0.75,nil
end

function Panel.editable()
    local mp=ProjectALife.DrivingMultiplayer
    if mp and mp.foreign(Panel.vehicleId) then Client.message(mp.notice(Panel.vehicleId)) return false end
    if Panel.modal then return false end
    if not Panel.routeEditing then Client.message("Turn on Edit route to change waypoints.") return false end
    if not Panel.vehicleId then Client.message("Select a car dot on the map first.") return false end
    local s=Panel.active()
    if s and (s.phase~="seated" or s.drivePending or s.parkPending) then
        Client.message("Stop this car before editing its route.") return false
    end
    return true
end

function Panel.saveVehicle()
    if not Panel.vehicleId then return end
    if Panel.saveTuningDraft then Panel.saveTuningDraft() end
    local state=Panel.vehicles[Panel.vehicleId] or {}
    state.route,state.selected,state.destinationMode=Panel.route,Panel.selected,Panel.destinationMode
    Panel.vehicles[Panel.vehicleId]=state
end

function Panel.selectVehicle(id)
    if Panel.modal and id then return end
    Panel.saveVehicle()
    local state=id and Panel.vehicles[id] or {route={},selected=0}
    if id then Panel.vehicles[id]=state end
    Panel.vehicleId,Panel.route,Panel.selected,Panel.destinationMode=id,state.route,state.selected,state.destinationMode==true
    Panel.selectionNotice=nil
    Panel.setEditing(false)
    Panel.session=Client.sessions[id]
    if Panel.modeButton then Panel.modeButton:setTitle(Panel.destinationMode and "Mode: destination" or "Mode: checkpoints") end
    if Panel.canvas then Panel.canvas.dragging=nil Panel.canvas.pan=nil end
    if Panel.session and Panel.session.phase~="seated" then Panel.sync(Panel.session) end
    Panel.refreshList()
    if Panel.loadTuning then Panel.loadTuning() end
    if not id and Panel.modal then Panel.closeCrew() end
end

function Panel.clearUnloadedSelection()
    local id=Panel.vehicleId
    if not id then return end
    if getVehicleById(id) then
        local it=getCell():getVehicles():iterator()
        while it:hasNext() do if it:next():getId()==id then return end end
    end
    Panel.selectVehicle(nil)
    Panel.selectionNotice="Car "..id.." unloaded; selection cleared. Use Center on me to choose a nearby car."
end

function Panel.centerOnMe()
    if Panel.modal or not Panel.canvas then return end
    local player=getSpecificPlayer(0)
    if not player then return end
    Panel.clearUnloadedSelection()
    Panel.setEditing(false)
    Panel.canvas.pan=nil
    Panel.centerX,Panel.centerY=player:getX(),player:getY()
    Panel.canvas.mapAPI:centerOn(Panel.centerX,Panel.centerY)
    Panel.updateButtons()
end

function Panel.refreshList()
    if not Panel.list then return end
    Panel.list:clear()
    for i,p in ipairs(Panel.route) do Panel.list:addItem(string.format("%d%s: %.1f, %.1f",i,p.kind=="dismount" and " [Dismount]" or "",p.x,p.y),i) end
    Panel.list.selected=Panel.selected
    local p=Panel.route[Panel.selected]
    Panel.xField:setText(p and tostring(p.x) or "")
    Panel.yField:setText(p and tostring(p.y) or "")
    Panel.updatePointTypes()
    Panel.saveVehicle()
end

function Panel.updatePointTypes()
    if not Panel.waypointButton then return end
    local p=Panel.route[Panel.selected]
    local dismount=p and p.kind=="dismount"
    for _,entry in ipairs({{Panel.waypointButton,not dismount},{Panel.dismountButton,dismount==true}}) do
        local enabled=entry[1].enable
        Panel.tabStyle(entry[1],entry[2])
        entry[1]:setEnable(enabled~=false)
    end
end

function Panel.sync(s)
    local id=s.vehicle:getId()
    local state=Panel.vehicles[id] or {route={},selected=0,destinationMode=false}
    Panel.vehicles[id]=state
    if not s.route or (s.trip or 0)==0 and not s.handoffAssigned or s.exitAt then return end
    if state.clearRequested then
        if s.phase=="seated" then state.clearRequested=nil end
        return
    end
    local selected=state.route[state.selected or 0]
    state.route={} state.selected=0
    for i,p in ipairs(s.route) do
        state.route[i]=Route.point(p)
        if selected and selected.x==p.x and selected.y==p.y then state.selected=i end
    end
    if state.selected==0 and #state.route>0 then state.selected=1 end
    if Panel.vehicleId==id then
        Panel.route,Panel.selected=state.route,state.selected
        if Panel.canvas then Panel.canvas.dragging=nil end
        Panel.refreshList()
    end
end

function Panel.bind(s)
    if Panel.vehicleId==s.vehicle:getId() then Panel.session=s end
    Panel.sync(s)
end

function Panel.add(x,y)
    if Panel.modal then return end
    if not Panel.routeEditing then Client.message("Select a car, then turn on Edit route to add waypoints.") return end
    if not Panel.vehicleId then Client.message("Select a car dot before drawing its route.") return end
    if not Route.finite(x) or not Route.finite(y) then Client.message("Enter numeric X and Y coordinates.") return end
    local s=Panel.active()
    if s and s.phase=="driving" and not s.braking then
        ProjectALife.DrivingFleet.focus(Client,s,Client.appendRoute,{{x=x,y=y}}) return
    end
    if not Panel.editable() then return end
    if Panel.destinationMode then Panel.route={} end
    if #Panel.route>=Route.maxPoints then Client.message("Maximum 20 waypoints.") return end
    Panel.route[#Panel.route+1]={x=x,y=y} Panel.selected=#Panel.route
    Panel.refreshList()
end

function Panel.setWaypointType(kind)
    if not Panel.editable() then return end
    local p=Panel.route[Panel.selected]
    if not p then return end
    p.kind=kind=="dismount" and "dismount" or nil
    Panel.refreshList()
end

function Panel.start()
    if Panel.modal or not Panel.vehicleId then return end
    Panel.updateButtons()
    if Panel.driveIssue then Client.message(Panel.driveIssue) return end
    Panel.setEditing(false)
    Client.startDrive(Panel.vehicleId,Panel.route,Client.tuningValues(Panel.vehicleId).speedKmh)
    Panel.updateButtons()
end

function Panel.deleteSelected()
    if not Panel.editable() then return end
    if not Panel.route[Panel.selected] then Client.message("Select a waypoint first.") return end
    table.remove(Panel.route,Panel.selected)
    Panel.selected=math.min(Panel.selected,#Panel.route)
    Panel.refreshList()
end

function Panel.clearRoute()
    if Panel.modal or not Panel.vehicleId or not Panel.routeEditing then return end
    local s=Panel.active()
    Panel.route={} Panel.selected=0
    if Panel.canvas then Panel.canvas.dragging=nil end
    Panel.refreshList()
    if Client.departures and Client.departures[Panel.vehicleId] or s and s.phase~="seated" then
        Panel.vehicles[Panel.vehicleId].clearRequested=true
        Client.stopVehicle(Panel.vehicleId)
    end
    Client.message("Route cleared for car "..Panel.vehicleId..". Crew remains attached.")
end

function Canvas:instantiate()
    self.javaObject=UIWorldMap.new(self)
    self.mapAPI=self.javaObject:getAPIv3()
    self.mapAPI:setMapItem(MapItem.getSingleton())
    self.javaObject:setX(self.x)
    self.javaObject:setY(self.y)
    self.javaObject:setWidth(self.width)
    self.javaObject:setHeight(self.height)
    self.javaObject:setAnchorLeft(self.anchorLeft)
    self.javaObject:setAnchorRight(self.anchorRight)
    self.javaObject:setAnchorTop(self.anchorTop)
    self.javaObject:setAnchorBottom(self.anchorBottom)
    self:createChildren()
    MapUtils.initDefaultMapData(self)
    self.mapAPI:setBoundsFromWorld()
    MapUtils.initDefaultStreetData(self)
    MapUtils.initDefaultStyleV3(self)
    self.mapAPI:setBoolean("Isometric",false)
    self.mapAPI:setBoolean("HideUnvisited",false)
    self.mapAPI:setBoolean("Players",false)
    self.mapAPI:setBoolean("WorldBounds",false)
    self.mapAPI:setMaxZoom(24)
    self.mapAPI:setZoom(20)
    local player=getSpecificPlayer(0)
    self.mapAPI:centerOn(player:getX(),player:getY())
end

function Canvas:prerender() end

function Canvas:world(x,y)
    return self.mapAPI:uiToWorldX(x,y),self.mapAPI:uiToWorldY(x,y)
end

function Canvas:screen(x,y)
    return self.mapAPI:worldToUIX(x,y),self.mapAPI:worldToUIY(x,y)
end

function Canvas:overControls(x,y)
    local controls=Panel.mapControls
    return controls and x>=controls.x and y>=controls.y and x<=controls.x+controls.width and y<=controls.y+controls.height
end

function Canvas:onMouseDown(x,y)
    if Panel.modal then return true end
    if self:overControls(x,y) then self.dragging=nil self.pan=nil return true end
    Panel.clearUnloadedSelection()
    if not Panel.routeEditing then
        local closest,best=nil,144
        local it=getCell():getVehicles():iterator()
        while it:hasNext() do
            local car=it:next()
            local sx,sy=self:screen(car:getX(),car:getY())
            local d=(sx-x)^2+(sy-y)^2
            if d<best then closest,best=car,d end
        end
        if closest then Panel.selectVehicle(closest:getId()) Panel.updateButtons() end
        return true
    end
    for i,p in ipairs(Panel.route) do
        local sx,sy = self:screen(p.x,p.y)
        if (sx-x)^2+(sy-y)^2 < 100 then
            Panel.selected=i self.dragging=(not Panel.active() or Panel.active().phase=="seated") and i or nil Panel.refreshList() return true
        end
    end
    local wx,wy = self:world(x,y)
    Panel.add(math.floor(wx*10+0.5)/10,math.floor(wy*10+0.5)/10)
    return true
end

function Canvas:onMouseUp(x,y)
    if self:overControls(x,y) then self.dragging=nil return true end
    if self.dragging and Panel.route[self.dragging] and Panel.editable() then
        local wx,wy = self:world(x,y)
        local p=Panel.route[self.dragging]
        p.x,p.y=math.floor(wx*10+0.5)/10,math.floor(wy*10+0.5)/10
        Panel.refreshList()
    end
    self.dragging=nil
    return true
end

function Canvas:onMouseUpOutside() self.dragging=nil end
function Canvas:onMouseWheel(delta)
    if Panel.modal or self:overControls(self:getMouseX(),self:getMouseY()) then return true end
    self.mapAPI:zoomAt(self:getMouseX(),self:getMouseY(),delta)
    return true
end

function Canvas:onRightMouseDown(x,y)
    if Panel.modal or self:overControls(x,y) then return true end
    self.pan={x=x,y=y,cx=self.mapAPI:getCenterWorldX(),cy=self.mapAPI:getCenterWorldY(),zoom=self.mapAPI:getZoomF()}
    self.pan.wx,self.pan.wy=self:world(x,y)
    return true
end

function Canvas:onMouseMove(dx,dy)
    if Panel.modal then return true end
    local pan=self.pan
    if not pan then return false end
    local x,y=self:getMouseX(),self:getMouseY()
    local wx=self.mapAPI:uiToWorldX(x,y,pan.zoom,pan.cx,pan.cy)
    local wy=self.mapAPI:uiToWorldY(x,y,pan.zoom,pan.cx,pan.cy)
    self.mapAPI:centerOn(pan.cx+pan.wx-wx,pan.cy+pan.wy-wy)
    return true
end

function Canvas:onRightMouseUp() self.pan=nil return true end
function Canvas:onRightMouseUpOutside() self.pan=nil return true end
function Canvas:onMouseMoveOutside(dx,dy) return self:onMouseMove(dx,dy) end

function Canvas:drawRect(x,y,w,h,a,r,g,b)
    local right,bottom=math.min(self.width-1,x+w),math.min(self.height-1,y+h)
    x,y=math.max(1,x),math.max(1,y)
    if right>x and bottom>y then ISPanel.drawRect(self,x,y,right-x,bottom-y,a,r,g,b) end
end

function Canvas:drawRectBorder(x,y,w,h,a,r,g,b)
    self:drawRect(x,y,w,1,a,r,g,b)
    self:drawRect(x,y+h-1,w,1,a,r,g,b)
    self:drawRect(x,y,1,h,a,r,g,b)
    self:drawRect(x+w-1,y,1,h,a,r,g,b)
end

function Canvas:drawLine2(x,y,x2,y2,a,r,g,b)
    local dx,dy=x2-x,y2-y
    local first,last=0,1
    local function edge(p,q)
        if p==0 then return q>=0 end
        local t=q/p
        if p<0 then
            if t>last then return false end
            first=math.max(first,t)
        else
            if t<first then return false end
            last=math.min(last,t)
        end
        return true
    end
    if edge(-dx,x-1) and edge(dx,self.width-2-x) and edge(-dy,y-1) and edge(dy,self.height-2-y) then
        ISPanel.drawLine(self,nil,x+first*dx,y+first*dy,x+last*dx,y+last*dy,1,a,r,g,b)
    end
end

function Canvas:drawText(text,x,y,r,g,b,a,font)
    local tm=getTextManager()
    if x>=1 and y>=1 and x+tm:MeasureStringX(font,text)<self.width and y+tm:getFontHeight(font)<self.height then
        ISPanel.drawText(self,text,x,y,r,g,b,a,font)
    end
end

function Panel.linkedNpc(npc)
    local binding=Panel.vehicleId and Client.bindings[Panel.vehicleId]
    local data=npc:getModData()
    for _,spec in ipairs(binding and binding.crew or {}) do
        if spec.uid==data.ProjectALifeUID and spec.generation==data.ProjectALifeGeneration then return spec end
    end
end

function Panel.remoteSeatIndex()
    local seats={}
    local mp=ProjectALife.DrivingMultiplayer
    for _,state in pairs(mp and mp.remote or {}) do
        for _,spec in ipairs(state.crew) do
            if spec.seated and not spec.deathGeneration then seats[spec.uid]=spec.generation end
        end
    end
    return seats
end

function Canvas:drawRoute()
    local car = Panel.vehicleId and getVehicleById(Panel.vehicleId)
    local px,py = self:screen(car and car:getX() or Panel.centerX or 0,car and car:getY() or Panel.centerY or 0)
    for i,p in ipairs(Panel.route) do
        local x,y=self:screen(p.x,p.y)
        self:drawLine2(px,py,x,y,0.9,0.2,0.9,0.7)
        local dismount=p.kind=="dismount"
        self:drawRect(x-4,y-4,8,8,1,dismount and 1 or Panel.selected==i and 1 or 0.2,dismount and 0.35 or 0.9,dismount and 0.7 or 0.7)
        self:drawText(tostring(i)..(dismount and " D" or ""),x+5,y-10,1,1,1,1,UIFont.Small)
        px,py=x,y
    end
    local active=Panel.active()
    if active and active.detourPoints then
        local sx,sy=self:screen(active.vehicle:getX(),active.vehicle:getY())
        for i=active.detourIndex,#active.detourPoints do
            local point=active.detourPoints[i]
            local x,y=self:screen(point.x,point.y)
            self:drawLine2(sx,sy,x,y,1,1,0.45,0.1)
            self:drawRect(x-4,y-4,8,8,1,1,0.45,0.1)
            sx,sy=x,y
        end
    end
    local function dot(obj,r,g,b,size)
        local x,y=self:screen(obj:getX(),obj:getY())
        self:drawRect(x-size/2,y-size/2,size,size,1,r,g,b)
    end
    local vehicles=getCell():getVehicles()
    local vehicleIterator=vehicles:iterator()
    while vehicleIterator:hasNext() do
        local v=vehicleIterator:next()
        local occupants=Panel.npcOccupants(v)
        local r,g,b,owner=Panel.carStyle(v,occupants)
        dot(v,r,g,b,12)
        if v==car then
            local cx,cy=self:screen(v:getX(),v:getY())
            self:drawRectBorder(cx-13,cy-13,26,26,1,1,0.9,0.2)
            self:drawText("Car "..v:getId().." | Linked: "..Panel.linkedCount(v).." | Seated: "..occupants,cx+17,cy-8,1,0.95,0.3,1,UIFont.Small)
            if owner then self:drawText(owner,cx+17,cy+getTextManager():getFontHeight(UIFont.Small),r,g,b,1,UIFont.Small) end
        end
    end
    if car then
        local x,y=self:screen(car:getX(),car:getY())
        local f=car:getForwardVector(Vector3f.new())
        self:drawLine2(x,y,x+f:x()*20,y+f:z()*20,1,1,1,0)
    end
    local zombies=getCell():getZombieList()
    local remoteSeats=Panel.remoteSeatIndex()
    for i=0,zombies:size()-1 do
        local npc=zombies:get(i)
        local data=npc:getModData()
        local owned=data.ProjectALifeOwned==true
        local remoteSeated=owned and data.ProjectALifeUID~=nil and data.ProjectALifeGeneration~=nil and not npc:isDead()
            and remoteSeats[data.ProjectALifeUID]==data.ProjectALifeGeneration
        if not Seats.vehicle(npc) and not remoteSeated then
            local linked=owned and car and Panel.linkedNpc(npc)
            if linked then
                local x,y=self:screen(npc:getX(),npc:getY())
                local cx,cy=self:screen(car:getX(),car:getY())
                self:drawLine2(cx,cy,x,y,0.35,1,0.8,0.2)
                dot(npc,1,0.8,0.2,7)
                self:drawRectBorder(x-6,y-6,12,12,0.9,1,0.8,0.2)
                self:drawText(linked.seat==0 and "Linked driver" or "Linked crew",x+9,y-8,1,0.85,0.35,1,UIFont.Small)
            else dot(npc,owned and 0 or 1,owned and 0.9 or 0.2,owned and 0.9 or 0.2,4) end
        end
    end
    local player=getSpecificPlayer(0)
    if player then dot(player,0.2,0.5,1,5) end
    local obstacle=Panel.active() and Panel.active().obstacle
    if obstacle then
        local x,y=self:screen(obstacle.x,obstacle.y)
        self:drawRectBorder(x-8,y-8,16,16,1,1,0,0)
    end
end

function Canvas:render()
    if Panel.tab~="map" or Panel.window.isCollapsed then return end
    if self.overlayError then return end
    self:setStencilRect(0,0,self.width,self.height)
    local ok,err=pcall(self.drawRoute,self)
    self:clearStencilRect()
    self:repaintStencilRect(0,0,self.width,self.height)
    if not ok then
        self.overlayError=tostring(err)
        Client.message("Map overlay error: " .. self.overlayError .. ". Close and reopen the driving panel to retry.")
    end
end

function Panel.saveButtonStyle(button)
    button.backgroundColor={r=0.08,g=0.32,b=0.16,a=1}
    button.borderColor={r=0.3,g=0.65,b=0.4,a=1}
    button.backgroundColorMouseOver={r=0.12,g=0.42,b=0.22,a=1}
    button.backgroundColorEnabled={r=0.08,g=0.32,b=0.16,a=1}
    button.borderColorEnabled={r=0.3,g=0.65,b=0.4,a=1}
    button:setEnable(button.enable~=false)
end

function Panel.styleList(list)
    list.backgroundColor={r=0.035,g=0.045,b=0.06,a=1}
    list.selectionColor={r=0.12,g=0.34,b=0.52,a=1}
    list.mouseOverHighlightColor={r=0.09,g=0.15,b=0.21,a=1}
    list.textColor={r=0.82,g=0.86,b=0.9,a=1}
    list.selectedTextColor={r=1,g=1,b=1,a=1}
end

function Panel.tabStyle(button,selected)
    button:setEnable(true)
    button.backgroundColor={r=selected and 0.16 or 0.07,g=selected and 0.3 or 0.09,b=selected and 0.43 or 0.12,a=1}
    button.borderColor={r=selected and 0.4 or 0.25,g=selected and 0.65 or 0.3,b=selected and 0.85 or 0.35,a=1}
    button.backgroundColorEnabled=button.backgroundColor
    button.borderColorEnabled=button.borderColor
end

function Panel.plainText(value)
    return tostring(value or ""):gsub("[<>]",""):gsub("[\r\n]"," ")
end

function Panel.updateOverview()
    local id=Panel.vehicleId
    local s=Panel.active()
    local binding=id and Client.bindings[id]
    local car=id and getVehicleById(id)
    local phase,detail,color="SELECT A CAR",Panel.selectionNotice or "Click a large car dot on the map. Center on me finds your current area.","0.65,0.8,1"
    if id then
        phase,detail="NO CREW","Edit NPC attachments, save the crew and add a destination."
        if binding then
            phase,detail="CREW ATTACHED",Panel.boardIssue or "Get in & drive boards the crew and follows your route. Get in car only boards."
            if Panel.boardIssue then phase,color="CREW NEEDS ATTENTION","1,0.8,0.35" end
            if not Panel.boardIssue and (detail:find("Wait until the car stops",1,true) or detail:find("checking that it has stopped",1,true)) then
                detail="Car stopped. Get in car sends the attached crew to their seats."
            end
        end
        if s then
            phase=({approach="BOARDING",boardwait="BOARDING",readywait="STARTING",starting="STARTING",seated="PARKED",
                driving="DRIVING",walkaway="CREW EXITING",exitwait="CREW EXITING",awaywait="CREW EXITING"})[s.phase] or s.phase:upper()
            if s.phase=="seated" then
                detail=s.stopReason or Panel.driveIssue or "Route ready. Press Start drive."
            else detail=s.status or s.navigationStatus or "Crew is following its orders." end
            if s.phase=="driving" then
                local mode=s.driveMode or ""
                if mode=="Precision manoeuvre" and s.driveModeReason then mode=mode..": "..s.driveModeReason end
                detail=(mode~="" and mode.." | " or "")..(s.speedReason or "Following the route.") color="0.45,0.95,0.65"
            end
            if s.terrainWaiting then phase,detail,color="WAITING FOR TERRAIN","Rechecking the route automatically. Move closer if the road ahead is not loaded.","1,0.8,0.35" end
            if s.braking then phase,detail,color="STOPPING",s.stopReason or "Braking with crew aboard.","1,0.8,0.35" end
            if s.escapeActive then phase,detail,color="ESCAPING ATTACK","Crew is driving away from the threat.","1,0.65,0.35" end
            if s.joining or s.joinPending then phase,detail="BOARDING PASSENGERS","Existing crew stays inside while the new passengers approach." end
            if s.detaching then
                phase,detail,color="DETACHING NPC",s.detaching.stage=="walkaway" and "NPC walking clear; other crew stays inside."
                    or s.detaching.reason or "Stopping for one NPC to leave. Route retained.","1,0.8,0.35"
            end
        end
        if Client.pending[id] then phase,detail="WAITING FOR HOST","Confirming this car's command." end
        if Panel.routeEditing and not Panel.boardIssue and (not s or s.phase~="driving") then detail="Editing route. Use the drive button to finish and depart; outside crew boards first." end
        if Client.departures and Client.departures[id] then
            phase,detail,color="BOARDING THEN DRIVING","Crew will depart when everyone is seated. STOP cancels boarding and departure.","0.65,0.8,1"
        end
    end
    local mp=ProjectALife.DrivingMultiplayer
    local remote=mp and mp.remote[id]
    if remote then
        phase,detail,color=remote.phase=="unloaded" and "RECONNECTING" or remote.phase:upper(),mp.notice(id),"0.7,0.5,1"
        if remote.phase=="unloaded" then color="1,0.65,0.25" end
    end
    local U=ProjectALife.DrivingCarMode
    if id and U.player(id) then
        local driver=car and car:getDriver()
        phase,color="PLAYER DRIVES","0.5,0.85,1"
        detail=driver and "You control the car normally. NPC passengers stay aboard; routes are saved for later NPC driving."
            or "Driver seat reserved for a player. Get in car boards NPC passengers only."
        for _,spec in ipairs(binding and binding.crew or {}) do
            if spec.passengerPhase=="approach" then detail="Passengers boarding individually. Keep the car stopped; driving away pauses boarding." break
            elseif spec.passengerStatus then detail=spec.passengerStatus break
            elseif spec.passengerPhase=="exit_pending" or spec.detaching then detail="Passenger exit queued. Stop the car and leave room beside the doors." break end
        end
    end
    local transition=id and Client.modeRequests and Client.modeRequests[id]
    if transition then
        phase,color="CHANGING CAR MODE","1,0.8,0.35"
        detail="To "..U.labels[transition.mode]..": "..transition.status
    end
    local title=(id and "CAR "..id.." | " or "")..phase
    if car then
        local _,_,_,owner=Panel.carStyle(car,Panel.npcOccupants(car))
        if owner then title=title.." | "..owner end
    end
    local metrics=""
    if car then
        metrics=string.format(" <LINE> %.1f / %.0f km/h | %d waypoints",ProjectALife.DrivingDemo.speed(car)*3.6,
            remote and remote.speedKmh or Client.tuningValues(id).speedKmh,remote and remote.carMode~="player" and remote.remaining or #Panel.route)
        local health=ProjectALife.CarHullHealth.read(car)
        if health then metrics=metrics..string.format(" <LINE> Car HP: %d / %d (%.0f%%)",math.ceil(health.current),health.max,100*health.current/health.max) end
    end
    local text="<TEXT> <RGB:"..color.."> "..Panel.plainText(title).." <RGB:0.9,0.92,0.94> "..metrics.." <LINE> "..Panel.plainText(detail)
    if text~=Panel.statusPanel.text then Panel.statusPanel.text=text Panel.statusPanel:paginate() end
    local passengers=ProjectALife.DrivingPassengers
    local current=id and passengers and passengers.currentState(id)
    local crew=current and current.crew or binding and binding.crew or {}
    local rows={"<TEXT> <RGB:0.8,0.85,1> ATTACHED CREW | "..#crew..(car and " / "..(car:getMaxPassengers()-(U.player(id) and 1 or 0))..(U.player(id) and " PASSENGER SEATS" or "") or "").." <RGB:0.9,0.92,0.94>"}
    for _,spec in ipairs(crew) do
        local npc=ProjectALife.DrivingDemo.findNpc(spec.uid,spec.generation)
        local name=ProjectALife.DrivingFleet.name(spec,npc)
        local occupied=ProjectALife.DrivingFleet.occupant(car,spec,npc)
        local state="Not loaded"
        if npc then
            local vehicle=Seats.vehicle(npc)
            state=npc:isDead() and "Dead" or occupied and "In car" or vehicle==car and "Seat body reconnecting" or vehicle and "Other car"
                or s and (s.phase=="approach" or s.phase=="boardwait" or s.joining) and "Approaching" or "Outside"
        end
        if remote and spec.seated and not occupied then state="Host reports seated; body reconnecting" end
        if spec.passengerPhase then state=({seated=occupied and "In car" or "Seat body reconnecting",exit_pending="Exit queued: waiting for stop",approach="Approaching / waiting for stop",walkaway="Walking clear",outside="Outside"})[spec.passengerPhase] or state end
        if remote and remote.boarding and not spec.seated and npc then state="Approaching / reconnecting" end
        if ProjectALife.DrivingFleet.dead(spec,npc) then state="Dead - replace in Edit NPC attachments" end
        if spec.detaching then state="Detaching - waiting for safe exit" end
        if spec.passengerStatus then state=(spec.detaching and "Detaching: " or "")..spec.passengerStatus end
        rows[#rows+1]=" <LINE> "..(spec.seat==0 and "Driver" or "Seat "..tostring((spec.seat or 0)+1))..": "..Panel.plainText(name).." | "..state
    end
    if #crew==0 then rows[#rows+1]=" <LINE> "..(id and "No NPCs linked. Use Edit NPC attachments." or "Select a car to see its driver and passengers.") end
    local crewText=table.concat(rows,"")
    if crewText~=Panel.crewPanel.text then Panel.crewPanel.text=crewText Panel.crewPanel:paginate() end
end

function Panel.updateLogs(force)
    local ui=Panel.logsUI
    if not ui or Panel.tab~="logs" or not ui.live and not force then return end
    local id=Panel.vehicleId
    local lines=ProjectALife.DrivingLog.lines
    local stamp=tostring(id)..":"..tostring(ui.selectedOnly)..":"..#lines..":"..tostring(lines[#lines])
    if stamp==ui.stamp and not force then return end
    ui.stamp=stamp
    local rows={"<TEXT> "..(ui.selectedOnly and id and "Car "..id.." + general" or "All cars").." <LINE> <LINE> "}
    local s=Panel.active()
    if s then
        rows[#rows+1]=Panel.plainText(ProjectALife.DrivingLog.safeSnapshot(s)).." <LINE> "
        rows[#rows+1]="Speed limit: "..Panel.plainText(s.speedReason or s.phase).." | Planner: "..Panel.plainText(s.navigationStatus or "idle").." <LINE> <LINE> "
    end
    local count=0
    for _,line in ipairs(lines) do
        local tagged=line:find("[Car ",1,true)
        if not ui.selectedOnly or not id or not tagged or line:find("[Car "..id.."]",1,true) then
            rows[#rows+1]=Panel.plainText(line).." <LINE> " count=count+1
        end
    end
    if count==0 then rows[#rows+1]="No driving log entries yet." end
    ui.text.text=table.concat(rows,"") ui.text:paginate()
    if ui.live then ui.text:setYScroll(math.min(0,ui.text.height-ui.text:getScrollHeight())) end
end

function Panel.allowed(playerNum)
    local console,probe=ProjectALife.AdminConsole,ProjectALife.DrivingProbe
    playerNum=playerNum or 0
    return console.allowed(playerNum) and console.access(playerNum).ok
        and probe.enabled() and probe.admin(getSpecificPlayer(playerNum))
end

function Panel.close()
    Panel.saveVehicle()
    if Panel.closeSpeedChoices then Panel.closeSpeedChoices() end
    if Panel.closeCrew then Panel.closeCrew() end
    if Panel.window then Panel.window:setVisible(false) end
end

function Panel.show(playerNum)
    if not Panel.allowed(playerNum) then return end
    if Panel.window then
        Panel.canvas.overlayError=nil Panel.updateButtons() Panel.window:setVisible(true)
        if type(Panel.window.bringToTop)=="function" then Panel.window:bringToTop() end
        return Panel.window
    end
    local core=getCore()
    local w,h=math.min(1280,core:getScreenWidth()-32),core:getScreenHeight()-48
    local window=ISCollapsableWindow:new(16,24,w,h)
    window.title=ProjectALife.Version.title("A-Life advanced driving")
    window:initialise() window:setResizable(false) window:addToUIManager() if ProjectALife.UIPos ~= nil then ProjectALife.UIPos.attach(window, "driving") end
    window.backgroundColor={r=0.035,g=0.045,b=0.06,a=0.97}
    Panel.window=window
    window.close=function() Panel.close() end
    local tm=getTextManager()
    local font=UIFont.Small
    local fontH=tm:getFontHeight(font)
    local pad,gap,section=16,8,12
    local controlH=math.max(30,fontH+12)
    local contentW=w-pad*2
    local function measure(text) return tm:MeasureStringX(font,text) end
    local function button(parent,x,y,width,title,fn)
        local b=ISButton:new(x,y,width,controlH,title,Panel,fn)
        b:initialise() parent:addChild(b)
        b.updateTooltip=function(self)
            if not Panel.modal then return ISButton.updateTooltip(self) end
            if self.tooltipUI then self.tooltipUI:setVisible(false) self.tooltipUI:removeFromUIManager() end
        end
        return b
    end
    local function label(parent,x,y,text,height)
        local l=ISLabel:new(x,y,height or fontH,text,0.85,0.88,0.9,1,font,true)
        l:initialise() parent:addChild(l) return l
    end
    local function field(parent,x,y,width,text)
        local f=ISTextEntryBox:new(text,x,y,width,controlH)
        f.font=font
        f:initialise() f:instantiate() parent:addChild(f) return f
    end
    local function rich(parent,x,y,width,height)
        local p=ISRichTextPanel:new(x,y,width,height)
        p:initialise() p.autosetheight=false p.clip=true p.defaultFont=font
        p.marginLeft,p.marginRight,p.marginTop,p.marginBottom=12,28,12,12
        p.backgroundColor={r=0.06,g=0.08,b=0.1,a=0.97}
        p.borderColor={r=0.25,g=0.32,b=0.4,a=1}
        p:addScrollBars() parent:addChild(p) return p
    end
    local function lines(text,width)
        local out,line={},""
        for word in text:gmatch("%S+") do
            local nextLine=line=="" and word or line.." "..word
            if line~="" and measure(nextLine)>width then out[#out+1]=line line=word else line=nextLine end
        end
        if line~="" then out[#out+1]=line end
        return out
    end
    local x,y=pad,window:titleBarHeight()+pad
    local function place(width)
        if x>pad and x+width>w-pad then x=pad y=y+controlH+gap end
        local left,top=x,y
        x=x+width+gap
        return left,top
    end
    local function tool(title,fn,reserve)
        local width=math.max(84,measure(reserve or title)+24)
        local left,top=place(width)
        return button(window,left,top,width,title,fn)
    end
    Panel.attachButton=tool("Edit NPC attachments",Panel.openCrew)
    Panel.inButton=tool("Get in car",function() if not Panel.modal then Client.getIn(Panel.vehicleId) end end)
    Panel.driveButton=tool("Start drive",Panel.start,"Get in & drive")
    Panel.stopButton=tool("STOP",function() if not Panel.modal then Client.stopVehicle(Panel.vehicleId) end end,"Cancel boarding")
    Panel.outButton=tool("Get out of car",function() if not Panel.modal then Client.getOut(Panel.vehicleId) end end)
    Panel.detachButton=tool("Detach crew",function() if not Panel.modal then Client.detachCrew(Panel.vehicleId) end end,"Remove dead crew")
    x,y=pad,y+controlH+gap
    Panel.carModeButtons={}
    for _,mode in ipairs({"player","mixed","npc","attack"}) do
        local selectedMode=mode
        Panel.carModeButtons[mode]=tool(ProjectALife.DrivingCarMode.labels[mode],function()
            if not Panel.modal then Client.setCarMode(Panel.vehicleId,selectedMode) end
        end)
    end
    Panel.cancelModeButton=tool("Cancel mode change",function() if not Panel.modal then Client.setCarMode(Panel.vehicleId,"cancel") end end)
    Panel.rideButton=tool("Enter driver's seat",function()
        if not Panel.modal then Client.ride(Panel.vehicleId,ProjectALife.DrivingCarMode.player(Panel.vehicleId) and 0 or nil) end
    end)
    Panel.repairHealthButton=tool("Repair car HP",function()
        if not Panel.modal then Client.repairCarHealth(Panel.vehicleId) end
    end)
    y=y+controlH+section
    local overviewH=math.max(104+fontH,fontH*(h>=900 and 7 or 5)+24)
    local statusW=math.floor((contentW-section)*0.58)
    Panel.statusPanel=rich(window,pad,y,statusW,overviewH)
    Panel.crewPanel=rich(window,pad+statusW+section,y,contentW-statusW-section,overviewH)
    y=y+overviewH+section
    Panel.mapTab=button(window,pad,y,math.max(84,measure("Map")+24),"Map",function() Panel.switchTab("map") end)
    Panel.tuningTab=button(window,pad+Panel.mapTab.width+gap,y,math.max(84,measure("Tuning")+24),"Tuning",function() Panel.saveVehicle() Panel.switchTab("tuning") end)
    local logsLeft=pad+Panel.mapTab.width+Panel.tuningTab.width+gap*2
    Panel.logsTab=button(window,logsLeft,y,math.max(84,measure("Logs")+24),"Logs",function() Panel.switchTab("logs") end)
    Panel.performanceTab=button(window,logsLeft+Panel.logsTab.width+gap,y,measure("Performance")+24,"Performance",function() Panel.switchTab("performance") end)
    y=y+controlH+gap
    local contentTop=y
    Panel.routeWidgets={}
    for _,text in ipairs(lines("Click a car to select it. Edit route adds waypoints; the drive button starts the route. Right-drag: pan. Wheel: zoom.",contentW)) do
        Panel.routeWidgets[#Panel.routeWidgets+1]=label(window,pad,y,text) y=y+fontH+4
    end
    local canvasTop=y+gap
    local legend=lines("Cars: teal = NPC crew linked or aboard; grey = unlinked; purple = other player; amber = reconnecting; light blue = player drives. Gold: linked crew. Cyan: other NPCs. Blue: you. Green: route. Pink D: dismount. Orange: path. Red: blockers.",contentW)
    local legendY=h-pad-#legend*(fontH+4)
    local canvasHeight=legendY-section-canvasTop
    local sideWidth=math.max(280,measure("20: -99999.9, -99999.9")+56,
        2*(math.max(measure("Add my position"),measure("Delete waypoint"),measure("Dismount point"),measure("Mode: checkpoints"))+24)+gap+40)
    local side=w-pad-sideWidth
    local mapArea=ISPanel:new(pad,canvasTop,side-section-pad,canvasHeight)
    mapArea:initialise() mapArea:instantiate() window:addChild(mapArea) Panel.mapArea=mapArea
    Panel.routeWidgets[#Panel.routeWidgets+1]=mapArea
    local canvas=Canvas:new(0,0,mapArea.width,mapArea.height)
    canvas:initialise() canvas:instantiate() mapArea:addChild(canvas) Panel.canvas=canvas
    Panel.routeWidgets[#Panel.routeWidgets+1]=canvas
    local mapControlW=math.max(measure("Center on me"),measure("Center on car"))+40
    local mapControlH=controlH*2+gap+16
    local controls=ISPanel:new(canvas.width-mapControlW-12,canvas.height-mapControlH-12,mapControlW,mapControlH)
    controls:initialise() controls:instantiate() controls.backgroundColor={r=0.04,g=0.06,b=0.08,a=0.96}
    controls.onMouseDown=function() return true end controls.onMouseUp=controls.onMouseDown
    controls.onRightMouseDown=controls.onMouseDown controls.onRightMouseUp=controls.onMouseDown
    controls.onMouseWheel=controls.onMouseDown controls.onMouseMove=controls.onMouseDown
    mapArea:addChild(controls) Panel.mapControls=controls
    Panel.centerMeButton=button(controls,8,8,mapControlW-16,"Center on me",Panel.centerOnMe)
    Panel.centerMeButton.tooltip="Center on your current position and finish route editing so you can select nearby cars."
    Panel.centerCarButton=button(controls,8,8+controlH+gap,mapControlW-16,"Center on car",function()
        if Panel.modal then return end
        local v=Panel.vehicleId and getVehicleById(Panel.vehicleId)
        if v then canvas.pan=nil canvas.dragging=nil Panel.centerX,Panel.centerY=v:getX(),v:getY() canvas.mapAPI:centerOn(Panel.centerX,Panel.centerY) end
    end)
    Panel.centerCarButton.tooltip="Center on the selected car without changing its route or edit mode."
    local sidebar=ScrollPanel:new(side,canvasTop,sideWidth,canvasHeight)
    sidebar:initialise() sidebar:instantiate()
    sidebar:setScrollChildren(true) sidebar:addScrollBars()
    sidebar.backgroundColor={r=0.06,g=0.07,b=0.08,a=0.95}
    sidebar.onMouseWheel=function(self,delta) self:setYScroll(self:getYScroll()-delta*controlH) return true end
    window:addChild(sidebar) Panel.sidebar=sidebar
    Panel.routeWidgets[#Panel.routeWidgets+1]=sidebar
    local inner=12
    local listY=inner+fontH+controlH*2+gap*3
    local editorH=fontH+4+controlH*4+gap*3
    local listH=math.max(fontH+12,canvasHeight-listY-gap-editorH-inner)
    local overflow=listY+listH+gap+editorH+inner>canvasHeight
    local innerW=sideWidth-inner*2-(overflow and 16 or 0)
    local half=math.floor((innerW-gap)/2)
    label(sidebar,inner,inner,"Route queue")
    Panel.editButton=button(sidebar,inner,inner+fontH+gap,half,"Edit route",function()
        if Panel.modal or not Panel.vehicleId then return end
        Panel.setEditing(not Panel.routeEditing)
        Panel.updateButtons()
    end)
    Panel.editButton.tooltip="The red queue border means route editing is active. New map points are always waypoints. Select one below to make it a dismount point."
    Panel.presetsButton=button(sidebar,inner+half+gap,inner+fontH+gap,innerW-half-gap,"Route presets",Panel.openPresets)
    Panel.presetsButton.tooltip="Save named waypoint routes and load them onto another car. Presets remain after restarting the game."
    Panel.modeButton=button(sidebar,inner,inner+fontH+controlH+gap*2,half,Panel.destinationMode and "Mode: destination" or "Mode: checkpoints",function()
        if not Panel.editable() then return end
        Panel.destinationMode=not Panel.destinationMode
        Panel.modeButton:setTitle(Panel.destinationMode and "Mode: destination" or "Mode: checkpoints")
        if Panel.destinationMode and #Panel.route>1 then Panel.route={Panel.route[#Panel.route]} Panel.selected=1 Panel.refreshList() end
        Client.message(Panel.destinationMode and "Click the map to set one destination. The driver finds the path."
            or "Click to add intermediate checkpoints. The driver finds a path between them.")
    end)
    Panel.modeButton.tooltip="When stopped: choose one destination or a queue of checkpoints. While driving: map clicks append waypoints."
    Panel.addPositionButton=button(sidebar,inner+half+gap,inner+fontH+controlH+gap*2,innerW-half-gap,"Add my position",function() local p=getSpecificPlayer(0) Panel.add(p:getX(),p:getY()) end)
    for _,widget in ipairs({Panel.editButton,Panel.modeButton,Panel.centerMeButton,Panel.centerCarButton}) do
        Panel.routeWidgets[#Panel.routeWidgets+1]=widget
    end
    local list=ISScrollingListBox:new(inner,listY,innerW,listH)
    list:initialise() list:instantiate() list:setFont(font,6)
    Panel.styleList(list)
    list.doRepaintStencil=true
    list.drawBorder=true
    list.onMouseDown=function(self,x,y)
        ISScrollingListBox.onMouseDown(self,x,y)
        Panel.selected=self.selected Panel.refreshList() return true
    end
    sidebar:addChild(list) Panel.list=list
    local row=listY+listH+gap
    label(sidebar,inner,row,"Selected point: type and X / Y")
    row=row+fontH+4
    Panel.waypointButton=button(sidebar,inner,row,half,"Waypoint",function() Panel.setWaypointType(nil) end)
    Panel.dismountButton=button(sidebar,inner+half+gap,row,innerW-half-gap,"Dismount point",function() Panel.setWaypointType("dismount") end)
    Panel.waypointButton.tooltip="The selected point is passed through. New points always use this type. Park the car to change an existing point."
    Panel.dismountButton.tooltip="At the selected point, brake and let the NPC crew out. This changes only this point. Park the car to change an existing point."
    row=row+controlH+gap
    Panel.xField=field(sidebar,inner,row,half,"") Panel.yField=field(sidebar,inner+half+gap,row,innerW-half-gap,"")
    row=row+controlH+gap
    Panel.xyButton=button(sidebar,inner,row,half,"Apply X/Y",function()
        if not Panel.editable() then return end
        local x,y=tonumber(Panel.xField:getText()),tonumber(Panel.yField:getText())
        if not Route.finite(x) or not Route.finite(y) then Client.message("Enter numeric coordinates.") return end
        if Panel.route[Panel.selected] then
            Panel.route[Panel.selected].x,Panel.route[Panel.selected].y=x,y
            Panel.refreshList()
        else Panel.add(x,y) end
    end)
    Panel.saveButtonStyle(Panel.xyButton)
    Panel.deleteButton=button(sidebar,inner+half+gap,row,innerW-half-gap,"Delete waypoint",Panel.deleteSelected)
    row=row+controlH+gap
    local clear=button(sidebar,inner,row,innerW,"Clear entire route",Panel.clearRoute)
    Panel.clearButton=clear
    clear.backgroundColor={r=0.4,g=0.12,b=0.1,a=1}
    clear.tooltip="Delete every waypoint. If driving, also stop the car."
    sidebar:setScrollHeight(row+controlH+inner)
    for i,text in ipairs(legend) do Panel.routeWidgets[#Panel.routeWidgets+1]=label(window,pad,legendY+(i-1)*(fontH+4),text) end
    local contentH=h-pad-contentTop
    Panel.buildTuning(window,pad,contentTop,contentW,contentH)
    Panel.buildPerformance(window,pad,contentTop,contentW,contentH)
    local logs=ISPanel:new(pad,contentTop,contentW,contentH)
    logs:initialise() logs:instantiate() window:addChild(logs)
    logs.backgroundColor={r=0.06,g=0.07,b=0.08,a=0.95}
    local ui={root=logs,live=true,selectedOnly=true}
    Panel.logsUI=ui
    local left=12
    local function logButton(title,fn,reserve)
        local width=measure(reserve or title)+24
        local b=button(logs,left,12,width,title,fn) left=left+width+gap return b
    end
    logButton("Copy driving log",ProjectALife.DrivingLog.copy)
    ui.filter=logButton("This car + general",function()
        if Panel.modal then return end
        ui.selectedOnly=not ui.selectedOnly
        ui.filter:setTitle(ui.selectedOnly and "This car + general" or "All cars")
        Panel.updateLogs(true)
    end)
    ui.pause=logButton("Pause live log",function()
        if Panel.modal then return end
        ui.live=not ui.live ui.pause:setTitle(ui.live and "Pause live log" or "Resume live log")
        if ui.live then Panel.updateLogs(true) end
    end,"Resume live log")
    ui.overhead=button(logs,12,controlH+12+gap,measure("Overhead messages: OFF")+24,
        Client.overheadMessages==false and "Overhead messages: OFF" or "Overhead messages: ON",function()
        if Panel.modal then return end
        Client.overheadMessages=Client.overheadMessages==false
        ui.overhead:setTitle(Client.overheadMessages and "Overhead messages: ON" or "Overhead messages: OFF")
    end)
    ui.overhead.tooltip="Show driving feedback above your character. Turning this off keeps all messages in this log. Lasts for this game session."
    local logTop=controlH*2+24+gap
    ui.text=rich(logs,12,logTop,contentW-24,contentH-logTop-12)
    ui.text.onMouseWheel=function(self,delta)
        ui.live=false ui.pause:setTitle("Resume live log")
        self:setYScroll(math.max(math.min(0,self.height-self:getScrollHeight()),math.min(0,self:getYScroll()-delta*fontH*3)))
        return true
    end
    window.update=function(self)
        if not Panel.allowed(playerNum) then Panel.close() return end
        if not self:isVisible() then return end
        ISCollapsableWindow.update(self)
        local now=getTimestampMs()
        if now>=(self.nextControls or 0) then
            Panel.updateButtons() Panel.updateTuning() Panel.updateOverview() Panel.updateLogs()
            Panel.updatePerformance()
            self.nextControls=now+200
        end
    end
    Panel.setEditing(Panel.routeEditing)
    Panel.refreshList()
    Panel.switchTab(Panel.tab or "map")
    Panel.updateButtons()
    Panel.updateOverview()
    return window
end

require "ProjectALife/Driving/ALifeDrivingCrewPicker"
ProjectALife.installDrivingCrewPicker()
require "ProjectALife/Driving/ALifeDrivingTuningPanel"
ProjectALife.installDrivingTuningPanel()
require "ProjectALife/Driving/ALifeDrivingPerformancePanel"
ProjectALife.installDrivingPerformancePanel()
require "ProjectALife/Driving/ALifeDrivingPresetPanel"
ProjectALife.installDrivingPresetPanel()
return Panel
