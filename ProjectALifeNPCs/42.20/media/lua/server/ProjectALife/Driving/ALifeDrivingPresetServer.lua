require "ProjectALife/Core/ALifeSafeCall"
local Codec=require "ProjectALife/Driving/ALifeDrivingRouteLibrary"
local Route=require "ProjectALife/Driving/ALifeDrivingRoute"
local S={tag="ProjectALife.DrivingRoutes.v1",protocol=1,peers=setmetatable({},{__mode="k"})}
ProjectALife.DrivingPresetServer=S

function S.sweepPlayers(live)
    local gone={}
    for player in pairs(S.peers) do
        if not live[player] then gone[#gone+1]=player end
    end
    for _,player in ipairs(gone) do S.peers[player]=nil end
end

function S.read()
    local record=ModData.getOrCreate(S.tag)
    if type(record)~="table" or record.schema~=nil and record.schema~=1 then
        return nil,"Server route storage is unavailable or uses a newer format. Existing data was kept."
    end
    local best,revision,slot,damaged=nil,0,nil,false
    for i=1,2 do
        local bank=record["bank"..i]
        if bank~=nil then
            local valid=type(bank)=="table" and #bank>0 and #bank<=Codec.maxChunks
            if valid then
                for _,part in ipairs(bank) do
                    if type(part)~="string" or #part>Codec.chunkBytes then valid=false break end
                end
            end
            local items,seq
            if valid then items,seq=Codec.decode(table.concat(bank)) end
            if items and seq>revision then best,revision,slot=items,seq,i end
            if not items then damaged=true end
        end
    end
    if not best and (damaged or record.schema~=nil) then
        return nil,"Server route storage could not be read. Existing data was kept; saving is disabled."
    end
    return {record=record,items=best or {},revision=best and revision or 1,slot=slot,
        notice=damaged and "Recovered the previous valid server route library." or nil}
end

function S.commit(state,items)
    if state.revision>=1000000000 then return nil,"Server route revision limit reached." end
    local text=Codec.encode(items,state.revision+1)
    if #text>Codec.maxBytes or not Codec.decode(text) then return nil,"Server route library exceeds its storage limits." end
    local chunks=Codec.split(text)
    local slot=state.slot==1 and 2 or 1
    state.record["bank"..slot]=chunks
    state.record.schema=1
    state.items,state.revision,state.slot=items,state.revision+1,slot
    return true
end

function S.write(state,args)
    local name,err=Codec.name(args.name)
    if not name then return nil,err end
    local found,index
    for i,item in ipairs(state.items) do
        if item.name:lower()==name:lower() then found,index=item,i break end
    end
    if args.action=="save" and found then return nil,"A server route with this name exists. Select it and use Update saved preset." end
    if args.action~="save" and not found then return nil,"This server route no longer exists. Refresh the library." end
    if args.action=="save" and #state.items>=Codec.maxPresets then return nil,"The server library holds 100 presets. Delete one before adding another." end
    local points
    if args.action~="delete" then
        points,err=Route.copy(args.points)
        if not points then return nil,err end
    end
    local items={}
    for i,item in ipairs(state.items) do if i~=index then items[#items+1]=item end end
    if args.action~="delete" then items[#items+1]={name=found and found.name or name,points=points} end
    table.sort(items,function(a,b) return a.name:lower()<b.name:lower() end)
    return S.commit(state,items)
end

function S.reply(player,args,state,ok,message)
    local canEdit=ProjectALife.DrivingProbe.admin(player)
    if not state then
        sendServerCommand(player,"ALifeDrivingRoutes","error",{request=args.request,message=message})
        return
    end
    local text=Codec.encode(state.items,state.revision)
    local chunks=Codec.split(text)
    local count=#chunks
    for i=1,count do
        sendServerCommand(player,"ALifeDrivingRoutes","library",{request=args.request,epoch=S.epoch,
            index=i,count=count,text=chunks[i],
            canEdit=canEdit,ok=ok,message=message or state.notice})
    end
end

function S.command(module,command,player,args)
    if module~="ALifeDrivingRoutes" or command~="request" or not isServer() or not player
            or type(args)~="table" or type(args.request)~="string" or #args.request>64 then return end
    local D=ProjectALife.DrivingDemo
    if not D or not D.enabled() then return end
    local now=getTimestampMs()
    local peer=S.peers[player] or {}
    peer.tokens=math.min(4,(peer.tokens or 4)+math.max(0,now-(peer.at or now))/250)
    peer.at=now S.peers[player]=peer
    if peer.tokens<1 then S.reply(player,args,nil,false,"Too many route requests. Wait a moment, then refresh.") return end
    peer.tokens=peer.tokens-1
    if args.protocol~=S.protocol or args.version~=D.version then
        S.reply(player,args,nil,false,"Route library version mismatch. Restart both clients and the server on the same build.") return
    end
    if args.action~="list" and args.action~="save" and args.action~="update" and args.action~="delete" then return end
    S.epoch=S.epoch or tostring(now)
    local success,state,err=pcall(S.read)
    if not success then S.reply(player,args,nil,false,"Could not read the server route library. Existing data was kept.") return end
    if not state then S.reply(player,args,nil,false,err) return end
    local ok,message=true,nil
    if args.action~="list" then
        if not ProjectALife.DrivingProbe.admin(player) then
            ok,message=false,"Only server admins can save, update or delete server routes."
        elseif args.epoch~=S.epoch or args.revision~=state.revision then
            ok,message=false,"Server routes changed since you opened them. The library was refreshed; review it and try again."
        else
            local completed
            completed,ok,message=pcall(S.write,state,args)
            if not completed then ok,message=false,"Could not save server routes. Refresh to check the library before retrying." end
            if ok then
                message=args.action=="delete" and "Server route deleted. Car queues are unchanged."
                    or "Saved to server routes. Available to other clients; existing car queues are unchanged."
                local players=getOnlinePlayers()
                for i=0,players:size()-1 do
                    local other=players:get(i)
                    if other~=player and S.peers[other] then
                        sendServerCommand(other,"ALifeDrivingRoutes","changed",{epoch=S.epoch,revision=state.revision})
                    end
                end
            end
        end
    end
    S.reply(player,args,state,ok==true,message)
end

Events.OnClientCommand.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnClientCommand:S.command", S.command) or S.command)
return S
