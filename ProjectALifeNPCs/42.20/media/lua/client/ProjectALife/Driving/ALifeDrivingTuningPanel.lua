ProjectALife=ProjectALife or {}

ProjectALife.installDrivingTuningPanel = function()
local P=ProjectALife.DrivingPanel
local C=ProjectALife.DrivingDemoClient
local T=ProjectALife.DrivingTuning
local Row=ISPanel:derive("ALifeDrivingTuningRow")

function Row:prerender()
    local y=self.y+self.parent:getYScroll()
    self.clipTop=math.max(0,-y)
    self.clipHeight=math.max(0,math.min(self.height,self.parent.height-y)-self.clipTop)
    self:setStencilRect(0,self.clipTop,self.width,self.clipHeight)
    ISPanel.prerender(self)
end

function Row:render()
    self:clearStencilRect()
    self:repaintStencilRect(0,self.clipTop,self.width,self.clipHeight)
end

function P.readTuningField(field)
    if field.speedChoices then return tostring(field:getOptionData(field.selected)) end
    return field:getText()
end

function P.writeTuningField(field,value)
    if not field.speedChoices then field:setText(tostring(value)) return end
    if field.expanded then field.expanded=false field:hidePopup() end
    local speed=tonumber(value)
    for i=1,#field.options do
        if field:getOptionData(i)==speed then field:setSelected(i) return end
    end
    if speed then field:addOptionWithData(tostring(speed).." km/h",speed) field:setSelected(#field.options) end
end

function P.closeSpeedChoices()
    local field=P.tuningUI and P.tuningUI.fields.speedKmh
    if field and field.expanded then field.expanded=false field:hidePopup() end
end

function P.copyTuning()
    local ui=P.tuningUI
    if not ui or not P.vehicleId or P.modal then return end
    local values=C.tuningValues(P.vehicleId)
    local lines={"A-Life driving lab "..tostring(ProjectALife.DrivingDemo.version).." | Tuning car "..P.vehicleId,
        "Applied settings:"}
    local dirty=false
    for _,f in ipairs(T.fields) do
        lines[#lines+1]=f.key.."="..tostring(values[f.key])
        if tonumber(P.readTuningField(ui.fields[f.key]))~=values[f.key] then dirty=true end
    end
    if dirty then
        lines[#lines+1]="Unapplied edits shown in panel (not active):"
        for _,f in ipairs(T.fields) do lines[#lines+1]=f.key.."="..P.readTuningField(ui.fields[f.key]) end
    end
    local text=table.concat(lines,"\n")
    local copied=Clipboard and type(Clipboard.setClipboard)=="function" and pcall(Clipboard.setClipboard,text)
    C.message(copied and "Tuning values copied. Paste them into your feedback with Ctrl+V."
        or "Clipboard unavailable; tuning values were not copied.")
    return copied,text
end

function P.saveTuningDraft()
    local ui=P.tuningUI
    if not ui or not ui.vehicleId then return end
    local state=P.vehicles[ui.vehicleId]
    if not state then return end
    local draft={}
    for key,field in pairs(ui.fields) do draft[key]=P.readTuningField(field) end
    state.tuningDraft=draft
end

function P.fillTuning(values)
    if not P.tuningUI then return end
    for key,field in pairs(P.tuningUI.fields) do P.writeTuningField(field,values[key]) end
    P.tuningUI.error=nil
end

function P.loadTuning()
    local ui=P.tuningUI
    if not ui then return end
    ui.vehicleId=P.vehicleId
    local state=P.vehicleId and P.vehicles[P.vehicleId]
    local values=state and state.tuningDraft or C.tuningValues(P.vehicleId)
    P.fillTuning(values)
    P.updateTuning()
end

function P.tuningApplied(id,values)
    local state=P.vehicles[id]
    if state then state.tuningDraft=nil end
    if P.vehicleId==id then
        P.fillTuning(values)
        if P.tuningUI then P.tuningUI.note="Applied to this car. Planner changes may briefly slow it while rebuilding the path." end
    end
end

function P.tuningGroup(group)
    local ui=P.tuningUI
    if not ui then return end
    P.closeSpeedChoices()
    ui.group=group
    for name,widgets in pairs(ui.groups) do
        for _,widget in ipairs(widgets) do widget:setVisible(name==group) widget:setEnabled(name==group) end
        P.tabStyle(ui.groupButtons[name],name==group)
    end
    ui.scroll:setScrollHeight(ui.heights[group]) ui.scroll:setYScroll(0)
end

function P.updateTuning()
    local ui=P.tuningUI
    if not ui then return end
    local id=P.vehicleId
    local active=P.active()
    local pending=id and C.pending[id]
    local current=C.tuningValues(id)
    local dirty=false
    for key,field in pairs(ui.fields) do
        if tonumber(P.readTuningField(field))~=current[key] then dirty=true end
    end
    local available=id~=nil and getVehicleById(id)~=nil and not pending and not P.modal
        and (not active or (active.phase=="driving" or active.phase=="seated") and not active.drivePending and not active.parkPending and not active.exitAt)
    ui.apply:setEnable(available and dirty or false)
    ui.copy:setEnable(id~=nil and not P.modal)
    local text="<TEXT> Car "..tostring(id or "not selected").." | "
        ..(not id and "Select a car on the Map tab first." or pending and "Waiting for host confirmation."
            or dirty and "Unapplied edits. Press Apply to car to use them." or "Showing applied settings.")
        .." <LINE> "..tostring(ui.error or ui.note or "Per-car settings last for this game session. Motion applies live; planner changes rebuild the path.")
    if text~=ui.lastInfo then ui.info.text=text ui.info:paginate() ui.lastInfo=text end
end

function P.applyTuning()
    local ui=P.tuningUI
    if not ui or P.modal or not P.vehicleId then return end
    local values={}
    for key,field in pairs(ui.fields) do values[key]=tonumber(P.readTuningField(field)) end
    local valid,reason,key=T.validate(values)
    if not valid then
        ui.error=reason
        if key then
            P.tuningGroup(T.byKey[key].group)
            ui.scroll:setYScroll(-math.max(0,ui.rows[key].y-12))
        end
        P.updateTuning() return
    end
    ui.error=nil
    P.saveTuningDraft()
    C.applyTuning(P.vehicleId,valid)
    P.updateTuning()
end

function P.switchTab(tab)
    if P.modal then return end
    P.closeSpeedChoices()
    if P.tab=="tuning" then P.saveTuningDraft() end
    if tab~="map" then P.setEditing(false) end
    P.tab=tab
    for _,widget in ipairs(P.routeWidgets or {}) do widget:setVisible(tab=="map") widget:setEnabled(tab=="map") end
    if P.tuningUI then
        P.tuningUI.root:setVisible(tab=="tuning") P.tuningUI.root:setEnabled(tab=="tuning")
        if tab=="tuning" then P.loadTuning() end
    end
    P.tabStyle(P.mapTab,tab=="map") P.tabStyle(P.tuningTab,tab=="tuning")
    if P.performanceUI then
        P.performanceUI.root:setVisible(tab=="performance") P.performanceUI.root:setEnabled(tab=="performance")
        P.tabStyle(P.performanceTab,tab=="performance")
        if tab=="performance" then P.updatePerformance(true) end
    end
    if P.logsUI then
        P.logsUI.root:setVisible(tab=="logs") P.logsUI.root:setEnabled(tab=="logs")
        P.tabStyle(P.logsTab,tab=="logs")
        if tab=="logs" then P.updateLogs(true) end
    end
    P.updateButtons()
    if P.statusPanel then P.updateOverview() end
end

function P.buildTuning(window,x,y,width,height)
    local font=UIFont.Small
    local tm=getTextManager()
    local fh=tm:getFontHeight(font)
    local ch=math.max(30,fh+12)
    local root=ISPanel:new(x,y,width,height)
    root:initialise() root:instantiate() root.backgroundColor={r=0.06,g=0.07,b=0.08,a=0.95}
    window:addChild(root)
    local ui={root=root,fields={},rows={},groups={},heights={},groupButtons={}}
    P.tuningUI=ui
    local left,top=12,12
    local function button(title,fn)
        local w=math.max(84,tm:MeasureStringX(font,title)+24)
        if left+w>width-12 then left=12 top=top+ch+8 end
        local b=ISButton:new(left,top,w,ch,title,P,fn)
        b:initialise() root:addChild(b) left=left+w+8 return b
    end
    ui.apply=button("Apply to car",P.applyTuning)
    P.saveButtonStyle(ui.apply)
    button("Revert edits",function() P.fillTuning(C.tuningValues(P.vehicleId)) ui.note=nil P.updateTuning() end)
    local reset=button("Reset defaults",function() P.fillTuning(T.copy()) ui.note="Defaults loaded into the fields. Press Apply to car to activate them." P.updateTuning() end)
    reset.tooltip="Load the responsive driving defaults into the fields, then Apply to car."
    local preset=button("Smoother preset",function()
        local values=C.tuningValues(P.vehicleId)
        values.cornering,values.lookMax,values.returnKmh=2,6,5.4
        P.fillTuning(values) ui.note="Preset edits: cornering 2, lookahead 6, return speed 5.4. Press Apply to car to test." P.updateTuning()
    end)
    preset.tooltip="Experimental starting point: adjusts three values, keeping other applied settings."
    ui.copy=button("Copy tuning value",P.copyTuning)
    ui.copy.tooltip="Copy this car's applied settings and any unapplied edits for feedback."
    top=top+ch+8 left=12
    for _,name in ipairs({"Motion","Steering","Pathfinding","Obstacles / recovery"}) do
        local group=name
        ui.groupButtons[group]=button(group,function() P.tuningGroup(group) end)
    end
    top=top+ch+8
    local infoH=fh*3+16
    local info=ISRichTextPanel:new(12,top,width-24,infoH)
    info:initialise() info.autosetheight=false info.clip=true info.defaultFont=font
    info.marginLeft,info.marginRight,info.marginTop,info.marginBottom=0,0,0,0
    root:addChild(info) ui.info=info
    top=top+infoH+8
    local scroll=P.ScrollPanel:new(12,top,width-24,height-top-12)
    scroll:initialise() scroll:instantiate()
    scroll:setScrollChildren(true) scroll:addScrollBars()
    scroll.onMouseWheel=function(self,delta)
        P.closeSpeedChoices()
        self:setYScroll(math.max(math.min(0,self.height-self:getScrollHeight()),math.min(0,self:getYScroll()-delta*(ch+fh+20))))
        return true
    end
    scroll.prerender=function(self)
        P.ScrollPanel.prerender(self)
        for group,rows in pairs(ui.groups) do
            for _,row in ipairs(rows) do
                local y=row.y+self:getYScroll()
                local visible=group==ui.group and y<self.height and y+row.height>0
                row:setVisible(visible) row:setEnabled(visible)
            end
        end
    end
    root:addChild(scroll) ui.scroll=scroll
    local rowWidth=scroll.width-40
    local valueWidth=math.max(140,tm:MeasureStringX(font,"75 km/h")+40)
    local labelWidth=rowWidth-valueWidth-12
    local function wrapped(text,w)
        local lines,line={},""
        for word in text:gmatch("%S+") do
            local candidate=line=="" and word or line.." "..word
            if line~="" and tm:MeasureStringX(font,candidate)>w then lines[#lines+1]=line line=word else line=candidate end
        end
        if line~="" then lines[#lines+1]=line end
        return lines
    end
    for _,f in ipairs(T.fields) do
        ui.groups[f.group]=ui.groups[f.group] or {}
        local topRow=ui.heights[f.group] or 12
        local names=wrapped(f.label,labelWidth)
        local default=T.default(f)
        local help=wrapped(f.help.." Range "..f.min.."-"..f.max.."; default "..default..".",rowWidth)
        local headH=math.max(ch,#names*(fh+2))
        local row=Row:new(12,topRow,rowWidth,headH+6+#help*(fh+2)+12)
        row:initialise() row:instantiate() scroll:addChild(row)
        ui.groups[f.group][#ui.groups[f.group]+1]=row ui.rows[f.key]=row
        for i,line in ipairs(names) do
            local label=ISLabel:new(0,(i-1)*(fh+2),fh,line,0.95,0.95,0.95,1,font,true)
            label:initialise() row:addChild(label)
        end
        local field
        if f.key=="speedKmh" then
            field=ISComboBox:new(rowWidth-valueWidth,0,valueWidth,ch,P,P.updateTuning)
            field.font=font field:initialise() field:instantiate()
            field.speedChoices=true field.doRepaintStencil=true
            field:addOptionWithData("1 km/h",1)
            for speed=5,f.max,5 do field:addOptionWithData(speed.." km/h",speed) end
            P.writeTuningField(field,default)
            field:setToolTipMap({defaultTooltip=f.help})
        else
            field=ISTextEntryBox:new(tostring(default),rowWidth-valueWidth,0,valueWidth,ch)
            field.font=font field:initialise() field:instantiate() field.tooltip=f.help
        end
        row:addChild(field) ui.fields[f.key]=field
        for i,line in ipairs(help) do
            local label=ISLabel:new(0,headH+6+(i-1)*(fh+2),fh,line,0.65,0.72,0.76,1,font,true)
            label:initialise() row:addChild(label)
        end
        ui.heights[f.group]=topRow+row.height+8
    end
    P.tuningGroup("Motion") P.loadTuning()
end


end
