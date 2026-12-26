-- Small SHA-256 implementation for server-side PIN hashing, without a native/Java dependency.
-- Pins are salted, never replicated, and protected separately by an online attempt limiter.
CamRecorderSHA256={}
local H=CamRecorderSHA256
local mod=4294967296
local function band(a,b)
    local result,place=0,1
    for _=1,32 do local x,y=a%2,b%2;if x==1 and y==1 then result=result+place end;a=math.floor(a/2);b=math.floor(b/2);place=place*2 end
    return result
end
local function bxor(a,b) return (a+b-2*band(a,b))%mod end
local function xor3(a,b,c) return bxor(bxor(a,b),c) end
local function ror(a,n) local low=a%2^n;return math.floor(a/2^n)+low*2^(32-n) end
local k={1116352408,1899447441,3049323471,3921009573,961987163,1508970993,2453635748,2870763221,3624381080,310598401,607225278,1426881987,1925078388,2162078206,2614888103,3248222580,3835390401,4022224774,264347078,604807628,770255983,1249150122,1555081692,1996064986,2554220882,2821834349,2952996808,3210313671,3336571891,3584528711,113926993,338241895,666307205,773529912,1294757372,1396182291,1695183700,1986661051,2177026350,2456956037,2730485921,2820302411,3259730800,3345764771,3516065817,3600352804,4094571909,275423344,430227734,506948616,659060556,883997877,958139571,1322822218,1537002063,1747873779,1955562222,2024104815,2227730452,2361852424,2428436474,2756734187,3204031479,3329325298}
function H.hash(text)
    local bytes={text:byte(1,#text)};local bits=#bytes*8;bytes[#bytes+1]=128
    while #bytes%64~=56 do bytes[#bytes+1]=0 end
    for i=7,0,-1 do bytes[#bytes+1]=math.floor(bits/2^(i*8))%256 end
    local state={1779033703,3144134277,1013904242,2773480762,1359893119,2600822924,528734635,1541459225}
    for at=1,#bytes,64 do
        local w={}
        for i=1,16 do local p=at+(i-1)*4;w[i]=bytes[p]*16777216+bytes[p+1]*65536+bytes[p+2]*256+bytes[p+3] end
        for i=17,64 do local a,b=w[i-15],w[i-2];w[i]=(w[i-16]+xor3(ror(a,7),ror(a,18),math.floor(a/8))+w[i-7]+xor3(ror(b,17),ror(b,19),math.floor(b/1024)))%mod end
        local a,b,c,d,e,f,g,h=unpack(state)
        for i=1,64 do
            local choose=bxor(band(e,f),band(mod-1-e,g));local maj=xor3(band(a,b),band(a,c),band(b,c))
            local t1=(h+xor3(ror(e,6),ror(e,11),ror(e,25))+choose+k[i]+w[i])%mod
            local t2=(xor3(ror(a,2),ror(a,13),ror(a,22))+maj)%mod
            h=g;g=f;f=e;e=(d+t1)%mod;d=c;c=b;b=a;a=(t1+t2)%mod
        end
        local values={a,b,c,d,e,f,g,h};for i=1,8 do state[i]=(state[i]+values[i])%mod end
    end
    local out={};for _,v in ipairs(state) do out[#out+1]=string.format("%08x",v) end;return table.concat(out)
end
function H.equal(a,b)
    if type(a)~="string" or type(b)~="string" or #a~=#b then return false end
    local difference=0;for i=1,#a do if a:byte(i)~=b:byte(i) then difference=difference+1 end end;return difference==0
end
