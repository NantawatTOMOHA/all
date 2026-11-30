ProjectALife=ProjectALife or {}
local Seats=require "ProjectALife/Driving/ALifeDrivingSeats"

ProjectALife.installDrivingCrewPicker = function()
local P=ProjectALife.DrivingPanel
local C=ProjectALife.DrivingDemoClient
local D=ProjectALife.DrivingDemo
local F=ProjectALife.DrivingFleet

function P.updateButtons()
    if not P.attachButton then return end
    P.clearUnloadedSelection()
    local id=P.vehicleId
    local car=id and getVehicleById(id)
    local s=P.active()
    local binding=id and C.bindings[id]
    local pending=id and C.pending[id]
    local departure=id and C.departures and C.departures[id]
    local available=car~=nil and not pending and not P.modal
    if P.repairHealthButton then
        local health=car and ProjectALife.CarHullHealth.read(car)
        P.repairHealthButton:setEnable(available and health~=nil and health.current<health.max and D.speed(car)<=0.15 or false)
        P.repairHealthButton.tooltip="Debug repair: stop the car, then restore its shared HP and engine. Does not restart the car or reboard the crew."
    end
    local idle=available and not s
    local parked=available and s and s.phase=="seated" and not s.drivePending and not s.parkPending and not s.exitRequested and not s.exitAt and not s.joining and not s.joinPending
    local canEdit=available and s and binding and (not ProjectALife.DrivingDetach.issue(s) or s.detaching~=nil)
    P.attachButton:setEnable(not departure and (idle==true or canEdit==true))
    P.attachButton.tooltip=not car and "Select a loaded car dot first." or canEdit and "Review links or detach one NPC. The car stops before they get out. Park to add passengers."
        or s and "Park the car before editing NPC attachments." or "Edit this car's driver and passengers, or detach all NPCs."
    local canBoard=(idle or parked) and binding~=nil
    local issue
    if canBoard then
        local crew
        if s then crew,issue=F.waitingCrew(s,binding,getSpecificPlayer(0))
        else
            crew,issue=F.crew(getSpecificPlayer(0),car,binding.crew,C.bindings,false)
            if crew then issue=ProjectALife.DrivingMotion.stopIssue(car) end
        end
        canBoard=crew~=nil and issue==nil
    end
    P.boardIssue=issue
    P.inButton:setEnable(canBoard==true and not departure)
    P.inButton.tooltip=issue or "Attached NPCs walk to their assigned seats, then wait inside."
    local seated=available and s and s.phase=="seated" and not s.drivePending and not s.parkPending
    P.driveIssue=not car and "Select a loaded car dot first."
        or P.modal and "Close the open dialog first."
        or departure and "Boarding, then driving. Press STOP to cancel."
        or (pending or s and (s.drivePending or s.parkPending or s.exitAt or s.exitRequested)) and "Wait for this car's current command to finish."
        or s and s.phase=="driving" and "This car is already driving."
        or #P.route==0 and "No waypoints queued. Open Map, choose Edit route and add a destination."
    local boarding
    if not P.driveIssue then P.driveIssue,boarding=F.departure(s,binding,car,getSpecificPlayer(0),C.bindings) end
    P.driveButton:setEnable(P.driveIssue==nil)
    P.driveButton:setTitle(boarding and "Get in & drive" or P.routeEditing and "Done & drive" or "Start drive")
    P.driveButton.tooltip=P.driveIssue or (boarding and "Finish editing, bring all attached crew aboard, then drive this route. STOP cancels both steps."
        or P.routeEditing and "Finish editing and start the engine in one click." or "Start the engine and follow this car's route.")
    P.outButton:setEnable(available and s~=nil and not s.detaching and (s.phase=="seated" or s.phase=="driving") and not s.exitAt and not s.exitRequested and not s.drivePending and not s.parkPending and not s.joining and not s.joinPending or false)
    P.outButton.tooltip="Stop this car, then let the attached crew get out and walk clear."
    P.stopButton:setEnable(car~=nil and not P.modal and departure~=nil or available and s~=nil and not s.stopRequested and not s.braking and not s.exitAt and not s.drivePending or false)
    P.stopButton.tooltip=departure and "Cancel boarding and the queued drive for this car." or "Stop this car and hold automatic attacks. Seated crew stays inside until Start drive or Attack mode is selected."
    P.detachButton:setEnable(idle and binding~=nil or false)
    P.detachButton:setTitle("Detach crew")
    P.detachButton.tooltip="Remove this car's NPC links after the crew has exited."
    local U=ProjectALife.DrivingCarMode
    local playerMode=U.player(id)
    local transition=C.modeRequests and C.modeRequests[id]
    for mode,button in pairs(P.carModeButtons or {}) do
        local selected=U.get(id)==mode
        local attackAllowed=mode~="attack" or ProjectALife.CarAttack.available(C,car,getSpecificPlayer(0))
        button:setEnable(available and not selected and not transition and attackAllowed or false)
        button.backgroundColor=selected and {r=0.13,g=0.35,b=0.5,a=1} or {r=0.05,g=0.06,b=0.08,a=1}
        button.borderColor=selected and {r=0.4,g=0.8,b=1,a=1} or {r=0.3,g=0.35,b=0.4,a=1}
        button.tooltip=mode=="attack" and ProjectALife.CarAttack.tooltip or mode=="player" and "Reserve the driver seat for a player; all linked NPCs ride as passengers. A driver-mode change waits for a safe stop and crew exit."
            or mode=="mixed" and "NPC driver; players may use unreserved passenger seats. Driver-mode changes keep the route and wait for a safe stop."
            or "NPC driver; block new player boarding. Players already inside can stay or leave."
    end
    if U.get(id)=="attack" then
        P.stopButton:setEnable(available or false)
        P.stopButton.tooltip="Cancel Attack mode and stop the car. Crew stays seated."
        if s and s.pursuit and s.pursuit.attack then
            P.driveButton:setEnable(false)
            P.driveButton.tooltip="Chasing a player. Saved waypoints resume when the threat clears or Attack mode is switched off."
        end
    end
    P.cancelModeButton:setEnable(car~=nil and not P.modal and transition~=nil and (not pending or pending.command=="getIn") or false)
    P.cancelModeButton.tooltip="Cancel the requested mode change. Stopping or exiting already begun will finish; driving does not restart automatically."
    P.rideButton:setTitle(playerMode and "Enter driver's seat" or "Ride as passenger")
    P.stopButton:setTitle(playerMode and "Cancel boarding" or "STOP")
    local rideSeat,rideIssue
    if available then rideSeat,rideIssue=ProjectALife.DrivingRiders.seat(getSpecificPlayer(0),car,playerMode and 0 or nil) end
    P.rideButton:setEnable(available and rideSeat~=nil or false)
    P.rideButton.tooltip=rideIssue or (rideSeat and ("Walk to "..(rideSeat==0 and "the driver seat" or "passenger seat "..(rideSeat+1))..". The door is unlocked for entry.") or "Select a loaded car first.")
    if playerMode then
        local waiting,aboard,approaching=false,false,false
        for _,spec in ipairs(binding and binding.crew or {}) do
            local phase=spec.passengerPhase
            if not phase or phase=="outside" then waiting=true end
            if phase=="seated" then aboard=true end
            if phase=="approach" then approaching=true end
        end
        P.boardIssue=nil
        P.inButton:setEnable(available and not transition and waiting and D.speed(car)<=0.15 or false)
        P.inButton.tooltip="Board linked NPC passengers individually. Keep the car stopped; the driver seat stays free for a player."
        P.driveButton:setEnable(false) P.driveButton:setTitle("Player drives")
        P.driveButton.tooltip="Drive normally using the game controls. Saved routes are not followed in Player drives mode."
        P.outButton:setEnable(available and (aboard or approaching) or false)
        P.outButton.tooltip="Queue passenger exits at the next stop. This does not brake a player-driven car."
        P.stopButton:setEnable(available and approaching or false)
        P.stopButton.tooltip="Cancel NPCs still approaching. Seated passengers stay inside; the car stays under player control."
        P.detachButton:setEnable(available and binding and #binding.crew>0 or false)
        P.detachButton.tooltip="Detach all NPCs. Seated passengers wait for a safe stop and walk clear before their links are removed."
    end
    if transition then
        P.attachButton:setEnable(false) P.inButton:setEnable(false) P.driveButton:setEnable(false)
        P.inButton.tooltip=transition.status P.driveButton.tooltip=transition.status
    end
    local editing=P.tab=="map" and available and P.routeEditing
    local editPoints=editing and (not s or seated)
    P.modeButton:setEnable(editPoints or false)
    P.editButton:setEnable(P.tab=="map" and available or false)
    P.xyButton:setEnable(editPoints and P.route[P.selected]~=nil or false)
    P.waypointButton:setEnable(editPoints and P.route[P.selected]~=nil or false)
    P.dismountButton:setEnable(editPoints and P.route[P.selected]~=nil or false)
    P.deleteButton:setEnable(editPoints and P.route[P.selected]~=nil or false)
    P.addPositionButton:setEnable(editing and (not s or seated or s.phase=="driving" and not s.braking) or false)
    P.clearButton:setEnable(editing and #P.route>0 or false)
    P.centerMeButton:setEnable(not P.modal and getSpecificPlayer(0)~=nil)
    P.centerCarButton:setEnable(car~=nil and not P.modal)
    if P.presetsButton then P.presetsButton:setEnable(not P.modal) end
    P.xField:setEnabled(editPoints or false) P.yField:setEnabled(editPoints or false)
    local mp=ProjectALife.DrivingMultiplayer
    if mp and mp.foreign(id) then
        for _,button in ipairs({P.attachButton,P.inButton,P.driveButton,P.outButton,P.stopButton,P.detachButton,
                P.editButton,P.modeButton,P.xyButton,P.waypointButton,P.dismountButton,P.deleteButton,P.addPositionButton,P.clearButton}) do
            button:setEnable(false) button.tooltip=mp.notice(id)
        end
        for _,button in pairs(P.carModeButtons or {}) do button:setEnable(false) button.tooltip=mp.notice(id) end
        P.cancelModeButton:setEnable(false)
        P.xField:setEnabled(false) P.yField:setEnabled(false)
        if mp.remote[id].recoverable then
            P.detachButton:setTitle("Remove dead crew")
            P.detachButton:setEnable(not pending and not P.modal and mp.canRecover(id,getSpecificPlayer(0)))
            P.detachButton.tooltip="Release confirmed dead crew only. Stand within 40 tiles of the stopped car. Route and living crew are kept."
        end
    end
end

function P.closeCrew()
    if not P.modal then return end
    P.modal.shade:setVisible(false)
    local lab = ProjectALife.Experiments
    if lab ~= nil and lab.enabled("driving_modal_release") then P.modal.shade:setCapture(false) end
    P.modal.shade:removeFromUIManager()
    P.modal=nil
    if P.window then P.window:setEnabled(true) end
    P.updateButtons()
end

function P.pickerRows()
    local m=P.modal
    if not m or m.kind=="presets" then return end
    m.list:clear()
    m.list.selected=0
    local car=getVehicleById(m.vehicleId)
    local count=0
    for i,spec in ipairs(m.chosen) do count=count+1 end
    local playerMode=ProjectALife.DrivingCarMode.player(m.vehicleId)
    local capacity=F.capacity(car,C.bindings[m.vehicleId],playerMode,m.adding)
    m.capacity=capacity.limit
    local used=count+(m.adding and not playerMode and capacity.linked or 0)
    local limit=m.capacity+(m.adding and not playerMode and capacity.linked or 0)
    local remaining=math.max(0,m.capacity-count)
    local details={capacity.total.." total seats"}
    if capacity.driver>0 then details[#details+1]="driver reserved for player" end
    if capacity.blocked>0 then details[#details+1]=capacity.blocked.." occupied / blocked by items" end
    if capacity.missing>0 then details[#details+1]=capacity.missing.." not installed" end
    if capacity.noEntry>0 then details[#details+1]=capacity.noEntry.." without usable entry" end
    m.capacityText.text="<TEXT> "..(remaining==0 and "<RGB:1,0.8,0.35> CAR FULL" or "<RGB:0.5,0.85,1> "..remaining.." NPC seat"..(remaining==1 and "" or "s").." available")
        .." | "..used.." / "..limit.." assigned <LINE> <RGB:0.8,0.85,0.9> "..table.concat(details," | ")
    m.capacityText:paginate()
    for _,row in ipairs(m.rows) do
        local selected
        for i,spec in ipairs(m.chosen) do if spec.uid==row.uid then selected=i break end end
        local role=selected==1 and not m.adding and not playerMode and "[Driver] " or selected and "[Passenger] "
            or row.current and m.adding and (row.current.seat==0 and "[Driver] " or "[Passenger] ") or "[ ] "
        local text=role..row.name
        local tm=getTextManager()
        while #text>4 and tm:MeasureStringX(UIFont.Small,text)>m.list.width-36 do text=text:sub(1,-2) end
        row.displayStatus=row.status or "Available"
        row.capacityBlocked=not selected and not row.current and not row.reason and remaining==0
        if row.capacityBlocked then row.displayStatus="Car full - deselect another NPC or free a seat first" end
        while #row.displayStatus>4 and tm:MeasureStringX(UIFont.Small,row.displayStatus)>m.list.width-36 do row.displayStatus=row.displayStatus:sub(1,-2) end
        row.chosen=selected~=nil or m.adding and row.current~=nil
        m.list:addItem(text,row)
        if m.focus and m.focus.uid==row.uid and m.focus.generation==row.generation then m.list.selected=#m.list.items end
    end
    local valid,invalid
    if count>0 then
        if m.adding then valid,invalid=F.addCrew(getSpecificPlayer(0),C.sessions[m.vehicleId],m.chosen,C.bindings)
        else valid,invalid=F.crew(getSpecificPlayer(0),car,m.chosen,C.bindings,true) end
    end
    m.confirm:setEnable(valid~=nil)
    local binding=C.bindings[m.vehicleId]
    local canDetach=car and binding and not C.sessions[m.vehicleId] and not C.pending[m.vehicleId]
    m.detach:setEnable(canDetach==true)
    m.detach.tooltip=canDetach and "Detach every NPC from this car. Its route is kept."
        or binding and "Use Get out of car first, then reopen this editor to detach the crew." or "This car has no saved NPC attachments."
    local detachIssue=ProjectALife.DrivingDetach.issue(C.sessions[m.vehicleId])
    local focused=m.focus and ProjectALife.DrivingDetach.find(binding,m.focus.uid,m.focus.generation)
    local session=C.sessions[m.vehicleId]
    local cancelling=focused and focused.detaching and session and session.detaching and session.detaching.stage=="stopping"
    m.detachOne:setTitle(cancelling and "Cancel detach" or "Detach selected")
    m.detachOne:setEnable(car~=nil and focused~=nil and (not detachIssue or cancelling==true) and not C.pending[m.vehicleId])
    m.detachOne.tooltip=cancelling and "Cancel the pending exit, keep this NPC attached, and move the car before trying again." or detachIssue or (focused and "Apply immediately: stop, detach this NPC, and let them walk clear. The other crew and route stay."
        or "Select an NPC attached to this car.")
    if m.driverButton then m.driverButton:setEnable(not playerMode and not m.adding and m.focus~=nil and not m.focus.reason) end
    local full=remaining==0 and (count>0 and "All NPC seats assigned. Save these attachments, or deselect a row to choose someone else."
        or "No additional NPC seats available. Detach a linked NPC or free an occupied seat first.")
    m.info.text="<TEXT> "..(m.reason or invalid or full or (m.adding and "Current crew stays assigned. Select additional passengers, then Save." or playerMode and "All selected NPCs are passengers; driver seat reserved for a player." or "First selected NPC drives. Save applies your selection."))
    m.info:paginate()
end

function P.pickerRefresh()
    local m=P.modal
    if not m or m.kind=="presets" then return end
    local car=getVehicleById(m.vehicleId)
    m.rows={}
    if m.adding and not C.sessions[m.vehicleId] then
        m.adding=false m.chosen={}
        for _,spec in ipairs(C.bindings[m.vehicleId] and C.bindings[m.vehicleId].crew or {}) do
            m.chosen[#m.chosen+1]={uid=spec.uid,generation=spec.generation}
        end
    end
    if not car then m.reason="Car is no longer loaded. Cancel and move closer." P.pickerRows() return end
    local list=getCell():getZombieList()
    local selected,current,seen={},{},{}
    for _,spec in ipairs(m.chosen) do selected[spec.uid]=true end
    for _,spec in ipairs(C.bindings[m.vehicleId] and C.bindings[m.vehicleId].crew or {}) do current[spec.uid]=spec end
    for i=0,list:size()-1 do
        local npc=list:get(i)
        local data=npc:getModData()
        if data.ProjectALifeOwned and type(data.ProjectALifeUID)=="string" then
            local dist=D.distance(npc,car)
            if dist<=F.attachRadius or selected[data.ProjectALifeUID] or current[data.ProjectALifeUID] then
                local linked=current[data.ProjectALifeUID]
                local reason=F.npcIssue(getSpecificPlayer(0),npc,car,false,linked)
                if ProjectALife.DrivingCarMode.player(m.vehicleId) and not F.dead(linked,npc) then
                    if linked or not Seats.vehicle(npc) and not D.member(npc) then reason=nil end
                end
                local assigned=F.assigned(C.bindings,data.ProjectALifeUID,m.vehicleId)
                local occupied=Seats.vehicle(npc)
                local where=occupied and (occupied==car and "In car" or "In car "..occupied:getId()) or "Outside"
                local status=linked and "This car "..m.vehicleId.." | "..where
                    or assigned and "Attached to car "..assigned.." | "..where
                    or occupied and "In car "..occupied:getId().." | Not attached here"
                    or reason or string.format("Available | %.0f tiles away",dist)
                if assigned then reason="Attached to car "..assigned..". Detach it there first." end
                if m.adding and linked then
                    reason="Linked to this car ("..m.vehicleId.."). Use Detach selected to let only this NPC out."
                    if linked.detaching then
                        status="This car "..m.vehicleId.." | Detaching: waiting for safe exit"
                        reason="Detach queued. Waiting for the car to stop and the door to be clear."
                    end
                end
                if dist>F.attachRadius and not (linked and (m.adding or ProjectALife.DrivingCarMode.player(m.vehicleId))) then
                    reason="Move this NPC within 40 tiles to change the crew selection."
                    status=(linked and "This car "..m.vehicleId.." | " or "")..string.format("Too far to edit: %.0f tiles",dist)
                end
                if F.dead(linked,npc) then
                    status=(linked and "This car "..m.vehicleId.." | " or "").."Dead"
                    reason="Dead NPC. Remove this selection and save a living driver, or use Detach selected. Other crew and route stay."
                end
                local name=ProjectALife.DrivingProbe.read(npc,"getFullName")
                if type(name)~="string" or name=="" then name=(data.ProjectALifeDrivingTest and "Test trooper " or "NPC ")..data.ProjectALifeUID:sub(-12) end
                seen[data.ProjectALifeUID]=true
                m.rows[#m.rows+1]={uid=data.ProjectALifeUID,generation=data.ProjectALifeGeneration,name=name,distance=dist,reason=reason,status=status,current=linked}
            end
        end
    end
    for uid,spec in pairs(current) do
        if not seen[uid] then
            local dead=F.dead(spec)
            m.rows[#m.rows+1]={uid=uid,generation=spec.generation,name=F.name(spec),distance=math.huge,current=spec,
                status="This car "..m.vehicleId..(dead and " | Dead" or " | Not loaded (death not confirmed)"),
                reason=dead and "Dead NPC. Save a living driver to replace it, or use Detach selected. Other crew and route stay."
                    or "Not loaded; death is not confirmed. Keep this link to wait, or remove its selection and save a replacement."}
        end
    end
    table.sort(m.rows,function(a,b)
        if (a.current~=nil)~=(b.current~=nil) then return a.current~=nil end
        if a.distance~=b.distance then return a.distance<b.distance end return a.uid<b.uid
    end)
    if m.focus then
        local uid=m.focus.uid m.focus=nil
        for _,row in ipairs(m.rows) do if row.uid==uid then m.focus=row break end end
    end
    m.reason=#m.rows==0 and "No loaded A-Life NPCs within 40 tiles of this car. Move the car or nearby NPCs closer, then Refresh." or nil
    P.pickerRows()
end

function P.pickerChoose(row,driver)
    local m=P.modal
    if not m or m.kind=="presets" or not row then return end
    m.focus=row m.reason=row.reason
    local found
    for i,spec in ipairs(m.chosen) do if spec.uid==row.uid then found=i break end end
    if row.reason and (not found or driver) then P.pickerRows() return end
    if not found and #m.chosen>=m.capacity then
        m.reason="Car full. Deselect a selected NPC to replace them, or free a seat. Your selection has not changed."
        P.pickerRows() return
    end
    if found then table.remove(m.chosen,found) end
    m.reason=nil
    if driver and not m.adding then table.insert(m.chosen,1,{uid=row.uid,generation=row.generation})
    elseif not found then m.chosen[#m.chosen+1]={uid=row.uid,generation=row.generation} end
    P.pickerRows()
end

function P.openCrew()
    if P.modal or not P.vehicleId or C.pending[P.vehicleId] or not getVehicleById(P.vehicleId) then return end
    local active=P.active()
    if active and ProjectALife.DrivingDetach.issue(active) and not active.detaching then return end
    if P.closeSpeedChoices then P.closeSpeedChoices() end
    if P.canvas then P.canvas.pan=nil P.canvas.dragging=nil end
    local core=getCore()
    local fontH=getTextManager():getFontHeight(UIFont.Small)
    local shade=ISPanel:new(0,0,core:getScreenWidth(),core:getScreenHeight())
    shade:initialise() shade:instantiate() shade.backgroundColor={r=0,g=0,b=0,a=0.75}
    shade.onMouseDown=function() return true end shade.onMouseUp=shade.onMouseDown
    shade.onRightMouseDown=shade.onMouseDown shade.onRightMouseUp=shade.onMouseDown shade.onMouseWheel=shade.onMouseDown
    shade.onMouseMove=shade.onMouseDown shade.onMouseDoubleClick=shade.onMouseDown
    shade:setCapture(true) shade:addToUIManager()
    local width,height=math.min(1000,shade.width-48),math.min(math.max(880,fontH*24+240),shade.height-48)
    local dialog=ISPanel:new((shade.width-width)/2,(shade.height-height)/2,width,height)
    dialog:initialise() dialog:instantiate() dialog.backgroundColor={r=0.08,g=0.09,b=0.1,a=1}
    shade:addChild(dialog)
    local m={vehicleId=P.vehicleId,shade=shade,dialog=dialog,chosen={},rows={},adding=active~=nil}
    P.modal=m
    local binding=C.bindings[P.vehicleId]
    if not m.adding then
        for _,spec in ipairs(binding and binding.crew or {}) do
            if F.dead(spec,D.findNpc(spec.uid,spec.generation)) then m.removedDead=true
            else m.chosen[#m.chosen+1]={uid=spec.uid,generation=spec.generation} end
        end
    end
    local controlH=math.max(30,fontH+12)
    local title=ISLabel:new(16,16,fontH,"Edit NPC attachments | Car "..P.vehicleId,1,1,1,1,UIFont.Small,true)
    title:initialise() dialog:addChild(title)
    local help=ISRichTextPanel:new(16,24+fontH,width-32,fontH*2+12)
    help:initialise() help.autosetheight=false help.clip=true help.defaultFont=UIFont.Small
    help.marginLeft,help.marginRight,help.marginTop,help.marginBottom=0,0,0,0
    help.text=ProjectALife.DrivingCarMode.player(m.vehicleId) and "<TEXT> Player drives: all selected NPCs use passenger seats. Save adds or edits links; Get in car boards them. Use Detach selected for an NPC already aboard; they leave at a safe stop."
        or m.adding and "<TEXT> Select a linked NPC, then Detach selected to stop and let them out. Other crew stays inside. Park to select extra passengers, Save crew attachments, then Get in car."
        or m.removedDead and "<TEXT> Dead crew excluded from this draft. The first living selection drives. Save crew attachments confirms the replacement; Cancel keeps the saved links."
        or "<TEXT> Click rows to select or remove NPCs, including missing crew. The first selected NPC drives. Save crew attachments applies edits; Cancel discards them."
    help:paginate() help:addScrollBars() dialog:addChild(help)
    local bottom=height-16-controlH
    local actionsY=bottom-controlH-12
    local infoH=fontH*2+12
    local capacityText=ISRichTextPanel:new(16,help.y+help.height+12,width-32,fontH*2+16)
    capacityText:initialise() capacityText.autosetheight=false capacityText.clip=true capacityText.defaultFont=UIFont.Small
    capacityText.marginLeft,capacityText.marginRight,capacityText.marginTop,capacityText.marginBottom=8,8,4,4
    capacityText:addScrollBars() dialog:addChild(capacityText) m.capacityText=capacityText
    local listTop=capacityText.y+capacityText.height+12
    local list=ISScrollingListBox:new(16,listTop,width-32,actionsY-16-infoH-listTop)
    list:initialise() list:instantiate() list:setFont(UIFont.Small,8) list.itemheight=fontH*2+20
    P.styleList(list)
    list.doDrawItem=function(self,y,item,alt)
        local height=item.height or self.itemheight
        if height<=0 or y+self:getYScroll()+height<0 or y+self:getYScroll()>=self.height then return y+height end
        local chosen=item.item.chosen
        local color=chosen and self.selectionColor or self.backgroundColor
        if not chosen and self.mouseoverselected==item.index and self:isMouseOver() and not self:isMouseOverScrollBar() then
            color=self.mouseOverHighlightColor
        end
        self:drawRect(0,y,self.width,height-1,color.a,color.r,color.g,color.b)
        self:drawRectBorder(0,y,self.width,height,0.35,0.3,0.36,0.42)
        if chosen then self:drawRect(0,y,3,height-1,1,0.4,0.8,1) end
        if self.selected==item.index then self:drawRectBorder(1,y+1,self.width-2,height-2,1,0.55,0.82,1) end
        local text=chosen and self.selectedTextColor or item.item.capacityBlocked and {r=0.55,g=0.6,b=0.65,a=1} or self.textColor
        self:drawText(item.text,15,y+8,text.r,text.g,text.b,text.a,UIFont.Small)
        self:drawText(item.item.displayStatus,15,y+fontH+12,item.item.current and 1 or 0.7,0.8,item.item.current and 0.35 or 0.85,1,UIFont.Small)
        return y+height
    end
    dialog:addChild(list) m.list=list
    list.onMouseDown=function(self,x,y)
        ISScrollingListBox.onMouseDown(self,x,y)
        local item=self.items[self.selected]
        if item then P.pickerChoose(item.item,false) end
        return true
    end
    local info=ISRichTextPanel:new(16,actionsY-8-infoH,width-32,infoH)
    info:initialise() info.autosetheight=false info.clip=true info.defaultFont=UIFont.Small
    info.marginLeft,info.marginRight,info.marginTop,info.marginBottom=0,0,0,0
    info:addScrollBars() dialog:addChild(info) m.info=info
    local x,buttonY=16,actionsY
    local function button(text,fn)
        local w=math.max(88,getTextManager():MeasureStringX(UIFont.Small,text)+24)
        local b=ISButton:new(x,buttonY,w,controlH,text,P,fn)
        b:initialise() dialog:addChild(b) x=x+w+8 return b
    end
    if not ProjectALife.DrivingCarMode.player(m.vehicleId) then m.driverButton=button("Set as driver",function() P.pickerChoose(m.focus,true) end) end
    button("Refresh",P.pickerRefresh)
    m.detachOne=button("Detach selected",function()
        if not P.modal or not m.detachOne.enable or not m.focus then return end
        local row=m.focus
        for i=#m.chosen,1,-1 do if m.chosen[i].uid==row.uid then table.remove(m.chosen,i) end end
        C.detachNpc(m.vehicleId,row.uid,row.generation)
        P.pickerRefresh()
    end)
    m.detach=button("Detach all NPCs",function()
        if not P.modal or not m.detach.enable or C.sessions[m.vehicleId] or C.pending[m.vehicleId] then return end
        local id=m.vehicleId
        P.closeCrew() C.detachCrew(id) P.updateButtons()
    end)
    m.detach.backgroundColor={r=0.3,g=0.09,b=0.07,a=0.9}
    x,buttonY=16,bottom
    m.confirm=button("Save crew attachments",function()
        if not P.modal or #m.chosen==0 or #m.chosen>m.capacity then return end
        local valid,reason
        if m.adding then valid,reason=F.addCrew(getSpecificPlayer(0),C.sessions[m.vehicleId],m.chosen,C.bindings)
        else valid,reason=F.crew(getSpecificPlayer(0),getVehicleById(m.vehicleId),m.chosen,C.bindings,true) end
        if not valid then m.reason=reason P.pickerRows() return end
        local id,crew=m.vehicleId,m.chosen
        P.closeCrew() C.attachCrew(id,crew) P.updateButtons()
    end)
    P.saveButtonStyle(m.confirm)
    button("Cancel",P.closeCrew)
    P.pickerRefresh()
    P.updateButtons()
end

end
