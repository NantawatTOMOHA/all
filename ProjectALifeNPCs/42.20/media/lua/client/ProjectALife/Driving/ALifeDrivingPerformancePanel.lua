local P=require "ProjectALife/Driving/ALifeDrivingPerformance"

ProjectALife.installDrivingPerformancePanel = function()
local Panel=ProjectALife.DrivingPanel

function Panel.updatePerformance(force)
    local ui=Panel.performanceUI
    if not ui or Panel.tab~="performance" then return end
    local now=getTimestampMs()
    if not force and now<(ui.nextRefresh or 0) then return end
    ui.nextRefresh=now+1000
    ui.start:setEnable(not P.active and not Panel.modal)
    ui.stop:setEnable(P.active~=nil and not Panel.modal)
    ui.save:setEnable(P.record~=nil and not P.active and not Panel.modal)
    local r=P.record
    local rows={"<TEXT> <RGB:0.65,0.85,1> "}
    if not r then
        rows[#rows+1]="READY TO RECORD <RGB:0.9,0.92,0.94> <LINE> Press Record 120s, then drive normally. Recording continues when this panel is closed."
    else
        local elapsed=math.min(120,math.max(0,((r.finished or getTimestampMs())-r.started)/1000))
        rows[#rows+1]=(P.active and "RECORDING" or "RECORDING STOPPED")..string.format(" | %.0f / 120 seconds",elapsed)
        rows[#rows+1]=" <RGB:0.9,0.92,0.94> <LINE> "..#r.samples.." car samples | "..#r.carOrder.." cars captured"
        if r.omittedCars>0 then rows[#rows+1]=" | "..r.omittedCars.." additional cars omitted" end
    end
    rows[#rows+1]=" <LINE> "..Panel.plainText(ui.notice or "Stop, then Save report. Attach the small .txt file from Zomboid/Lua to your feedback.")
    local status=table.concat(rows,"")
    if status~=ui.status.text then ui.status.text=status ui.status:paginate() end
    local details={"<TEXT> <RGB:0.65,0.85,1> GAME AND DRIVING WORK <RGB:0.9,0.92,0.94> <LINE> "}
    local latest,previous
    local totals={}
    if r then
        for i=1,120 do
            local bucket=r.buckets[i]
            if bucket then
                if bucket.fps~=nil then previous,latest=latest,bucket end
                for name,m in pairs(bucket.metrics) do
                    local total=totals[name] or {count=0,ms=0,max=0}
                    totals[name]=total total.count=total.count+m.count total.ms=total.ms+m.ms total.max=math.max(total.max,m.max)
                end
            end
        end
    end
    local b=previous or latest
    if b then
        details[#details+1]=string.format("Game FPS: %s | CPU: %s ms | GPU: %s ms <LINE> ",tostring(b.fps),tostring(b.cpu),tostring(b.gpu))
        details[#details+1]=string.format("Lua update gap: mean %.1f ms / max %.0f ms | gaps over 50 ms: %d <LINE> ",
            b.ticks>0 and b.tickMs/b.ticks or 0,b.tickMax,b.hist[6]+b.hist[7]+b.hist[8])
        details[#details+1]=string.format("Controlled cars: %s | loaded cars: %s | loaded zombies: %s <LINE> ",tostring(b.cars),tostring(b.vehicles),tostring(b.zombies))
        details[#details+1]=string.format("Last second: %d searches / %d nodes / %d impulses | visible tab: %s <LINE> ",b.searches,b.nodes,b.impulses,tostring(b.tab))
    else details[#details+1]="Game readings appear after recording starts. <LINE> " end
    details[#details+1]=" <LINE> <RGB:0.65,0.85,1> TIMED SECTIONS <RGB:0.9,0.92,0.94> <LINE> Total time and longest call during this capture. Nested totals overlap. <LINE> "
    local names={fleet="All driving updates",navigation="Navigation",search="Search expansion",plan_setup="Search setup",collision="Collision sweeps",scene="Scene collection",control="Physics control",identity="NPC lookup",map="Map drawing",overview="Status and crew",tuning="Tuning controls",logs="Log panel",recorder="Recorder sampling"}
    for _,name in ipairs(P.sections) do
        local m=totals[name]
        details[#details+1]=m and string.format("%s: %.0f ms total | %.0f ms longest | %d calls <LINE> ",names[name],m.ms,m.max,m.count)
            or names[name]..": no samples <LINE> "
    end
    details[#details+1]=" <LINE> <RGB:0.65,0.85,1> CAPTURE LIMITS <RGB:0.9,0.92,0.94> <LINE> 120 seconds, 8 cars, one car sample per second, 80 recent events. Export at most 512 KiB. No continuous file writes or uploads. <LINE> <LINE> Millisecond timing; zero can mean less than one millisecond. Lua update gaps are not render frame times. Native engine and host-server time need separate profiling. <LINE> <LINE> For comparison, replay the same route and tuning. Include a run with the panel closed, then one with the map visible."
    local text=table.concat(details,"")
    if text~=ui.details.text then ui.details.text=text ui.details:paginate() end
end

function Panel.buildPerformance(window,x,y,width,height)
    local font,tm=UIFont.Small,getTextManager()
    local fh=tm:getFontHeight(font)
    local ch=math.max(30,fh+12)
    local root=ISPanel:new(x,y,width,height)
    root:initialise() root:instantiate() window:addChild(root)
    root.backgroundColor={r=0.06,g=0.07,b=0.08,a=0.95}
    local ui={root=root}
    Panel.performanceUI=ui
    local left,top=12,12
    local function button(title,callback)
        local w=tm:MeasureStringX(font,title)+28
        if left+w>width-12 then left=12 top=top+ch+8 end
        local b=ISButton:new(left,top,w,ch,title,Panel,callback)
        b:initialise() root:addChild(b) left=left+w+8 return b
    end
    ui.start=button("Record 120s",function()
        if Panel.modal or P.active then return end
        P.start() ui.notice=nil Panel.updatePerformance(true)
    end)
    ui.start.tooltip="Starts a new bounded capture, replacing the previous in-memory capture. Export the previous one first if you want to keep it."
    ui.stop=button("Stop recording",function() if not Panel.modal then P.stop() Panel.updatePerformance(true) end end)
    ui.save=button("Save report",function()
        if Panel.modal then return end
        local file,err=P.export()
        ui.notice=file and "Saved: Zomboid/Lua/"..file..". Attach this file to your feedback." or err
        Panel.updatePerformance(true)
    end)
    Panel.saveButtonStyle(ui.save)
    top=top+ch+12
    local function rich(y,h)
        local box=ISRichTextPanel:new(12,y,width-24,h)
        box:initialise() box.autosetheight=false box.clip=true box.defaultFont=font
        box.marginLeft,box.marginRight,box.marginTop,box.marginBottom=12,28,12,12
        box.backgroundColor={r=0.04,g=0.055,b=0.075,a=1}
        box.borderColor={r=0.25,g=0.32,b=0.4,a=1}
        box:addScrollBars() root:addChild(box)
        box.onMouseWheel=function(self,delta)
            self:setYScroll(math.max(math.min(0,self.height-self:getScrollHeight()),math.min(0,self:getYScroll()-delta*fh*3)))
            return true
        end
        return box
    end
    local statusH=math.min(fh*4+24,math.max(fh*3+24,math.floor((height-top-24)*0.3)))
    ui.status=rich(top,statusH)
    top=top+statusH+12
    ui.details=rich(top,math.max(20,height-top-12))
end

end
