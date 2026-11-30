-- Survivor PDA: A-LIFE CONTRACTS texts that follow who they speak of. A text may hold {K:male form|female form}, K = N
-- (the person who hired you), T (the target: the one to find, bring home, kill or carry word to) or P (your survivor).
-- The forms are chosen with vars._N / _T / _P (true = a woman, false = a man, nil = not known: the first form).
-- Kahlua's gsub gives a replacement function only its first capture, so the tags are read with string.find.
local X={}
function X.Resolve(s,v)
 if type(s)~='string' or not string.find(s,'{',1,true) then return s end
 local out,i={},1
 while true do
  local a,b,k,m,f=string.find(s,'{(%u):([^|{}]*)|([^|{}]*)}',i)
  if not a then break end
  out[#out+1]=string.sub(s,i,a-1);out[#out+1]=(type(v)=='table' and v['_'..k]==true) and f or m;i=b+1
 end
 out[#out+1]=string.sub(s,i)
 return table.concat(out)
end
-- [KEY] names, then the tags
function X.Fill(s,v)
 s=tostring(s or '')
 for k,x in pairs(v or {}) do if type(k)=='string' and string.sub(k,1,1)~='_' then s=s:gsub('%['..k..'%]',function() return tostring(x) end) end end
 return X.Resolve(s,v)
end
-- the local survivor (client side: the reader of the PDA)
function X.Player()
 local p=getSpecificPlayer and getSpecificPlayer(0);if not p then return nil end
 local ok,f=pcall(function() return p:isFemale() end);if ok and type(f)=='boolean' then return f end
 return nil
end
PRPGE_ALifeSex=X
return X
