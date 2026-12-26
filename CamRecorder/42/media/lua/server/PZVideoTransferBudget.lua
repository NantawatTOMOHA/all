-- Byte-credit scheduling for completed media only; it never selects render clients.
CamRecorderTransferBudget={}
local B=CamRecorderTransferBudget
function B.group(state,recording,factionName)
    local security=state.security and state.security[recording.cameraId]
    local circuit=security and state.circuits and state.circuits[security.circuit]
    if circuit and circuit.faction and factionName then
        local name=factionName(circuit.owner)
        if name and name~="" then return "faction:"..name end
    end
    return security and security.circuit and security.circuit~="" and "circuit:"..security.circuit or "player:"..recording.owner
end
local function lane() return {pending={},tokens=65536,last=0,cursor=""} end
function B.new(clock)
    local s={clock=clock,up=lane(),down=lane(),active={},maxClients=4,upRate=1048576,downRate=2097152,queueLimit=512,ttl=12000}
    function s:configure(upRate,downRate,maxClients)
        self.upRate=math.max(32768,upRate);self.downRate=math.max(32768,downRate);self.maxClients=math.max(1,maxClients)
    end
    function s:reset() self.up=lane();self.down=lane();self.active={} end
    function s:release(key,owner)
        local a=self.active[key];if a and a.owner==owner then self.active[key]=nil;return true end
        return false
    end
    function s:authorized(key,owner)
        local a=self.active[key];return a~=nil and a.owner==owner and a.expires>self.clock()
    end
    function s:enqueue(kind,key,group,owner,bytes,callback)
        local l=kind=="up" and self.up or self.down
        if kind=="up" and self:authorized(key,owner) then return true end
        if not l.pending[key] then local n=0;for _ in pairs(l.pending) do n=n+1 end;if n>=self.queueLimit then return false end end
        local old=l.pending[key]
        l.pending[key]={key=key,group=group,owner=owner,bytes=math.max(1,bytes),callback=callback,created=old and old.created or self.clock(),touched=self.clock()}
        return true
    end
    function s:drainLane(kind,l,rate,now)
        if l.last==0 then l.last=now end
        l.tokens=math.min(65536,l.tokens+math.max(0,now-l.last)*rate/1000);l.last=now
        for key,item in pairs(l.pending) do if now-item.touched>60000 then l.pending[key]=nil end end
        for _=1,64 do
            local pending=false;for _ in pairs(l.pending) do pending=true;break end
            if not pending then break end
            local owners={};local ownerCount=0
            if kind=="up" then
                for _,a in pairs(self.active) do if not owners[a.owner] then owners[a.owner]=true;ownerCount=ownerCount+1 end end
            end
            local firstItem,nextItem
            for _,item in pairs(l.pending) do
                if (kind~="up" or owners[item.owner] or ownerCount<self.maxClients) and item.bytes<=l.tokens then
                    if not firstItem or item.group<firstItem.group or item.group==firstItem.group and
                        (item.created<firstItem.created or item.created==firstItem.created and item.key<firstItem.key) then firstItem=item end
                    if item.group>l.cursor and (not nextItem or item.group<nextItem.group or item.group==nextItem.group and
                        (item.created<nextItem.created or item.created==nextItem.created and item.key<nextItem.key)) then
                        nextItem=item
                    end
                end
            end
            local item=nextItem or firstItem
            if not item then break end
            l.pending[item.key]=nil;l.cursor=item.group;l.tokens=l.tokens-item.bytes
            if kind=="up" then self.active[item.key]={owner=item.owner,expires=now+self.ttl} end
            local ok,reason=pcall(item.callback)
            if not ok then self.active[item.key]=nil;print("[CamRecorder transfer callback] "..tostring(reason)) end
        end
    end
    function s:pump()
        local now=self.clock()
        for key,a in pairs(self.active) do if now>=a.expires then self.active[key]=nil end end
        self:drainLane("up",self.up,self.upRate,now);self:drainLane("down",self.down,self.downRate,now)
    end
    return s
end
